# Twig v0.3

Your worktrees. One shortcut away.

Twig v0.3 finds worktrees from all the major coding agents, not only Codex, and helps you clean up the ones you have already merged.

**Version 0.3.0, build 4.**

## What's new

- **Every coding agent, automatically.** Twig finds worktrees created by Codex, Claude Code, Grok Build (formerly Cursor), Devin Desktop (formerly Windsurf), Antigravity, Conductor, T3 Code and OpenCode, plus any other linked worktree of a repository it already knows. Nothing to set up: if an agent keeps worktrees on your Mac, they appear.
- **See which tool made each worktree.** Every row shows a small icon of the agent that created it, and the details window names it.
- **Choose your sources.** **Settings → Agent worktrees** lists each agent with where Twig looks and how many worktrees it found. Turn off any you don't want to see.
- **Clean up merged worktrees.** Twig recognizes clean worktrees whose work is already in `main` or `master`, whether by fast-forward, merge commit or squash merge. Use the merged filter to see only those, then delete one, or all at once with **Delete All…**, after a confirmation.
- **Deletion stays safe.** Twig checks each worktree again just before removing it and uses Git's own removal, which refuses anything with uncommitted changes or a lock. Branches are always kept, and a main checkout is never deleted.

## Refinements

- Discovery, project detection and Git status run in parallel, and repeated work is cached, so the list appears and updates faster.
- Git status loads in the order rows appear in the menu.
- Pinned rows now use the same layout as every other row.
- Finding Claude Code repositories never looks inside Desktop, Documents, Downloads, iCloud Drive or network volumes, so a background scan never asks for folder access. Add such a repository in Settings to include its worktrees.

## Download and upgrade

[Download Twig v0.3](https://github.com/lkuczborski/Twig/releases/download/v0.3/Twig-v0.3-macos-universal.zip) · [SHA-256 checksum](https://github.com/lkuczborski/Twig/releases/download/v0.3/Twig-v0.3-macos-universal.zip.sha256)

**macOS 14 or later · Universal app for Apple Silicon and Intel · Developer ID signed and notarized**

Quit Twig, unzip the download, and move **Twig.app** to **Applications**, replacing the previous copy. Your preferences, pins, labels and editor choices are preserved, and every agent source starts turned on. Updates are installed manually.

Twig remains local, with no account, analytics or cloud service. It reads Git metadata and folder names only, never agent conversations or session logs, and it changes files only when you confirm a worktree deletion. Agent and product names and icons belong to their owners; Twig is not affiliated with them. See the [agent worktrees and cleanup notes](https://github.com/lkuczborski/Twig/blob/v0.3/docs/features/agent-worktrees-and-cleanup.md) and the [roadmap](https://github.com/lkuczborski/Twig/blob/v0.3/docs/ROADMAP.md).
