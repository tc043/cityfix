---
type: status
title: Status
sources:
  - resource: ../../../tool/check.dart
  - resource: "dart tool/check.dart --android"
generated:
  by: "claude-code"
  at: "2026-12-23T17:20:00+00:00"
verified: []
status: draft
stale_after: "2027-01-22T00:00:00+00:00"
---

# Status

These are the results of 2026-12-23, on x86-64 Linux with Flutter 3.50.4:

| Check, and its part of `tool/check.dart` | Result |
| --- | --- |
| Tests of the app (`test-app`) | TODO |
| Tests of the server (`test-server`) and of what both use (`test-shared`) | TODO |
| The server as a program, over the network (`real`) | TODO |
| The app for browsers builds (`web`) and starts in Chrome without the rest of the internet (`browser`) | TODO |
| Format and analyzer (`format`, `analyze`) | clean |
| No Firebase and no keys (`tree`), links and paths (`docs`) | clean |
| The app for Android builds, and asks for three permissions (`android`) | TODO |

## What this doesn't show

- The Android app was built, but not started: there was no phone or emulator. So the camera, the location, the
  address of a place and the file on the phone are only checked with stand-ins.
- The versions for iPhone, macOS, Windows and Linux were not built. Their folders are what Flutter 3.50 makes,
  with our names, texts, permissions and icons.
- The check in Chrome only sees that the first page is there and not blank.
- The workflow on GitHub has not run yet.

## Known gaps

- Nobody hears of anything while the app is closed ([D-6](../../decisions.md#d-6-notices-in-place-of-push)).
- In a browser, a report that waits for a network is lost when the page is closed, and letters that Roboto
  lacks need Google's font server ([D-10](../../decisions.md#d-10-the-app-for-browsers-comes-from-the-server)).
- Before a Flutter that sets `targetSdk` 37, the app has to learn to ask for the local network
  ([D-14](../../decisions.md#d-14-androids-version-follows-flutter-up-to-36)).
- For the App Store, `geolocator` wants `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ios`, or Apple asks
  why the app wants the location all the time.

## How to refresh

```bash
dart tool/check.dart --android
```

Then update the table, `generated` and `stale_after`.
