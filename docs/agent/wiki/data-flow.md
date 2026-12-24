---
type: flow
title: How a report travels
sources:
  - resource: ../../../lib/data/
  - resource: ../../../server/lib/src/
  - resource: ../../../shared/lib/src/client.dart
generated:
  by: "claude-code"
  at: "2026-12-23T17:12:00+00:00"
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
3. **The outbox** ([`outbox.dart`](../../../lib/data/outbox.dart)) sends it with
   [`CityFixClient`](../../../shared/lib/src/client.dart): `PUT /api/reports/ID`, the photo as base64.
4. **The server** looks up who it is by the token ([`accounts.dart`](../../../server/lib/src/accounts.dart)),
   checks everything again and saves the report and the photo in one step
   ([`reports.dart`](../../../server/lib/src/reports.dart), [`photos.dart`](../../../server/lib/src/photos.dart)).
   A report with an ID that is there already is not added again.
5. **The answer** is the report as it is now. The outbox tells
   [`ReportEvents`](../../../lib/data/report_events.dart), and the lists, the map and the numbers load again.

## Without a network

- `CityFixClient` ends every call in time, with an `OfflineException` if nobody answered. The outbox then puts
  the report into [`LocalStore`](../../../lib/data/local_store_sqlite.dart), a SQLite file on the phone, by
  user. It tries again every minute while the app is open, and when the app starts or the user logs in.
- The ID and the time are those of the first try. So a report whose answer got lost is not there twice, and it
  counts from when it was made, up to 30 days back.
- If the server refuses a report, the user is told, and it is not kept to be sent.
- The app opens with the account that [`Session`](../../../lib/data/session.dart) keeps, and shows the reports
  that the list showed last.
- Votes, comments and a new status are not kept for later: they need a network.
- In a browser there is no such file ([`local_store_none.dart`](../../../lib/data/local_store_none.dart)): what
  waits is gone when the page is closed.

## Back to the phone

- A list asks for page after page, and `next` says where the last one ended. The map asks for what is in view.
- When somebody else gives the report a new status or comments on it, the server writes a notice for its author
  in the same step. [`Notices`](../../../lib/data/notices.dart) asks for them every minute while the app is open.
- The numbers of votes and comments are kept with the report by triggers in
  [`database.dart`](../../../server/lib/src/database.dart), and a photo goes with its report in the same way.
- A photo has a path of its own, `/photos/ID`, that never changes, so it can be kept by whoever loads it.
