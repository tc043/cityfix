import 'dart:async';
import 'dart:io';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:test/test.dart';

import 'support.dart';

/// The backups that the server makes by itself. `command_line_test.dart` has the program.
void main() {
  late Directory folder;
  late String data, backups;
  final now = DateTime(2026, 12, 24, 13);
  setUp(() {
    folder = Directory.systemTemp.createTempSync('cityfix');
    data = '${folder.path}/cityfix.db';
    backups = (Directory('${folder.path}/backups')..createSync()).path;
    openDatabase(data).close();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  File write(String name, List<int> bytes, {Duration age = Duration.zero}) => File('$backups/$name')
    ..writeAsBytesSync(bytes)
    ..setLastModifiedSync(now.subtract(age));
  Set<String> names() => {
    for (final file in Directory(backups).listSync()) file.path.split('/').last,
  };

  test('there is one for each day', () async {
    await backUpToday(data, backups, now: now);
    expect(names(), {'cityfix-2026-12-24.db'});
    final first = File('$backups/cityfix-2026-12-24.db');
    openDatabase(first.path).close();
    first.setLastModifiedSync(DateTime(2020));
    await backUpToday(data, backups, now: now.add(const Duration(hours: 10)));
    expect(first.lastModifiedSync(), DateTime(2020));
    await backUpToday(data, backups, now: now.add(const Duration(hours: 11)));
    expect(names(), {'cityfix-2026-12-24.db', 'cityfix-2026-12-25.db'});
  });

  test('the newest 14 are kept, and everything else in the folder', () async {
    final others = {
      ...['2026-01-01.db', 'cityfix.db', 'cityfix-2020-01-01.db.gz', 'cityfix-2020-01-01 (1).db'],
      ...['my cityfix-2020-01-01.db', 'cityfix-2020-1-1.db', 'cityfix-2020-01-01.db.part'],
    };
    for (final name in others) {
      write(name, 'A letter'.codeUnits, age: const Duration(days: 99));
    }
    Directory('$backups/cityfix-2020-01-02.db').createSync();
    for (var day = 1; day <= 23; day++) {
      write('cityfix-2026-12-${'$day'.padLeft(2, '0')}.db', const []);
    }
    await backUpToday(data, backups, now: now);
    expect(names(), {
      ...others,
      'cityfix-2020-01-02.db',
      for (var day = 11; day <= 24; day++) 'cityfix-2026-12-$day.db',
    });
  });

  test(
    'what is left of a stopped one does not stay in the way, but nobody else loses a file',
    () async {
      const today = 'cityfix-2026-12-24.db';
      const long = Duration(minutes: 61);
      // Another one may be writing it.
      write('$today.part', List.filled(5000, 0), age: const Duration(minutes: 59));
      await expectLater(backUpToday(data, backups, now: now), throwsA(isA<Problem>()));
      expect(names(), {'$today.part'});

      write('$today.part', List.filled(5000, 0), age: long);
      write('$today.part-journal', const [1], age: long);
      write('cityfix-2026-12-20.db.part', const [], age: long);
      write('cityfix-2026-12-21.db.part', File(data).readAsBytesSync(), age: long);
      await backUpToday(data, backups, now: now);
      expect(names(), {today});

      File('$backups/$today').deleteSync();
      final letter = write('$today.part', 'A letter'.codeUnits, age: long);
      await expectLater(backUpToday(data, backups, now: now), throwsA(isA<Problem>()));
      expect(letter.readAsStringSync(), 'A letter');
    },
  );

  test('without the data, there is nothing that looks like a backup', () async {
    File(data).deleteSync();
    await expectLater(backUpToday(data, backups, now: now), throwsA(isA<Problem>()));
    expect(names(), isEmpty);
    expect(File(data).existsSync(), isFalse);
  });

  test('what is broken does not take the place of the good ones', () async {
    final db = openDatabase(data);
    final page = db.first("SELECT rootpage FROM sqlite_schema WHERE name = 'reports'")!;
    db.close();
    File(data).openSync(mode: FileMode.append)
      ..setPositionSync(((page.values.single! as int) - 1) * 4096)
      ..writeFromSync(List.filled(100, 255))
      ..closeSync();
    await expectLater(
      backUpToday(data, backups, now: now),
      throwsA(isA<Problem>().having((e) => e.message, 'message', contains('damaged'))),
    );
    expect(names(), isEmpty);
  });

  test('one that fails is said, and tried again after an hour', () async {
    late void Function() hourPasses;
    final log = Log();
    Directory(backups).deleteSync();
    Future<void> until(bool Function() done) async {
      while (!done()) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    log.during(
      () => runZoned(
        () => backUpEveryDay(data, backups),
        zoneSpecification: ZoneSpecification(
          createPeriodicTimer: (_, _, _, period, work) {
            expect(period, const Duration(hours: 1));
            final timer = Timer(Duration.zero, () {});
            hourPasses = () => work(timer);
            return timer;
          },
        ),
      ),
    );
    await until(() => '$log'.isNotEmpty);
    expect(
      '$log',
      'The backup to $backups failed: There is no folder $backups.\nThe next try is in an hour.\n',
    );
    expect(Directory(backups).existsSync(), isFalse, reason: 'its disk may not be there');

    Directory(backups).createSync();
    hourPasses();
    await until(() => names().any((name) => name.endsWith('.db')));
    expect(names().single, matches(r'^cityfix-\d{4}-\d\d-\d\d\.db$'));
  });
}
