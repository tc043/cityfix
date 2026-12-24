import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/outbox.dart';
import 'messages.dart';
import 'place.dart';

/// A report that is only on this phone: until there is a network, or for good if the server has
/// [refused] it.
class WaitingCard extends StatelessWidget {
  const WaitingCard(this.report, {super.key, this.refused});

  final NewReport report;

  /// Why the server does not take it.
  final String? refused;

  Future<void> _remove(BuildContext context) async {
    final outbox = context.read<Outbox>();
    final navigator = Navigator.of(context);
    final sure = await confirm(
      context,
      title: 'Remove this report?',
      text: 'It has not been sent yet, and nobody will see it.',
      action: 'Remove',
    );
    if (!sure) return;
    try {
      await outbox.remove(report.id);
    } on Exception {
      // This card is gone by now.
      if (!navigator.mounted) return;
      showMessage(
        navigator.context,
        'Your report was on its way already, and could not be removed. If it is in the list, '
        'please delete it there.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gray = theme.colorScheme.onSurfaceVariant;
    final color = refused == null ? theme.colorScheme.primary : theme.colorScheme.error;
    final sending = context.select((Outbox outbox) => outbox.isBeingSent(report.id));
    return Card.outlined(
      margin: theme.cardTheme.margin,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  // The same bytes every time: from a copy, it would be decoded again.
                  if (report.photo case final Uint8List photo)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        photo,
                        height: 100,
                        cacheHeight: (100 * MediaQuery.devicePixelRatioOf(context)).round(),
                        semanticLabel: 'Photo of the problem',
                      ),
                    ),
                  Row(
                    spacing: 8,
                    children: [
                      Icon(
                        refused == null ? Icons.schedule_send : Icons.error_outline,
                        size: 18,
                        color: color,
                      ),
                      Expanded(
                        child: Text(
                          sending
                              ? 'Being sent…'
                              : refused == null
                              ? 'Waiting to be sent'
                              : 'Not accepted: $refused',
                          style: TextStyle(color: color),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    report.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  PlaceLine(
                    address: report.address,
                    latitude: report.latitude,
                    longitude: report.longitude,
                    maxLines: 2,
                  ),
                  Text(describeTime(report.createdAt), style: TextStyle(color: gray)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove this report',
              // Once it is there, it can be deleted there.
              onPressed: sending ? null : () => _remove(context),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}
