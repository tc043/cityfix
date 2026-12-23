import 'package:cityfix_shared/cityfix_shared.dart';

/// In a browser, nothing is kept for later: without a network it can't open the app either.
class LocalStore {
  LocalStore.inMemory();

  static Future<LocalStore> open() async => LocalStore.inMemory();

  final _waiting = <String, List<NewReport>>{};
  List<Report> _seen = const [];

  /// The reports of a user that are not sent yet, oldest first.
  List<NewReport> waiting(String userId) => List.of(_waiting[userId] ?? const []);

  void addWaiting(String userId, NewReport report) =>
      _waiting.putIfAbsent(userId, () => []).add(report);

  void removeWaiting(String id) {
    for (final reports in _waiting.values) {
      reports.removeWhere((report) => report.id == id);
    }
  }

  /// The reports that the list showed last, to have something to show without a network.
  List<Report> get seen => _seen;
  set seen(List<Report> reports) => _seen = List.of(reports);

  void close() {}
}
