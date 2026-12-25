import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';
import 'messages.dart';
import 'status_mark.dart';

/// What happened to the status of a report, newest first.
class StatusHistory extends StatelessWidget {
  const StatusHistory(this.changes, {super.key});

  /// Oldest first, as the server has them.
  final List<StatusChange> changes;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      for (final change in changes.reversed)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            StatusMark(change.status),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      context.texts.status(change.status),
                      fullTime(context.texts, change.at),
                      if (change.by case final by?) context.texts.changedBy(by),
                    ].join(' · '),
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  if (change.note case final note?) Text(note),
                ],
              ),
            ),
          ],
        ),
    ],
  );
}
