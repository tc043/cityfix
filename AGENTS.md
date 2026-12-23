# AGENTS.md

Rules for changing this repo, for people and agents. Read before editing.

**Keep this file current.** If you change the layout, the tools or the rules, change the matching line
here in the same change.

## The three parts

- The root is the Flutter app: `lib/data` (session, store, outbox, notices), `lib/screens` and
  `lib/widgets`.
- `server/` answers the app, in Dart. It keeps everything in one SQLite file, and it alone decides who
  may do what.
- `shared/` is what both use: the data, the limits and the client. What they say to each other is in
  [`docs/api.md`](docs/api.md).

## Changing something

- Whether something is allowed or valid is decided on the server. The app checks as well only to tell the
  user sooner, with the functions in `shared/lib/src/limits.dart`.
- Never change a version of the database in `server/lib/src/database.dart` that is on `main`: add one.
- Every fix and every feature comes with a test. App tests go through `test/support/harness.dart`, which
  runs the whole app against the real server in memory. Test what the user sees, not how it is built.
- Nothing before `runApp` may wait for the network, and every page needs a way on when there is none.
- No secrets in the repo, not even for a minute: git keeps them.

## Writing code

- Lines are up to 100 characters: `dart format --line-length 100`. The analyzer has nothing to say.
- Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`: Flutter has moved
  its widgets there.
- Take colours from the theme (`lib/theme.dart`). A fixed white or grey can't be read in dark mode.
- After an `await`, check `mounted` before you use a `context` or call `setState`.
- Whatever has to be cleaned up is: controllers, timers, listeners.
- The phone is only reached through `lib/data/device.dart`, so that tests can take its place.
- Say each thing in one place, in short and plain words. Comments say why, not what.
