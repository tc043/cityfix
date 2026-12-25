# Decisions

Why CityFix is built the way it is. An entry is a choice that someone could reasonably undo, with what it
costs. New ones go at the end. An entry that is replaced is deleted, and its number is not used again.

## D-1. A server of our own, with SQLite

Before version 2, the app kept everything in Firebase. Now a small server keeps everything in one SQLite file,
and the reports depend on nobody else's service, account or price.

- **Not SQLite on the phone alone:** reports are for others to see, so there has to be a place that all
  phones reach. The phone has a SQLite file too, for what waits to be sent and what was seen last.
- **Not another service such as Supabase:** the rules would again be in a console that is not in git, and
  could not be tested here. The app's tests run the real server in memory.
- **Not PostgreSQL:** it is one more program to run. SQLite does for a city, and a backup is one file.

It costs: somebody has to run the server and make backups. It is one program on one computer, so it can't be
spread over several.

## D-2. The server decides, and only its command line gives roles

The app shows what a user may do, but the server checks each request. Nobody can make themselves or others an
admin over the network. The first admin is made like any other, by whoever has the server.

It costs: an admin can't make moderators in the app, nor remove somebody's account. They can suspend it
([D-21](#d-21-moderators-look-after-posts-and-admins-also-after-people)).

## D-3. The server is in Dart

The app and the server share the data, the limits and the client in `shared/`, so they can't come to disagree.
One language, one set of tools, one command that checks all.

It costs: `shared/` can't use anything of Flutter.

## D-4. The phone makes up the ID of a report

A report may be sent twice: when the answer is lost, or when it waited for a network. The ID is made with the
report, so the second time gives the one that is there. It is 128 random bits, so two are never the same.

It costs: the server has to refuse an ID that somebody else has used.

## D-5. Photos are in the database

A report and its photo are saved or lost together, and the backup has both. The app makes photos smaller and
takes out where they were made before it sends them. A photo is fetched without a token, for browsers and
caches, but its name can't be guessed.

It costs: the file grows by some hundred KB with each photo. Who has the address of a photo can see it, and
pass it on.

## D-6. Notices in place of push

Push needs Google's or Apple's service, and an account there. The app asks the server for news every minute
while it is open, and shows how much is unread.

It costs: nobody hears of anything while the app is closed.

## D-7. No mail

The server sends none, so it needs no mail account. Who forgot their password asks the admin, who runs
`reset-password`. An email address is only a name to log in with, and nobody checks whose it is.

It costs: the admin has to tell a real owner from somebody else, by the name and the day of registration that
the command prints. Anyone can register with any address.

## D-8. Plain http only to local addresses

An address that is typed into the app has to be https, or everyone on the way can read the password. In a
network at home or in an office there is often no certificate, so a local address can be http: private ranges,
`localhost`, names that end in `.local` or have no dot. It is the same in all builds. The address given with
`CITYFIX_SERVER` is not checked: that is up to who builds the app.

The app itself checks this (`lib/data/server_address.dart`), because nothing else would:

- Android's cleartext setting and Apple's App Transport Security are for connections that the system makes.
  Dart makes its own, also for photos and map tiles. Flutter's
  [page about it](https://docs.flutter.dev/release/breaking-changes/network-policy-ios-android) says: "If the
  socket is owned by Dart/Flutter, no policy will be enforced."
- The check that Flutter once had for `HttpClient` is off in the engine of 3.50.4: `FlutterDartProject.mm`
  sets `may_insecurely_connect_to_all_domains = true` for iOS, and `FlutterLoader.java` never passes
  `--disallow-insecure-connections` for Android.

So these settings are left at their strict defaults: they stop nothing that CityFix needs.

It costs: who is in the same network can read what goes to a server without https.

## D-9. Material from `material_ui`

Flutter has moved its Material widgets out of the SDK into this package. `package:flutter/material.dart` still
works, but it is deprecated since Flutter 3.47.

It costs: other packages may still use the old ones. A theme of one says nothing to the other.

## D-10. The app for browsers comes from the server

One address does for both, so the server need not let pages of other sites in (CORS). It is built with
`--no-web-resources-cdn`, so that Flutter's own files and its font come from the server too, and not from
Google.

`--wasm` makes two apps: one in WebAssembly for Chrome and the browsers built like it, and one in JavaScript
for the others. Measured with this app, the first loads in 16 s instead of 18 at 1.6 Mbit/s, and needs about
a third less work for each frame of a long list. `browser` in `tool/check.dart` starts both.

It costs: the build takes some seconds more, and there are two apps to try. `flutter run -d chrome` can't talk
to a server, because it comes from another address: build the app and open it from the server. In a browser, a
report can't wait for a network: the form says so and stays open. For letters that Roboto lacks, such as
Chinese ones or emoji, Flutter still asks `fonts.gstatic.com` for a font.

## D-11. Maps from OpenStreetMap

It is free and needs no key. `lib/widgets/map_tiles.dart` says which app asks and names the source, as
[its rules](https://operations.osmfoundation.org/policies/tiles/) want. The address of a place comes from
what the phone has for that, which on most Android phones is a service of Google.

It costs: the tiles are given for light use, without a promise. A large city needs a tile server of its own or
a paid one. Browsers and most computers find no addresses.

## D-12. A release is signed with your own key, or not made

Without `android/key.properties`, a release build stops and says so. `CITYFIX_DEBUG_KEY=1` signs with the
debug key, to try it. Flutter's template does that without a word, and then the app can never be updated with
a real key: people have to remove it first, with all that waits in it.

The release on GitHub does the same: without the key among the secrets of the repository, it has no app for
Android, and its notes say so.

It costs: one more step before the first release.

## D-13. The app is not in the phone's backup

What says that a user is logged in would go to their cloud. So `allowBackup` is off for Android.

It costs: on a new phone they log in again, and reports that were never sent stay on the old one.

## D-14. Android's version follows Flutter, up to 36

`targetSdk` is what Flutter sets, now 36. From 37 on, Android
[asks the user](https://developer.android.com/privacy-and-security/local-network-permission) before an app
reaches the local network. The app doesn't ask for that yet, so with 37 a server in the office is out of reach.

It costs: when a new Flutter sets 37, the app has to ask first (`ACCESS_LOCAL_NETWORK`).

## D-15. The old data is not moved

It would take a program that is run once, with the keys of the old project. Firebase also hashes passwords in
a way of its own, so everyone would need a new one anyway. Version 2 starts empty.

It costs: the reports of the old project are not in the app any more.

## D-16. One command checks everything

`tool/check.dart` runs the same on every computer and on GitHub, and needs only Dart itself. It also builds
the server and uses it over the network, and opens the app for browsers in Chrome: the old one was a blank
page, and no test saw it.

It costs: a few minutes. The Android build and Docker are left out unless asked for, since not everyone has the
Android SDK, or Docker and the ports 80 and 443.

## D-17. The app is `io.github.tc043.cityfix`

To a phone, another ID is another app, so it can't be changed once the app is published. Before that, it was: the
old one was the domain of somebody else. This one is the address that GitHub gives the owner of this repository.

It costs: whoever built the app with the old ID has two of them now, and logs in again in the new one. Who
publishes a changed copy needs an ID of their own: `git grep io.github.tc043.cityfix` finds all places.

## D-18. The server packs the app for browsers

The first visit loads some MB, and packed with gzip it is a third of that. `server/lib/src/web.dart` packs
each file once, when somebody first asks for it, and keeps it until the file changes. It also packs long
answers of the API: the pins of a full map are 41 KB instead of 113.

- **Not only in the proxy in front:** a server in an office has none, and not every proxy packs without being
  told to. Those that do, such as Caddy with `encode`, leave alone what is packed already.
- **Not as files beside the app:** the build would need one more step, and an old file could stay beside a new
  one.

It costs: some MB of memory, and a quarter of a second for the first visitor after a start. Brotli would
make it a quarter smaller still, but Dart has none.

## D-19. Browsers get the app for screen readers from the start

Flutter draws the app as a picture, and only describes it to a screen reader once somebody has pressed a
hidden button, "Enable accessibility". Those who need it hardly know that. So `lib/main.dart` switches it on
in every browser: a page can't ask whether there is a screen reader.

It costs: a third to two thirds more work for each frame of a list of 200 reports. That was still less in
WebAssembly than without all this in JavaScript. Clicking into a text, `Tab` and `Enter` work as before.

## D-20. Fake votes are made harder, not impossible

Without a check of the email address ([D-7](#d-7-no-mail)), one person can make many accounts. So nobody can
vote before a day has passed since they registered, only 5 new votes a day for one report come from one
address, and an address makes at most 100 accounts a day. Nobody votes for their own report. When an admin
suspends somebody, their votes go. The limits of an address need `--behind-proxy` if there is a proxy.

- **Not a check by email or phone:** it needs a mail account or costs money, and whoever wants many addresses
  has them.
- **Not a puzzle with pictures:** the good ones are a service of somebody else.

It costs: whoever has patience or many addresses still gets some votes through, and a test shows how many. A
new user has to wait. In an office that shares one address, the sixth vote of the day for a report has to wait
too.

## D-21. Moderators look after posts, and admins also after people

Both change the status of reports, remove what others wrote with a reason, and see what was flagged. Only
admins see who somebody is, with their email address, and suspend them. Staff can't be blocked or suspended:
people have to hear from the city, and nobody on the staff can lock out the others. Making somebody staff
([D-2](#d-2-the-server-decides-and-only-its-command-line-gives-roles)) ends both.

Every change of a status is written down with who did it. Staff see the name, and the others only that it was
staff: they speak for the city, and nobody should go after one of them.

It costs: whoever is suspended can register again with another email address. Against a bad admin, only the
command line helps.

## D-22. Removing an account removes all that they wrote

Users can do it themselves with their password, as both app stores demand. Reports, photos, comments, votes,
flags and blocks go at once and for good, also the comments of others on these reports. SQLite writes zeros
over them in the file, and its log is emptied. What they did as staff stays, without their name.

- **Not keeping the reports without a name:** the description, the photo or the place can say who it was, such
  as a hole in front of their own house.

If the answer gets lost, a 401 alone does not tell the app that the account is gone: a new password on another
device gives one too. So it asks the server, and only a clear answer takes what waits on the phone.

It costs: the city loses reports that it may still need, and the numbers of the past change. Older backups
still have all of it. Whoever is suspended can't log in, so they have to ask whoever runs the server.

## D-23. What the app says is in Dart classes, one for each language

Flutter's way is ARB files, from which a tool writes the code. Here a language is a class in `lib/texts` and
one in `shared/lib/src/texts`. The server uses the same as the app. The analyzer names every text that a
language lacks, and no code is generated. A text can count in its own way: Malay has no plural forms.

The app follows the phone until the user chooses, and is in English on a phone in any other language.

It costs: whoever translates has to edit Dart. A browser also loads what Flutter itself says in all of its
languages, not only in ours: 83 kB, compressed.

## D-24. In browsers, reports and tabs have an address

One can send others the link to a report, `https://SERVER/#/report/ID`, reload the page, and go back with the
browser. The server never sees what is behind the `#`, so it needs to know nothing about the pages. Flutter's
own `Navigator` does it, with the addresses in `lib/screens/addresses.dart`.

- **Not a package such as `go_router`:** it makes the pages from the address. Here, pages without an address
  have to stay as they are too: a form that is not sent, and what is below the login after a session ended.
- **Not on phones:** there, a link opens the browser. For the app to open it (App Links on Android, Universal
  Links on iPhones), a website has to name the app. That takes a domain that somebody owns, and there is none.

It costs: a link needs a server that also hands out the app for browsers. Flutter keeps all pages in one entry
of the browser's history, so after Back there is usually no Forward.

## D-25. The rules and the privacy text are in the app

They are among the other texts, in each language, and the same for every server. Only the contact comes from
the server. So they are there without a network and before the login, and belong to what this version of the
app does: whoever changes what is kept, or who sees it, changes the text in the same commit. Each sentence is
short and says only what the code does.

- **Not a text from the server:** each one would have to write it, in both languages, and nobody would notice
  when it is no longer true.

It costs: a city can't add rules of its own without building the app itself. A new text only reaches people
with a new version of the app. It is not legal advice, and whoever runs a server is responsible for it.
