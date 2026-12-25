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
  at: "2026-12-24T02:20:00+00:00"
verified: []
status: draft
---

# Code map

## Folders

| Path | What it is |
| --- | --- |
| [`lib/`](../../../lib/) | The Flutter app |
| [`server/`](../../../server/) | The server and its command line. [How to run it](../../../server/README.md), also with Docker: the `Dockerfile` makes the image, and `compose.yaml` puts HTTPS in front |
| [`shared/`](../../../shared/) | The data, the limits and the client, for both |
| [`test/`](../../../test/) | The tests of the app. The others are in `server/test` and `shared/test` |
| [`integration_test/`](../../../integration_test/) | The whole app on a real device, with a real server |
| [`tool/`](../../../tool/) | The checks, and what makes the icons and the files to download |
| [`docs/`](../../../docs/) | [The API](../../api.md), [the decisions](../../decisions.md) and this wiki |
| [`assets/images/`](../../../assets/images/) | The logo: `logo.png` for the icons, and its middle, `logo.webp`, in the app |
| `android/`, `ios/`, `macos/`, `web/`, `windows/`, `linux/` | What Flutter makes for each platform, with our names, texts, permissions and icons. The key for Android is in `android/key.properties`, not in git |
| [`.github/workflows/check.yml`](../../../.github/workflows/check.yml) | Runs the checks on GitHub |
| [`.github/workflows/builds.yml`](../../../.github/workflows/builds.yml) | Builds the app for every system, and tries it on an Android phone and with Docker |
| [`.github/workflows/release.yml`](../../../.github/workflows/release.yml) | Makes a release with files to download out of a tag |

## The app

| File | What it is |
| --- | --- |
| [`lib/main.dart`](../../../lib/main.dart) | Starts the app, in browsers for screen readers too. Nothing here waits for the network |
| [`lib/app.dart`](../../../lib/app.dart) | Hands out what is in `lib/data`, and opens the login, the home page, and what the address in a browser says |
| [`lib/theme.dart`](../../../lib/theme.dart) | The colors, light and dark, also those of the statuses |
| [`lib/texts/texts.dart`](../../../lib/texts/texts.dart) | All that the app says, and in which language |
| [`lib/texts/english.dart`](../../../lib/texts/english.dart), [`malay.dart`](../../../lib/texts/malay.dart) | The same in English and in Malay |

What it knows and does, in `lib/data`:

| File | What it is |
| --- | --- |
| [`lib/data/session.dart`](../../../lib/data/session.dart) | Who is logged in, on which server, and the client that talks to it. Kept on the device |
| [`lib/data/server_address.dart`](../../../lib/data/server_address.dart) | Which address of a server the user may type, and whether CityFix answers there |
| [`lib/data/outbox.dart`](../../../lib/data/outbox.dart) | Sends new reports, and those that wait for a network |
| [`lib/data/local_store.dart`](../../../lib/data/local_store.dart) | What the app keeps on the phone: reports that wait, and those seen last |
| [`lib/data/sqlite_store.dart`](../../../lib/data/sqlite_store.dart) | Keeps it in a SQLite file |
| [`lib/data/no_store.dart`](../../../lib/data/no_store.dart) | Keeps no report for later: for browsers, and for a device that can't be written to |
| [`lib/data/preferences.dart`](../../../lib/data/preferences.dart) | Opens the settings of the device, or new ones if they are broken |
| [`lib/data/notifier.dart`](../../../lib/data/notifier.dart) | A `ChangeNotifier` that an answer can reach after the app is closed |
| [`lib/data/report_events.dart`](../../../lib/data/report_events.dart) | Tells the lists, the map and the numbers that a report changed, and which one |
| [`lib/data/pager.dart`](../../../lib/data/pager.dart) | A long list that comes page after page |
| [`lib/data/notices.dart`](../../../lib/data/notices.dart) | Asks every minute what happened to what the user wrote, and for staff how much was reported to them |
| [`lib/data/settings.dart`](../../../lib/data/settings.dart) | What is kept about this device: light or dark, the language, where it was found last, and what the last photo was for |
| [`lib/data/device.dart`](../../../lib/data/device.dart) | The place, its address, the camera, and how to load a newer version. Tests put another one here |
| [`lib/data/reload.dart`](../../../lib/data/reload.dart), [`reload_in_browser.dart`](../../../lib/data/reload_in_browser.dart) | Loads the app again. Only browsers can |
| [`lib/data/photo.dart`](../../../lib/data/photo.dart) | Makes a photo small and upright, and takes out where it was made |

