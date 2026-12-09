# CopyPad — Specification

Working name: **CopyPad** (can be renamed before the first release).

## 1. Purpose

A tiny native macOS app for keeping lists of CLI commands in plain text files
and copying any command with a single click.

It is a text editor with two modes:

- **Edit** — a plain monospace text editor.
- **View** — the same text, read-only; clicking a command copies it to the
  clipboard.

Nothing more. No sync service, no accounts, no snippet database.

## 2. Target user and accessibility

The primary user controls the Mac with a head tracker and dwell clicking
(no physical mouse buttons, keyboard used rarely). Every interaction must work
with a plain left click:

- No double-click, right-click, drag, or hover-only controls are required for
  any core action. Hover may add highlighting, but never reveals the only way
  to do something.
- Click targets are large: a whole command row is clickable, not a small icon.
- Keyboard shortcuts exist as extras, never as the only way.
- Exceptions, all for rare sidebar housekeeping: deleting and pinning a
  page live in the sidebar context menu (right-click), and the page order is
  changed by dragging. Everything used day to day (copying, switching mode,
  opening or creating a page, searching) works with a single left click.
- Clear visual feedback after every copy.

## 3. Data model: plain Markdown files

- Notes are ordinary `.md` files in one folder (default
  `~/Documents/CopyPad`, created on first launch if missing, changeable in
  Settings).
- One file = one page (for example `ddev.md`, `git.md`, `scrcpy.md`).
- The app never uses a private format; files stay readable and editable in any
  text editor and can be kept in git or iCloud Drive.
- Files changed outside the app are reloaded automatically.

### 3.0 Page title and icon (front matter)

A page can start with a small front matter block, the same convention used by
GitHub, Obsidian and static site generators:

~~~markdown
---
title: Docker Compose
icon: docker
---

## Start
...
~~~

- Only simple `key: value` lines are read; no YAML library is used. Unknown
  keys and their lines are kept unchanged when the app saves the file.
- `title` is the page title. Without it, the title is the `#` heading on the
  first non-empty line of the body; without that, the file name with its
  extension (for example `ddev.md`).
- `icon` is a Simple Icons slug (see 4.6). It is written only when the icon
  was picked by hand; otherwise the icon is matched automatically.
- The front matter is not shown in the text editor: the title and icon have
  their own fields in the page header (4.2). The app adds the block when the
  title or icon is first set in the app.
- The file name follows the title: it is the title in lower case with every
  run of characters other than letters and digits replaced by `-`
  (`Docker Compose` → `docker-compose.md`). On a clash `-2`, `-3`… is added;
  an empty title gives `untitled.md`. The file is renamed on autosave after
  the title changes, never while typing.

### 3.1 Supported syntax (deliberately small)

~~~markdown
# Page title            <- heading (levels 1–3)

Plain text paragraphs are shown as notes and are not copyable.

## Start a project

```
ddev start
ddev snapshot restore --latest   # restore the latest DB snapshot
```

Inline `ddev describe` in a sentence is also copyable.
~~~

Rules:

| Element | View mode | Copy on click |
|---|---|---|
| `#`, `##`, `###` heading | Heading | No |
| Plain text | Muted paragraph | No |
| Line inside a fenced code block | Command row | **That line** |
| Trailing `  # comment` on a command line | Shown dimmed after the command | Comment is **not** copied |
| Inline `` `code` `` in text | Highlighted chip | **The chip text** |
| Empty lines | Spacing | — |

Code fences follow CommonMark: a fence is three or more backticks or tildes
(` ``` ` or `~~~`), and it is closed by a fence of the same character that is
at least as long. An info string after the opening fence (` ```bash `) is
ignored. A fence that is never closed runs to the end of the file.

Indented (four-space) code blocks and lists are not special: they are shown
as plain text, and inline code inside them is still copyable.

Comment detection: a `#` preceded by **two or more spaces or at least one
tab** marks a trailing comment, unless the `#` is inside single or double
quotes. So commands that contain `#` themselves (URLs, `grep '#'`,
`echo "a  # b"`) are left intact. Quote tracking is simple (paired `'` and
`"` on the line), not a full shell parser. Lines that start with `#` inside a
code block are shown as comment-only rows and are not copyable.

### 3.2 Multi-line commands

