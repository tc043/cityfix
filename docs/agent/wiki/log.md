---
type: log
title: Change log
sources:
  - resource: index.md
generated:
  by: "claude-code"
  at: "2026-12-25T07:18:00+00:00"
verified: []
status: draft
---

# Change log

One line for each change to the project that changed the wiki, newest first. Git has the details.

## 2026-12-25

- Reviews of the server and the app: one long email address stopped the server for a minute, the packed files
  could fill its memory, and a deleted account could still be read in the file and on the device.
- Browsers show something at once, load a third, and tell a screen reader what is there
  ([D-18](../../decisions.md#d-18-the-server-packs-the-app-for-browsers),
  [D-19](../../decisions.md#d-19-browsers-get-the-app-for-screen-readers-from-the-start)). Reports have a link.
- Fake votes are harder ([D-20](../../decisions.md#d-20-fake-votes-are-made-harder-not-impossible)). Staff give
  reasons, and only admins see and suspend people. Everyone can flag, block, and delete their account.
- The app speaks Malay too. The map hides what is fixed, and a server can be for one area.
- The server makes a backup each day. GitHub builds the app for every system and makes the releases.

## 2026-12-24

- Two reviews of the app: a report, a login or a photo no longer gets lost or to somebody else, a vote is one
  request, and the maps and cards work with a keyboard and a screen reader.
- A review of the server: limits for what one person can take, a command `remove`, and files only it can read.
- Created the wiki and [the decisions](../../decisions.md).
- Added [`tool/check.dart`](../../../tool/check.dart), which checks everything, and the GitHub workflow.
- Brought the folders of all platforms to what Flutter 3.50 makes. The app has an icon and asks for less.
- Replaced Firebase with a server of our own and SQLite
  ([D-1](../../decisions.md#d-1-a-server-of-our-own-with-sqlite)), and wrote the app again on top of it.
