import 'package:cityfix_shared/cityfix_shared.dart';

import 'local_store.dart';

Future<LocalStore> openStore() async => NoStore();
LocalStore openInMemory() => NoStore();

/// There are no files here.
Future<void> putAside(String name) async {}

/// For a browser, which can throw away what a page keeps, and does not open the app without a
/// network either. Also for a device where nothing can be written.
class NoStore implements LocalStore {
  String? _owner;

  @override
  bool get keeps => false;

  @override
  List<NewReport> waiting(String owner) => const [];

  @override
  void addWaiting(String owner, NewReport report) =>
      throw UnsupportedError('Nothing can wait here');

  @override
  void removeWaiting(String id) {}

  @override
  Map<String, String> refused(String owner) => const {};

  @override
  void setRefused(String id, String reason) {}

  @override
  set owner(String? owner) {
    if (owner != _owner) seen = const [];
    _owner = owner;
  }

  @override
  List<Report> seen = const [];

  @override
  void close() {}
}