- A line ending with ` \` continues on the next line. Such lines form one
  command row and are copied exactly as written: backslashes, line breaks and
  the indentation of continuation lines are kept; only leading and trailing
  whitespace of the whole command is trimmed. A line with a comment after the
  ` \` does not end with ` \`, so it ends the command.
- Every code block has a borderless copy icon in its top-right corner, level
  with the first row, that copies all commands of the block, one per line
  (multi-line commands keep their line breaks). Trailing comments,
  comment-only lines and empty lines are left out. The icon is always
  visible, not hover-only. A block of a single command is shown as just that
  row, with the copy icon at its right end.

## 4. User interface

One main window plus the standard Settings window; no menu bar extra in v1.

```
┌───────────────┬─────────────────────────────────────────────┐
│ ● ● ●  [◧]    │  [🐳] [Docker                      ]  ( Edit ) │
│───────────────│─────────────────────────────────────────────│
│ 🔍 Search     │  # Start a project                          │
│ 🐳 Docker     │                                             │
│ ⎇  Git        │  ┌──────────────────────────────────────────┐│
│ Ⓢ  scrcpy.md  │  │ ddev start                            ⧉  ││
│ ...           │  │ ddev snapshot restore --latest  restore… ││
│               │  └──────────────────────────────────────────┘│
│ [+ New page]  │                                             │
└───────────────┴─────────────────────────────────────────────┘

Collapsed sidebar: a narrow column of page icons.
┌──────┬──────────────────────────────────────────────┐
│ ●●●  │ [◧]  [🐳] [Docker                 ]  ( Edit )   │
│──────│──────────────────────────────────────────────│
│ 🐳   │  ...                                         │
│ ⎇    │                                              │
│ ＋   │                                              │
└──────┴──────────────────────────────────────────────┘

