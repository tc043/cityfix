import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

import 'accounts.dart';
import 'database.dart';
import 'errors.dart';
import 'moderation.dart';
import 'reports.dart';

const _people = [
  ('Aisyah', Role.admin),
  ('Daniel', Role.moderator),
  ('Priya', Role.user),
  ('Wei Ling', Role.user),
  ('Farid', Role.user),
  ('Grace', Role.user),
  ('Kumar', Role.user),
  ('Siti', Role.user),
  // Gets suspended.
  ('Jason', Role.user),
];

const _places = [
  ('Jalan Ampang', 3.1598, 101.7190),
  ('Jalan Bukit Bintang', 3.1466, 101.7113),
  ('Jalan Tuanku Abdul Rahman', 3.1556, 101.6960),
  ('Jalan Raja Chulan', 3.1508, 101.7065),
  ('Jalan Imbi', 3.1430, 101.7150),
  ('Jalan Pudu', 3.1360, 101.7130),
  ('Jalan Cheras', 3.1060, 101.7260),
  ('Jalan Sentul', 3.1830, 101.6930),
  ('Jalan Ipoh', 3.1850, 101.6800),
  ('Jalan Bangsar', 3.1290, 101.6790),
  ('Jalan Maarof', 3.1330, 101.6710),
  ('Jalan Klang Lama', 3.0900, 101.6720),
  ('Jalan Gombak', 3.2050, 101.7030),
  ('Jalan Genting Klang', 3.2010, 101.7190),
  ('Jalan Tun Razak', 3.1700, 101.7130),
  ('Jalan Semantan', 3.1500, 101.6670),
  ('Jalan Kepong', 3.2100, 101.6450),
];

const _problems = [
  'Deep pothole in the left lane. Motorcycles swerve around it.',
  'The street light at the corner has been off for a week. It is very dark here at night.',
  'Rubbish is piling up next to the bins, and it smells.',
  'A drain is blocked, so the road floods whenever it rains.',
  "The pavement is broken. A wheelchair can't get past.",
  'A large branch hangs low over the bus stop.',
  'The traffic light stays red for all sides.',
  'A manhole cover is loose and bangs under every car.',
  'The zebra crossing in front of the school can hardly be seen any more.',
  'Water has been leaking from a pipe under the road since yesterday.',
  'Someone left an old sofa and two mattresses on the pavement.',
  'The road sign fell over and lies in the grass.',
  'The railing of the footbridge is rusted through.',
  'Several small potholes one after the other, right after the junction.',
  'Two of the lights in the underpass flicker, and the others are off.',
];

/// The problems that look like [_photo]. The second one is at night.
const _photographed = [0, 1, 13];

const _comments = [
  'I saw this too. It is getting worse.',
  'My bicycle got a flat tire here.',
  'Still there this morning.',
  'Thank you for reporting it!',
  'It is worse on the other side of the road.',
  'Please be careful here in the evening.',
  'A team came by today and took pictures.',
  'We have passed this on to the contractor.',
];

/// Why staff rejected a report.
const _rejections = [
  'This road belongs to a private company. Please write to them.',
  'We were there twice and found nothing. Please report it again with a photo.',
  'This was reported before, and we are on it.',
];

/// What staff say when they start, and when they are done.
const _starts = ['The contractor comes this week.', 'We need a part that has to be ordered.'];
const _ends = ['Repaired this morning.', 'Done. Thank you for telling us!'];

const _advertisement = 'CHEAP WATCHES!!! Best price in town, call now';

