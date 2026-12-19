# Prunebar

A native macOS menu bar app that finds git worktrees left behind by AI coding agents (Claude Code, Codex, Conductor, Cursor, and others) and safely cleans them without ever deleting your git branches.

Built with Swift 6 and SwiftUI. No Electron, no background daemons, and zero third-party dependencies.

**[⬇ Download Prunebar for macOS](https://github.com/benjagc2002/prunebar/releases/latest/download/Prunebar.dmg)** — signed and notarized by Apple, macOS 14 Sonoma or later. Open the disk image and drag Prunebar to Applications. Or with Homebrew: `brew tap benjagc2002/tap && brew trust benjagc2002/tap && brew install --cask prunebar`.

<p align="center"><img src="docs/edge-demo.gif" width="480" alt="Pointing at the left edge slides Prunebar open"></p>

## The Problem

AI coding agents love `git worktree` — every session spins up an isolated checkout under `.claude/worktrees/`, sibling folders, or workspace directories. Weeks later, dozens of forgotten worktrees sit around with full `node_modules/`, `build/`, `Pods/`, or `target/` trees quietly consuming tens of gigabytes of disk space.

Deleting directories by hand is risky: you might wipe uncommitted edits, unpushed commits, or a `.env` file that isn't tracked by git. **Prunebar** scans your local repositories via `git worktree list --porcelain`, classifies every linked worktree by strict safety rules, and only offers one-click cleanup when it is verifiably safe.

## Screenshots

### Lives at the screen edge

Prunebar can live hidden on the left edge of the screen (the default), a corner, the notch or another edge, and slide open when you point at it: a map of your worktrees sized by disk use, colored by safety, with a **Prune** button that goes through the same confirmation as the popover. It never takes focus and turns its collapsed hint red when free disk space falls under 10 %. Pick the spot, size and display in **Settings → Live at the edge**.

| Left edge, open | Settings |
| :---: | :---: |
| <img src="docs/edge-drawer.png" width="320" alt="Prunebar drawer open on the left edge"> | <img src="docs/edge-settings.png" width="300" alt="Edge settings"> |

### Menu bar popover

| Light | Dark | Glass |
| :---: | :---: | :---: |
| ![Prunebar Light](docs/popover-light.png) | ![Prunebar Dark](docs/popover-dark.png) | ![Prunebar Glass](docs/popover-glass.png) |

After a successful prune, a black island drops from the top edge of the screen, shows how much space was freed, and hides itself after 4 seconds. It never takes focus from the app you are working in.

![Freed island](docs/freed-island.png)

To preview the UI locally with sample data (zero filesystem scanning or git commands):

```bash
open -a /path/to/Prunebar.app --args -demo YES
```

To export the popover (Dark, Light, Glass), the freed island and the menu bar icon as PNGs:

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
| **Safe** | Green (`#2BE37A`) | Clean working tree (`git status --porcelain` empty), unlocked, branch merged into the repo's default branch (`origin/HEAD` → `origin/main` → `origin/master` fallback) **or** tip pushed/reachable on a remote, and no non-regenerable ignored files. | **Prune** (`git worktree remove` + `git worktree prune`) or bulk **Prune N safe** after confirmation. `--force` is never used unless the only leftovers are regenerable caches (`build/`, `.dart_tool/`, `Pods/`, `node_modules/`, `DerivedData/`, `target/`, `.next/`, `dist/`, `__pycache__/`, `.DS_Store`, `*.xcuserstate`). |
| **Review** | Yellow (`#FFD60A`) | Would otherwise be Safe, but contains ignored files outside the regenerable cache list (for example `.env`, local secrets, or custom config). | **Reveal** in Finder so you can inspect or copy files before removing manually. Excluded from bulk clean. |
| **Unpushed** | Blue (`#5AC8FA`) | Clean and unlocked, but has local commits not on any remote (or a detached `HEAD` not reachable from a remote branch). | **Push** (`git push -u origin <branch>`) after confirmation (for named branches). |
| **Dirty / Locked** | Gray | Uncommitted or untracked changes, or locked via `git worktree lock`. | Protected — no remove action. Displays dirty file count and lock reason. |

## Features

- **Disk map** — a treemap of worktree disk usage where each block is sized by bytes and colored by safety class (safe green, review yellow, unpushed blue, dirty/locked gray), with the free disk space and one green **Prune N safe** button underneath.
- **Grouped by class** — safe worktrees first, largest first inside each group, each row with a dot in its class color, `repo/branch`, a one-line summary (`merged · pushed · idle 54 d`) and its allocated size.
- **Menu bar ring** — a tiny ring showing the fraction of worktree disk usage that is safe to free, next to the reclaimable size; a plain branch glyph when nothing is waiting.
- **Freed island** — a non-activating panel that drops from the top edge after a prune and hides itself.
- **Automatic discovery** — scans configurable root folders (defaults to existing `~/Developer`, `~/Projects`, and `~/code`, depth 3) for main `.git` repositories, then calls `git worktree list --porcelain` so worktrees anywhere on disk are found.
- **Four appearance modes** — Automatic (follows macOS light/dark), Light (`#F6F6F7`), Dark (pure black `#000`), and Glass (translucent behind-window material that falls back to Dark when *Reduce transparency* is enabled).
- **Lightweight refresh** — rescans automatically every 30 minutes, on popover open (throttled), or manually.

## Build from Source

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
