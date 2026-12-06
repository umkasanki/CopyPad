# CopyPad — notes for Claude Code

Read `docs/SPEC.md` first; it is the source of truth for features and scope.

## Rules

- Everything that goes into git is in **English only**: code, comments,
  commit messages, docs, PR text. The user may chat in Russian; replies to
  the user can be in Russian, repository content cannot.
- The user works with a head tracker and dwell clicking. Every everyday UI
  action must be reachable with a single left click: no double-click,
  right-click, drag or hover-only controls for core actions. Keep click
  targets large. Exceptions, all rare sidebar housekeeping: deleting and
  pinning a page live in the sidebar context menu, and pages are reordered
  by dragging (SPEC section 2).
- No third-party dependencies without asking first. Already approved: the
  bundled Simple Icons set (CC0 data, no code).
- Keep `CommandParser` free of UI code and covered by unit tests.

## Project

- Swift 6, SwiftUI, macOS 14+. Project generated with XcodeGen from
  `project.yml` (`xcodegen generate`); do not commit `*.xcodeproj`.
- Work milestone by milestone (see SPEC section 7) and let the user try each
  one before moving on.
