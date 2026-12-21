# Agent worktrees, merged filter, and cleanup

Twig discovers worktrees created by the major coding agents and editors, not only Codex. It can also show only merged worktrees and remove the ones that are safe to delete.

## Automatic discovery

| Source | Location searched | Notes |
| --- | --- | --- |
| Codex | `<codexHome>/worktrees/<id>/<repo>` | Unchanged; Codex home comes from Settings, then `CODEX_HOME`, then `~/.codex`. Worktrees a chat made in its own `~/Documents/Codex/<date>/…` folder are labelled Codex when their repository is already known, but that folder is never searched. As with any known repository's worktree in Documents, reading one makes macOS ask for access to that folder. A different worktree root chosen in Codex's settings is not read. |
| Claude Code | `<repo>/.claude/worktrees/<name>` | Repositories are found by decoding the folder names in `~/.claude/projects` (or `$CLAUDE_CONFIG_DIR/projects`). Session files inside those folders are never opened. Folders macOS asks permission for (Desktop, Documents, Downloads, iCloud Drive and similar) and network or removable volumes are not entered; add such a repository in Settings to see its worktrees. |
| Grok Build (formerly Cursor) | `~/.grok/build-desktop/worktrees/<repo>/<id>`, `~/.grok/worktrees/<repo>/<name>` and `~/.cursor/worktrees/<repo>/<name>` | The desktop app uses `build-desktop`, confirmed with Grok Build 3.35.11. The terminal UI uses `~/.grok/worktrees`, from the [Grok Build docs](https://docs.grok.com/build/agents-window/configuration/worktrees). Worktrees made before the November 2026 rename stay in `~/.cursor`. |
| Devin Desktop (formerly Windsurf) | `~/.windsurf/worktrees/<repo>/<name>` | The [Devin Local docs](https://docs.devin.ai/desktop/devin-local/worktrees.md) still use this folder after the June 2026 rename. |
| Antigravity | `~/.gemini/antigravity/worktrees/<project>/<name>` | Taken from third-party write-ups and not checked against an installed Antigravity. |
| Conductor | `~/conductor/workspaces/<repo>/<name>` | From the [Conductor docs](https://www.conductor.build/docs/concepts/git-worktrees). |
| T3 Code | `~/.t3/worktrees/<repo>/<branch>`, or `$T3CODE_HOME/worktrees` | From the T3 Code source. A custom worktree folder chosen in T3 Code's settings is not read. |
| OpenCode | `~/.local/share/opencode/worktree/<project>/<name>`, or under `$XDG_DATA_HOME` | From the OpenCode source. |
| Other linked worktrees | Every linked worktree registered in a discovered repository's `worktrees/` metadata | Finds worktrees from tools without a known folder, such as Git's own `git worktree add`. |
| Your repositories | Explicit roots added in Settings | Unchanged. |

Each worktree is attributed to the tool whose folder contains it. Rows show that tool as a small icon at the start of the secondary line: Twig always uses its own bundled copy from [`Resources/SourceIcons`](../../Resources/SourceIcons/README.md), so a tool looks the same on every Mac, whether or not its app is installed. The tooltip and the details window name the tool. **Settings → Agent worktrees** lists every source with its icon, location and worktree count. Each source can be turned off; that choice is saved as `disabledWorktreeSources` in preferences. `TwigInspect` uses the same sources and reports a `source` for each worktree.

Discovery still runs no Git commands or project code. Agent folders are watched with FSEvents, but only to a shallow depth. A source whose folder doesn't exist yet is watched through its parent until the folder is created.

## Merged worktrees

A clean, unlocked linked worktree counts as **merged** when its HEAD is already contained in an integration branch. The integration branches are `origin/HEAD`, `main`, `master`, `origin/main` and `origin/master`, except a branch with the same name as the worktree's own branch. Containment is checked with `git for-each-ref --contains`.

A squash merge is detected when every file changed since the fork point is identical in the integration branch. The check is skipped when more than 1,000 paths changed. A freshly created worktree whose branch has never moved is not treated as merged, even though the integration branch contains its HEAD. The check uses the worktree's reflog.

Checkouts with uncommitted or untracked files, conflicts, unavailable status, or tracked files that use Git filters are never called merged. The main checkout and locked worktrees are never eligible for deletion. Verdicts are cached by checkout, HEAD, revision, and the current integration refs, so later status reads only repeat the merge commands when a ref moves.

These rules can miss a real merge, for example a rebase merge whose files were later changed again on the main branch. In that case the worktree stays undeletable. They should not mark an unmerged worktree as merged.

## Filter and deletion

- The menu shows a bar with **N merged worktrees** and **Delete All…** when merged worktrees exist. A filter button with a count toggles **Show Only Merged Worktrees**; the gear menu offers the same toggle and **Delete Merged Worktrees…**.
- While a search is active, the counts and both bulk delete actions cover only the merged worktrees that match it, and the bar's button names the number, such as **Delete 2…**. Changing the search withdraws a pending confirmation if it would hide any worktree in it.
- Rows that are safe to delete show a trash button on hover, on selection, or in the merged filter. They also have **Delete Worktree…** in the row menu. The details window has a **Cleanup** section that explains why a worktree can or can't be deleted.
- Every deletion asks for confirmation inline, naming the worktrees and branches. Return never confirms and Escape cancels.
- Before deleting, Twig reads Git status again in the background. It then runs `git worktree remove` without `--force`, so Git itself refuses a dirty or locked checkout. Hooks, filesystem monitors and transports are disabled for that command. Ignored files inside the folder are removed with it, and the branch is kept. An agent folder left empty is removed with `rmdir`, but only inside a known agent location.
- Pins, labels, editor overrides, and open history of removed worktrees are forgotten. Failures are listed in the confirmation area, and the rest of the batch continues.

## Performance

- Checkout inspection, registry expansion, and project detection run in parallel across worktrees.
- Sorted, filtered and sectioned lists are cached in the store. They are rebuilt only when worktrees, preferences, installed apps or status change.
- Launch resolution is cached, and preference lookups use canonical keys directly instead of resolving symlinks on every render.
- The installed-application catalog refreshes at the same time as the discovery scan, instead of after it.
- Git status runs `min(8, max(4, cores / 2))` reads at once, in display order. Twig runs the real `git` binary, found once through `xcrun --find git`, instead of the `/usr/bin/git` shim.
- One attribute-pathspec `ls-files` call replaces the earlier per-file filter check.

These measurements come from a development Mac with 26 real worktrees, using release builds:

| | Before | After |
| --- | --- | --- |
| Codex discovery (16 worktrees) | 12.4 ms | 4–6 ms |
| Project detection for all worktrees | 44 ms | 7–9 ms |
| Discovery across all sources (26 worktrees) | — | 13–15 ms |
| Git status, 16 worktrees, one at a time | 1.22–1.25 s every pass | 1.32 s first pass, then 0.25–0.53 s |

## Verification

- Automated: `./script/test.sh` passes with 187 tests: 162 core and 25 sync. The tests include real Git fixtures for fast-forward, merge-commit and squash merges. Unmerged, dirty, fresh and integration-branch checkouts stay unmerged. Removal is refused for main, locked and dirty checkouts, and the empty-folder clean-up is tested.
- Real machine: `swift run TwigInspect` found Claude Code, Codex and other linked worktrees on the development Mac.
- Native preview (`./script/build_and_run.sh --demo-details`): source icons, the pinned row, the merged filter and bar, and the trash buttons were seen in the running app. The deletion confirmation was not exercised there. The demo has merged Grok Build and Claude Code worktrees in Website, and unmerged Claude Code, Grok Build, Devin Desktop, T3 Code and OpenCode worktrees.
