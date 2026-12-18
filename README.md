# Prunebar

A native macOS menu bar app that finds git worktrees left behind by AI coding agents (Claude Code, Codex, Conductor, Cursor, and others) and safely cleans them without ever deleting your git branches.

Built with Swift 6 and SwiftUI. No Electron, no background daemons, and zero third-party dependencies.

## The Problem

AI coding agents love `git worktree` — every session spins up an isolated checkout under `.claude/worktrees/`, sibling folders, or workspace directories. Weeks later, dozens of forgotten worktrees sit around with full `node_modules/`, `build/`, `Pods/`, or `target/` trees quietly consuming tens of gigabytes of disk space.

Deleting directories by hand is risky: you might wipe uncommitted edits, unpushed commits, or a `.env` file that isn't tracked by git. **Prunebar** scans your local repositories via `git worktree list --porcelain`, classifies every linked worktree by strict safety rules, and only offers one-click cleanup when it is verifiably safe.

## Screenshots

| Light | Dark | Glass |
| :---: | :---: | :---: |
| ![Prunebar Light](docs/popover-light.png) | ![Prunebar Dark](docs/popover-dark.png) | ![Prunebar Glass](docs/popover-glass.png) |

To preview the UI locally with sample data (zero filesystem scanning or git commands):

```bash
open -a /path/to/Prunebar.app --args -demo YES
```

To export popover screenshots for every appearance mode:

```bash
/path/to/Prunebar.app/Contents/MacOS/Prunebar -demo YES -snapshot ./snapshots
```

To run a read-only CLI scan and print JSON to stdout (no removals):

```bash
/path/to/Prunebar.app/Contents/MacOS/Prunebar --dump --root ~/Developer
```

## Safety Rules

Prunebar **never deletes git branches** and re-verifies live git status right before removing a worktree.

| Class | Color | Conditions | Action |
| :--- | :--- | :--- | :--- |
| **Safe** | Green | Clean working tree (`git status --porcelain` empty), unlocked, branch merged into the repo's default branch (`origin/HEAD` → `origin/main` → `origin/master` fallback) **or** tip pushed/reachable on a remote, and no non-regenerable ignored files. | **Clean** (`git worktree remove` + `git worktree prune`) or bulk **Clean N safe** after confirmation. `--force` is never used unless the only leftovers are regenerable caches (`build/`, `.dart_tool/`, `Pods/`, `node_modules/`, `DerivedData/`, `target/`, `.next/`, `dist/`, `__pycache__/`, `.DS_Store`, `*.xcuserstate`). |
| **Review** | Blue | Would otherwise be Safe, but contains ignored files outside the regenerable cache list (for example `.env`, local secrets, or custom config). | **Reveal** in Finder so you can inspect or copy files before removing manually. Excluded from bulk clean. |
| **Unpushed** | Yellow | Clean and unlocked, but has local commits not on any remote (or a detached `HEAD` not reachable from a remote branch). | **Push** (`git push -u origin <branch>`) after confirmation (for named branches). |
| **Dirty / Locked** | Red | Uncommitted or untracked changes, or locked via `git worktree lock`. | Protected — no remove action. Displays dirty file count and lock reason. |

## Features

- **Menu bar summary** — displays `arrow.triangle.branch` and total reclaimable disk space (for example `3.3 GB`), staying quiet when nothing safe is waiting to be cleaned.
- **Grouped by repository** — sorted by disk usage descending, with per-worktree status dots, monospace names, one-line summaries (`merged · pushed · idle 54 d`), allocated disk sizes, and volume free space.
- **Automatic discovery** — scans configurable root folders (defaults to existing `~/Developer`, `~/Projects`, and `~/code`, depth 3) for main `.git` repositories, then calls `git worktree list --porcelain` so worktrees anywhere on disk are found.
- **Four appearance modes** — Automatic (follows macOS light/dark), Light (`#F6F6F7`), Dark (`#1F1F22`), and Glass (translucent behind-window material that falls back to Dark when *Reduce transparency* is enabled).
- **Lightweight refresh** — rescans automatically every 30 minutes, on popover open (throttled), or manually.

## Install (Build from Source)

### Requirements

- macOS 14.0 (Sonoma) or later
- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Git (`/usr/bin/git` or available on `PATH`)

### Build & Run

```bash
cd ~/Developer/prunebar
xcodegen generate
xcodebuild -scheme Prunebar -configuration Release -destination 'platform=macOS' build
```

Run the unit and integration test suite:

```bash
xcodegen generate
xcodebuild -scheme Prunebar -destination 'platform=macOS' build test
```

You can also open the generated `Prunebar.xcodeproj` in Xcode and run the `Prunebar` scheme directly.

## Privacy

- **Fully local** — all repository discovery, `git` inspection, and disk size calculations run locally on your Mac.
- **No network traffic** — Prunebar never phones home, collects analytics, or contacts any external service. The only network activity occurs if you explicitly confirm a **Push** (`git push -u origin <branch>`) action to your own git remote.
- **Safe command execution** — git commands invoke `/usr/bin/git` directly via `Process` with explicit argument arrays, never through shell string interpolation.

## License

MIT License. See [LICENSE](LICENSE) for details.