The pages, in `lib/screens`:

| File | What it is |
| --- | --- |
| [`lib/screens/addresses.dart`](../../../lib/screens/addresses.dart) | Which page an address leads to, and which ones need no login |
| [`lib/screens/login_screen.dart`](../../../lib/screens/login_screen.dart) | Logs in, and leads to registering, to the rules, to another server and to another language |
| [`lib/screens/register_screen.dart`](../../../lib/screens/register_screen.dart) | Makes an account |
| [`lib/screens/home_screen.dart`](../../../lib/screens/home_screen.dart) | The four tabs, and the bell with the notices |
| [`lib/screens/overview_tab.dart`](../../../lib/screens/overview_tab.dart) | The numbers and the trend |
| [`lib/screens/reports_tab.dart`](../../../lib/screens/reports_tab.dart) | The reports of everyone, to filter and sort |
| [`lib/screens/map_tab.dart`](../../../lib/screens/map_tab.dart) | The reports on a map, to filter |
| [`lib/screens/profile_tab.dart`](../../../lib/screens/profile_tab.dart) | The account, the settings and the user's own reports |
| [`lib/screens/report_screen.dart`](../../../lib/screens/report_screen.dart) | One report with its map, status, what happened to it, votes and comments |
| [`lib/screens/report_form_screen.dart`](../../../lib/screens/report_form_screen.dart) | Reports a problem |
| [`lib/screens/notices_screen.dart`](../../../lib/screens/notices_screen.dart) | What happened to what the user wrote |
| [`lib/screens/flagged_screen.dart`](../../../lib/screens/flagged_screen.dart) | For staff: what people have reported to them, to open, delete or leave |
| [`lib/screens/person_screen.dart`](../../../lib/screens/person_screen.dart) | For admins: who somebody is, and a way to suspend them or let them back in |
| [`lib/screens/suspended_screen.dart`](../../../lib/screens/suspended_screen.dart) | For admins: everyone who is suspended |
| [`lib/screens/edit_profile_screen.dart`](../../../lib/screens/edit_profile_screen.dart) | Changes the name and the picture, and leads to the password |
| [`lib/screens/password_screen.dart`](../../../lib/screens/password_screen.dart) | Changes the password |
| [`lib/screens/blocked_screen.dart`](../../../lib/screens/blocked_screen.dart) | The people whom the user has blocked |
| [`lib/screens/delete_account_screen.dart`](../../../lib/screens/delete_account_screen.dart) | Deletes the account, with what waits on the phone |
| [`lib/screens/rules_screen.dart`](../../../lib/screens/rules_screen.dart) | The rules, what CityFix keeps about people, and whom to ask. It needs no login |

What the pages are made of, in `lib/widgets`:

