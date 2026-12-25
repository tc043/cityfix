---
type: status
title: Status
sources:
  - resource: ../../../tool/check.dart
  - resource: "dart tool/check.dart --android"
  - resource: ../../../.github/workflows/builds.yml
generated:
  by: "claude-code"
  at: "2026-12-25T07:18:00+00:00"
verified: []
status: draft
stale_after: "2027-01-24T00:00:00+00:00"
---

# Status

These are the results of 2026-12-25, on x86-64 Linux with Flutter 3.50.4:

| Check, and its part of `tool/check.dart` | Result |
| --- | --- |
| Tests of the app (`test-app`) | 668 passed |
| Tests of the server (`test-server`) and of what both use (`test-shared`) | 183 and 24 passed |
| The server as a program: accounts, a report with a photo, a role, a backup and a start from it (`real`) | passed |
| The app for browsers builds (`web`), as WebAssembly and as JavaScript | passed |
| Both start in Chrome without the rest of the internet. A screen reader finds the login, and a link opens its report (`browser`) | passed |
| Format and analyzer (`format`, `analyze`) | clean |
| No Firebase and no keys (`tree`), links and paths (`docs`) | clean |
| The app for Android builds, and asks for three permissions (`android`) | passed |

GitHub also does this for each pull request ([`builds.yml`](../../../.github/workflows/builds.yml)). All of it passed
on 2026-12-25, before the last small fixes of that day:

| Where | What |
| --- | --- |
| An Android 14 emulator | The whole app with a real server. A report that was written without the server is sent after Android has closed the app |
| Linux, Windows and macOS | The app for release builds, starts, and still runs 15 seconds later |
| iPhone | The app builds. Nothing starts it |
| Docker | The image builds, answers over HTTPS through its proxy, and starts again, also from a backup |

## Measured

- **First visit in a browser**, at 1.6 Mbit/s: something to see after 0.2 s, the app after 16 s, 2.9 MB. In a
  browser without WebAssembly for Flutter, 18 s and 3.4 MB. The next visit takes 1.5 s.
- **200,000 reports**: the server answers for the lists, the map and the numbers in 58 ms at most.
- **29 made-up accounts from one address**: none of their votes counted on the first day.

## What this doesn't show

- No real phone, no real screen reader, and no browser but Chrome.
- Nobody has clicked through the versions for iPhone, macOS and Windows.
- The Malay texts were not read by somebody who speaks it from home.
- No server has run on the internet for longer, and no release was made.

## Tried by hand

- In Chrome, with the real server, as a new user, a moderator and an admin, in English and Malay: a report with a
  photo, links, reasons and notices, flags, blocks, suspending, deleting the account, the map and its filter, and a
  server that goes away and comes back.
- An 85 MB file of the version before, with data in every table: the server brought it up to date, also after it
  was killed 25 times half way.
- The app of the version before with this server: all works, but staff can't reject a report or remove one of
  somebody else until they have the new app, which asks for the reason.
- For Android, release builds: without a key it stops and says so, and with a key or with `CITYFIX_DEBUG_KEY=1`
  it is signed with that one.

## Known gaps

- Nobody hears of anything while the app is closed ([D-6](../../decisions.md#d-6-notices-in-place-of-push)).
- In a browser, a report can't wait for a network, and letters that Roboto lacks need Google's font server
  ([D-10](../../decisions.md#d-10-the-app-for-browsers-comes-from-the-server)).
- Links open the browser and not the app
  ([D-24](../../decisions.md#d-24-in-browsers-reports-and-tabs-have-an-address)).
- If the network goes just as an account is deleted, and the user then logs out instead of trying again, reports
  that wait to be sent stay on the phone.
- In a browser, a text field that the app itself has emptied, such as after sending a comment, still has the old
  text for a screen reader until one is in it again.
- Before a Flutter that sets `targetSdk` 37, the app has to learn to ask for the local network
  ([D-14](../../decisions.md#d-14-androids-version-follows-flutter-up-to-36)).

## How to refresh

```bash
dart tool/check.dart --android
```

Then update the tables, `generated` and `stale_after`.
