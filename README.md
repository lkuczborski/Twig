<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="Twig app icon">
</p>

<h1 align="center">Twig</h1>
<p align="center"><strong>Your worktrees. One shortcut away.</strong></p>
<p align="center">A small native macOS menu-bar app that gathers the worktrees your coding agents create and gets you back to the right project in the right editor.</p>
<p align="center">
  <a href="https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip">Download v0.4</a> ·
  <a href="https://github.com/lkuczborski/Twig/releases">Releases</a> ·
  <a href="LICENSE">MIT License</a>
</p>

<p align="center">
  <img src="docs/assets/twig-menu.png" width="360" alt="Twig grouping worktrees by project, with icons for the coding agent that created each one, editor icons, a merge conflict, and two merged worktrees">
  <br><sub>Twig interface</sub>
</p>

## Every agent's worktrees in one place

Coding agents each keep their worktrees somewhere different. Twig finds them all automatically, shows which agent made each one, and opens it in the right editor. Press **Control–Shift–T**, type a few letters, and you're back in the project.

| Agent | Where Twig looks |
| --- | --- |
| Codex | `~/.codex/worktrees` or `$CODEX_HOME/worktrees` |
| Claude Code | `<repository>/.claude/worktrees`, for repositories listed in `~/.claude/projects` |
| Grok Build (formerly Cursor) | `~/.grok/build-desktop/worktrees`, `~/.grok/worktrees` and `~/.cursor/worktrees` |
| Devin Desktop (formerly Windsurf) | `~/.windsurf/worktrees` |
| Antigravity | `~/.gemini/antigravity/worktrees` |
| Conductor | `~/conductor/workspaces` |
| T3 Code | `~/.t3/worktrees` or `$T3CODE_HOME/worktrees` |
| OpenCode | `~/.local/share/opencode/worktree` or under `$XDG_DATA_HOME` |
| Plain `git worktree` | Any other linked worktree of a repository Twig already knows |

Each row shows the icon of the agent that created it. **Settings → Agent worktrees** lists every source with its folder and count; turn off any you don't want. Add other local repositories with **Add Repository…** to include all their worktrees too.

## Clean up merged worktrees

Agents leave worktrees behind. Twig marks clean worktrees whose work is already in `main` or `master`, whether by fast-forward, merge commit or squash merge. The filter button next to search shows only those; delete one, or all at once with **Delete All…**, after a confirmation. Search first to delete only the matching ones. Twig checks each worktree again just before removing it, Git refuses anything with uncommitted changes, branches are kept, and a repository's main checkout is never deleted. Details are in [agent worktrees and cleanup](docs/features/agent-worktrees-and-cleanup.md).

## Pick up where you left off

- **Stay on the keyboard.** Use a configurable global shortcut, fuzzy search, arrow-key selection, and Return to open. Jump back to your previous worktree with **Shift–Command–Return**.
- **Pick up recent work.** Activity groups worktrees into Today, weekdays from this week, Last week, and older dates. Switch to alphabetical Project groups in **Settings → Worktree list → Sort by**. Pins stay at the top, and your choice is saved.
- **Recognize your work.** See the agent, project type, destination-editor icon, and last-opened time alongside each branch name. Add searchable personal labels; long branches keep their distinctive endings visible.
- **See local Git status.** Spot changed files, unresolved conflicts, merged work, and commits ahead or behind the locally known upstream. Checks run in the background without fetching; unavailable status never implies a clean checkout.
- **Choose your tools.** Open once in another supported installed editor, save an editor for a whole repository, or open Apple's Terminal in the selected worktree. Individual worktree choices still take priority.
- **Get started quickly.** Welcome shows a scrollable list of discovered worktrees, explains the shortcut, and offers optional launch at login. Reopen it from Settings at any time.

Twig opens the project itself—including Xcode workspaces and nested project targets—rather than making you find it inside a folder. Every automatic suggestion has an explanation and can be overridden.

## Install

1. [Download Twig v0.4](https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip).
2. Unzip it and move **Twig.app** to **Applications**.
3. Open Twig. The welcome window introduces your worktrees; the branch symbol stays in your menu bar.

**macOS 14 or later · Apple Silicon and Intel · Developer ID signed and notarized**

Twig has no Dock icon. Liquid Glass is available on macOS 26 and later; earlier versions use native translucent material. Launch at login is optional and can be changed in Settings. [SHA-256 checksum](https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip.sha256).

**Upgrading:** quit Twig before replacing the app in Applications. Saved discovery settings, editor choices, pins, labels, and open history are preserved, and every agent source starts turned on. v0.4 build 6 and later update themselves: Twig checks GitHub once a day and shows a new version in its menu. **Settings → Updates** can install updates automatically or turn checks off. Earlier versions need this one manual download.

See what's new in each version on the [Releases](https://github.com/lkuczborski/Twig/releases) page.

## Keyboard and actions

