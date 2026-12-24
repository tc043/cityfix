---
type: status
title: Status
sources:
  - resource: ../../../tool/check.dart
  - resource: "dart tool/check.dart --android"
generated:
  by: "claude-code"
  at: "2026-12-24T04:10:00+00:00"
verified: []
status: draft
stale_after: "2027-01-23T00:00:00+00:00"
---

# Status

These are the results of 2026-12-24, on x86-64 Linux with Flutter 3.50.4:

| Check, and its part of `tool/check.dart` | Result |
| --- | --- |
| Tests of the app (`test-app`) | 450 passed |
| Tests of the server (`test-server`) and of what both use (`test-shared`) | 109 and 19 passed |
| The server as a program: accounts, a report with a photo, a role, a backup and a start from it (`real`) | passed |
| The app for browsers builds (`web`) and starts in Chrome without the rest of the internet (`browser`) | passed |
| Format and analyzer (`format`, `analyze`) | clean |
| No Firebase and no keys (`tree`), links and paths (`docs`) | clean |
| The app for Android builds, and asks for three permissions (`android`) | passed |

Without Android, this took 2 minutes on 4 processors.

## What this doesn't show

- The Android app was built, but not started: there was no phone or emulator. So the camera, the location, the
  address of a place and the way to the phone's settings are only checked with stand-ins.
- The versions for iPhone, macOS and Windows were not built. Their folders are what Flutter 3.50 makes, with our
  names, texts, permissions and icons.
- The workflow on GitHub has not run yet.
- The Docker image was not built, and the commands for it in
  [the server's README](../../../server/README.md) were not tried: there was no Docker.

## Tried by hand

These are not part of `tool/check.dart`, which only sees that the first page in Chrome is there and not blank.

- In Chrome, with the real server: registering, a report with a photo, a status, a vote and comments from staff,
  the notices about them, a server that goes away and comes back, a session that ends while a report is being
  written, and two tabs with different users.
- On Linux as a program, which keeps its data like a phone: a report was written without the server, and the
  program killed. It opened again without the server, and sent the report by itself when that was back, with
  the time when it was written.
- For Android, release builds: without a key it stops and says so, and with a key or with `CITYFIX_DEBUG_KEY=1`
  it is signed with that one.

## Known gaps

- Nobody hears of anything while the app is closed ([D-6](../../decisions.md#d-6-notices-in-place-of-push)).
- In a browser, a report can't wait for a network, and letters that Roboto lacks need Google's font server
  ([D-10](../../decisions.md#d-10-the-app-for-browsers-comes-from-the-server)).
- Before a Flutter that sets `targetSdk` 37, the app has to learn to ask for the local network
  ([D-14](../../decisions.md#d-14-androids-version-follows-flutter-up-to-36)).
- For the App Store, `geolocator` wants `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ios`, or Apple asks
  why the app wants the location all the time.

## How to refresh

```bash
dart tool/check.dart --android
```

Then update the table, `generated` and `stale_after`.
