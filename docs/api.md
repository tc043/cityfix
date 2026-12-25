# What the app and the server say to each other

JSON over HTTP. `shared/lib/src/client.dart` asks, `server/lib/src/api.dart` answers, and
`shared/lib/src/models.dart` holds what goes over. Change all of them and this page together.

## Rules for all of it

- Everything but `register`, `login`, `accounts`, `health`, `about` and the photos needs `Authorization: Bearer TOKEN`.
- An error is `{"error": WORDS, "field": NAME}`. The words are for the user, in the language that
  `Accept-Language` wants if the server has it (`shared/lib/src/texts/`). `field` is there if one field of a form
  is wrong. What no app ever sends is refused in English.

  | Status | Means |
  | --- | --- |
  | 400 | Something in the request is wrong |
  | 401 | The token is not valid any more: log in again |
  | 403 | This user can't do that, or the password is wrong at the login, or the account is suspended |
  | 404 | It is not there, or this user may not see it |
  | 409 | It is taken: the email, or the ID of the report |
  | 413 | Too large |
  | 426 | The app is too old: update it |
  | 429 | Too many tries: wait |
  | 503 | Very busy, or too much at the same moment from one user or address: try again in a minute |

- Times are ISO 8601 in UTC. Photos are sent as base64 and come back as a path, such as `/photos/ID`.
- A list gives `next` if there is more. Send it as `after` to get the next page.
- Whoever changes something gets the whole new state of it back.
- An answer of 4 KB or more is packed with gzip for whoever sends `Accept-Encoding: gzip`, as browsers and Dart do.
- An answer is always a JSON object, `{}` if there is nothing to say. Anything else is not from CityFix, and
  the client treats it like no network.

## Apps and servers of different ages

People update an app late or never, so an app and a server that don't fit have to say so. Both send their
number, `apiVersion` in `shared/lib/src/client.dart`, as the header `cityfix-api`.

- **Something more** needs no new number: another field, request or kind of notice, or a new status. An app
  shows a status that it does not know as "Other", and so on: `parse` in `shared/lib/src/models.dart`.
- **Something that an older app can't live with** gets the next number. The server says 426 to an app below
  `oldestApi` in `server/lib/src/api.dart`, but for `health`: that is not for apps. An app that can't read an
  answer that has the header says which of the two is too old. An app without the header is from before there
  was one, and counts as 0. It gets its notices in the way that it knows. A server without the header is too
  old for the app if it does not know a request, or if the app can't read its answer to somebody who is logged in.
- The server is updated first, and then the app.

## How much and how often

How long a text may be is in `shared/lib/src/limits.dart`, in characters as people count them. A photo is a
JPEG, PNG or WebP of at most 5 MB, and at most 4096 pixels on its longer side. An email address has no
characters that can't be seen.

| What | At most |
| --- | --- |
| Wrong passwords at the login, for one account from one address | 10 in 15 minutes |
| Wrong passwords at the login, from one address | 100 in 15 minutes |
| Wrong passwords when changing it or removing the account, for one user | 10 in 15 minutes |
| New accounts from one address | 30 in 15 minutes |
| New accounts from one address, in a day | 100 |
| Reports, comments, avatars and flags of one user | 200, 500, 50 and 50 in a day |
| New votes for one report from one address | 5 in a day. One that is taken back does not count |
| Logins, new accounts, removed ones and changes of a password at the same moment, from one address | 4 |
| Photos that one user sends at the same moment | 4 of the largest size |
| Devices on which a user is logged in | 20. One more logs out the one that was not used for longest |
| Days that a user stays logged in without using the app | 90 |

New accounts, reports, comments, avatars and flags count also when they are refused, and votes only when they
are not. All counts of 15 minutes start again together, and so do those of a day. So twice as many can come
around that moment. They also start again with the server.

## Accounts

| Request | Body | Answer |
| --- | --- | --- |
| `POST /api/register` | `name`, `email`, `password` | `token`, `account` |
| `POST /api/login` | `email`, `password` | `token`, `account` |
| `POST /api/logout` | | |
| `GET /api/me` | | account |
| `PATCH /api/me` | `name` | account |
| `PUT /api/me/avatar` | `photo` | account |
| `DELETE /api/me/avatar` | | account |
| `DELETE /api/me` | `password` | Removes the user with all that they wrote: reports, photos, comments, votes |
| `POST /api/me/password` | `current`, `password` | Logs out the user's other devices |
| `GET /api/accounts/ID` | | `exists`: whether there is such a user. An app asks when it got no answer to `DELETE /api/me`, and then a 401: that alone does not say that the account is gone |

Nobody can change a role here: only the command line of the server does.

