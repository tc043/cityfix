import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/device.dart';
import '../data/photo.dart';
import '../texts/texts.dart';

void showMessage(
  BuildContext context,
  String message, {
  bool isError = false,
  SnackBarAction? action,
}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: isError ? TextStyle(color: colors.onErrorContainer) : null),
        backgroundColor: isError ? colors.errorContainer : null,
        action: action,
        // Or it would stay until the user does something, also on other pages.
        persist: false,
        duration: Duration(seconds: action == null ? 4 : 10),
      ),
    );
}

/// What to tell the user about something that went wrong.
String describeError(AppTexts texts, Object error) => switch (error) {
  ApiException(:final message) => message,
  OfflineException() => texts.offline,
  MismatchException(:final appIsOlder) => appIsOlder ? texts.appTooOld : texts.serverTooOld,
  PhotoException(:final message) => message(texts),
  NoPlaceException(:final reason) => reason.message(texts),
  _ => texts.somethingFailed,
};

/// Such as "just now", "5 min ago" or "3 May 2026, 14:05".
String describeTime(AppTexts texts, DateTime time, {DateTime? now}) {
  final past = (now ?? DateTime.now()).difference(time);
  // The clock of a phone may be a little behind that of the server. If it is far behind, only the
  // date is right.
  if (past < const Duration(minutes: -5) || past >= const Duration(days: 1)) {
    return fullTime(texts, time);
  }
  if (past < const Duration(minutes: 1)) return texts.justNow;
  if (past < const Duration(hours: 1)) return texts.minutesAgo(past.inMinutes);
  return texts.hoursAgo(past.inHours);
}

/// Such as "3 May 2026, 14:05".
String fullTime(AppTexts texts, DateTime time) =>
    DateFormat('d MMM y, HH:mm', texts.language).format(time.toLocal());

/// Asks before something that can't be undone.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.texts.cancel),
          ),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;
