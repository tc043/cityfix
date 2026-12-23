import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/outbox.dart';
import 'messages.dart';
import 'place.dart';

/// A report that is only on this phone, until there is a network.
class WaitingCard extends StatelessWidget {
  const WaitingCard(this.report, {super.key});

  final NewReport report;

  Future<void> _remove(BuildContext context) async {
    final outbox = context.read<Outbox>();
    final sure = await confirm(
      context,
      title: 'Remove this report?',
      text: 'It has not been sent yet, and nobody will see it.',
      action: 'Remove',
    );
    if (sure) outbox.remove(report.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gray = theme.colorScheme.onSurfaceVariant;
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
                  if (report.photo case final photo?)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        Uint8List.fromList(photo),
                        height: 100,
                        cacheHeight: 300,
                        gaplessPlayback: true,
                        semanticLabel: 'Photo of the problem',
                      ),
                    ),
                  Row(
                    spacing: 8,
                    children: [
                      Icon(Icons.schedule_send, size: 18, color: theme.colorScheme.primary),
                      Expanded(
                        child: Text(
                          'Waiting to be sent',
                          style: TextStyle(color: theme.colorScheme.primary),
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
              onPressed: () => _remove(context),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}