Hidden sidebar (setting "Collapsed sidebar: Hide completely").
┌─────────────────────────────────────────────────────────┐
│ ●●● [◧]  [🐳] [Docker                       ]  ( Edit )   │
│─────────────────────────────────────────────────────────│
│  ...                                                    │
└─────────────────────────────────────────────────────────┘
```

No visible title bar: the sidebar and the page each have a header strip of
the same height, reaching the top edge of the window and underlined by a
thin line. The window buttons (close, minimise, zoom) and the sidebar button
[◧] sit in the sidebar's strip; when the sidebar is collapsed, the sidebar
button moves to the start of the page's strip. When it is hidden
completely, the window buttons are in the page's strip too, and the page
header starts after them.

### 4.1 Sidebar

- List of pages: icon, then title (rules in 3.0), in an order set by hand.
  On first launch the pages are sorted alphabetically by title (same title:
  by file name); a page the app has not seen before, a new one included,
  joins at the bottom.
- **Reorder** by dragging a page to a new place (see the exception in
  section 2). It is the system list drag: the other rows make room and a
  line shows where the page will land. A click without moving the pointer
  still opens the page.
- **Pin to Top / Unpin** is in the page's context menu. Pinned pages stay
  above the others, show a lock after the title (a small lock on the icon
  when the sidebar is collapsed) and are set apart by a thin line. A page
  dropped among the pinned pages is pinned, one dropped among the others is
  unpinned; dropped on the border between the two it keeps its state.
- Order and pins are kept in the app's settings, per notes folder, not in
  the Markdown files. A new title keeps the page's place and pin; a file
  renamed by another app counts as a new page.
- The sidebar can be collapsed and expanded with a large, always visible
  toggle button in the window toolbar (single left click; also ⌃⌘S). Dragging
  the divider is never required. Collapsed, it becomes a narrow column of
  large page icons (click opens the page; the title is in a tooltip as an
  extra) with the **+** button at the bottom. The app remembers the state.
  The collapsed column has the same background as the page and shows no
  highlight behind the open page's icon.
- What collapsing does is a setting (4.5): **Show icons** (default) gives
  the narrow icon column above; **Hide completely** removes the sidebar and
  leaves only the page. The toggle button and ⌃⌘S work the same in both.
- **+ New page** button: creates `untitled.md` right away and opens it in
  Edit mode with the cursor in the title field. No name dialog: the file is
  renamed from the title (3.0).
- **Delete** is in the page's context menu in the sidebar (right-click; see
  the exception in section 2). It asks for confirmation ("Move ddev.md to
  the Trash?") and then moves the file to the Trash. There is no Rename:
  editing the title renames the file.
- Search field at the top of the sidebar filters across all pages. While
  it has text, the results fill the page area (the open page stays below,
  its edits saved first): matching command rows grouped by page, in sidebar
  order. A command matches when every word of the query occurs in it, its
  comment, the heading above it or the page title, ignoring case and
  accents; inline `code` counts as a command, comment-only rows do not.
  Clicking a row copies it, like in View mode. Each group header has a
  large **Open** button that opens the page and clears the search. The
  results header has a large **Clear Search** button; the × in the field,
  Esc and clicking a page in the sidebar also end the search. Keyboard
  extras: Return copies the first result, ⌘Return opens its page, ⌘F puts
  the cursor in the field.
- Collapsed, the column has a large search button above the page icons:
  one click expands the sidebar with the cursor in the search field.

### 4.2 Header

- Page icon and title. In Edit mode the title is a large text field and the
  icon is a large button that opens the icon picker (4.6). In View mode both
  are shown as plain text and image.
- A single large **Edit** toggle button (also ⌘E), showing a `</>` code icon.
  Like every capsule button in the app it is outlined at rest and filled with
  the text colour (white with a dark label in dark mode) on hover; the Edit
  button also stays filled while in Edit mode. Pages always
  open in View mode, except a newly created page, which opens in Edit.
- On launch the app reopens the page that was open last (following a
  rename); if that file is gone, the first page.

### 4.3 View mode

- Command rows: monospace, full-width click target, hover highlight.
- Click → copy → the row turns one step lighter and a small "Copied" label
  appears at its right end for about one second, without changing the row's
  size. Optional subtle sound (off by default).
- Comments dimmed and right of the command; truncated with a tooltip if long.
- Text size follows a setting (default 14 pt), adjustable with ⌘+ / ⌘−
  and ⌘0 (View menu). It applies to page text, commands and the Edit mode
  editor; headings grow with it.

### 4.4 Edit mode

- Plain monospace `TextEditor` / `NSTextView`, no rich text, no
  autocorrect, no smart quotes or dashes (they break commands).
- Autosave about 1 second after typing stops and when switching mode or page.
- If the file changes on disk while there are unsaved edits, autosave pauses
  and a bar appears: "File changed outside CopyPad", with large **Use disk
  version** and **Keep mine** buttons. Nothing is lost silently. Change
  events caused by the app's own saves are ignored.
- Optional light syntax colouring for headings and fences (nice to have).

### 4.5 Settings

Opened from the menu (CopyPad → Settings…, ⌘,), a rare action. Laid out
like System Settings: sections Notes, Appearance and Behaviour; each row
has a title and a short note. Every control is a button,
switch or segmented control: one click, no dragging. Changes apply at
once; a sample command under the text size shows the current size.

- Notes folder: the current path, **Choose…** (an open panel) and **Show in
  Finder**. Changing it saves the open page and opens the new folder.
- Collapsed sidebar: show icons (default) or hide completely (4.1), a
  segmented control.
- Text size: large **−** and **+** buttons around the current size, one
  point per click from 10 to 24 pt, and **Default** (14 pt).
- Copy sound on/off (off by default): the quiet system sound "Tink".
- Window stays on top on/off (handy next to a terminal). Implemented with
  `NSWindow.level`, because SwiftUI's `windowLevel` needs macOS 15.

### 4.6 Icons

- Icons come from [Simple Icons](https://simpleicons.org) (CC0): logos of
  languages, tools and apps, shown in their brand colour. The set is bundled
  with the app; no network access.
- Look: in the sidebar and the page header, the logo in its brand colour,
  fitted by its drawing into a neutral circle, so every icon has the same
  shape; a near-black logo on a dark window (or a near-white one on a
  light window) takes the text colour. Pages without a logo get the same
  circle with their first letter in colour. In the picker, the logo is
  white (or dark on light brand colours) on a circle of its brand colour,
  and near-black circles get a thin outline so they stay visible on a dark
  window.
- Automatic match: without an `icon` key, the app looks for a Simple Icons
  slug made from the title, then from the file name, by the Simple Icons
  rules (lower case; `+` → `plus`, `.` → `dot`, `&` → `and`; accents
  dropped; other characters removed). `Docker` → `docker`, `Craft CMS` and
  `craft-cms.md` → `craftcms`, `Node.js` → `nodedotjs`. The match is not
  written to the file. An `icon` value that is not in the set falls back to
  the automatic match.
- Fallback: a circle with the first letter of the title.
- Picker: in Edit mode the header icon is a large button that opens a
  popover with a search field, a **Reset to automatic** button and a grid of
  large icons with their names. Search looks at names, slugs and aliases:
  exact matches first, then names that start with the query, then names
  that contain it. One click on an icon writes `icon:` to the front matter
  and closes the picker; Reset removes the key.
- Data: `Sources/CopyPad/Resources/simple-icons.json`, built from the Simple
  Icons npm package by `scripts/build-simple-icons.py` (slug, title, colour,
  path and aliases of every icon). `simple-icons-NOTICE.md` next to it
  gives the version, the CC0 licence and the trademark note.

## 5. Technical design

- **Platform:** macOS 14+ (developed on macOS 27), Apple Silicon and Intel.
- **Language / UI:** Swift 6, SwiftUI; AppKit (`NSTextView`) only where
  SwiftUI's `TextEditor` cannot disable smart substitutions.
- **No third-party code dependencies.** Bundled data: Simple Icons (CC0),
  approved for the icon set.
- **Project:** XcodeGen (`project.yml`), so the Xcode project is generated and
  not committed.
- **Sandbox:** off. The app is installed locally (copied to `/Applications`),
  not distributed through the App Store, so it reads and writes the notes
  folder directly.
- **Install:** `scripts/install.sh` builds Release (universal), signs it ad
  hoc and copies it to `/Applications`. No notarization.
- **App icon:** a white note sheet with a `>_` prompt on a brick-red macOS
  tile, drawn by `scripts/make-app-icon.swift` (CoreGraphics) and written
  into the asset catalog by `scripts/build-app-icon.sh`.

### 5.1 Modules

| Component | Responsibility |
|---|---|
| `NotesStore` | Lists `.md` files in the folder, reads/writes them, renames a file when its title changes, watches the folder for external changes (FSEvents or a `DispatchSource` on the directory, so atomic saves by other editors are caught) |
| `PageArrangement` | Pure value: page order and pins; adds new pages at the bottom, moves a page to a new place, follows renames. Covered by unit tests |
| `FrontMatter` | Pure functions: split a file into front matter and body, read `title`/`icon`, write them back keeping unknown lines; slugify titles. Covered by unit tests |
| `SVGPath` | Reads SVG path data into lines and curves (arcs become curves). Covered by unit tests |
| `IconLibrary` | Loads the bundled Simple Icons, matches a title or file name to a slug, searches for the picker. Covered by unit tests |
| `CommandParser` | Pure function: text → `[Block]` (heading, paragraph, codeBlock(rows), inline code). Handles comments and `\` continuations |
| `ClipboardService` | Writes plain text to `NSPasteboard`, plays the optional sound |
| `ViewModeView` | Renders blocks, handles clicks and the copied feedback |
| `EditModeView` | Text editor with autosave |
| `SearchIndex` | Searches command rows across all pages. Covered by unit tests |

`CommandParser` has no UI dependencies and is fully covered by unit tests
(comments with spaces and tabs, `#` inside commands and quotes,
continuations, backtick and tilde fences, info strings, unclosed fences,
inline code).

