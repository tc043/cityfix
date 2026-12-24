# What the app and the server say to each other

JSON over HTTP. `shared/lib/src/client.dart` asks, `server/lib/src/api.dart` answers, and
`shared/lib/src/models.dart` holds what goes over. Change all of them and this page together.

## Rules for all of it

- Everything but `register`, `login`, `health` and the photos needs `Authorization: Bearer TOKEN`.
- An error is `{"error": WORDS, "field": NAME}`. The words are for the user. `field` is there if one
  field of a form is wrong.

  | Status | Means |
  | --- | --- |
  | 400 | Something in the request is wrong |
  | 401 | The token is not valid any more: log in again |
  | 403 | This user can't do that, or the password is wrong at the login |
  | 404 | It is not there, or this user may not see it |
  | 409 | It is taken: the email, or the ID of the report |
  | 413 | Too large |
  | 429 | Too many tries: wait |
  | 503 | Very busy, or too much at the same moment from one user or address: try again in a minute |

- Times are ISO 8601 in UTC. Photos are sent as base64 and come back as a path, such as `/photos/ID`.
- A list gives `next` if there is more. Send it as `after` to get the next page.
- Whoever changes something gets the whole new state of it back.
- An answer is always a JSON object, `{}` if there is nothing to say. Anything else is not from CityFix, and
  the client treats it like no network.

## How much and how often

How long a text may be is in `shared/lib/src/limits.dart`, in characters as people count them. A photo is a
JPEG, PNG or WebP of at most 5 MB, and at most 4096 pixels on its longer side. An email address has no
characters that can't be seen.

| What | At most |
| --- | --- |
| Wrong passwords at the login, for one account from one address | 10 in 15 minutes |
| Wrong passwords at the login, from one address | 100 in 15 minutes |
| Wrong passwords when changing it, for one user | 10 in 15 minutes |
| New accounts from one address | 30 in 15 minutes |
| Reports, comments and avatars of one user | 200, 500 and 50 in a day |
| Logins, new accounts and changes of a password at the same moment, from one address | 4 |
| Photos that one user sends at the same moment | 4 of the largest size |
| Devices on which a user is logged in | 20. One more logs out the one that was not used for longest |
| Days that a user stays logged in without using the app | 90 |

New accounts, reports, comments and avatars count also when they are refused. All counts of 15 minutes start
again together, and so do those of a day. So twice as many can come around that moment. They also start again
with the server.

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
| `POST /api/me/password` | `current`, `password` | Logs out the user's other devices |

Nobody can change a role here: only the command line of the server does.

## Reports

A report is `pending`, `in_progress`, `resolved` or `rejected`. Only who reported it and the staff
(moderators and admins) see a rejected one.

| Request | Answer |
| --- | --- |
| `GET /api/reports?status=&sort=newest\|votes&mine=1&after=` | `reports`, `next`. Without `status`, the rejected ones are left out, unless they are asked for with `mine` |
| `GET /api/pins?south=&west=&north=&east=` | `pins` for the map: the newest 1000 in this area, without the rejected ones |
| `GET /api/reports/ID` | report |
| `PUT /api/reports/ID` with `description`, `latitude`, `longitude`, `address`, `waited`, `photo` | report. The app makes up the ID, so sending it twice adds it once. After a `DELETE`, it is added again |
| `DELETE /api/reports/ID` | Its author and staff can do this |
| `PUT /api/reports/ID/status` with `status` | report. Only for staff |
| `PUT` or `DELETE /api/reports/ID/vote` | report. A user has one vote |
| `GET /api/reports/ID/comments?after=` | `comments`, `next`, newest first |
| `POST /api/reports/ID/comments` with `text` | comment. The same text once more within 10 minutes, with none in between, gives the first one again |
| `DELETE /api/comments/ID` | Its author and staff can do this |

The pages of a list fit together while others report. Only by votes, a report that gets or loses one
meanwhile can come twice or not at all.

A report may have waited on a phone without a network: `waited` says for how many milliseconds. It is not
a time, because the clock of a phone can be wrong. After more than 30 days, a report counts from when it
arrives.

## Notices

The author of a report gets one when somebody else changes its status or comments on it.

| Request | Answer |
| --- | --- |
| `GET /api/notices` | `notices`, the newest 50, and how many are `unread` |
| `POST /api/notices/read` with `upTo`, the ID of a notice | Marks it and all before it as read |

## The rest

| Request | Answer |
| --- | --- |
| `GET /api/stats?days=&offset=` | `byStatus`; `reportedLastDay` and `resolvedLastDay` (24 hours); `days` with the reports of each. `offset` is the user's time zone in minutes from UTC and says when a day starts |
| `GET /api/health` | `ok`, for whoever watches the server |
| `GET /photos/ID` | The photo. Its name can't be guessed, and it never changes |
