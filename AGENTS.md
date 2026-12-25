# AGENTS.md

Rules for changing this repo, for people and agents. Read before editing.

**Keep this file current.** If you change the layout, the tools or the rules, change the matching line
here in the same change.

- Where things are, and what the last checks gave: [`docs/agent/wiki/index.md`](docs/agent/wiki/index.md).
- Why it is built this way: [`docs/decisions.md`](docs/decisions.md).
- Try it and build the app: [`README.md`](README.md). Run the server: [`server/README.md`](server/README.md).

## The three parts

- The root is the Flutter app: `lib/data` (session, store, outbox, notices), `lib/screens` and
  `lib/widgets`.
- `server/` answers the app, in Dart. It keeps everything in one SQLite file, and it alone decides who
  may do what.
- `shared/` is what both use: the data, the limits and the client. What they say to each other is in
  [`docs/api.md`](docs/api.md).

## Changing something

- What people read is in `shared/lib/src/texts/` (what the server says) and `lib/texts/` (the rest), in every
  language. A text anywhere else is a mistake. `DateFormat` and `NumberFormat` need `texts.language`.
- Whether something is allowed or valid is decided on the server. The app checks as well only to tell the
  user sooner, with the functions in `shared/lib/src/limits.dart`.
- Never change a version of a database that is on `main`, add one: there are files with the old one. The
  server's are in `server/lib/src/database.dart`, the phone's in `lib/data/sqlite_store.dart`.
- Every fix and every feature comes with a test. App tests go through `test/support/harness.dart`, which
  runs the whole app against the real server in memory. Test what the user sees, not how it is built.
- Nothing before `runApp` may wait for the network, and every page needs a way on when there is none.
- No secrets in the repo, not even for a minute: git keeps them.
- A choice that someone could reasonably undo goes into [decisions](docs/decisions.md), and a new file into
  the [code map](docs/agent/wiki/code-map.md).
- What changes between the app and the server also goes into [`docs/api.md`](docs/api.md).
- A new permission goes into the texts in `ios/Runner/Info.plist` and `macos/Runner/Info.plist` too, in
  Malay into `ms.lproj/InfoPlist.strings` beside them, and one for Android into `_permissions` in
  `tool/check.dart`.
- The ID of the app never changes: [D-17](docs/decisions.md#d-17-the-app-is-iogithubtc043cityfix).
- Another version of Flutter goes into `tool/get_flutter.sh`, for GitHub and the Docker image.
- Never hand-edit the icons in `android`, `ios`, `macos`, `web` and `windows`: `dart run tool/icons.dart`
  makes them from the logo.

## Writing code

- `dart format` has nothing to change, and the analyzer has nothing to say.
- Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`: Flutter has moved
  its widgets there.
- Take colors from the theme (`lib/theme.dart`). A fixed white or grey can't be read in dark mode.
- After an `await`, check `mounted` before you use a `context` or call `setState`.
- Whatever has to be cleaned up is: controllers, timers, listeners.
- The phone is only reached through `lib/data/device.dart`, so that tests can take its place.
- Say each thing in one place, in short and plain words. Comments say why, not what.

## Before committing

- `dart tool/check.dart` (`--list` shows the parts, and their names run only those). After a change in
  `android/`, a permission or a package, `--android` too: it needs the Android SDK. After one in
  `server/Dockerfile` or `server/compose.yaml`, `docker`.
- What this computer can't build or try, GitHub does for a pull request: all systems, an Android phone
  and Docker (`.github/workflows/builds.yml`).
- If results or known gaps changed, update [`status.md`](docs/agent/wiki/status.md), and add a line to
  [`log.md`](docs/agent/wiki/log.md).
- Keep answers and documents short and plain. Say each thing in one place.
