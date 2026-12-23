import 'dart:convert';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// What the app keeps on the phone, in SQLite: the reports that wait for a network, and those that
/// the list showed last.
class LocalStore {
  LocalStore._(this._db) {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS waiting (
        number INTEGER PRIMARY KEY,
        id TEXT NOT NULL UNIQUE,
        user_id TEXT NOT NULL,
        description TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        address TEXT,
        created_at INTEGER NOT NULL,
        photo BLOB
      ) STRICT;
      CREATE TABLE IF NOT EXISTS seen (number INTEGER PRIMARY KEY, report TEXT NOT NULL) STRICT;
    ''');
  }

  LocalStore.inMemory() : this._(sqlite3.openInMemory());

  static Future<LocalStore> open() async {
    final folder = await getApplicationSupportDirectory();
    return LocalStore._(sqlite3.open('${folder.path}/cityfix.db'));
  }

  final Database _db;

  /// The reports of a user that are not sent yet, oldest first.
  List<NewReport> waiting(String userId) => [
    for (final row in _db.select('SELECT * FROM waiting WHERE user_id = ? ORDER BY number', [
      userId,
    ]))
      NewReport(
        id: row['id'] as String,
        description: row['description'] as String,
        latitude: row['latitude'] as double,
        longitude: row['longitude'] as double,
        address: row['address'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
        photo: row['photo'] as List<int>?,
      ),
  ];

  void addWaiting(String userId, NewReport report) => _db.execute(
    '''
    INSERT OR IGNORE INTO waiting
      (id, user_id, description, latitude, longitude, address, created_at, photo)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ''',
    [
      report.id,
      userId,
      report.description,
      report.latitude,
      report.longitude,
      report.address,
      report.createdAt.millisecondsSinceEpoch,
      report.photo,
    ],
  );

  void removeWaiting(String id) => _db.execute('DELETE FROM waiting WHERE id = ?', [id]);

  /// The reports that the list showed last, to have something to show without a network.
  List<Report> get seen => [
    for (final row in _db.select('SELECT report FROM seen ORDER BY number'))
      Report.fromJson(jsonDecode(row['report'] as String) as Json),
  ];

  set seen(List<Report> reports) {
    _db.execute('BEGIN');
    _db.execute('DELETE FROM seen');
    for (final report in reports) {
      _db.execute('INSERT INTO seen (report) VALUES (?)', [jsonEncode(report.toJson())]);
    }
    _db.execute('COMMIT');
  }

  void close() => _db.close();
}
