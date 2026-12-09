# Commitree

<p align="center">
  <img src="res/img/logo-doc.png" width="120" alt="Commitree Logo">
</p>

<p align="center">
  <b>A visual Git desktop client built with Flutter</b>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License"></a>
  <a href="https://github.com/ecnux-shine/Commitree/actions/workflows/build.yml">
  <img src="https://img.shields.io/badge/Flutter-3.47.9-02569B" alt="Flutter 3.47.9">
  <img src="https://img.shields.io/badge/version-0.1.1-6E7681" alt="Version 0.1.1">
</p>

<p align="center">
  English · <a href="README_ZH.md">简体中文</a>
</p>

---

Commitree is a desktop Git client that shows you what Git is actually doing. The commit graph, the working tree, the staging area and a real shell live in one window, so you can move between clicking and typing without losing context.

It is built for people who already know Git and do not want a tool that hides the commands it runs. Every Git operation is executed through the `git` executable you point it at, so hooks, credential helpers and existing configuration keep working exactly as they do on the command line.

> **Status:** early development (`0.1.1`). Windows is the primary platform today; CI covers Windows and Linux, while the macOS runner is not covered yet.

<p align="center">
  <img src="res/img/screenshot.png" width="760" alt="Commitree welcome window">
</p>

<p align="center">
  <sub>The welcome window: recent projects, new repository, open folder and clone.</sub>
</p>

---

## Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Getting Started](#getting-started)
- [Project Structure](#project-structure)
- [Architecture](#architecture)
- [Data Locations](#data-locations)
- [Themes and Language Packs](#themes-and-language-packs)
- [Contributing](#contributing)
- [License](#license)

---

## Features

### Workspace

- Welcome window with new repository, open folder and clone actions
- Recent projects list, plus automatic restore of the last opened project
- Three sidebar tabs — directory tree, staging area, commit history — with a resizable splitter
- Live refresh: file changes are watched and the current view updates without a manual reload

### Staging and committing

- File-level staging with multi-select checkboxes and tri-state select-all
- Commit message box with **Commit**, **Commit & Push** and an amend dialog
- Push target follows the current branch unless you pin a different one
- Conflict banner for in-progress merge, rebase, revert and cherry-pick operations

### History and diffs

- Commit graph drawn from lane layout, with branch, tag and remote labels
- Commit detail panel: message, author, date and changed files
- Diff viewer with add/remove tinting and a unified / split layout toggle
- Commit context menu: new branch, new tag, cherry-pick, revert, reset (soft / mixed / hard), rebase, interactive rebase, move branch, edit message

### Branch and remote

- Branch selector for switching, creating and merging branches
- Multiple remotes with a remote switcher and an add-remote wizard
- Fetch (optionally with all tags), pull, push, force push and tag sync
- Credential prompt on authentication failure, and a progress view for clone

### Browsing and editing files

- Full working-tree browser; entries matched by `.gitignore` are visually marked
- `.gitignore` editor that generates rules from the files you pick, preserving existing comments and ordering
- Markdown, README and LICENSE preview with an in-place editor and syntax highlighting
- Image viewer, and "open with system default" for anything else

### Built-in terminal

- Multi-tab terminal sessions backed by a real PTY, rooted at the repository
- Collapsible panel docked under the main view

### Appearance and language

- Built-in light and dark palettes, custom themes loaded from `themes/`, plus theme-package upload (`.zip` or JSON) in Settings
- English and Simplified Chinese out of the box, with language packs (upload `.zip` or `.json` in Settings)
- Settings for theme, language, Git identity (`git config --global`), Git executable and extensions
- Startup update check against the latest tag on GitHub, with "skip this version"

---

## Requirements

| Requirement | Version / notes |
| --- | --- |
| Flutter | `3.47.x` (CI pins `3.47.9`) |
| Dart SDK | `^3.13.7` (declared in `pubspec.yaml`) |
| Git | Any recent 2.x; resolved from `PATH` or set in **Settings → Git** |

Platform toolchains:

- **Windows** — Visual Studio with the *Desktop development with C++* workload
- **macOS** — Xcode with command line tools
- **Linux** — GTK 3 development packages, `ninja-build`, `clang`, `pkg-config`

---

## Getting Started

```bash
git clone https://github.com/ecnux-shine/Commitree.git
cd Commitree
flutter pub get
flutter run -d windows
```

Run the analyzer and formatter before sending changes:

```bash
dart format lib
flutter analyze
```

### Release build

```bash
flutter build windows --release
```

The bundle is written to `build/windows/x64/runner/Release/`.

Two GitHub Actions workflows:

- `.github/workflows/build.yml` — on every push to `main` and on manual dispatch, builds the Windows and Linux desktop bundles in parallel and uploads them as the `windows-release` and `linux-release` artifacts (kept 7 days). It does not create a Release.
- `.github/workflows/release.yml` — on a `v*.*.*` tag or manual dispatch, first checks that the tag matches the `pubspec.yaml` version, then produces `Commitree-<version>-windows-x64.zip` (portable), `Commitree-<version>-windows-x64-setup.exe` (Inno Setup installer) and `Commitree-<version>-linux-x64.tar.gz`, publishes them with `SHA256SUMS.txt`, and creates the Release.

Prebuilt releases, when available, are published on the [Releases](https://github.com/ecnux-shine/Commitree/releases) page.

### Build-time defines

| Define | Purpose |
| --- | --- |
| `COMMITREE_COMMIT` | Commit hash shown in **Settings → About** when the GitHub API is unreachable |
| `COMMITREE_BUILD_DATE` | Build date used for the same fallback |
| `COMMITREE_ENABLE_SEMANTICS=true` | Re-enables the Windows accessibility tree (disabled by default as a workaround for a Flutter Windows engine crash, see `lib/main.dart`) |

---

## Project Structure

```text
Commitree/
├─ lib/
│  ├─ main.dart              App entry: window setup, session restore, update check
│  ├─ core/                  Services and domain logic (Git, watching, settings, themes, i18n)
│  ├─ views/                 Main panes: graph, staging area, history, tree, terminal, commit detail
│  ├─ workspace/             Window shell: title bar, sidebar, docked layout
│  ├─ dialogs/               Operation dialogs (clone, merge, rebase, reset, gitignore, settings …)
│  ├─ widgets/               Shared inputs, buttons and selectors
│  ├─ menu/                  Custom menu system (popup levels, tree controller, tool buttons)
│  └─ start/                 Welcome window and recent-projects panel
├─ res/
│  ├─ img/                   Logos and documentation screenshots
│  ├─ icons/                 SVG icon set
│  └─ font/                  JetBrains Mono
├─ windows/                  Windows runner (incl. `win32_window`) and Inno Setup script
├─ linux/ · macos/           Other platform runners (macOS not covered by CI)
├─ themes/Warm/ · plugins/Japanese/
│                            Local test fixtures (theme and language pack, not shipped)
├─ test/                     Widget test scaffold
└─ .github/workflows/        Windows / Linux build and release workflows
```

---

## Architecture

**Git integration.** All repository work is delegated to the `git` CLI through `GitExec.run`, with UTF-8 stdout/stderr and explicit `-C <root>`. The Git layer has no libgit2 and uses no FFI directly; the terminal comes from `kyroon_pty` and window capabilities from `window_manager` (cnativeapi), each backed by its own native implementation. The executable is resolved once, validated in **Settings → Git**, and reused.

**Repository watching.** `RepoWatcher` subscribes to filesystem events, debounces bursts, and separates `.git/index` changes from `HEAD`/ref changes. The staging area refreshes on index changes while the history view only reloads on ref changes, which keeps the graph from flashing on every `git status`. Events caused by Commitree's own commands are muted for a short window.

**State management.** No state-management package. Services are singletons that expose `ValueNotifier` / `ChangeNotifier`, and widgets listen to the exact notifier they need (`ThemeService.palette`, `RepoWatcher.historyRevision`, `RemoteOperationProgress.active`, …).

**Rendering.** The commit graph is laid out by `GitTreeLayout` and painted by a `CustomPainter` in `GitGraphView`; labels are measured before layout so lanes do not overlap. Menus, buttons, checkboxes and the title bar are hand-built widgets; text inputs are Material `TextField`s with a custom look.

**Performance.** Large directory scans and `.gitignore` parsing run in isolates via `compute`. File lists and parsed ignore rules are cached per repository and expire after 5 minutes.

**Localization.** `LocalizationService.t(key)` looks up a string map; English is the key itself, Simplified Chinese is built in, and additional languages are JSON packs discovered at startup. Switching a language rebuilds the UI under a new locale key, so the new strings apply immediately.

**Theming.** An `AppPalette` holds ten semantic colors (`background`, `surface`, `surfaceAlt`, `border`, `text`, `muted`, `accent`, `hover`, `selection`, `danger`). Light and dark are compiled in; anything else is loaded from `themes/`.

---

## Data Locations

Commitree keeps its own data and caches inside the application directory, never in the repositories it opens (the old OS config directory is only read once as a migration source). Everything below is keyed to the application directory, never to the repository root.

| What | Location |
| --- | --- |
| Settings | `<app root>/.tmp/settings.json` (when missing, the old `%APPDATA%\Commitree\settings.json` is read once as a migration source) |
| Recent projects | `<app root>/.tmp/recent.json` |
| Last session | `<app root>/.tmp/session.json` |
| Release info cache | `<app root>/.tmp/about.json` |
| Per-repository caches | `<app root>/.tmp/repos/<sha256(repo path)>/` (`files.json`, `gitignore.json`) |
| Themes | `<app root>/themes/<Name>/theme.json` (an uploaded `.zip` is extracted into a same-named directory) |
| Language packs | `<app root>/plugins/` (a directory containing `plugin.json`, or a single `.json` file; an uploaded `.zip` is extracted into a same-named directory) |

`<app root>` is the `COMMITREE_ROOT` environment variable when set, otherwise the directory containing the executable (`commitree.exe`).

---

## Themes and Language Packs

**Theme** — drop a JSON file at `themes/<Name>/theme.json` (or `themes/<Name>.json`), or upload a `.zip` from **Settings → Options → Theme → Upload** (it is extracted into a same-named directory). Only `background`, `surface` and `text` are required; the rest fall back to the built-in palette, and dark/light is inferred from the luminance of `background` versus `text`.

```json
{
  "name": "MyTheme",
  "colors": {
    "background": "#F4EAE0",
    "surface": "#FFFCF8",
    "text": "#3B2E24",
    "accent": "#C0703A"
  }
}
```

**Language pack** — a JSON file in the plugin directory; `name` is the label shown in the language dropdown and `strings` maps the English source string to your translation. Use either `plugins/<Name>/plugin.json` or `plugins/<Name>.json`; both also accept `.zip` upload. English and Simplified Chinese are built in.

```json
{
  "type": "language",
  "name": "Français",
  "strings": { "Settings": "Paramètres", "Cancel": "Annuler" }
}
```

---

## Contributing

Issues and pull requests are welcome. Before opening a pull request:

1. Keep changes focused — one concern per pull request.
2. Run `dart format lib` and `flutter analyze`; both should be clean.
3. Match the surrounding style: file names are `PascalCase.dart`, services are singletons, and UI strings go through `LocalizationService` with an entry in the built-in Chinese map.
4. Describe the user-visible behavior in the pull request, and include a screenshot or recording for UI changes.

The `test/` suite is still a scaffold from the Flutter template, so `flutter test` is not part of the required checks yet — new widget tests are welcome.

Please read [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) before participating.

---

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Shine.
