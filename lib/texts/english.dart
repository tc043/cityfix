import 'package:cityfix_shared/cityfix_shared.dart';

import 'texts.dart';

class EnglishAppTexts extends EnglishTexts implements AppTexts {
  const EnglishAppTexts();

  @override
  String get languageName => 'English';

  // Words on many pages.
  @override
  String get cancel => 'Cancel';
  @override
  String get ok => 'OK';
  @override
  String get close => 'Close';
  @override
  String get tryAgain => 'Try again';
  @override
  String get refresh => 'Refresh';
  @override
  String get delete => 'Delete';
  @override
  String get send => 'Send';
  @override
  String get save => 'Save';
  @override
  String get email => 'Email';
  @override
  String get password => 'Password';
  @override
  String get name => 'Name';

  // What the pages in lib/screens say.
  // (end)

  // What lib/widgets and lib/data say.
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}
