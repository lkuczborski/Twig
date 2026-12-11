# Changelog

What each Twig release added. For what may come next, see the [roadmap](docs/ROADMAP.md); for full release notes, follow each version's link.

## v0.3 — 11 December 2026

Version 0.3.0, build 4. [Release notes](docs/RELEASE_NOTES_v0.3.md)

### Added

- **Agent worktree discovery.** Worktrees from Codex, Claude Code, Grok Build (formerly Cursor), Devin Desktop (formerly Windsurf), Antigravity, Conductor, T3 Code and OpenCode are found automatically, plus every other linked worktree registered in a known repository. Discovery reads Git metadata and folder names only, never agent conversations. `CODEX_HOME`, `CLAUDE_CONFIG_DIR`, `T3CODE_HOME` and `XDG_DATA_HOME` are honored.
- **Agent sources.** Each row shows the creating agent's official icon in a shared macOS shape, and the details window names it. **Settings → Agent worktrees** lists each source with its folder and count, and any source can be turned off.
- **Merged-worktree cleanup.** Clean linked worktrees merged into `main` or `master`, by fast-forward, merge commit or squash merge, are marked Merged. A filter shows only those; delete one or all after confirmation. Each is rechecked before `git worktree remove` without `--force`, so dirty or locked worktrees are refused. Branches are kept, and main checkouts are never removed.

### Changed

- Discovery, project detection and Git status run in parallel. Derived lists, merge verdicts and decoded Claude Code repositories are cached, and Git status loads in menu order.
- Finding Claude Code repositories never enters folders macOS asks permission for, such as Documents or iCloud Drive, or network volumes. Such repositories are included when added in Settings.
- Pinned rows use the same layout as other rows.
- Demo modes run the real menu-bar app.
- CI and releases both use Xcode 27.2.

### Known limits

- The Devin Desktop folder follows Devin's documentation and the Antigravity folder is unverified; neither was observed on a real install.

## v0.2 — 7 November 2026

Version 0.2.0, build 3, a refreshed download that replaced the original build 2 the same day. [Release notes](docs/RELEASE_NOTES_v0.2.md)

### Added

- **Keyboard workflow.** Configurable global shortcut, default Control–Shift–T; fuzzy search with literal path matching; arrow-key selection in displayed order; Return to open; previous-worktree action with Shift–Command–Return.
- **Worktree organization.** Pins, searchable personal labels, and branch names with middle truncation. Settings selects date-grouped Activity or alphabetical Project groups; pins stay first, recent work leads within a project, and search remains ranked by relevance.
- **Worktree context.** Project type, recorded successful-open age, destination-editor icon, and local Git changed-file, conflict and ahead/behind indicators, read without fetching. Secondary context adapts to the available width.
- **Opening actions.** Open once with another supported installed editor, repository editor defaults below individual worktree choices, and Apple's Terminal in the worktree.
- **Regular Git repositories.** Explicit checkout or bare-repository roots alongside Codex, with linked-worktree discovery, deduplication, and saved unavailable-root status.
- **Welcome and launch at login.** A scrollable discovered-worktree list, shortcut guidance, and optional native login-item controls. Welcome can be reopened from Settings.

### Changed

- Gray section labels and spacing, a compact search-and-list layout, and panel alignment to the menu-bar icon within screen bounds. On macOS 27 the clicked icon keeps its selection during search.
- Existing v0.1 preferences are read without a reset; the former grouping preference migrates to Activity or Project.

## v0.1 — 21 October 2026

The first public release. [Release notes](docs/RELEASE_NOTES_v0.1.md)

### Added

- Recent Codex worktrees with live branch and detached-HEAD labels.
- Automatic editor and project-target detection, installed-editor discovery, and saved per-worktree choices.
- Search across projects, branches, paths and editors.
- Finder, enclosing-folder and copy-path actions.
- Event-driven filesystem syncing, cached detection, manual refresh, preferences recovery, and read-only JSON diagnostics.
- Native Liquid Glass on macOS 26 and translucent material on earlier versions.
