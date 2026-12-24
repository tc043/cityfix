import 'dart:io';

import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/no_store.dart';
import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/preferences.dart';
import 'package:cityfix/data/sqlite_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/harness.dart';

NewReport report(String description) => NewReport(
  id: Outbox.newId(),
  description: description,
  latitude: 3,
  longitude: 101.6869,
  createdAt: DateTime.fromMillisecondsSinceEpoch(1700000000123),
  photo: onePixel,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late String path;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('cityfix');
    path = '${folder.path}/cityfix.db';
    addTearDown(() => folder.deleteSync(recursive: true));
  });

  /// Tells the plugins where the files of the app are, or that there is no such place.
  void setFolder(String? path) {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(channel, (_) async => path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  Future<List<Report>> reports(List<String> descriptions) async {
    final server = TestServer();
    addTearDown(server.close);
    final ann = await server.join('Ann');
    return [for (final description in descriptions) await ann.send(report(description))];
  }

  List<String> waiting(LocalStore store, String owner) => [
    for (final report in store.waiting(owner)) report.description,
  ];

  test('keeps everything in a file', () async {
    setFolder(folder.path);
    var store = await LocalStore.open();
    expect(store.keeps, isTrue);
    final pothole = report('Pothole 🕳️');
    final lamp = report('Lamp');
    store
      ..owner = 'Ann'
      ..addWaiting('Ann', pothole)
      ..addWaiting('Ann', pothole)
      ..addWaiting('Ann', lamp)
      ..addWaiting('Bob', report('Tree'))
      ..setRefused(lamp.id, 'Too large')
      ..seen = await reports(['Seen', 'Seen too'])
      ..close();

    store = await LocalStore.open();
    expect(waiting(store, 'Ann'), ['Pothole 🕳️', 'Lamp']);
    expect(waiting(store, 'Bob'), ['Tree']);
    expect(waiting(store, 'Eve'), isEmpty);
    expect(store.refused('Ann'), {lamp.id: 'Too large'});
    expect(store.refused('Bob'), isEmpty);
    final kept = store.waiting('Ann').first;
    expect(kept.id, pothole.id);
    expect((kept.latitude, kept.longitude, kept.address), (3, 101.6869, null));
    expect(kept.createdAt, pothole.createdAt);
    expect(kept.photo, onePixel);

    store.owner = 'Ann';
    expect([for (final report in store.seen) report.description], ['Seen', 'Seen too']);
    store
      ..removeWaiting(pothole.id)
      ..close();
    store = await LocalStore.open();
    expect(waiting(store, 'Ann'), ['Lamp']);
    store.close();
  });

  for (final (name, open) in [('SQLite', LocalStore.inMemory), ('no store', NoStore.new)]) {
    test('$name shows nobody what another user has seen', () async {
      final store = open()..owner = 'Ann';
      store.seen = await reports(['For Ann']);
      expect(store.seen, hasLength(1));
      store.owner = 'Ann';
      expect(store.seen, hasLength(1));
      store.owner = 'Bob';
      expect(store.seen, isEmpty);
      store.owner = 'Ann';
      expect(store.seen, isEmpty, reason: 'It is gone, not only hidden');

      store.seen = await reports(['For Ann']);
      store.owner = null;
      expect(store.seen, isEmpty);
      store.close();
    });
  }

  test('keeps nothing for later without a store, and says so', () {
    final store = NoStore();
    expect(store.keeps, isFalse);
    expect(() => store.addWaiting('Ann', report('Pothole')), throwsUnsupportedError);
    expect(store.waiting('Ann'), isEmpty);
  });

  test('puts a broken file aside and starts anew', () async {
    openFile(path)
      ..addWaiting('Ann', report('Pothole'))
      ..close();
    final whole = File(path).readAsBytesSync();
    for (final (name, bytes) in [
      ('no database', Uint8List.fromList(List.filled(5000, 65))),
      ('broken in the middle', Uint8List.fromList(whole)..fillRange(4096, whole.length, 7)),
      ('cut off', whole.sublist(0, whole.length ~/ 2)),
    ]) {
      File(path).writeAsBytesSync(bytes);
      var store = openFile(path);
      expect(store.keeps, isTrue, reason: name);
      expect(waiting(store, 'Ann'), isEmpty, reason: name);
      store
        ..addWaiting('Ann', report('Lamp'))
        ..close();
      store = openFile(path);
      expect(waiting(store, 'Ann'), ['Lamp'], reason: name);
      store.close();
      expect(File('$path.broken').readAsBytesSync(), bytes, reason: name);
    }
  });

  test('puts the file of a newer app aside', () {
    sqlite3.open(path)
      ..userVersion = 99
      ..close();
    final store = openFile(path);
    expect(store.keeps, isTrue);
    store
      ..addWaiting('Ann', report('Lamp'))
      ..close();
    final aside = sqlite3.open('$path.broken');
    expect(aside.userVersion, 99);
    aside.close();
  });

  test('has a version, for later changes', () {
    openFile(path).close();
    final db = sqlite3.open(path);
    expect(db.userVersion, 1);
    db.close();
  });

  test('forgets what was seen if it can not be read', () async {
    openFile(path)
      ..owner = 'Ann'
      ..seen = await reports(['Pothole'])
      ..close();
    for (final report in ['', '[]', '{"id": 1}']) {
      sqlite3.open(path)
        ..execute('UPDATE seen SET report = ?', [report])
        ..close();
      final store = openFile(path)..owner = 'Ann';
      expect(store.seen, isEmpty);
      store.close();
    }
  });

  test('opens the app where nothing can be written, and leaves the file alone', () async {
    setFolder(null);
    expect((await LocalStore.open()).keeps, isFalse);
    setFolder('${folder.path}/not/there');
    expect((await LocalStore.open()).keeps, isFalse);

    // Another program holds the file.
    openFile(path).close();
    final other = sqlite3.open(path)..execute('BEGIN EXCLUSIVE');
    final store = openFile(path);
    expect(store.keeps, isFalse);
    other
      ..execute('COMMIT')
      ..close();
    expect(File('$path.broken').existsSync(), isFalse);
    expect(openFile(path).keeps, isTrue);
  });

  test('starts with new preferences if the file with the old ones is broken', () async {
    setFolder(folder.path);
    // As the plugins of Linux and Windows do.
    final file = File('${folder.path}/shared_preferences.json')..writeAsStringSync('{"flutter.th');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/shared_preferences');
    messenger.setMockMethodCallHandler(channel, (_) async {
      if (file.existsSync()) throw PlatformException(code: 'broken');
      return <String, Object>{};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect((await openPreferences()).getKeys(), isEmpty);
    expect(File('${file.path}.broken').readAsStringSync(), '{"flutter.th');
  });
}
