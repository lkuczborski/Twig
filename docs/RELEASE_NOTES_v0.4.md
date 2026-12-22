Twig v0.4 updates itself, recognizes more of the worktrees your coding agents create, and lets you clean up just the merged ones you searched for.

**Version 0.4.0, build 6.** This replaces build 5, first published on 21 December 2026, which had no built-in updates. If you downloaded build 5, download this one once more; later versions arrive in the app.

## What's new

- **Built-in updates.** Twig checks for a new version once a day and shows it in its menu, where you can read what changed and install it. Turn on **Download and install updates automatically** in **Settings → Updates** to skip that step, or turn checks off. **Check for Updates…** is in the gear menu.
- **Grok Build desktop worktrees.** Twig now finds worktrees created by the Grok Build desktop app, in `~/.grok/build-desktop/worktrees`, and shows the Grok Build icon on them. Before, they were missing or had no icon.
- **Worktrees from Codex chats.** Worktrees that a Codex chat makes in its own folder under `~/Documents/Codex` now show the Codex icon when Twig already knows their repository.
- **Delete only what you searched for.** While you search, the merged count and both bulk delete actions cover only the matching worktrees, and the button names the number, such as **Delete 2…**. Before, they covered every merged worktree, including ones the search had hidden.

## Refinements

- Changing the search withdraws a pending delete confirmation if it would hide any worktree in it.
- Twig never searches or watches `~/Documents/Codex`. If a repository you use has a worktree in Documents, macOS may ask whether Twig can access that folder.

## Download and upgrade

[Download Twig v0.4](https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip) · [SHA-256 checksum](https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip.sha256)

**macOS 14 or later · Universal app for Apple Silicon and Intel · Developer ID signed and notarized**

Quit Twig, unzip the download, and move **Twig.app** to **Applications**, replacing the previous copy. Your preferences, pins, labels, editor choices and agent source settings are preserved. Versions before this one have no built-in updates, so this is the last manual download.

Twig remains local, with no account, analytics or cloud service. It goes online only to check for and download updates from GitHub, and sends no information about you or your projects. It reads Git metadata and folder names only, never agent conversations or session logs, and it changes files only when you confirm a worktree deletion. Updates use [Sparkle](https://sparkle-project.org), and Twig installs only updates signed with its own key. Agent and product names and icons belong to their owners; Twig is not affiliated with them. See the [agent worktrees and cleanup notes](https://github.com/lkuczborski/Twig/blob/v0.4/docs/features/agent-worktrees-and-cleanup.md) for where Twig looks and how cleanup works.