/// Fills an empty database with what a small city could have in it, for trying the app out. Gives
/// the people in it, and the one password that they all have.
Future<(List<PersonDetails>, String password)> addSample(
  Database db, {
  // The password is random, so there is no need to take long.
  Passwords passwords = const Passwords(rounds: 10),
  DateTime Function()? now,
}) async {
  if (db.first('SELECT 1 FROM users') != null) {
    throw const Problem(
      'There are people in this database already. The sample needs an empty one.',
    );
  }
  final end = (now ?? DateTime.now)();
  final random = Random(7);
  DateTime daysAgo(double days) => end.subtract(Duration(minutes: (days * 24 * 60).round()));

  // Everything goes through the same code as in the app, but at another time.
  var time = daysAgo(62);
  final accounts = Accounts(db, passwords: passwords, now: () => time);
  final reports = Reports(db, now: () => time);
  final moderation = Moderation(db, accounts, reports, now: () => time);
  final password = randomId(9);
  for (final (name, role) in _people) {
    final email = '${name.toLowerCase().replaceAll(' ', '.')}@example.org';
    final (_, account) = await accounts.register(name, email, password);
    db.execute('UPDATE users SET role = ? WHERE id = ?', [role.name, account.id]);
  }
  db.execute('DELETE FROM sessions');
  final people = [
    for (final row in db.select('SELECT id FROM users ORDER BY rowid'))
      accounts.account(row['id'] as String)!,
  ];
  final [admin, moderator, ...others, jason] = people;
  people.removeLast();

  final events = <(DateTime, void Function())>[];
  void at(double days, void Function() event) => events.add((daysAgo(days), event));
  for (var i = 0; i < 60; i++) {
    final id = randomId();
    // Up to 60 days ago, and one today.
    final reported = (59 - i) + random.nextDouble() * 0.9;
    final started = reported * random.nextDouble(), done = started * random.nextDouble();
    final luck = random.nextInt(10);
    final rejected = luck == 0;
    // Nobody sees a rejected report any more.
    double later() => reported - (reported - (rejected ? started : 0)) * random.nextDouble();
    final author = others[random.nextInt(others.length)];
    final (street, latitude, longitude) = _places[random.nextInt(_places.length)];
    final problem = i % _problems.length;
    at(reported, () {
      reports.add(
        author,
        id,
        description: _problems[problem],
        latitude: latitude + (random.nextDouble() - 0.5) / 200,
        longitude: longitude + (random.nextDouble() - 0.5) / 200,
        address: '$street, Kuala Lumpur',
        photo: _photographed.contains(problem)
            ? base64Encode(_photo(random, night: problem == 1))
            : null,
      );
    });
    for (final person in [...people]..shuffle(random)) {
      if (person != author && random.nextInt(3) == 0) {
        at(later(), () => reports.vote(person, id, on: true));
      }
      if (random.nextInt(8) == 0) {
        // The last two are what staff would say.
        final staff = person.role.isStaff;
        final text = _comments[staff ? 6 + random.nextInt(2) : random.nextInt(6)];
        at(later(), () => reports.addComment(person, id, text));
      }
    }
    // Most of the old ones are done, and the newest are still to be looked at.
    void set(double days, Account staff, ReportStatus status, String? note) =>
        at(days, () => reports.setStatus(staff, id, status, note: note));
    if (rejected) {
      set(started, moderator, ReportStatus.rejected, _rejections[i % _rejections.length]);
    } else if (reported > 4 && luck < 8) {
      final note = i % 3 == 0 ? _starts[i % _starts.length] : null;
      set(started, moderator, ReportStatus.inProgress, note);
      if (luck < 6) {
        set(done, admin, ReportStatus.resolved, i % 4 == 0 ? _ends[i ~/ 4 % _ends.length] : null);
      }
    }
  }

  // Jason advertises, and some tell the staff. That is not dealt with yet.
  final advertisement = randomId();
  final (street, latitude, longitude) = _places.first;
  at(6, () {
    reports.add(
      jason,
      advertisement,
      description: _advertisement,
      latitude: latitude,
      longitude: longitude,
      address: '$street, Kuala Lumpur',
    );
  });
  at(5.5, () => moderation.flag(others[0], advertisement, reason: FlagReason.spam));
  at(5.4, () {
    const note = 'The same is everywhere in town';
    moderation.flag(others[1], advertisement, reason: FlagReason.spam, note: note);
  });
  at(5.3, () => moderation.flag(others[2], advertisement, reason: FlagReason.wrong));
  at(5.2, () {
    final last = reports.list(others[0]).items.firstWhere((r) => r.author.id != jason.id);
    final comment = reports.addComment(jason, last.id, _advertisement).id;
    moderation.flag(others[3], last.id, comment: comment, reason: FlagReason.spam);
  });
  at(5, () => moderation.suspend(admin, jason.id, reason: 'You advertise in reports and comments'));
  at(2, () {
    for (final person in people) {
      reports.readNotices(person, 1 << 32);
    }
  });
  events.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (moment, event) in events) {
    time = moment;
    event();
  }
  return (
    [
      for (final person in [...people, jason]) moderation.person(admin, person.id),
    ],
    password,
  );
}

/// A hole in a road, by day or by night, as a PNG.
Uint8List _photo(Random random, {required bool night}) {
  const width = 480, height = 360;
  final x0 = 160 + random.nextInt(160), y0 = 190 + random.nextInt(80);
  final size = 50 + random.nextInt(40), light = night ? 0.35 : 1.0;
  final waves = random.nextDouble() * pi;
  final lines = BytesBuilder();
  for (var y = 0; y < height; y++) {
    lines.addByte(0); // The line is as it is, without a filter.
    for (var x = 0; x < width; x++) {
      final dx = (x - x0) / size, dy = (y - y0) / size * 2;
      final edge = 1 + sin(atan2(dy, dx) * 5 + waves) / 8 + sin(atan2(dy, dx) * 9) / 12;
      final deep = sqrt(dx * dx + dy * dy) / edge;
      final (red, green, blue) = switch (y) {
        < 80 => (150 + y, 190 + y ~/ 2, 225), // Sky
        < 100 => (110, 140, 80), // Grass
        _ when deep < 1 => (
          45 + (deep * 30).round(),
          40 + (deep * 28).round(),
          38 + (deep * 25).round(),
        ),
        _ when deep < 1.15 => (150, 146, 140), // The broken edge
        _ when (x - 240).abs() < 3 + y ~/ 60 && y ~/ 32 % 2 == 0 => (225, 225, 215), // White line
        _ => (105 + (x * 7 + y * 13) % 5, 105 + (x * 7 + y * 13) % 5, 110), // Road
      };
      for (final color in [red, green, blue]) {
        lines.addByte((color * light).round());
      }
    }
  }
  final png = BytesBuilder()..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void part(String name, List<int> data) {
    final bytes = [...ascii.encode(name), ...data];
    png
      ..add(_uint32(data.length))
      ..add(bytes)
      ..add(_uint32(_crc32(bytes)));
  }

  // Eight bits for each of red, green and blue.
  part('IHDR', [..._uint32(width), ..._uint32(height), 8, 2, 0, 0, 0]);
  part('IDAT', zlib.encode(lines.takeBytes()));
  part('IEND', const []);
  return png.takeBytes();
}

Uint8List _uint32(int value) => Uint8List(4)..buffer.asByteData().setUint32(0, value);

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
