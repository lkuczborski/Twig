# Twig architecture

Twig is a native macOS 14+ menu bar utility built with Swift 6, SwiftUI, and a narrow AppKit launch boundary. Its only third-party dependency is [Sparkle](https://sparkle-project.org), which checks for and installs updates; nothing else in the app uses the network. Discovery suggests a compatible editor from local evidence; it cannot establish which editor a person actually prefers without a saved choice.

## Targets and responsibilities

| Target / component | Responsibility |
| --- | --- |
| `TwigCore/Discovery` | Discover existing Codex, Claude Code, Grok Build, Devin Desktop, Antigravity, Conductor, T3 Code, OpenCode, registered linked, and explicitly added checkouts; parse live Git metadata, estimate recent activity, cache project inference in a scanner actor. |
| `TwigSync` | FSEvents lifecycle, directory-event routing, and pending refresh state independent of views. |
| `TwigCore/Detection` | Scan project structure and bounded snippets; return ranked editor/target candidates with reasons. |
| `TwigCore/Launching` | Identify installed app bundles and resolve launch policy without launching anything. |
| `TwigCore/Preferences` | Versioned preferences, canonical worktree keys, atomic JSON persistence. |
| `TwigCore/Presentation/WorktreePresentation.swift` | Project-type and successful-open-age descriptions derived from existing detection and preferences. |
| `TwigCore/Git/GitStatusReader.swift`, `GitStatusParser.swift`, `BoundedGitProcess.swift` | Bounded local read-only Git status and merged-branch verdicts, parsed independently of discovery. |
| `TwigCore/Git/WorktreeRemover.swift`, `Twig/Stores/WorktreeCleanup.swift` | Deletion eligibility and confirmed `git worktree remove` of merged linked worktrees. |
| `Twig/Services/WorktreeGitStatusStore.swift` | Observable status cache, bounded parallel reads, event invalidation, and visibility cancellation. |
| `Twig/Services/UpdateService.swift` | Sparkle updater lifecycle, its saved choices, and the update notice shown in the menu. |
| `Twig` | Menu bar, search, worktree actions, detection details, settings, observable state, and `NSWorkspace` integration. |
| `TwigInspect` | Read-only JSON diagnostics using the same core discovery, detection, and launch resolution. Never opens an editor or saves settings. |
| `TwigCoreTests` | Swift Testing fixtures for discovery, detection, caching, installed apps, policy, and persistence. |
| `TwigSyncTests` | Refresh-state/routing fixtures and real FSEvents integration tests. |

```mermaid
flowchart LR
    Files[Agent folders + Git metadata] --> Discovery[WorktreeDiscoverer]
    Discovery --> Scanner[WorktreeScanner actor]
    Projects[Project files] --> Detection[ProjectDetector]
    Detection --> Scanner
    Scanner --> Store[TwigStore / MainActor]
    Preferences[Versioned preferences] --> Store
    Apps[Installed app catalog] --> Resolver[LaunchResolver]
    Store --> Resolver
    Resolver --> UI[Menu and details]
    UI -->|User opens worktree| Workspace[WorkspaceService / NSWorkspace]
```

## Discovery contract

The GUI chooses Codex home from its saved setting, then `CODEX_HOME`, then `~/.codex`. `TwigInspect --codex-home PATH` takes precedence over those defaults.

`WorktreeDiscoverer.discover(in:)` returns `WorktreeDiscoveryResult(worktrees:warnings:)`. The supported layout is `<codexHome>/worktrees/<identifier>/<repository>`, with a compatibility path for checkouts directly under `worktrees/<identifier>`. This is a local filesystem convention, not a public Codex API.

`WorktreeCatalog.discover(codexHome:repositoryRoots:options:)` adds the other agent sources described in [agent worktrees and cleanup](features/agent-worktrees-and-cleanup.md). These are Claude Code worktrees under repositories decoded from `~/.claude/projects` folder names (reused until that folder changes or for five minutes), the Grok Build, Devin Desktop, Antigravity, Conductor, T3 Code and OpenCode folders, and explicit repository roots. Every linked worktree registered in a discovered repository's Git metadata is added too. Each `Worktree` carries a `WorktreeSource`, chosen by the location that contains it. Sources can be disabled in preferences. The catalog also returns the folders to watch, with a maximum event depth for each. None of these sources are public APIs, and arbitrary folders are not searched.

A `Worktree` carries its canonical folder path as a stable ID, repository folder name, branch, optional HEAD revision, activity date, and resolved Git administrative/common directories for watching. Branch changes do not change the ID. Discovery accepts Git pointer files or `.git` directories, reads the current `HEAD`, follows safe symbolic refs, and checks loose or packed refs. Detached HEAD is represented by a nil branch; unborn branches may have a name but no revision. Reciprocal Git pointers, when present, must refer back to the checkout. Invalid or missing metadata produces a warning instead of stopping the whole scan.

The scanner does not invoke Git. Symlinked checkout groups, checkouts, project children, and Git reference paths are excluded. Git's explicit `gitdir` and `commondir` pointers may refer outside the checkout, as required by linked worktrees. Small metadata reads are capped at 16 KiB; `packed-refs` has an 8 MiB cap. Only existing checkouts appear; archived or deleted worktrees are not reconstructed.

### What “recent” means

`lastActivity` is the latest observed modification time among:

- The checkout root and up to 2,000 visible project entries through three levels, excluding dependency/build directories and symlinks.
- `.git`, per-worktree `HEAD`, `index`, `logs/HEAD`, and `codex-thread.json`.
- The current loose branch ref, when it exists.

Only modification times are read from `logs/HEAD` and `codex-thread.json`. Activity order uses the later of this activity date and the last successful open through Twig, with canonical path as a stable tie-breaker. Pins are separated at the top. Project order groups all remaining repositories by shared Git identity, uses natural alphabetical project-name order with a repository-key tie-breaker, and preserves activity order inside each group. Search suppresses sections/pins and preserves relevance ranking. `sortOrder` is persisted; legacy `groupByRepository` preferences migrate to the corresponding mode, while new preferences default to Activity. This is not Codex conversation recency. Deep or hidden source edits beyond the scan bounds may not affect order until Git metadata changes or the worktree is opened through Twig. File timestamps can also reflect checkout or build activity.

Activity sections use those same effective dates, the current calendar/time zone, and a shared presentation time: Today, weekday names within this calendar week, Last week, Earlier this month, then month names (including the year for prior years). Unknown activity falls under Older; future timestamps are shown under Today. Local calendar boundaries handle midnight and daylight-saving transitions. Day, time-zone, system-clock, and locale notifications update the presentation time, with refreshes on show and wake as backstops; no polling timer or discovery rescan is needed. Search passes no date map and keeps its flat relevance order. Project grouping is independent of the date map.

The worktree-details implementation uses a separate **last opened** label from `TwigPreferences.lastOpenedDate(for:)`. That value records a successful project open through Twig, including open-once actions. It is not inferred from `lastActivity`, file modification times, Git commits, or Codex chats. Checkouts without a saved successful open have no age label.

## Project detection and launch policy

`ProjectDetector.detect(at:)` returns a `ProjectDetection` containing candidates, the examined file count, and a truncation flag. A `ProjectCandidate` holds an `IDEID`, launch target, project kind, evidence reason, and relative confidence score. Scores rank evidence; they are not probabilities about a user's preference.

Detection visits shallow directories first, through four levels and at most 6,000 entries. It skips symlinks, Git internals, common dependency/build directories, and the contents of project/app bundles. Content inspection has a 1 MiB budget, with at most 64 KiB per file plus a byte to detect truncation. Reads focus on selected configuration formats and ambiguous Objective-C `.m` files. No project script, package manager, build tool, or executable is run.

Rules cover explicit editor metadata, Xcode workspaces/projects and Swift packages, JVM/Android, JavaScript/TypeScript, Python, Rust, Go, C/C++, .NET, PHP, Ruby, R, Flutter/Dart, Unity/Unreal, and additional source-language hints. Editor metadata and manifests rank above source extensions; generic folder editors rank last. A monorepo can yield multiple launch targets, which remain visible in the details window.

`LaunchResolver.resolve(...)` is a pure decision function. Its precedence is:

1. The saved worktree override, including its chosen target when valid.
2. A saved repository editor, resolving its project target in the current checkout.
3. The highest-ranked project-evidence candidate whose IDE is installed.
4. The configured fallback editor, if installed.
5. An installed generic folder editor.
6. Finder.

An unavailable explicit override becomes `.missingApp`; Twig does not silently replace that choice. Targets are normalized and constrained to the worktree, including after symlink resolution. `WorkspaceService` checks existence again immediately before opening and passes URLs to `NSWorkspace`, without shell interpolation. Finder opening, revealing the enclosing folder, and copying the folder path are separate actions.

Installed applications are identified by known bundle identifiers through Launch Services, supplemented by a bounded scan of `/Applications` and `~/Applications`. That scan examines at most three levels and 6,000 entries across both roots, reads at most 256 KiB from an app's `Info.plist`, and does not descend into app bundles or symlinked directories.

## State, persistence, and concurrency

The menu uses one native SwiftUI `glassEffect(.regular)` surface on macOS 26+, with matching rounded clipping. `MenuBarPanelController` presents it through an `NSHostingView` in a transparent, nonactivating `NSPanel`. This avoids `MenuBarExtra`'s additional frosted window backdrop, which caused the glass to sample already-blurred content instead of the desktop directly. There is no AppKit glass wrapper, custom blur, tint, or opacity approximation. Earlier macOS versions use one SwiftUI ultra-thin material in the same transparent panel.

AppKit owns application startup, the status item, positioning, focus, Escape/outside-click dismissal, and reusable Settings/detail windows; SwiftUI owns all view content, controls, glass, and observable model bindings. Presentation actions are explicit callbacks, so the hosted views do not rely on scene actions from an absent SwiftUI scene. Native edit-menu commands preserve text editing. Event monitors exist only while the panel is open and are removed on dismissal. Native action-menu tracking preserves the parent panel, and clicks on Twig's status button are left to its native status-item handling rather than the outside-click monitor. No refresh polling or presentation timer is added.

On macOS 27, `NSStatusItemExpandedInterfaceDelegate` connects the panel to AppKit’s expanded-interface session, which owns the clicked status item’s selection while search is focused. Explicit dismissal cancels the session; its end callback hides the panel. Older versions keep the button target/action path. Shortcut activation attempts a programmatic click and falls back to direct panel presentation; a session highlight from that fallback is not assumed. The panel aligns with the status button’s left edge when it fits, otherwise its right edge, then clamps to that screen’s visible bounds.

Search keeps the scroll container alive and sizes its viewport from the unfiltered catalog, so matching and empty states do not resize the hosting panel or move the search header. SwiftUI geometry changes resize and re-anchor the panel when its catalog or banners change; presentation restores search focus through `FocusState`.

Worktree button actions capture modifier flags synchronously. Option-click opens the checkout folder through the existing workspace service; an ordinary click resolves and opens its IDE. The same Finder action remains available in the row menu.

`TwigStore` owns observable UI state on `MainActor`. The `WorktreeScanner` actor serializes discovery and detection off the main actor. It caches project inference by canonical checkout ID, rechecks only invalidated or new checkouts, and prunes removed entries. Git metadata and activity are refreshed on a relevant change; branch-only changes reuse project inference. Manual full refresh and changing Codex home discard inference. Results from a Codex home that changed during scanning are discarded.

### Event-driven syncing

There is no repeating refresh timer. A utility-queue FSEvents stream watches the worktree catalog, each linked checkout's external Git administrative/common directories, and application directories. Missing roots are watched through their closest existing ancestor until creation. Directory notifications are batched by macOS with a one-second latency; a single 250 ms debounce coalesces a delivered burst while content is visible. Common build/dependency events and Git object churn are ignored. A checkout event invalidates that project's inference; an external HEAD/ref event refreshes metadata; catalog changes trigger discovery; app installation/removal invalidates the application catalog.

Changes merge into pending state while Twig's views are hidden, without scheduling scans. An unchanged menu reopening does no work. Opening after a relevant change consumes pending work; clicking a row waits for any active refresh before resolving its current target. Small AppKit window observers measure actual visibility because SwiftUI can retain dismissed content. Visible details, repository Settings, and welcome surfaces also participate so their checkout context stays current.

Dropped events and moved roots trigger conservative full invalidation and subscription rebuilding. The event ID captured before a scan is used when expanding/replacing subscriptions, so events during the scan are replayed. Sleep stops the stream; wake restarts it and marks data stale, with scanning deferred if hidden. A failed watcher falls back to refreshing on presentation and exposes manual ⌘R. FSEvents are advisory, so manual full refresh remains available.

Launch Services lookup runs on the main actor; supplementary application-directory scanning runs in a detached utility task. The app catalog is cached until a relevant event or explicit refresh. The small preferences file remains synchronous and owned by the main actor.

Preferences are stored at `~/Library/Application Support/Twig/preferences.json`, with schema version 1 and atomic writes. They contain Codex home, fallback editor, per-worktree overrides, and last-open timestamps. Overrides use canonical checkout paths, not repository names or branch names, so sibling worktrees keep independent choices. Selecting a project in details can save its target as well as its IDE. “Automatic” removes that override.

Unknown schema versions or unreadable preferences block ordinary saves to preserve existing data. The GUI offers explicit backup-and-reset recovery. `PreferencesPersisting` is the existing injection boundary for alternative storage; `TwigStore` currently uses `FilePreferencesStore` directly.

## Worktree details

Worktree details are included in v0.2 build 3. Automated and native preview checks are recorded in [VERIFICATION.md](VERIFICATION.md), with their practical limits.

`WorktreePresentation` derives a useful project type for the resolved launch target and formats saved successful-open times. `WorktreeRowView` and `WorktreeMetadataView` retain two-line rows and branch identity, fitting secondary context into the available width. The destination icon comes from the installed application's metadata; unavailable editors and Finder have explicit fallback presentation. Tooltips and accessibility descriptions retain context that does not fit inline.

`GitStatusReader` in `Sources/TwigCore/Git/GitStatusReader.swift` obtains changed-file and conflict counts plus ahead/behind counts against the locally known upstream. `GitStatusParser.swift` interprets the machine-readable output; `BoundedGitProcess.swift` owns process execution and its limits. These reads use local Git with argument arrays, never a shell or fetch. The default aggregate budget is two seconds and 1 MiB of command output per checkout read, including configuration, tracked-file, attribute, and status commands. Positive finite timeout overrides are accepted only up to 60 seconds. Errors, cancellation, unsupported filtered-file comparisons, and budget exhaustion produce unavailable status, not a zero-change result.

For clean, unlocked linked worktrees, the same reader asks whether HEAD is contained in an integration branch (`origin/HEAD`, `main`, `master`, `origin/main`, `origin/master`), or whether a squash merge left no file differences. Freshly created branches with a single reflog entry are excluded. Verdicts are cached by checkout, HEAD and integration refs. Removal re-reads status, then runs `git worktree remove` without `--force` and with hooks disabled, keeping the branch.

Status inspection disables repository filter commands, hooks, filesystem-monitor commands, optional locks, and transports, and does not execute project code. Tracked filter attributes that would affect comparison make status unavailable; unused filter configuration alone does not. Nested submodule uncommitted/untracked contents are excluded; a changed gitlink commit still counts. Ahead/behind values describe existing local refs and can be stale relative to a remote until another tool fetches.

`Sources/Twig/Services/WorktreeGitStatusStore.swift` owns status results separately from discovery and editor inference, so status does not block the worktree list. It schedules `min(8, max(4, cores / 2))` checkout reads concurrently in display order, caches results by canonical checkout ID, invalidates them on relevant filesystem/Git changes, and drops obsolete in-flight results. When all Twig views are hidden, active work is cancelled and pending changes are retained for the next presentation. There is no idle polling timer. Manual refresh remains available; unavailable results are retried when Twig is presented again.

Status invalidation includes Git exclude and attribute metadata, scopes known linked-worktree index events to the relevant checkout, and conservatively refreshes after `MustScanSubDirs` or ancestor notifications. These paths have automated routing coverage; the verification record distinguishes the native checks performed from fixture coverage.

## Privacy and extension boundaries

The app reads local project structure, selected small source/configuration snippets, Git metadata, installed app metadata, and its own preferences. It does not read agent conversations, session logs, credentials, or Git commit messages. Discovery and inspection do not modify worktrees; only a confirmed deletion removes one. Opening an IDE is an explicit user action; the receiving IDE controls its own project-loading behavior.

Extend the current layers rather than adding project rules to views:

- Add an editor's stable identifier and bundle IDs to the catalog, then add evidence rules and fixture coverage. Keep unavailable-editor behavior in launch policy.
- Add project formats in the detector, preserving bounded reads, reasons, deterministic ranking, and target containment.
- Add future actions through an action model and the platform service boundary; keep scanning side-effect free.
- Add a new agent's worktree folder to `WorktreeSource` and `WorktreeLocations.layoutRoots`, with a fixture in `AgentWorktreeDiscoveryTests`. Introduce a discovery-source protocol only if a source needs more than a folder layout.
- Extend event routing or scan caching while preserving hidden-state coalescing, a manual full refresh, and the same core result types.
- Migrate preference schema explicitly before introducing repository-wide rules or custom applications.

Discovery, detection, launch-policy, and persistence tests use isolated directory fixtures and do not need installed IDEs, an active Codex account, a GUI session, or Git execution. Status tests additionally create isolated Git repositories to exercise actual status behavior. Real watcher tests require access to the macOS FSEvents service; GUI launching and window visibility still require smoke testing. `TwigInspect` exposes the actual local candidates and decisions for that verification; its JSON includes paths and branch names, so review it before sharing.


## Updates

Sparkle reads `appcast.xml` from the latest GitHub release once a day. The feed, its release notes, and the download are all signed with an EdDSA key whose public half is `SUPublicEDKey` in `Support/Info.plist`; Twig refuses a feed or an archive that does not match, before unpacking it. System profiling is off, so a check sends nothing beyond an ordinary web request that names the app version.

Twig has no Dock icon, so a scheduled check never opens a window. `UpdateService` shows the new version at the bottom of the menu instead, and Sparkle's window opens when the person chooses it. With automatic installation on, the update is downloaded and verified in the background, then installed when Twig quits or when the person chooses **Relaunch** in the menu. Development bundles have no feed address, which turns the updater off.

## Distribution

`Support/Info.plist` defines `com.luku.Twig`, the version and build numbers, the icon, and the minimum system version. Both build workflows use `script/bundle.sh` to stage the same metadata, icon, licenses, and `Sparkle.framework`, without the XPC services that only sandboxed apps need. The development workflow ad-hoc signs; `script/release.sh` requires a clean commit, builds both CPU architectures, Developer ID signs with hardened runtime and a secure timestamp, notarizes, staples, and validates the extracted download. Credentials stay in Keychain. The packaging script cannot publish a repository or release; publication follows verification as an independent explicit operation.
