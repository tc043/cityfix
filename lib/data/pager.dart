import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/foundation.dart';

/// A long list that comes page after page. An answer to an old question never replaces a newer one.
class Pager<T> extends ChangeNotifier {
  Pager({required this.ask, required this.idOf});

  /// Gets the page that follows this one, or the first.
  final Future<Page<T>> Function(String? after) ask;

  /// What tells two items apart.
  final Object Function(T item) idOf;

  List<T>? _items;
  String? _next;
  Object? _error;
  Object? _moreError;
  bool _loading = false;

  /// Goes up with every [load], so that a late answer to an earlier one is known as such.
  int _question = 0;

  /// What is loaded, or null before the first answer.
  List<T>? get items => _items;

  /// Why the last [load] failed. What was loaded before is still in [items].
  Object? get error => _error;

  /// Why the last [loadMore] failed.
  Object? get moreError => _moreError;
  bool get hasMore => _next != null;
  bool get loading => _loading;

  /// Loads the list again, as far as it was loaded, so that it keeps its place on the screen.
  Future<void> load() async {
    final question = ++_question;
    final length = _items?.length ?? 0;
    _loading = true;
    notifyListeners();
    try {
      final found = <T>[];
      String? next;
      do {
        final page = await ask(next);
        if (question != _question) return;
        _append(found, page.items);
        next = page.next;
      } while (next != null && found.length < length);
      _items = found;
      _next = next;
      _error = _moreError = null;
    } on Exception catch (error) {
      if (question != _question) return;
      _error = error;
    }
    _loading = false;
    notifyListeners();
  }

  /// Loads the next page. After an error, only if the user wants it [again].
  Future<void> loadMore({bool again = false}) async {
    if (_loading || !hasMore || (_moreError != null && !again)) return;
    final question = _question;
    _loading = true;
    _moreError = null;
    notifyListeners();
    try {
      final page = await ask(_next);
      if (question != _question) return;
      _append(_items!, page.items);
      _next = page.next;
    } on Exception catch (error) {
      if (question != _question) return;
      _moreError = error;
    }
    _loading = false;
    notifyListeners();
  }

  /// Shows these until the first answer comes.
  void startWith(List<T> items) => _items = List.of(items);

  /// Forgets everything, before a [load] that asks for something else.
  void clear() {
    _question++;
    _items = null;
    _next = null;
    _error = _moreError = null;
    _loading = false;
  }

  /// Puts it at the top, also if it is in the list already.
  void addFirst(T item) => _change([
    item,
    for (final other in _items ?? <T>[])
      if (idOf(other) != idOf(item)) other,
  ]);

  bool has(T item) => _items?.any((other) => idOf(other) == idOf(item)) ?? false;

  /// Puts it in the place of the one that is in the list.
  void replace(T item) =>
      _change([for (final other in _items ?? <T>[]) idOf(other) == idOf(item) ? item : other]);

  void remove(T item) => _change([
    for (final other in _items ?? <T>[])
      if (idOf(other) != idOf(item)) other,
  ]);

  void _change(List<T> items) {
    _items = items;
    notifyListeners();
    // What is on its way may not know of this change yet.
    if (_loading) unawaited(load());
  }

  /// While others vote, a report can move from one page to the next, and come twice.
  void _append(List<T> items, List<T> more) {
    final known = {for (final item in items) idOf(item)};
    items.addAll(more.where((item) => known.add(idOf(item))));
  }

  @override
  void dispose() {
    _question++;
    super.dispose();
  }
}