| File | What it is |
| --- | --- |
| [`lib/widgets/report_list.dart`](../../../lib/widgets/report_list.dart) | Reports, page after page, with those that wait on top |
| [`lib/widgets/report_card.dart`](../../../lib/widgets/report_card.dart) | A report in a list |
| [`lib/widgets/waiting_card.dart`](../../../lib/widgets/waiting_card.dart) | A report that is only on this phone: it waits, or the server refused it |
| [`lib/widgets/report_photo.dart`](../../../lib/widgets/report_photo.dart) | The photo of a report, and all of it on a page of its own |
| [`lib/widgets/vote_button.dart`](../../../lib/widgets/vote_button.dart) | Votes, or takes the vote back. For one's own report, it only shows the number |
| [`lib/widgets/comments.dart`](../../../lib/widgets/comments.dart) | The comments on a report, and the field for a new one |
| [`lib/widgets/more_menu.dart`](../../../lib/widgets/more_menu.dart) | What one can do about a report or a comment of somebody else, and what blocking does |
| [`lib/widgets/flag_dialog.dart`](../../../lib/widgets/flag_dialog.dart) | Asks what is wrong with it, and tells the staff |
| [`lib/widgets/ask_why.dart`](../../../lib/widgets/ask_why.dart) | Asks staff for a reason or a note, and keeps it until the server has it |
| [`lib/widgets/person_link.dart`](../../../lib/widgets/person_link.dart) | A name or a picture that leads admins to the page about that person |
| [`lib/widgets/staff_lines.dart`](../../../lib/widgets/staff_lines.dart) | What only staff find in their profile |
| [`lib/widgets/long_text_field.dart`](../../../lib/widgets/long_text_field.dart) | A text of more than a line, with a count near the end |
| [`lib/widgets/place.dart`](../../../lib/widgets/place.dart) | How a place is written, its pin, and a small map that opens a large one |
| [`lib/widgets/place_picker.dart`](../../../lib/widgets/place_picker.dart) | A map to put a pin on |
| [`lib/widgets/map_tiles.dart`](../../../lib/widgets/map_tiles.dart) | The pictures of the map from OpenStreetMap, its name, and the area that it starts with |
| [`lib/widgets/pin_groups.dart`](../../../lib/widgets/pin_groups.dart) | Puts pins together that are too close |
| [`lib/widgets/pin_card.dart`](../../../lib/widgets/pin_card.dart) | The reports at a place on the map, one at a time |
| [`lib/widgets/status_chip.dart`](../../../lib/widgets/status_chip.dart) | The name of a status in its color |
| [`lib/widgets/status_mark.dart`](../../../lib/widgets/status_mark.dart) | A round sign for a status |
| [`lib/widgets/status_history.dart`](../../../lib/widgets/status_history.dart) | What happened to the status of a report, and what staff said about it |
| [`lib/widgets/trend_chart.dart`](../../../lib/widgets/trend_chart.dart) | How many reports there were on each day or in each month |
| [`lib/widgets/avatar.dart`](../../../lib/widgets/avatar.dart) | The picture of a person, or the first letter |
| [`lib/widgets/photo_field.dart`](../../../lib/widgets/photo_field.dart) | A photo in a form, to choose, take or remove: of a problem, or of the user |
| [`lib/widgets/forms.dart`](../../../lib/widgets/forms.dart) | What every form does: checks, sends once, shows what is wrong |
| [`lib/widgets/password_field.dart`](../../../lib/widgets/password_field.dart) | A password that can be shown, and a new one, typed twice |
| [`lib/widgets/server_line.dart`](../../../lib/widgets/server_line.dart) | Which server the app talks to, and a way to another one |
| [`lib/widgets/messages.dart`](../../../lib/widgets/messages.dart) | Short messages, errors in words, and times such as "5 min ago" |
| [`lib/widgets/problem.dart`](../../../lib/widgets/problem.dart) | What a page shows when it could not load, with a way to try again or to a newer version |
| [`lib/widgets/refresh_button.dart`](../../../lib/widgets/refresh_button.dart) | Loads a page again, on a wide screen |
| [`lib/widgets/pager_end.dart`](../../../lib/widgets/pager_end.dart) | The end of a list that loads the next page |
| [`lib/widgets/pager_page.dart`](../../../lib/widgets/pager_page.dart) | A page with nothing but such a list |
| [`lib/widgets/content_width.dart`](../../../lib/widgets/content_width.dart) | How wide text and cards may be on a large screen |

## The server

| File | What it is |
| --- | --- |
| [`server/bin/cityfix_server.dart`](../../../server/bin/cityfix_server.dart) | The command line: starts the server, gives roles and new passwords, removes accounts, makes backups |
| [`server/lib/cityfix_server.dart`](../../../server/lib/cityfix_server.dart) | What the command line and the tests use |
| [`server/lib/testing.dart`](../../../server/lib/testing.dart) | The real server in memory, for the tests of the app and the server |
| [`server/lib/src/api.dart`](../../../server/lib/src/api.dart) | Answers each request: who asks, what is in it, and who may do that |
| [`server/lib/src/serve.dart`](../../../server/lib/src/serve.dart) | Listens to the network, and drops who only connects |
| [`server/lib/src/web.dart`](../../../server/lib/src/web.dart) | Hands out the app for browsers, packed |
| [`server/lib/src/accounts.dart`](../../../server/lib/src/accounts.dart) | The users, their passwords, and who is logged in |
| [`server/lib/src/reports.dart`](../../../server/lib/src/reports.dart) | Reports, votes, comments, notices and numbers |
| [`server/lib/src/moderation.dart`](../../../server/lib/src/moderation.dart) | Flags, blocks and suspended people |
| [`server/lib/src/photos.dart`](../../../server/lib/src/photos.dart) | Checks and keeps photos |
| [`server/lib/src/database.dart`](../../../server/lib/src/database.dart) | The tables, version by version, and how the file is opened |
| [`server/lib/src/backups.dart`](../../../server/lib/src/backups.dart) | Copies the database while the server runs, also by itself each day |
| [`server/lib/src/limiter.dart`](../../../server/lib/src/limiter.dart) | How often something may be tried |
| [`server/lib/src/errors.dart`](../../../server/lib/src/errors.dart) | What the server refuses, in words for the user |
| [`server/lib/src/sample.dart`](../../../server/lib/src/sample.dart) | Made-up people and reports, to try CityFix out |

