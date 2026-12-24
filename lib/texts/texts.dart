import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/widgets.dart';

import 'english.dart';
import 'malay.dart';

/// All that the app says, together with what it shares with the server. Nothing that people read is
/// written anywhere else in `lib/`.
///
/// Another language is one more class like [EnglishAppTexts], here and in `shared/lib/src/texts/`,
/// and a line in [_all]. The analyzer then names every text that it lacks.
abstract interface class AppTexts implements Texts {
  static const _all = [EnglishAppTexts(), MalayAppTexts()];

  /// The languages that there are, the one for everybody else first.
  static final locales = [for (final texts in _all) Locale(texts.language)];

  static AppTexts of(Locale locale) =>
      _all.firstWhere((texts) => texts.language == locale.languageCode, orElse: () => _all.first);

  /// The name of the language in itself, for the choice.
  String get languageName;

  // Words on many pages.
  String get cancel;
  String get ok;
  String get close;
  String get tryAgain;
  String get refresh;
  String get delete;
  String get send;
  String get save;
  String get email;
  String get password;
  String get name;

  // What the pages in lib/screens say.
  // (end)

  // What lib/widgets and lib/data say.
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}

extension TextsOfContext on BuildContext {
  /// What the app says, in the language of the user. Whoever asks for it in `build` is built again
  /// when that changes.
  AppTexts get texts => AppTexts.of(Localizations.localeOf(this));
}
