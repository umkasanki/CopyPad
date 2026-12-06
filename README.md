# CopyPad

A small macOS app for keeping CLI commands in plain Markdown files and
copying any command with one click.

![CopyPad in View mode](docs/screenshots/view-mode.png)

## Features

- **Plain Markdown files.** Every page is an ordinary `.md` file in one
  folder (`~/Documents/CopyPad` by default). Edit them in CopyPad or in any
  other editor; changes made elsewhere show up within a second.
- **One click copies.** In View mode every command in a fenced code block is
  a full-width row: click it and the command is on the clipboard, without its
  trailing `# comment`. Inline `code` in text is copyable too. A copy icon
  copies a whole block.
- **Edit mode** is a plain monospace editor with no smart quotes or dashes,
  so `"` and `--` stay as typed. Autosave about a second after typing stops.
- **Titles rename files.** Typing a title renames the file to match
  (`Craft CMS` → `craft-cms.md`).
- **Brand icons.** Pages get a logo from the bundled
  [Simple Icons](https://simpleicons.org) set automatically from the title or
  file name; the icon picker searches all ~3,500 logos.
- **Search across pages** from the sidebar: matching commands are listed by
  page and copy with one click.
- **Settings:** notes folder, text size, copy sound, keep the window on top,
  and whether the collapsed sidebar shows icons or hides completely.
- **Built for head trackers and dwell clicking:** every everyday action is a
  single left click on a large target. The only exception is deleting a page,
  which lives in the sidebar's right-click menu.

## A page

````markdown
---
title: Docker
icon: docker
---

## Containers

```bash
docker compose up -d        # start in the background
docker compose logs -f      # follow the logs
docker ps
```
````

The front matter is optional: without `title` the first heading or the file
name is used, and without `icon` the logo is matched automatically.

## Install

### Homebrew

```sh
brew tap umkasanki/tap
brew trust umkasanki/tap        # third-party taps must be trusted once
brew install --cask copypad
```

The cask clears the quarantine flag, so the app opens on the first launch.

### Download

Download `CopyPad-<version>.dmg` (or the `.zip`) from the
[latest release](https://github.com/umkasanki/CopyPad/releases/latest) and
drag CopyPad into Applications. Requires macOS 14 or later.

The app is signed ad hoc, not notarized, so macOS blocks the first launch.
Either right-click CopyPad in Applications and choose Open, or remove the
quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/CopyPad.app
```

### Build from source

Requirements: macOS 14 or later, Xcode 16 or later, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
scripts/install.sh
```

The script builds a Release version (Apple Silicon and Intel), signs it ad
hoc and copies it to `/Applications`. Set `DEST` to install elsewhere, for
example `DEST=~/Applications scripts/install.sh`. CopyPad is meant for local
use: it is not sandboxed or notarized.

## Development

```sh
xcodegen generate
xcodebuild -project CopyPad.xcodeproj -scheme CopyPad \
    -destination 'platform=macOS' test
```

- `Sources/CopyPadCore`: UI-free logic (file store, front matter, command
  parser, search, icon library), covered by unit tests.
- `Sources/CopyPad`: the SwiftUI app.
- `scripts/build-app-icon.sh`: redraws the app icon.
- Releases: push a tag such as `v0.2.0`; `.github/workflows/release.yml`
  builds the app, publishes a GitHub Release with a `.dmg` and a `.zip`
  and bumps the Homebrew cask (needs the `TAP_TOKEN` repo secret).
- `scripts/build-simple-icons.py`: rebuilds the bundled icon data from the
  Simple Icons npm package.
- [docs/SPEC.md](docs/SPEC.md): the full specification.

## Credits

Brand icons from [Simple Icons](https://simpleicons.org), CC0. The logos are
trademarks of their owners.
