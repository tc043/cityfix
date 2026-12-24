---
type: map
title: Code map
sources:
  - resource: ../../../lib/
  - resource: ../../../server/
  - resource: ../../../shared/
  - resource: ../../../test/
  - resource: ../../../tool/
generated:
  by: "claude-code"
  at: "2026-12-23T17:12:00+00:00"
verified: []
status: draft
---

# Code map

## Folders

| Path | What it is |
| --- | --- |
| [`lib/`](../../../lib/) | The Flutter app |
| [`server/`](../../../server/) | The server, and its command line |
| [`shared/`](../../../shared/) | The data, the limits and the client, for both |
| [`test/`](../../../test/) | The tests of the app. The server's are in `server/test` |
| [`tool/`](../../../tool/) | The checks, and what makes the icons |
| [`docs/`](../../../docs/) | [The API](../../api.md), [the decisions](../../decisions.md) and this wiki |
| [`assets/images/`](../../../assets/images/) | The logo, in the app and for the icons |
| `android/`, `ios/`, `macos/`, `web/`, `windows/`, `linux/` | What Flutter makes for each platform, with our names, texts, permissions and icons. The key for Android is in `android/key.properties`, not in git |
| [`.github/workflows/check.yml`](../../../.github/workflows/check.yml) | Runs the checks on GitHub |

## The app

| File | What it is |
| --- | --- |
| [`lib/main.dart`](../../../lib/main.dart) | Starts the app. Nothing here waits for the network |
| [`lib/app.dart`](../../../lib/app.dart) | Hands out what is in `lib/data`, and shows the login or the home page |
| [`lib/theme.dart`](../../../lib/theme.dart) | The colors, light and dark, also those of the statuses |

What it knows and does, in `lib/data`:

| File | What it is |
| --- | --- |
| [`lib/data/session.dart`](../../../lib/data/session.dart) | Who is logged in, on which server, and the client that talks to it |
| [`lib/data/outbox.dart`](../../../lib/data/outbox.dart) | Sends new reports, and those that wait for a network |
| [`lib/data/local_store.dart`](../../../lib/data/local_store.dart) | Picks one of the next two |
| [`lib/data/local_store_sqlite.dart`](../../../lib/data/local_store_sqlite.dart) | What the app keeps on the phone: reports that wait, and those seen last |
| [`lib/data/local_store_none.dart`](../../../lib/data/local_store_none.dart) | The same for browsers, only in memory |
| [`lib/data/report_events.dart`](../../../lib/data/report_events.dart) | Tells the lists, the map and the numbers to load again |
| [`lib/data/notices.dart`](../../../lib/data/notices.dart) | Asks every minute what happened to the user's reports |
| [`lib/data/settings.dart`](../../../lib/data/settings.dart) | Light or dark, as chosen on this device |
| [`lib/data/device.dart`](../../../lib/data/device.dart) | The place, its address and the camera. Tests put another one here |
| [`lib/data/photo.dart`](../../../lib/data/photo.dart) | Makes a photo small and takes out where it was made |

The pages, in `lib/screens`:

| File | What it is |
| --- | --- |
| [`lib/screens/login_screen.dart`](../../../lib/screens/login_screen.dart) | Logs in, and leads to registering and to another server |
| [`lib/screens/register_screen.dart`](../../../lib/screens/register_screen.dart) | Makes an account |
| [`lib/screens/home_screen.dart`](../../../lib/screens/home_screen.dart) | The four tabs, and the bell with the notices |
| [`lib/screens/overview_tab.dart`](../../../lib/screens/overview_tab.dart) | The numbers and the trend |
| [`lib/screens/reports_tab.dart`](../../../lib/screens/reports_tab.dart) | The reports of everyone, to filter and sort |
| [`lib/screens/map_tab.dart`](../../../lib/screens/map_tab.dart) | Every report on a map |
| [`lib/screens/profile_tab.dart`](../../../lib/screens/profile_tab.dart) | The account, the settings and the user's own reports |
| [`lib/screens/report_screen.dart`](../../../lib/screens/report_screen.dart) | One report with its map, status, votes and comments |
| [`lib/screens/report_form_screen.dart`](../../../lib/screens/report_form_screen.dart) | Reports a problem |
| [`lib/screens/notices_screen.dart`](../../../lib/screens/notices_screen.dart) | What happened to the user's reports |
| [`lib/screens/edit_profile_screen.dart`](../../../lib/screens/edit_profile_screen.dart) | Changes the name and the picture |

