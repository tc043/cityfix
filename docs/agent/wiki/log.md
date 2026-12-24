---
type: log
title: Change log
sources:
  - resource: index.md
generated:
  by: "claude-code"
  at: "2026-12-24T02:20:00+00:00"
verified: []
status: draft
---

# Change log

One line for each change to the project that changed the wiki, newest first. Git has the details.

## 2026-12-24

- A review of the server: limits for what one person can take, a command `remove`, and files only it can read.
- Created the wiki and [the decisions](../../decisions.md).
- Added [`tool/check.dart`](../../../tool/check.dart), which checks everything, and the GitHub workflow.
- Brought the folders of all platforms to what Flutter 3.50 makes. The app has an icon and asks for less.
- Replaced Firebase with a server of our own and SQLite
  ([D-1](../../decisions.md#d-1-a-server-of-our-own-with-sqlite)), and wrote the app again on top of it.
