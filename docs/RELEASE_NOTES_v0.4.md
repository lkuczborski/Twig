Twig v0.4 recognizes more of the worktrees your coding agents create, and lets you clean up just the merged ones you searched for.

**Version 0.4.0, build 5.**

## What's new

- **Grok Build desktop worktrees.** Twig now finds worktrees created by the Grok Build desktop app, in `~/.grok/build-desktop/worktrees`, and shows the Grok Build icon on them. Before, they were missing or had no icon.
- **Worktrees from Codex chats.** Worktrees that a Codex chat makes in its own folder under `~/Documents/Codex` now show the Codex icon when Twig already knows their repository.
- **Delete only what you searched for.** While you search, the merged count and both bulk delete actions cover only the matching worktrees, and the button names the number, such as **Delete 2…**. Before, they covered every merged worktree, including ones the search had hidden.

## Refinements

- Changing the search withdraws a pending delete confirmation if it would hide any worktree in it.
- Twig never searches or watches `~/Documents/Codex`. If a repository you use has a worktree in Documents, macOS may ask whether Twig can access that folder.

## Download and upgrade

[Download Twig v0.4](https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip) · [SHA-256 checksum](https://github.com/lkuczborski/Twig/releases/download/v0.4/Twig-v0.4-macos-universal.zip.sha256)

**macOS 14 or later · Universal app for Apple Silicon and Intel · Developer ID signed and notarized**

Quit Twig, unzip the download, and move **Twig.app** to **Applications**, replacing the previous copy. Your preferences, pins, labels, editor choices and agent source settings are preserved. Updates are installed manually.

Twig remains local, with no account, analytics or cloud service. It reads Git metadata and folder names only, never agent conversations or session logs, and it changes files only when you confirm a worktree deletion. Agent and product names and icons belong to their owners; Twig is not affiliated with them. See the [agent worktrees and cleanup notes](https://github.com/lkuczborski/Twig/blob/v0.4/docs/features/agent-worktrees-and-cleanup.md) for where Twig looks and how cleanup works.
