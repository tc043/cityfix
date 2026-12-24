import 'package:cityfix_server/testing.dart';
import 'package:cityfix_shared/cityfix_shared.dart';

var _count = 0;

/// Puts a report straight into the database, to have one of long ago. It belongs to the user who
/// joined last, and gives its ID.
String addReport(
  TestServer server, {
  ReportStatus status = ReportStatus.pending,
  DateTime? at,
  DateTime? resolvedAt,
  double latitude = 3.139,
  double longitude = 101.6869,
  String description = 'Hole in the road',
  String? address = 'Jalan Ampang, Kuala Lumpur',
}) {
  final id = 'report-${'${_count++}'.padLeft(12, '0')}';
  final created = at ?? DateTime.now();
  final resolved = status == ReportStatus.resolved ? resolvedAt ?? created : null;
  server.db.execute(
    '''
    INSERT INTO reports
      (id, user_id, description, latitude, longitude, address, status, created_at, resolved_at)
    VALUES (?, (SELECT id FROM users ORDER BY rowid DESC LIMIT 1), ?, ?, ?, ?, ?, ?, ?)
    ''',
    [
      id,
      description,
      latitude,
      longitude,
      address,
      status.code,
      created.millisecondsSinceEpoch,
      resolved?.millisecondsSinceEpoch,
    ],
  );
  return id;
}
