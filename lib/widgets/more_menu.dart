import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/local_store.dart';
import '../data/notices.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import 'flag_dialog.dart';

/// What somebody can do about a report of another person, or about a [comment] on it.
class MoreMenu extends StatelessWidget {
  const MoreMenu(this.report, {super.key, this.comment, required this.onBlock});

  final Report report;
  final Comment? comment;

  /// Called with the author. Null while something else is being done.
  final ValueChanged<Person>? onBlock;

  @override
  Widget build(BuildContext context) {
    final author = comment?.author ?? report.author;
    final isStaff = context.select((Session session) => session.account?.role.isStaff ?? false);
    return PopupMenuButton<VoidCallback>(
      tooltip: comment == null ? context.texts.more : context.texts.moreAboutComment(author.name),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => unawaited(showFlagDialog(context, report, comment: comment)),
          child: Text(context.texts.reportToStaff),
        ),
        // The city has to see what people write, and they have to hear from the city.
        if (!isStaff && !author.isStaff)
          PopupMenuItem(
            enabled: onBlock != null,
            value: () => onBlock?.call(author),
            child: Text(
              context.texts.blockSomebody(author.name),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

/// Blocks somebody, or no longer if [on] is false. The caller lets the pages load again: the server
/// leaves out what they wrote.
Future<void> setBlocked(BuildContext context, Person person, {required bool on}) async {
  final client = context.read<Session>().client;
  final store = context.read<LocalStore>();
  final notices = context.read<Notices>();
  try {
    await (on ? client.block(person.id) : client.unblock(person.id));
  } on ApiException catch (error) {
    // They have deleted their account, and all that they wrote is gone as well.
    if (error.statusCode != 404) rethrow;
  }
  // Or a list that opens later would show them again until the server has answered.
  if (on) store.seen = [...store.seen.where((report) => report.author.id != person.id)];
  // Without an answer, it asks again within a minute.
  notices.refresh().ignore();
}
