# Twig verification

The records below distinguish development checks from distribution checks. The current release is v0.4, **0.4.0, build 6**, which replaced the unannounced build 5. The refreshed v0.2 is **0.2.0, build 3**; the original build 2 record is retained as historical evidence.

## v0.4 build 6 distribution — 22 December 2026

Build 6 adds [built-in updates](ARCHITECTURE.md#updates) to v0.4 and replaces build 5 at the owner's request. Automatic checks are on by default and automatic installation is off.

The release pipeline passed **195 tests in release configuration, 170 core and 25 sync**, and built both **arm64 and x86_64** with **Xcode 27.2**. The app is Developer ID signed with hardened runtime, notarized by Apple (submission `dc8af2e5-0a5a-45de-b1a6-f0677dc88442`, Accepted, no issues in the log), and stapled. Signature, stapled-ticket and Gatekeeper checks passed for the staged app and for the app extracted from the final ZIP.

Packaging used commit `ce89de9bedb0f660a3e9b272bb2f065e858caafa` on `main`, which the moved `v0.4` tag points to. The public ZIP matched its checksum, the public ZIP and `appcast.xml` were byte-identical to the verified build, and both update signatures verified. A copy of the app relabelled as build 5 then found, downloaded and installed build 6 from the public GitHub feed, and passed Gatekeeper afterwards. Build 5's files and tag target were preserved locally. Producing an Intel slice does not constitute testing on Intel hardware.

## Built-in updates, development checks — 21 December 2026

Sparkle 2.11.0 was exercised with Developer ID signed, un-notarized copies of the universal release build that used their own bundle identifier and a signed feed on `localhost`.

- With automatic installation on, build 6 downloaded build 7 in the background and installed it on quit. The menu notice's **Relaunch** action also installed and reopened it.
- With the default settings, the scheduled check opened no window and showed the new version in the menu. Choosing it closed the menu and opened Sparkle's window with the release notes; **Install Update** and **Install and Relaunch** completed the update.
- A feed changed after signing was refused before any download, and an archive changed after signing was refused before unpacking. Both copies stayed on build 6, while an unmodified control updated.
- The updates used Twig's real signing key. A temporary hook, not kept in the source, pressed the buttons. The build 6 distribution record covers the public GitHub feed.

## v0.4 build 5 distribution — 21 December 2026

v0.4 recognizes Grok Build desktop worktrees and worktrees made in Codex chat folders, and limits bulk deletion to the current search; see [agent worktrees and cleanup](features/agent-worktrees-and-cleanup.md). `Support/Info.plist` sets version **0.4.0**, build **5**.

The release pipeline passed **195 tests in release configuration, 170 core and 25 sync**, and built both **arm64 and x86_64** with **Xcode 27.2**. The app is Developer ID signed with hardened runtime, notarized by Apple (submission `64d103ff-5e50-4644-bac3-232909795f1a`, Accepted, no issues in the log), and stapled. Signature, stapled-ticket and Gatekeeper checks passed for the staged app and for the app extracted from the final ZIP.

Packaging used commit `fa19689f741110b848f4853bb91131714d19d93c`, which the annotated `v0.4` tag points to; this record is later bookkeeping. The uploaded ZIP matched its published SHA-256 checksum and was byte-identical to the verified build, and the app from the public download passed the Gatekeeper and stapled-ticket checks. The owner confirmed that the Grok Build and Codex icons look right in the menu. Producing an Intel slice does not constitute testing on Intel hardware.

## v0.3 build 4 distribution — 11 December 2026

v0.3 adds discovery of worktrees from Codex, Claude Code, Grok Build, Devin Desktop, Antigravity, Conductor, T3 Code and OpenCode, and merged-worktree cleanup; see [agent worktrees and cleanup](features/agent-worktrees-and-cleanup.md). `Support/Info.plist` sets version **0.3.0**, build **4**.

The release pipeline passed **194 tests in release configuration, 169 core and 25 sync**, and built both **arm64 and x86_64** with **Xcode 27.2**. The app is Developer ID signed with hardened runtime, notarized by Apple (submission `3b13bcb1-f69d-4298-9dda-4193443354af`, Accepted, no issues in the log), and stapled. Signature, stapled-ticket and Gatekeeper checks passed for the staged app and for the app extracted from the final ZIP. The ZIP bundles the eight agent icons and their source notice in `Resources/SourceIcons`.

Packaging used commit `2a599cd2fc8dc43c2f44862db4c6361c4dc972bd`, which the annotated `v0.3` tag points to; this record is later bookkeeping. The uploaded ZIP matched its published SHA-256 checksum and was byte-identical to the verified build. The GitHub Actions run for the release was not picked up because no runner with the `xcode-27` label was registered; the release pipeline's own test run covers the same suite. In the demo app, agent icons, the merged filter with **Delete All…**, and the Settings source list were checked. The Devin Desktop and Antigravity folders were not observed on a real install of those apps. Producing an Intel slice does not constitute testing on Intel hardware.

## v0.2 build 3 distribution — 7 November 2026

The final code and approved no-separator layout passed a fresh complete debug suite: **171 tests, 148 core and 23 sync**, including real FSEvents tests, with no warnings or errors. `Support/Info.plist` keeps version **0.2.0** and increments the build number to **3**. The README uses the user-supplied CleanShot X capture of the actual native Activity view with disposable repositories.

The release pipeline also passed **171 tests in release configuration** and built both **arm64 and x86_64** with **Xcode 27.2**. Build 3 is Developer ID signed with hardened runtime, notarized by Apple (submission `111fcf5f-684a-48e6-a874-3ceb37147902`, Accepted), and stapled. Signature, stapled-ticket, and Gatekeeper checks passed for the staged app and the app extracted from the final ZIP. Apple's submission log reported no issues. The release has no `TWIG_PREVIEW` override or bundled demo repositories.

Packaging used commit `6e19194c0290efddd4e97615334b2bc2960cc254`; subsequent release bookkeeping changes only this verification record. The previously published build 2 archive, checksum, release metadata, and tag target were preserved locally before replacement. The public release contains the universal app ZIP, its SHA-256 checksum, and GitHub's source archives; intro media remains excluded. Producing an Intel slice does not constitute testing on Intel hardware. The older-macOS, full VoiceOver, and multi-display limits recorded below still apply.

## v0.2 build 3: date sections and simpler menu — 7 November 2026

Activity now groups the effective activity dates into Today, earlier weekdays in the current calendar week, Last week, Earlier this month where applicable, and older month headings. Pins remain separate, Project keeps alphabetical repository groups, and search remains flat and relevance-ranked. The final approved presentation uses adaptive gray section labels, extra top spacing, counts, and no separator lines. Sorting moved to Settings → Worktree list, and the permanent keyboard-hint footer was removed; keyboard handlers remain in place.

The complete regression run passed **171 tests: 148 core and 23 sync**, including 12 calendar-grouping tests. Coverage includes local midnight, configurable week starts, time-zone differences, both Warsaw daylight-saving transitions, weeks crossing month/year boundaries, effective-date overrides, future/unknown dates, pins/deduplication, stable localized section IDs, and unchanged Project/search behavior. Calendar, time-zone, clock, and locale notifications refresh headings without polling, with show/wake refreshes as backstops.

The `--demo-activity` preview built and launched with isolated preferences and five real Git worktrees. Native inspection confirmed Today (two worktrees), Thursday, Last week, and October, stronger section headings, and the absence of the header sort control and keyboard footer. All five rows fit in the inspected preview. Source, checkout, Git administrative, and current-branch-reference timestamps are backdated consistently with the saved open history. The Settings sort control compiled; its native interaction was left for later after the user took control to capture the preview. The debug app remains separate from the user's real discovery preferences. Subsequent styling-only builds passed after adjusting the gray headings and spacing and removing separators. The user approved the final interface and supplied the CleanShot X capture now used in the README; the screenshot shows the native app with disposable demonstration repositories.

## Activity / Project sorting before the final Settings move — 7 November 2026

This earlier development check used a saved Activity / Project switch in the menu header. The final build moves that control to Settings → Worktree list, as recorded above. Activity preserves global recent-first order after pins; Project includes every repository in natural alphabetical order, preserving recent-first order inside each project. Search kept relevance ranking and temporarily disabled that earlier header switch. Legacy grouping preferences migrate to the equivalent view, and new preferences default to Activity.

The complete regression run passed **159 tests: 136 core and 23 sync**, including real FSEvents tests. Sorting coverage checks interleaved activity across repositories, natural project-name order, distinct repositories with the same name, singleton and pinned sections, canonical aliases, search-rank preservation, and preference migration/round trips/unknown-value fallback.

Native checks with disposable real repositories confirmed both views, preserved selection across a mode change, arrow navigation in the new visible order, flat search results, and restoration of Project view after clearing the query. The selected mode was saved to preferences. Creating `ActivityCheck.swift` in the third unpinned checkout moved that checkout to the first Recent position automatically and updated its changed-file indicator.

The real worktree list was switched to Activity through the native control, and the saved preference was verified. The normal menu-bar build then compiled and passed launch verification with those real preferences.

Activity remains a bounded estimate from source/Git metadata timestamps and successful Twig opens. Deep or hidden source edits beyond the discovery scan bounds may not change order until Git metadata changes or the worktree is opened through Twig. It is not Codex conversation activity.

## v0.2 build 3: menu-bar presentation — 7 November 2026

On macOS 27, the status item uses `NSStatusItemExpandedInterfaceDelegate` to associate the custom worktree panel with AppKit's expanded-interface session. AppKit's begin/end callbacks show and hide the panel; explicit dismissal cancels the session. Older macOS versions keep the existing button target/action path. The earlier state/highlight retry experiments are removed, and search focus behavior is unchanged.

The panel opens from the status button's left edge if it fits, otherwise aligns the right edges, with a screen-bounds fallback. It uses the status button's own screen and global AppKit coordinates, preserving nonzero screen origins.

The user confirmed edge alignment in the running build. Native geometry also showed the panel and status button both at x=1072, with the 360-point panel fully inside the 1512-point visible screen. The session-based normal build compiled and passed launch verification with real discovery settings. The user then confirmed that the icon stays visibly highlighted after clicking it, including while typing in search. Logical `state`/`isHighlighted` values alone did not verify the system-rendered background in earlier attempts. Right-edge fallback on a repositioned icon, multiple displays, and older macOS versions remain outside completed verification.

The global shortcut retains direct panel presentation as a fallback: macOS 27's session API has no public begin method. A programmatic button click is attempted first, but a visible session highlight from shortcut activation is not assumed. Auxiliary Settings, Welcome, and details windows do not create an expanded-interface session.

## Worktree-details development checks for v0.2 build 3 — 7 November 2026

The implementation adds project type, successful-open age, destination-editor icons, and local Git change/conflict/ahead/behind indicators to the existing two-line rows. These features are included in the refreshed v0.2 build 3. See the [feature record](features/WORKTREE_DETAILS.md) for behavior and limits.

The combined development build passed. An initial complete run passed **152 tests: 130 core, including 16 Git tests, and 22 sync**. A transport-denial test and an `info/exclude` routing test were then added; focused reruns passed **17 Git tests, 20 routing tests, and 3 real FSEvents tests**. Together, those runs cover the final **154-test inventory: 131 core and 23 sync**. This records a complete baseline plus targeted followups, not a single final 154-test run.

Native preview checks used disposable repositories with real Git state and separate preferences. Verified:

- Two changed files, one commit ahead, and one conflicted file with one commit ahead/one behind, matching Git's results for the corresponding fixtures.
- Swift and JS / TS project types, Xcode and Finder destination icons, saved successful-open ages, pins and labels, and preserved branch identity.
- Search and Down-arrow selection, plus exact open dates and all Git counts in the details view.
- Adding an untracked `LiveRefresh.md` file updated the visible changed-file count from **2 to 3** through the filesystem watcher. Adding that file to the common `.git/info/exclude` changed the count from **3 to 2** automatically, without manual refresh.

Independent review identified and corrected invalidation for `info/exclude` and attributes, the scope of known linked-worktree index events, and conservative status refresh for `MustScanSubDirs` and ancestor events. Automated routing coverage passed; the native file-addition and `info/exclude` checks also confirmed automatic status updates.

The demo generator now matches Foundation's canonical spelling of macOS temporary aliases such as `/private/tmp` → `/tmp`, so saved pin, label, and last-opened keys match discovered checkout IDs. The corrected keys were checked directly with Foundation; ordinary `/Users` paths remain unchanged.

The default reader budget is two seconds and 1 MiB across a checkout's commands, with at most four checkout reads running concurrently. Positive finite timeout overrides are bounded at 60 seconds. Core tests cover the status reader's local-only process boundaries; a filtered-repository unavailable state was not exercised through the UI. Full VoiceOver navigation, Intel hardware, and older supported macOS releases were not tested for this feature.

## Original v0.2 build 2 distribution — 7 November 2026

The original v0.2 archive contained **Twig 0.2.0, build 2**, built in release configuration with **Xcode 27.2** for both **arm64 and x86_64**. That release pipeline passed the 124-test suite, signed with Developer ID and hardened runtime, obtained Apple's notarization approval, stapled the ticket, and checked Gatekeeper acceptance both before and after extracting the final ZIP. The requested v0.2 replacement uses build 3; the counts in this paragraph describe the original distribution run.

The signed release is a normal build: it has no `TWIG_PREVIEW` demo preference override. CI continues to exercise Xcode 27.1. Producing an Intel slice does not constitute testing on Intel hardware. VoiceOver, multiple displays, older supported macOS versions, the login approval-required state, and a full sign-out/sign-in cycle remain outside this verification.

## Original v0.2 build 2 application checks — 7 November 2026

All 124 tests passed again (104 core and 20 sync), with real FSEvents tests run outside the tool sandbox. Terminal’s descendant shells had the exact fixture checkout as their working directory, corroborated by Git metadata and saved open time. A Developer ID signed build installed in Applications registered and unregistered launch at login successfully; the original off state was restored. A full sign-out/reboot and an approval-required state were not exercised. The normal build discovered 22 real worktrees with existing preferences; welcome overflow scrolled correctly. See [the v0.2 feature record](features/NEXT_VERSION.md) for details.

Native checks covered keyboard navigation, exact Finder/Xcode opening, label/pin persistence, repository defaults, additional Git roots, and the scrollable welcome. The user confirmed the global shortcut from another app. See the [v0.2 feature record](features/NEXT_VERSION.md) for branch details and validation limits.

The historical v0.1 verification follows; the test counts in that record refer to the earlier release.

Validated locally on Apple Silicon macOS 27, Swift 6.4 / Xcode. MVP checks were performed on 29 September 2026; the minimal UI and event-driven syncing iteration was checked on 1 October 2026.

## Automated checks

`./script/test.sh` passes **75 tests in eight suites**:

- 22 project-detection fixtures: project/workspace precedence, editor configuration, JetBrains product inference, Android Gradle content, nested projects, language families, source-only Xcode documents, path aliases/spaces, symlinks, ignored dependencies, deterministic ranking, and scan/read budgets.
- 14 discovery fixtures: current/detached/unborn HEAD, branch changes, loose/packed refs, relative git pointers, stale worktrees, missing/oversized metadata, symlink boundaries, reference cycles, SHA-256 revisions, and activity ordering.
- 12 launch-policy fixtures: installed-app filtering, saved overrides, unavailable apps, correct targets, containment, configured fallback priority, generic fallback, and Finder.
- 7 persistence fixtures: round trips, canonical keys, removing overrides, optional fields, version handling, atomic saves, and preserving corrupted data until explicit recovery.
- 3 installed-app fixtures: supported bundle IDs, vendor subfolders, preview aliases, root precedence, malformed metadata, depth limits, symlinks, and embedded helper exclusion.
- 3 scanner-cache fixtures: branch updates without repeated inference, targeted invalidation, new/removed/recreated worktrees, Codex home changes, and manual full refresh.
- 11 sync-state/routing fixtures: hidden changes remain pending, unchanged openings do no work, changes during a scan remain queued, ignored build/dependency/Git-object paths, linked metadata outside a checkout, topology changes, app inventory, dropped events, and deduplicated roots.
- 3 real FSEvents fixtures: changing linked Git HEAD emits a correctly routed event, creation of a missing watched root is observed through its parent, and subscriptions can stop and move to another root. These run outside the tool sandbox because it blocks the FSEvents daemon.

Shell scripts pass `bash -n`. Bundle metadata passes `plutil -lint`; the locally ad-hoc-signed bundle passes `codesign --verify --deep --strict`. Development launch is checked with the script’s `--verify` mode.

## Real local data

The latest read-only diagnostic found 15 extant Codex worktrees with no discovery warnings and identified installed Xcode. Branch labels for all 15 were cross-checked against `git symbolic-ref --short -q HEAD`, including detached HEAD results. Every resolved target existed. The count is a point-in-time snapshot; it changes when Codex creates or removes worktrees.

Diagnostic JSON was kept in a temporary local file because it contains personal paths/branch names. Reproduce with `swift run TwigInspect`.

## Native UI smoke checks

The UI automation tool could not bind directly to the accessory app's menu-only surface. `./script/build_and_run.sh --preview` builds a development window containing the **same WorktreeMenuView, store, services, settings, and actions** to make those interactions inspectable. Normal builds omit that preview scene.

Verified through native UI automation:

- The real list rendered, including branch names and detached commit labels; layout visually inspected.
- Searching for a repository reduced the list to the expected single worktree.
- Selecting “Always open with → Xcode” saved the override and changed the row's explanation.
- Clicking that row opened Xcode at the exact selected worktree folder; the Xcode project navigator and branch control confirmed it.
- Restoring “Automatic” removed the test override and restored the detected `Package.swift` explanation.
- Settings opened with the active Codex home and the correct fallback value.
- “Open enclosing folder” opened Finder at the parent directory and selected the exact worktree folder.

For the 1 October iteration, native preview checks confirmed that the initial visibility notification populated the real list, repository/branch rows rendered without app logos or extra labels, search narrowed the list, and the gear and per-worktree menus retained their actions. Cache and hidden-refresh behavior were checked through the scanner and refresh-state tests; menu-only checks were completed in the later glass iteration below.

The final app was rebuilt in normal menu bar mode after these checks.

### Glass, search, and Option-click iteration

The initial implementation stacked clear Liquid Glass with an ultra-thin backdrop inside `MenuBarExtra`. The user's comparison revealed that this washed out the content behind the panel. It has been replaced with native SwiftUI regular Liquid Glass hosted in a transparent AppKit panel, with no additional material on macOS 26+.

A CleanShot capture of the actual running menu panel over a controlled cyan/white/black backdrop confirmed distinct light and dark bands through the glass and rounded reflective edges. The same test in `MenuBarExtra` produced a broadly frosted surface. Temporary test windows and rendering diagnostics were removed after verification.

Repeated full-list, matching `Beatly`, and no-results `sfs` searches retained identical 360 × 435 dimensions and a search header at the top. Option-click opened the exact canonical Beatly worktree folder in Finder. The native row menu opened the SwiftUI detection-details window, the gear menu opened SwiftUI Settings, and both windows closed through their native close controls. Five consecutive status-item open/close cycles passed; search received focus on presentation and Escape dismissed the panel. A status-click race in the global event monitor was found and fixed during this check. The 75-test regression suite and build/launch checks passed.

## Practical limits

Xcode is the only supported IDE installed on this test machine. Other editors' detection, bundle matching, and launch decisions have fixture coverage; their actual installed applications were not launched. Menu-bar placement and search were checked on this display, but multiple displays, VoiceOver, older macOS versions, and Intel hardware still need release testing. Project-target detail actions and preference recovery have code/core coverage but were not exhaustively exercised through every UI path.

v0.1 distribution validation is recorded below; local development builds remain ad-hoc signed. Heuristics cannot prove a user's preferred editor; use the per-worktree override for ambiguous repositories. Recency is filesystem/Git activity plus successful opens, not Codex chat recency.
