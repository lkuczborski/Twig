# Agent icons

Twig shows these icons only to say which tool created a worktree. Each name and icon is a trademark of its owner. Twig is not affiliated with or endorsed by them.

Twig always uses these bundled copies, so a tool looks the same on every Mac, whether or not its app is installed. Each file is named after a `WorktreeSource` raw value. A test fails if an agent has no icon here.

Every file is kept exactly as its owner published it, only resized to 128 × 128 pixels. Don't redraw, recolour, crop or recompose them. When a brand changes its icon, replace the file with the new official asset.

The app, not these files, gives every icon the same macOS app-icon shape (`WorktreeSourceIcon` in `Sources/Twig/Views/WorktreeSourceIcon.swift`). It follows Apple's icon grid: artwork fills the central 824/1024 with continuous corners of 22.5% of that square.
- **Codex** is already a finished macOS app icon and is drawn as it is.
- **Square and rounded-square tiles** are given the shared corners.
- **Antigravity**'s press-kit icon is its mark on a transparent background. The app draws it as published, in the same square, with no tile.

| File | Tool | Official source |
| --- | --- | --- |
| `codex.png` | Codex | The icon of OpenAI's Codex app for macOS (`com.openai.codex`), as macOS renders it |
| `claudeCode.png` | Claude Code | Apple touch icon of `https://code.claude.com/docs` |
| `grokBuild.png` | Grok Build (formerly Cursor) | `https://cursor.com/marketing-static/icon-512x512.png`, the cube icon the Grok Build app still uses |
| `devin.png` | Devin Desktop | `https://devin.ai/icon.png` |
| `antigravity.png` | Antigravity | Full-colour icon from the press kit at `https://antigravity.google/press/` (`assets/image/brand/antigravity-icon__full-color.png`) |
| `conductor.png` | Conductor | `https://www.conductor.build/icon.png` |
| `t3Code.png` | T3 Code | `assets/prod/t3-black-web-icon-512x512.png` in [pingdotgg/t3code](https://github.com/pingdotgg/t3code), MIT License, Copyright (c) 2026 T3 Tools Inc. |
| `openCode.png` | OpenCode | `packages/desktop/icons/prod/icon.png` in [anomalyco/opencode](https://github.com/anomalyco/opencode), MIT License, Copyright (c) 2025 opencode |

All eight were retrieved on 10 December 2026.
