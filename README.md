# CityFix

Report what is broken in your city, and see it get fixed. A pothole, a street light, a full bin: take a
photo, put it on the map and send it. Others vote and comment, and the staff say when it is done.

![On a phone: the numbers, the reports, the map, and one report](docs/pictures/phone.webp)

![In a browser on a computer, in dark mode](docs/pictures/desk.webp)

CityFix is an app for Android, browsers and Linux, and a small server that keeps everything in one file.
There are also the iPhone, macOS and Windows versions that Flutter makes, but nobody has built them since
[the change to the server](docs/decisions.md#d-1-a-server-of-our-own-with-sqlite).

## What it does

| Who | What they can do |
| --- | --- |
| **Everyone with an account** | Report a problem with a photo and a place, also without a network: the phone sends it later. See all reports in a list and on a map, sort and filter them, vote and comment. See the numbers and the trend. Read what happened to their own reports. Report bad posts to the staff, and block people. Remove what they wrote, or their account with all of it. The rules and what CityFix keeps about people can be read without an account |
| **Moderators and admins** | Also give a report a new status, see the rejected ones, and remove any report or comment |

The app speaks English and Malay, as the phone does or as you choose. For another language,
[`lib/texts/texts.dart`](lib/texts/texts.dart) says what to add.

## Try it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later. From this folder:

```bash
flutter build web --no-web-resources-cdn
cd server
dart run cityfix_server --data sample.db sample
dart run cityfix_server --data sample.db serve --web ../build/web
```

`sample` makes up people and reports, and prints how to log in. Open <http://localhost:8080>. `Ctrl+C` stops
the server.

**On an Android phone or emulator**, leave the server running and start the app with `flutter run` in the
folder of this file. The emulator finds the server by itself. On a phone, tap **Change** next to the server
on the first page and type the address of your computer, such as `192.168.1.5:8080`. Both have to be in the
same network.

## Your own server

Start it as above, but with another file and without `sample`: it makes the file. Register in the app, and
then make yourself an admin, while the server runs:

```bash
dart run cityfix_server --data cityfix.db serve --web ../build/web
dart run cityfix_server --data cityfix.db role you@example.org admin
```

Only this command can change what someone may do. [`server/README.md`](server/README.md) has the others, such
as backups and new passwords for those who forgot theirs, and says how to run the server on the internet: with
HTTPS in front, as a program or with Docker.

## Build the app

**For browsers**, with the `flutter build web` from above. It always talks to the server that it came from.

**For Android**, you need a key of your own, made once. Keep it and its password safe: without them, nobody
can update the app.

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

**For Linux**, with `flutter build linux` and the same `--dart-define`, on a computer that has
[what Flutter needs for that](https://docs.flutter.dev/platform-integration/linux/setup). Take the whole folder
`build/linux/x64/release/bundle` along.

## The old version

Before version 2, CityFix kept its data in Firebase. Nothing of that is moved, and the app and the server
never talk to it: everyone registers again. The old project can be closed. Its keys are still in the git
history, so close it, or make new keys, if it is still open.

## Changing the code

```bash
dart tool/check.dart
```

checks everything but the Android build, which `--android` adds. GitHub does the same for every pull
request. Read [`AGENTS.md`](AGENTS.md) first. The [wiki](docs/agent/wiki/index.md) says where everything
is, [decisions](docs/decisions.md) why it is so, and [the API](docs/api.md) what the app and the server say
to each other.