What the pages are made of, in `lib/widgets`:

| File | What it is |
| --- | --- |
| [`lib/widgets/report_list.dart`](../../../lib/widgets/report_list.dart) | Reports, page after page, with those that wait on top |
| [`lib/widgets/report_card.dart`](../../../lib/widgets/report_card.dart) | A report in a list |
| [`lib/widgets/report_photo.dart`](../../../lib/widgets/report_photo.dart) | The photo of a report |
| [`lib/widgets/map_tiles.dart`](../../../lib/widgets/map_tiles.dart) | The pictures of the map from OpenStreetMap, and its name |
| [`lib/widgets/status_chip.dart`](../../../lib/widgets/status_chip.dart) | The name of a status in its color |
| [`lib/widgets/avatar.dart`](../../../lib/widgets/avatar.dart) | The picture of a person, or the first letter |
| [`lib/widgets/messages.dart`](../../../lib/widgets/messages.dart) | Short messages, errors in words, and times such as "5 min ago" |
| [`lib/widgets/problem.dart`](../../../lib/widgets/problem.dart) | What a page shows when it could not load, with a way to try again |

## The server

| File | What it is |
| --- | --- |
| [`server/bin/cityfix_server.dart`](../../../server/bin/cityfix_server.dart) | The command line: starts the server, gives roles and new passwords, makes backups |
| [`server/lib/cityfix_server.dart`](../../../server/lib/cityfix_server.dart) | What the command line and the tests use |
| [`server/lib/testing.dart`](../../../server/lib/testing.dart) | The real server in memory, for the tests of the app and the server |
| [`server/lib/src/api.dart`](../../../server/lib/src/api.dart) | Answers each request: who asks, what is in it, and who may do that |
| [`server/lib/src/accounts.dart`](../../../server/lib/src/accounts.dart) | The users, their passwords, and who is logged in |
| [`server/lib/src/reports.dart`](../../../server/lib/src/reports.dart) | Reports, votes, comments, notices and numbers |
| [`server/lib/src/photos.dart`](../../../server/lib/src/photos.dart) | Checks and keeps photos |
| [`server/lib/src/database.dart`](../../../server/lib/src/database.dart) | The tables, version by version, and how the file is opened |
| [`server/lib/src/limiter.dart`](../../../server/lib/src/limiter.dart) | How often something may be tried |
| [`server/lib/src/errors.dart`](../../../server/lib/src/errors.dart) | What the server refuses, in words for the user |

## What both use

| File | What it is |
| --- | --- |
| [`shared/lib/cityfix_shared.dart`](../../../shared/lib/cityfix_shared.dart) | The three together |
| [`shared/lib/src/models.dart`](../../../shared/lib/src/models.dart) | The data that goes over the network |
| [`shared/lib/src/limits.dart`](../../../shared/lib/src/limits.dart) | How long a text and how large a photo may be, and the checks for it |
| [`shared/lib/src/client.dart`](../../../shared/lib/src/client.dart) | Asks the server, and turns what goes wrong into two kinds of exceptions |

## Tests and tools

| File | What it is |
| --- | --- |
| [`test/support/harness.dart`](../../../test/support/harness.dart) | Runs the whole app with the real server in memory and a phone that does as told |
| [`test/start_test.dart`](../../../test/start_test.dart) | Starting, with and without a network |
| [`server/test/api_test.dart`](../../../server/test/api_test.dart) | The server through its client |
| [`tool/check.dart`](../../../tool/check.dart) | Checks everything, also on GitHub |
| [`tool/try_server.dart`](../../../tool/try_server.dart) | A part of it: uses a running server over the network |
| [`tool/icons.dart`](../../../tool/icons.dart) | Makes the icons of all platforms from the logo |
