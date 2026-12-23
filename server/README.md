# The CityFix server

One program and one SQLite file. The file holds everything: accounts, reports, comments and photos.
What the server answers is in [`docs/api.md`](../docs/api.md).

## Try it out

In this folder, with Dart installed:

```sh
dart pub get
dart run cityfix_server --data sample.db sample   # made-up reports; prints whom to log in as
dart run cityfix_server --data sample.db serve    # http://localhost:8080
dart test
```

## Run it

```sh
dart build cli --output out                       # makes out/bundle: take the whole folder along
out/bundle/bin/cityfix_server --data /var/lib/cityfix/cityfix.db serve
```

It makes the file if there is none. Below, `cityfix_server` is this program.

| Setting | Means |
| --- | --- |
| `--data FILE`, before the command, or `CITYFIX_DATA` | The SQLite file. `cityfix.db` in this folder by default |
| `serve --port 8080`, or `PORT` | The port |
| `serve --host 127.0.0.1` | Answers only this computer. All networks by default |
| `serve --web FOLDER` | Also hands out the app for browsers: `build/web`, from `flutter build web` |
| `serve --behind-proxy` | Believes the proxy in front who asks. See below |

The file has the emails and the password hashes of all users: only the user that runs the server should
be able to read it. Anyone can register, so keep an eye on the free space of the disk.

### On the internet, only behind HTTPS

The server itself speaks plain HTTP, so on the internet passwords could be read on the way. Put a server
in front that does HTTPS. With [Caddy](https://caddyserver.com), this is the whole `Caddyfile`; it gets the
certificate by itself:

```
cityfix.example.org {
	encode zstd gzip
	reverse_proxy 127.0.0.1:8080
}
```

```sh
cityfix_server --data /var/lib/cityfix/cityfix.db serve --host 127.0.0.1 --behind-proxy --web build/web
```

- With `--behind-proxy`, the limit on wrong passwords counts for the address in `X-Forwarded-For`. Without
  it, all users would share one limit. Use it only if nobody can get past the proxy, because anyone else
  could make that address up.
- A proxy must let 8 MB through for a photo. Caddy does; nginx needs `client_max_body_size 8m;` and
  `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;`.
- The app and the server have to be at the top of the address: `/api` and `/photos` are not looked for in
  a folder.

### With Docker

From the folder above:

```sh
docker build -f server/Dockerfile -t cityfix .
docker run -d --name cityfix --restart unless-stopped -p 127.0.0.1:8080:8080 -v cityfix:/data \
  cityfix serve --behind-proxy
docker exec cityfix cityfix_server role ann@example.org admin
```

The image has no app for browsers. To add it, mount it: `-v "$PWD/build/web:/web:ro"` and `serve --web /web`.

## Look after it

All of these work while the server runs, and count at once.

```sh
cityfix_server --data FILE role ann@example.org admin      # or moderator, or user
cityfix_server --data FILE reset-password ann@example.org  # prints a new one, and logs Ann out
cityfix_server --data FILE backup /backups/2026-05-20.db   # not a copy by hand: that can miss the newest
```

- **The first admin** registers in the app like everyone, and then gets the role as above. Moderators and
  admins can do the same: change the status of reports and remove what others wrote.
- **Restore**: stop the server, move `FILE`, `FILE-wal` and `FILE-shm` away, copy the backup to `FILE`, start
  the server.
- **Update**: back up, replace the program, start it. It brings the file up to date by itself, and an older
  program can't open it any more.
- `GET /api/health` answers `{"ok":true}` as long as the server and its database work.