## What both use

| File | What it is |
| --- | --- |
| [`shared/lib/cityfix_shared.dart`](../../../shared/lib/cityfix_shared.dart) | All of them together |
| [`shared/lib/src/models.dart`](../../../shared/lib/src/models.dart) | The data that goes over the network |
| [`shared/lib/src/limits.dart`](../../../shared/lib/src/limits.dart) | How long a text and how large a photo may be, and the checks for it |
| [`shared/lib/src/client.dart`](../../../shared/lib/src/client.dart) | Asks the server, and turns what goes wrong into three kinds of exceptions |
| [`shared/lib/src/texts/texts.dart`](../../../shared/lib/src/texts/texts.dart) | What the server says to people, and in which language |
| [`shared/lib/src/texts/english.dart`](../../../shared/lib/src/texts/english.dart), [`malay.dart`](../../../shared/lib/src/texts/malay.dart) | The same in English and in Malay |

## Tests

Of the app, against the real server in memory:

| File | What it tests |
| --- | --- |
| [`test/start_test.dart`](../../../test/start_test.dart) | Starting, with and without a network, and the end of a session |
| [`test/account_test.dart`](../../../test/account_test.dart) | Login, registering, the profile, the password and another server |
| [`test/home_test.dart`](../../../test/home_test.dart) | The tabs, and how often they ask the server |
| [`test/addresses_test.dart`](../../../test/addresses_test.dart) | The addresses in a browser, for whom they open what, and the link to a report |
| [`test/overview_test.dart`](../../../test/overview_test.dart) | The numbers and the trend |
| [`test/reports_test.dart`](../../../test/reports_test.dart) | The lists and one report |
| [`test/comments_test.dart`](../../../test/comments_test.dart) | Comments |
| [`test/report_form_test.dart`](../../../test/report_form_test.dart) | The form for a new report, and its place |
| [`test/map_test.dart`](../../../test/map_test.dart) | The map, its pins and its filter, and where it starts |
| [`test/notices_test.dart`](../../../test/notices_test.dart) | The page with the notices |
| [`test/people_test.dart`](../../../test/people_test.dart) | Reporting to the staff, blocking, and the mark of staff |
| [`test/delete_account_test.dart`](../../../test/delete_account_test.dart) | Deleting the account, and what waits then or while somebody is suspended |
| [`test/rules_test.dart`](../../../test/rules_test.dart) | The page with the rules, from everywhere and without a network |
| [`test/staff_test.dart`](../../../test/staff_test.dart) | What only staff can do: notes and reasons, what was reported to them, and people |
| [`test/messages_test.dart`](../../../test/messages_test.dart) | Messages, times, problems and pictures of people |
| [`test/newer_server_test.dart`](../../../test/newer_server_test.dart) | A server with a status that the app does not know, and one that does not know what the app asks |
| [`test/theme_test.dart`](../../../test/theme_test.dart) | Whether the colors can be read and told apart |
| [`test/texts_test.dart`](../../../test/texts_test.dart) | No text outside of `lib/texts`, every page in Malay, and the choice of the language |
| [`test/settings_test.dart`](../../../test/settings_test.dart) | What is kept about this device, also if it is broken |
| [`test/harness_test.dart`](../../../test/harness_test.dart) | The harness itself |
| [`test/data/device_test.dart`](../../../test/data/device_test.dart) | The place and its address, with a phone that fails in every way |
| [`test/data/local_store_test.dart`](../../../test/data/local_store_test.dart) | The file on the phone, also if it is broken or newer |
| [`test/data/notices_test.dart`](../../../test/data/notices_test.dart) | When the server is asked for notices |
| [`test/data/outbox_test.dart`](../../../test/data/outbox_test.dart) | Reports that wait |
| [`test/data/photo_test.dart`](../../../test/data/photo_test.dart) | How photos are made smaller |
| [`test/data/session_test.dart`](../../../test/data/session_test.dart) | Who is logged in, also if answers come late |

