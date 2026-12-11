# Twig roadmap

Twig helps you return to the right local worktree in the right editor, with understandable and overridable choices. **v0.3 is the current release**; see the [changelog](../CHANGELOG.md) for what each version shipped. The items below are proposals, not delivery commitments.

## Improve daily use

- Support custom application bundles for editors outside the built-in catalog. Open-once currently lists supported installed editors.
- Add adapters for other terminal applications after verifying their directory-opening behavior. The current action targets Apple's Terminal.
- Offer the best few detected project targets inline when a repository is ambiguous, while preserving saved editor and target choices.
- Support multiple Codex homes. Explicit Git roots are available; Codex discovery still has one configured home.
- Confirm the Devin Desktop and Antigravity worktree folders on real installs, and follow custom worktree locations that agents allow, such as T3 Code's worktree-directory setting.
- Benchmark event latency, idle CPU/wakeups, and burst behavior on large worktree collections. Preserve inference/application caching, hidden-state coalescing, dropped-event recovery, and manual refresh.
- Offer bounded deeper scans for large monorepos with progress and cancellation. Add explicit preference migrations when a future schema requires them, and retain choices for temporarily missing paths.

Broaden validation across VoiceOver, input methods, multiple displays, older supported macOS releases, and Intel hardware. Continue exercising missing editors, unavailable repositories, stale project targets, and unreadable preferences. Installed login-item registration and removal have been checked locally; full sign-in/reboot behavior and the approval-required state remain separate validation work. Universal packaging does not substitute for Intel hardware testing.

## Optional context and integrations

- Last-commit context, beyond the existing local changed-file, conflict and ahead/behind indicators. Keep any additional reads bounded and off the UI path.
- Pull-request links and CI state through an optional authenticated provider, with explicit network use and refresh cadence.
- Optional Codex chat association and **Open chat** through a supported integration, without requiring conversation-text indexing.
- Explicit repository actions that show what will run and where. Discovery must never execute detected project configuration automatically.

These integrations are not implemented. The complete local workflow should remain useful offline, with a clear distinction between observed local facts, remote status, and inferred associations.

## Distribution and lifecycle

- A signed automatic-update channel. Updates currently require replacing the app manually.
- A diagnostics export that removes identifying paths and branch names by default, with review before sharing.
- Extend worktree cleanup beyond merged, clean linked worktrees, for example optional branch deletion or archival rather than removal. Checkouts are never deleted without confirmation.
- Versioned detection rules and regression fixtures for new IDEs and project formats, including an explanation when a rule changes an automatic suggestion.

Automatic updates are not implemented. Merged-worktree cleanup removes only clean, merged linked worktrees, and Git itself refuses dirty or locked checkouts. A failed update must leave a launchable app; a failed cleanup must preserve the checkout. These features should have independent failure handling.
