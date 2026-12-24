# CityFix

Report what is broken in your city, and see it get fixed. A pothole, a street light, a full bin: take a
photo, put it on the map and send it. Others vote and comment, and the staff say when it is done.

<!-- screenshots -->

CityFix is an app for Android and browsers, and a small server that keeps everything in one file. There
are also the iPhone, macOS, Windows and Linux versions that Flutter makes, but nobody has built them since
[the change to the server](docs/decisions.md#d-1-a-server-of-our-own-with-sqlite).

## What it does

| Who | What they can do |
| --- | --- |
| **Everyone with an account** | Report a problem with a photo and a place, also without a network: the phone sends it later. See all reports in a list and on a map, sort and filter them, vote and comment. See the numbers and the trend. Read what happened to their own reports. Remove what they wrote |
| **Moderators and admins** | Also give a report a new status, see the rejected ones, and remove any report or comment |

## Try it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later. From this folder:

```bash
flutter build web --no-web-resources-cdn
cd server
dart run bin/cityfix_server.dart sample
dart run bin/cityfix_server.dart serve --web ../build/web
```

`sample` fills an empty database with made-up people and reports, and prints how to log in. Open
<http://localhost:8080>. `Ctrl+C` stops the server.

**On an Android phone or emulator**, leave the server running and start the app from this folder with
`flutter run`. The emulator finds the server by itself. On a phone, tap **Change** next to the server on
the first page and type the address of your computer, such as `192.168.1.5:8080`. Both have to be in the
same network.

## Your own server

Start `serve` without `sample` before it, and register in the app. Then make yourself an admin:

```bash
dart run bin/cityfix_server.dart role you@example.org admin
```

Only this command can change what someone may do. It works while the server runs. The others:

| Command | What it does |
| --- | --- |
| `role EMAIL moderator` or `user` | Makes someone a moderator, or a user again |
| `reset-password EMAIL` | Gives someone who forgot their password a new one. CityFix sends no mail |
| `backup FILE` | Copies everything to a file, also while the server runs |
| `help serve` | Shows the options: the port, the network, the folder of the app for browsers |

Everything is in `cityfix.db` in the folder you start the server from. `--data FILE` before the command, or
the setting `CITYFIX_DATA`, puts it elsewhere. To go back to a backup, stop the server and put the copy in
its place, without the files `cityfix.db-wal` and `cityfix.db-shm` of the old one.

## Build it for real

**The server.** This makes the folder `build/server/bundle`, which runs without Dart on the same kind of
computer. Keep what is in it together:

```bash
cd server && dart build cli --output ../build/server
../build/server/bundle/bin/cityfix_server serve --web ../build/web
```

**HTTPS.** On the internet the server needs it, and the app takes no other address there
([why](docs/decisions.md#d-8-plain-http-only-to-local-addresses)). Let a program such as
[Caddy](https://caddyserver.com) do it. It gets the certificate by itself:

```bash
../build/server/bundle/bin/cityfix_server serve --web ../build/web --host 127.0.0.1 --behind-proxy
caddy reverse-proxy --from cityfix.example.org --to localhost:8080
```

**The app for Android.** It needs a key of your own, once. Keep the key and its password safe: without
them, nobody can update the app.

```bash
keytool -genkeypair -keystore android/cityfix.jks -alias cityfix -keyalg RSA -keysize 2048 -validity 10000
```

Write the password and where the key is, seen from `android/`, into `android/key.properties`. Git ignores
both files:

```properties
storeFile=cityfix.jks
storePassword=...
keyAlias=cityfix
keyPassword=...
```

Then build it with the address of your server. Without that, everyone has to type it:

```bash
flutter build apk --dart-define=CITYFIX_SERVER=https://cityfix.example.org
```

The app is in `build/app/outputs/flutter-apk/app-release.apk`. To try a release build without a key, put
`CITYFIX_DEBUG_KEY=1` in front. Don't give that one to others.

**The app for browsers** is the `flutter build web` from above. It always talks to the server that it came
from.

## The old version

Before version 2, CityFix kept its data in Firebase. Nothing of that is moved, and the app and the server
never talk to it: everyone registers again. You can close the old Firebase project. Its keys are still in the git history,
so do that, or make new ones, if the project is still open.

## Changing the code

```bash
dart tool/check.dart
```

checks everything but the Android build, which `--android` adds. GitHub does the same for every pull
request. Read [`AGENTS.md`](AGENTS.md) first. The [wiki](docs/agent/wiki/index.md) says where everything
is, [decisions](docs/decisions.md) why it is so, and [the API](docs/api.md) what the app and the server say
to each other.