A person is `id`, `name`, `avatar` and `isStaff`.

## Reports

A report is `pending`, `in_progress`, `resolved` or `rejected`. Only who reported it and the staff
(moderators and admins) see a rejected one. Nobody sees the reports and comments of people they have blocked
in lists, on the map, in the numbers of comments, or in notices.

| Request | Answer |
| --- | --- |
| `GET /api/reports?status=&sort=newest\|votes&mine=1&after=` | `reports`, `next`. Without `status`, the rejected ones are left out, unless they are asked for with `mine` |
| `GET /api/pins?south=&west=&north=&east=&status=` | `pins` for the map: the newest 1000 in this area. `status` can be several, as in `pending,in_progress`. Without it, all but the rejected ones, which nobody gets here |
| `GET /api/reports/ID` | report, with `changes`: what happened to its status, oldest first, as `status`, `note`, `at`, and for staff `by`. Every answer with one report has them, and no list does |
| `PUT /api/reports/ID` with `description`, `latitude`, `longitude`, `address`, `waited`, `photo` | report. The app makes up the ID, so sending it twice adds it once. After a `DELETE`, it is added again |
| `DELETE /api/reports/ID` with `reason` | Its author and staff can do this. Staff have to say a reason if it is not their own |
| `PUT /api/reports/ID/status` with `status`, `note` | report. Only for staff. `rejected` needs a note |
| `PUT` or `DELETE /api/reports/ID/vote` | report. A user has one vote, but not for their own report, and only from one day after they registered |
| `GET /api/reports/ID/comments?after=` | `comments`, `next`, newest first |
| `POST /api/reports/ID/comments` with `text` | comment. The same text once more within 10 minutes, with none in between, gives the first one again |
| `DELETE /api/comments/ID` with `reason` | As for a report |

The pages of a list fit together while others report. Only by votes, a report that gets or loses one
meanwhile can come twice or not at all.

A report may have waited on a phone without a network: `waited` says for how many milliseconds. It is not
a time, because the clock of a phone can be wrong. After more than 30 days, a report counts from when it
arrives.

If the server has an area (`serve --area`), a report has to be in it.

## Keeping order

| Request | Answer |
| --- | --- |
| `POST /api/flags` with `report`, `comment`, `reason`, `note` | Tells the staff about a report, or about a comment on it. The reasons are `spam`, `offensive`, `private`, `wrong` and `other`; `other` needs a note. Once more from the same user replaces the first one |
| `GET /api/flags?after=` | For staff: `flagged`, `next`, the newest first. Each is a `report`, a `comment` or null, how many people gave which of the `reasons`, their `notes`, and `at` |
| `DELETE /api/flags` with `report`, `comment` | For staff: nothing is wrong with it. Removing what was flagged does the same |
| `GET /api/blocks` | `people` that the user has blocked |
| `PUT` or `DELETE /api/blocks/USER` | Staff can't block, and nobody can block staff |
| `GET /api/people` | For admins: `people` who are suspended, the last one first |
| `GET /api/people/USER` | For admins: `account` as they see it themselves, `reports` and `comments` as numbers, and why they are `suspended`, or null |
| `PUT /api/people/USER/suspended` with `reason`, `removeAll` | For admins: the same person. They are logged out everywhere and can't log in, and are told the reason. Their votes and flags go, and with `removeAll` also their reports and comments. Staff can't be suspended |
| `DELETE /api/people/USER/suspended` | For admins: they can log in again |

## Notices

The author of a report gets one when somebody else changes its status (`kind` is `status`) or comments on it
(`comment`), or when staff remove it (`reportRemoved`), and the author of a comment when staff remove that
(`commentRemoved`). `text` is the description of the report, or the comment. `note` is what staff said.
`reportId` is null if there is nothing to open any more. When a report goes, so do the notices about it, but not
those of comments that were removed from it.

| Request | Answer |
| --- | --- |
| `GET /api/notices` | `notices`, the newest 50, and how many are `unread`. For staff also `flagged`: how many reports and comments people have flagged |
| `POST /api/notices/read` with `upTo`, the ID of a notice | Marks it and all before it as read |

## The rest

| Request | Answer |
| --- | --- |
| `GET /api/stats?days=&offset=` | `byStatus`; `reportedLastDay` and `resolvedLastDay` (24 hours); `days` with the reports of each. `offset` is the user's time zone in minutes from UTC and says when a day starts |
| `GET /api/health` | `ok`, for whoever watches the server |
| `GET /api/about` | `contact`, how to reach whoever runs the server, and `area` with `south`, `west`, `north`, `east`. Either can be null |
| `GET /photos/ID` | The photo. Its name can't be guessed, and it never changes |