## 6. Out of scope for v1

- Placeholders like `{{project}}` with a fill-in prompt.
- Running commands directly in a terminal.
- Menu bar extra / global hotkey panel.
- iCloud or other sync (the folder can simply live in iCloud Drive).
- Rich Markdown (links, images, tables, bold) beyond what is listed above.

These are candidates for v2, in roughly this order: menu bar panel, global
hotkey, placeholders, "run in terminal".

## 7. Milestones

1. **Skeleton:** XcodeGen project, window with collapsible sidebar,
   `NotesStore` reading a folder, `FrontMatter` with unit tests, header with
   the title field, file renamed from the title, **+ New page**, Edit mode
   with autosave. Icons show the first-letter fallback for now.
2. **Parser:** `CommandParser` with unit tests.
3. **View mode:** rendering, click to copy, feedback, Copy block button.
4. **Icons:** bundled Simple Icons, automatic match, icon picker, icon column
   in the collapsed sidebar.
5. **Search** across pages.
6. **Settings**, remember last page, text size, collapsed sidebar mode.
7. **Polish:** Delete in the sidebar context menu, app icon, local code
   signing, install by copying to `/Applications`, README with screenshots.

## 8. Acceptance criteria

- A command can be copied with one plain click; no everyday action requires
  double-click, right-click, drag or hover-only controls (delete uses the
  sidebar context menu, see section 2).
- Copied text exactly matches the command, without the trailing comment and
  without leading/trailing whitespace.
- Edits made in another editor show up in the app within a second.
- No data loss when switching pages or quitting during editing.
- Typing `"`, `'` or `--` in Edit mode never turns into smart punctuation.
