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

[A release](https://github.com/tc043/cityfix/releases) has the program for Linux, with the app for browsers in `web`.
To make the program yourself:

```sh
dart build cli --output out                       # makes out/bundle: take the whole folder along
sudo install -d -m 700 -o "$USER" /var/lib/cityfix /backups    # only for the user that runs it
out/bundle/bin/cityfix_server --data /var/lib/cityfix/cityfix.db serve
```

It makes the file if there is none. Below, `cityfix_server` is this program.

| Setting | Means |
| --- | --- |
| `--data FILE`, before the command, or `CITYFIX_DATA` | The SQLite file. `cityfix.db` in this folder by default |
| `serve --port 8080`, or `PORT` | The port |
| `serve --host 127.0.0.1` | Answers only this computer. All networks by default |
| `serve --web FOLDER` | Also hands out the app for browsers: `build/web`, once it is [built](../README.md#try-it). Without it, the link to a report leads nowhere |
| `serve --backups FOLDER` | Makes a backup in this folder each day. [See below](#look-after-it) |
| `serve --behind-proxy` | Believes the proxy in front who asks. See below |
| `serve --area 2.9,101.5,3.3,101.9`, or `CITYFIX_AREA` | Takes only reports in this area: its south, west, north and east side in degrees. The map starts there. The whole world by default |
| `serve --contact help@example.org`, or `CITYFIX_CONTACT` | How people reach you, in your words. Everyone can read it, and whoever is suspended is told |

The app shows the same rules and privacy text for every server, with your contact below it. That text is not
legal advice: you are responsible for the rules of your server, and for what the law wants you to say there.

The file has the emails and the password hashes of all users, so the server makes it, and each backup, so
that only its own user can read them. On Windows, the folder has to keep others out. Anyone can register,
so keep an eye on the free space of the disk.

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
cityfix_server --data /var/lib/cityfix/cityfix.db serve --host 127.0.0.1 --behind-proxy \
  --web build/web --backups /backups
```

- With `--behind-proxy`, the limits on passwords, new accounts and votes count for the address in
  `X-Forwarded-For`. Without it, all users share them, and the server says so when it sees that header. Use it
  only if nobody can get past the proxy, because anyone else could make that address up.
- A proxy must let 8 MB through for a photo. Caddy does; nginx needs `client_max_body_size 8m;` and
  `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;`.
- The app and the server have to be at the top of the address: `/api` and `/photos` are not looked for in
  a folder.

### With Docker

This is all it takes on a computer with [Docker](https://docs.docker.com/engine/install/) 27 or later, whose ports 80
and 443 are open and that the name leads to. `compose.yaml` builds the server with the app for browsers in it, and
puts Caddy in front, which does the HTTPS.

```sh
git clone https://github.com/tc043/cityfix.git
cd cityfix/server
echo DOMAIN=cityfix.example.org > .env
docker compose up -d                                                    # the first time, it builds for some minutes
docker compose exec cityfix cityfix_server role ann@example.org admin    # once Ann has registered in the app
```

- `CITYFIX_AREA` and `CITYFIX_CONTACT` from the table above belong into `.env` too.
- With `DOMAIN=localhost`, you can try it on your own computer. The browser warns, since nobody but Caddy has signed
  the certificate.
- `docker compose exec cityfix cityfix_server` is `cityfix_server --data FILE` for everything in
  [Look after it](#look-after-it).
- To build, it needs about 4 GB of free disk. `docker builder prune` gives most of that back.
- If the kernel has no IPv6, take the last lines out of `compose.yaml`: `networks` and what is below it.
- **In an office network** without HTTPS, only the server is enough. In the folder above:
  ```sh
  docker build -f server/Dockerfile -t cityfix .
  docker run -d --name cityfix --restart unless-stopped -p 8080:8080 -v cityfix:/data cityfix
  ```

## Look after it

All of these work while the server runs, and count at once.

```sh
cityfix_server --data FILE role ann@example.org admin      # or moderator, or user
cityfix_server --data FILE reset-password ann@example.org  # prints a new one, and logs Ann out
cityfix_server --data FILE remove ann@example.org          # says who that is. With --yes, removes all of Ann's
cityfix_server --data FILE backup /backups/2026-05-20.db   # not a copy by hand: that can miss the newest
```

- **The first admin** registers in the app like everyone, and then gets the role as above. Moderators change
  the status of reports, remove what others wrote and see what people have flagged. Admins also suspend
  people. Whoever becomes staff is no longer blocked or suspended.
- Nobody checks whose an email address is: the name and the day of registration that `role` and
  `reset-password` print have to be those of the person you mean.
- **A new password** does not help right after ten wrong ones: from the same address, the login works again
  after a quarter of an hour.
- **`remove`** takes the account with its reports, photos, comments and votes, for good. Older backups still
  have them. People can do the same in the app with their password.
- **A backup each day** comes with `serve --backups /backups`: one right after the start if there is none
  of today, such as `cityfix-2026-05-20.db`, and then one after each midnight. It takes about a minute for
  each GB, on purpose, so that nobody waits meanwhile. The newest 14 stay, and no other file in the folder
  is removed, but for what is left of a backup that was stopped (`cityfix-2026-05-20.db.part`), once it is
  an hour old.
  - **Put the folder on another disk, or copy it to another computer.** A backup on the same disk is gone
    with it. There has to be room for 15 times the data.
  - One that fails, such as with a full disk, is said on stderr and tried again after an hour. The server
    goes on. So look now and then whether today's is there.
  - Each server needs a folder of its own.
- **Backup with Docker**: there is one each day in `/backups`, which is a volume. This makes one more, and copies
  all of them:
  ```sh
  docker compose exec cityfix cityfix_server backup /backups/2026-05-20.db
  docker compose cp cityfix:/backups .
  ```
- **Restore**: stop the server, move `FILE`, `FILE-wal` and `FILE-shm` away, copy the backup to `FILE`, start
  the server.
- **Restore with Docker**:
  ```sh
  docker compose stop cityfix
  docker compose run --rm --entrypoint sh cityfix -c 'rm /data/cityfix.db* && cp /backups/2026-05-20.db /data/cityfix.db'
  docker compose start cityfix
  ```
- **Update**: back up, stop the server, replace the program, start it. It brings the file up to date by itself,
  and an older program can't open it any more. One that still runs meanwhile can't save everything. With Docker:
  `git pull` and `docker compose up -d --build`.
- `GET /api/health` answers `{"ok":true}` as long as the server can read the database. When the disk is full,
  people can still read, but not log in or write.
