import 'package:cityfix_shared/cityfix_shared.dart';

import 'no_store.dart' if (dart.library.io) 'sqlite_store.dart' as platform;

/// What the app keeps on the phone: the reports that wait for a network, and those that the list
/// showed last. Each belongs to an owner: one user on one server.
abstract class LocalStore {
  /// Forgets everything when it is closed. For tests.
  factory LocalStore.inMemory() => platform.openInMemory();

  /// Always gives one, or the app could not open.
  static Future<LocalStore> open() => platform.openStore();

  /// Whether what is added here is still there when the app opens again. If not, nothing can wait.
  bool get keeps;

  /// The reports of [owner] that are not sent yet, oldest first.
  List<NewReport> waiting(String owner);

  /// Keeps a report until it is removed. It throws if there is no room for it.
  void addWaiting(String owner, NewReport report);

  void removeWaiting(String id);

  /// Why the server refused reports of [owner] that waited, by their ID.
  Map<String, String> refused(String owner);

  void setRefused(String id, String reason);

  /// Says who uses the app now, if anyone. It forgets what anybody else has [seen].
  set owner(String? owner);

  /// The reports that the list showed last, to have something to show without a network.
  List<Report> get seen;
  set seen(List<Report> reports);

  void close();
}
