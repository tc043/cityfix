---
type: flow
title: How a report travels
sources:
  - resource: ../../../lib/data/
  - resource: ../../../server/lib/src/
  - resource: ../../../shared/lib/src/client.dart
generated:
  by: "claude-code"
  at: "2026-12-24T04:10:00+00:00"
verified: []
status: draft
---

# How a report travels

## From the phone to the database

1. **The form** ([`report_form_screen.dart`](../../../lib/screens/report_form_screen.dart)) asks
   [`Device`](../../../lib/data/device.dart) for a photo, the place and its address.
   [`shrinkPhoto`](../../../lib/data/photo.dart) makes the photo small and takes out what the camera wrote
   into it.
2. **The report** is a `NewReport` ([`models.dart`](../../../shared/lib/src/models.dart)). `Outbox.newId` makes
   its ID on the phone ([D-4](../../decisions.md#d-4-the-phone-makes-up-the-id-of-a-report)).
3. **The outbox** ([`outbox.dart`](../../../lib/data/outbox.dart)) first puts it into
   [`LocalStore`](../../../lib/data/local_store.dart), a SQLite file on the phone, in case the app is closed
   meanwhile. Then it sends it with [`CityFixClient`](../../../shared/lib/src/client.dart):
   `PUT /api/reports/ID`, the photo as base64.
4. **The server** looks up who it is by the token ([`accounts.dart`](../../../server/lib/src/accounts.dart)),
   checks everything again and saves the report and the photo in one step
   ([`reports.dart`](../../../server/lib/src/reports.dart), [`photos.dart`](../../../server/lib/src/photos.dart)).
   A report with an ID that is there already is not added again.
5. **The answer** is the report as it is now. The outbox takes it out of the phone's file and tells
   [`ReportEvents`](../../../lib/data/report_events.dart), and the lists, the map and the numbers load again.

## Without a network

- `CityFixClient` ends every call in time, with an `OfflineException` if nobody answered. The report then
  stays in the phone's file, as it does when the server is in trouble or the app is too old for it, and is on
  top of the user's own reports. The outbox tries again every minute, when the app starts or comes back to the
  front, and after a login.
- The ID is that of the first try, so a report whose answer got lost is not there twice. The app says how long
  it waited, and not at what time it was made: the clock of a phone can be wrong. So it counts from when it was
  made, up to 30 days back.
- The user can remove a report that waits. If it is there already, because only the answer got lost, the app
  removes it on the server too.
- A report waits for the user who wrote it and the server it was meant for. While somebody else is logged in,
  nobody sees or sends it.
- When the user deletes the account, what waits goes too, or whoever registers with that email later would send
  it. When the user is suspended, it stays on the phone, and is sent once they can log in again.
- If the server refuses a new report, the form says why, and nothing is kept. If it refuses one that waited,
  the report stays on the phone with the reason, until the user removes it.
- The app opens with the account that [`Session`](../../../lib/data/session.dart) keeps, and shows the first
  page of the reports that the list showed last.
- Votes, comments and a new status are not kept for later: they need a network.
- In a browser there is no such file ([`no_store.dart`](../../../lib/data/no_store.dart)). Without a network,
  the form says so and keeps what is in it.

## Back to the phone

- A list asks for page after page, and `next` says where the last one ended. The map asks for the chosen
  statuses in view.
- When somebody else gives the report a new status, comments on it or removes it, the server writes a notice for
  its author in the same step. [`Notices`](../../../lib/data/notices.dart) asks for them every minute while the
  app is open. With news, or when the network is back, it tells `ReportEvents`, and the lists load again.
- After a vote or a new status, the server answers with the report as it is now, and the app counts a new
  comment itself. `ReportEvents` hands that to the lists, so that they need not ask.
- When the server ends the session, the login opens above the pages
  ([`app.dart`](../../../lib/app.dart)). If the same user comes back, everything is as it was, also a
  half-written report.
- The numbers of votes and comments are kept with the report by triggers in
  [`database.dart`](../../../server/lib/src/database.dart), and a photo goes with its report in the same way.
- A photo has a path of its own, `/photos/ID`, that never changes, so it can be kept by whoever loads it.
