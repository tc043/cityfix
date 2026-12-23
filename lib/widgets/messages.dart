import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/device.dart';
import '../data/photo.dart';

void showMessage(BuildContext context, String message, {bool isError = false}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: isError ? TextStyle(color: colors.onErrorContainer) : null),
        backgroundColor: isError ? colors.errorContainer : null,
      ),
    );
}

/// What to tell the user about something that went wrong.
String describeError(Object error) => switch (error) {
  ApiException(:final message) => message,
  OfflineException() || PhotoException() || NoPlaceException() => '$error',
  _ => 'Something went wrong. Please try again.',
};

/// Such as "just now", "5 min ago" or "3 May 2026, 14:05".
String describeTime(DateTime time, {DateTime? now}) {
  final past = (now ?? DateTime.now()).difference(time);
  if (past < const Duration(minutes: 1)) return 'just now';
  if (past < const Duration(hours: 1)) return '${past.inMinutes} min ago';
  if (past < const Duration(days: 1)) return '${past.inHours} h ago';
  return DateFormat('d MMM y, HH:mm').format(time);
}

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
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;
