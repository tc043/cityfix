import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/report_screen.dart';
import '../texts/texts.dart';
import 'avatar.dart';
import 'messages.dart';
import 'place.dart';
import 'report_photo.dart';
import 'status_chip.dart';
import 'vote_button.dart';

/// A report in a list.
class ReportCard extends StatelessWidget {
  const ReportCard(this.report, {super.key});

  final Report report;

  void _open(BuildContext context, {bool atComments = false}) => unawaited(
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ReportScreen(id: report.id, report: report, atComments: atComments),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gray = theme.colorScheme.onSurfaceVariant;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              if (report.photo case final photo?) ReportPhoto(photo, height: 160),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusChip(report.status),
                  Text(
                    describeTime(context.texts, report.createdAt),
                    style: TextStyle(color: gray),
                  ),
                ],
              ),
              Text(
                report.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              PlaceLine.of(report, maxLines: 2),
              Row(
                spacing: 8,
                children: [
                  Avatar(report.author, radius: 12),
                  Expanded(
                    child: Text(
                      report.author.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: gray),
                    ),
                  ),
                  VoteButton(report),
                  MergeSemantics(
                    child: Tooltip(
                      message: context.texts.comments,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: gray),
                        onPressed: () => _open(context, atComments: true),
                        icon: const Icon(Icons.comment_outlined),
                        label: Text('${report.comments}'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