| Shortcut | Action |
| --- | --- |
| ⌃⇧T | Show or hide Twig from any app; configurable in Settings |
| ↑ / ↓ | Select the previous or next visible worktree |
| Return | Open the selected worktree |
| ⇧⌘Return | Reopen the previous successfully opened worktree |
| Option-click | Open the worktree folder in Finder |
| ⌘R | Refresh |
| ⌘, | Settings |
| Escape | Dismiss Twig |
| ⌘Q | Quit Twig |

Only the configurable global shortcut works from another app; the other keyboard shortcuts apply while Twig is focused. The filter button next to search shows only merged worktrees. The gear menu contains the previous-worktree action, **Add Repository…**, Settings, and Quit. Each row's actions menu contains pins, labels, opening choices, Finder actions, path copying, **Project & detection details**, and **Delete Worktree…** for merged worktrees.

Fuzzy search covers project names, branches, personal labels, editor names, and agent names. Folder paths use literal matching to keep shared directory prefixes from producing unrelated matches.

## How it works

Twig reads local Git metadata and inspects project structure and small configuration snippets to suggest an installed editor. It opens project and directory URLs through macOS. Discovery never runs project scripts, build tools, or hooks.

| Project evidence | Examples of suggested editors |
| --- | --- |
| Xcode projects, workspaces, Swift packages | Xcode |
| VS Code workspaces and editor metadata | Visual Studio Code, Grok Build, Devin Desktop, Zed |
| JetBrains metadata and language manifests | IntelliJ IDEA, PyCharm, WebStorm, GoLand, CLion, RustRover, PhpStorm, RubyMine |
| Android, Flutter, .NET, game projects | Android Studio, Rider |
| R projects and other source folders | RStudio or an installed general editor |

A saved worktree choice takes priority, followed by a repository editor choice, project detection, and your fallback editor. An installed general editor or Finder handles projects without another match. Repository choices resolve the project target inside each checkout. **Open once with…** leaves saved editor choices intact. Mixed repositories expose their detected targets in **Project & detection details**.

Discovery looks only in the agent folders listed above and in repositories you add; it does not search your disk. Each agent is recognized by where it keeps worktrees, so no agent needs to be running. Claude Code repositories are found from the folder names in `~/.claude/projects`, never from conversation contents, and folders macOS asks permission for, such as Documents, are not entered. `CODEX_HOME`, `CLAUDE_CONFIG_DIR`, `T3CODE_HOME` and `XDG_DATA_HOME` are honored, and Settings can choose another Codex home. Only existing local checkouts appear; archived, deleted, and remote worktrees are not reconstructed. “Recent” means observed filesystem/Git activity or the last successful open through Twig, rather than chat activity.

Activity uses gray date headings and spacing to separate work without extra rules or a permanent keyboard-hint footer. The panel aligns to an edge of its menu-bar icon and stays within the screen. On macOS 27, clicking the icon keeps its native selection visible while the panel is open, including during search.

Filesystem events invalidate cached results. When Twig's views are hidden, changes wait without rescanning; unchanged openings reuse cached results. Manual refresh remains available.

**Local. Private. Yours.** No account, analytics, or cloud service. Twig goes online only to check for and download updates from GitHub, which you can turn off. It does not read agent conversations, session logs, or credentials. It changes files only when you confirm a worktree deletion, and that keeps the branch. Pins, labels, editor choices, and discovery sources are saved locally; labels do not rename Git branches or folders.

## Build from source

Develop with **Xcode 27.1 or 27.2**. CI and the release workflow both use Xcode 27.2. The app runs on macOS 14 or later and has one third-party dependency, [Sparkle](https://sparkle-project.org), which installs updates.

```sh
git clone https://github.com/lkuczborski/Twig.git
cd Twig
./script/build_and_run.sh
./script/test.sh
```

The run script stages an ad-hoc signed development app in `dist/Twig.app` and opens it using your saved Twig preferences. Use `./script/build_and_run.sh --build` to build without launching. The separate [release workflow](docs/RELEASING.md) builds both architectures, signs, notarizes, staples, and checks the extracted archive before publication.

To explore the actual interface using invented repositories and separate demo preferences:

```sh
./script/build_and_run.sh --demo          # Menu with sample worktrees
./script/build_and_run.sh --demo-welcome  # Include the welcome window
./script/build_and_run.sh --demo-details  # Row details with real local Git states
./script/build_and_run.sh --demo-activity # Date-grouped Activity for screenshots
```

Each demo creates fresh Git fixtures under `dist/demos/`; it does not copy personal projects or conversations. Demo mode still uses real installed editors and real macOS login-item controls.

Read the [development guide](docs/DEVELOPMENT.md), [architecture](docs/ARCHITECTURE.md), and [verification notes](docs/VERIFICATION.md). Ideas and reproducible bug reports are welcome in [Issues](https://github.com/lkuczborski/Twig/issues).

## License

[MIT](LICENSE) · Copyright © 2026 Łukasz Kuczborski.