On a real device, with a server that runs: [`integration_test/app_test.dart`](../../../integration_test/app_test.dart).

What they use, in `test/support`:

| File | What it is |
| --- | --- |
| [`test/support/harness.dart`](../../../test/support/harness.dart) | Runs the whole app with the real server and a phone that does as told |
| [`test/support/real_things.dart`](../../../test/support/real_things.dart) | The real fonts, and photos that can be seen |
| [`test/support/sizes.dart`](../../../test/support/sizes.dart) | Runs a test on every screen that the app has to work on |
| [`test/support/contrast.dart`](../../../test/support/contrast.dart) | Measures whether a text can be read on what is behind it |
| [`test/support/reports.dart`](../../../test/support/reports.dart) | Reports and screens for the tests of the lists |
| [`test/support/rows.dart`](../../../test/support/rows.dart) | Puts old reports straight into the database |
| [`test/support/network.dart`](../../../test/support/network.dart) | A network where requests get stuck |
| [`test/support/slow_server.dart`](../../../test/support/slow_server.dart) | A server whose answers wait until the test lets them through |
| [`test/support/unsteady_server.dart`](../../../test/support/unsteady_server.dart) | A server that says no, and whose answers come late or get lost |

Of the server and of what both use:

| File | What it tests |
| --- | --- |
| [`server/test/accounts_test.dart`](../../../server/test/accounts_test.dart) | Registering, logging in, tokens and passwords |
| [`server/test/reports_test.dart`](../../../server/test/reports_test.dart) | Reports, votes, statuses and photos |
| [`server/test/comments_and_notices_test.dart`](../../../server/test/comments_and_notices_test.dart) | Comments and notices |
| [`server/test/stats_and_pins_test.dart`](../../../server/test/stats_and_pins_test.dart) | The numbers, and the pins of the map |
| [`server/test/moderation_test.dart`](../../../server/test/moderation_test.dart) | Flags, blocks and suspending |
| [`server/test/apps_test.dart`](../../../server/test/apps_test.dart) | Apps of any age and language, what the server says about itself, and its area |
| [`server/test/limits_test.dart`](../../../server/test/limits_test.dart) | What is too large, too long, wrong or too often |
| [`server/test/database_test.dart`](../../../server/test/database_test.dart) | The file, its versions, the counts and the indexes |
| [`server/test/network_test.dart`](../../../server/test/network_test.dart) | The server on a real port, with callers that misbehave |
| [`server/test/backups_test.dart`](../../../server/test/backups_test.dart) | The backups that the server makes by itself, and which files it removes |
| [`server/test/command_line_test.dart`](../../../server/test/command_line_test.dart) | The program as people start it |
| [`server/test/support.dart`](../../../server/test/support.dart) | What these tests use |
| [`shared/test/client_test.dart`](../../../shared/test/client_test.dart) | What the client asks, and what it makes of the answers |
| [`shared/test/limits_test.dart`](../../../shared/test/limits_test.dart) | The checks that the app and the server do |
| [`shared/test/models_test.dart`](../../../shared/test/models_test.dart) | The data, there and back |
| [`shared/test/texts_test.dart`](../../../shared/test/texts_test.dart) | Which language somebody gets |

## Tools

| File | What it is |
| --- | --- |
| [`tool/check.dart`](../../../tool/check.dart) | Checks everything, also on GitHub |
| [`tool/try_server.dart`](../../../tool/try_server.dart) | A part of it: uses a running server over the network |
| [`tool/phone.dart`](../../../tool/phone.dart) | Tries the app on an Android emulator, also when Android closes it before a report was sent |
| [`tool/package.dart`](../../../tool/package.dart) | Builds the app and the server for a system, and packs them to download |
| [`tool/get_flutter.sh`](../../../tool/get_flutter.sh) | Gets the Flutter that all of this is built with |
| [`tool/icons.dart`](../../../tool/icons.dart) | Makes the icons of all platforms from the logo |
