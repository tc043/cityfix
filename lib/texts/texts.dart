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
  String get home;
  String get reports;
  String get map;
  String get profile;
  String get notices;
  String get reportProblem;

  String get logIn;
  String get register;
  String get enterPassword;
  String get forgotPassword;
  String get askForNewPassword;

  /// After registering.
  String get photoNotStored;

  String get unresolved;
  String get reportedLastDay;
  String get resolvedLastDay;
  String get nothingReportedYet;
  String get beTheFirst;
  String get byStatus;
  String get newReports;

  /// [perDay] is null if it is less than 0.1.
  String reportsInDays(String count, int days, {required String? perDay});
  String get monthsNotWhole;

  String get sort;
  String get newestFirst;
  String get mostVotesFirst;
  String get allReports;
  String get myRejected;

  String get nothingReportedHere;
  String onlyNewestOnMap(int count);

  /// What a screen reader says of a pin.
  String reportOnMap(ReportStatus status);

  /// The same of a group of them, at least two.
  String reportsOnMap(int count);
  String get youAreHere;
  String get myLocation;
  String get openSettings;

  String get report;
  String resolvedOn(String time);
  String get openPhoto;
  String get changeStatus;
  String get deleteReport;
  String get askDeleteReport;
  String get deletesCommentsToo;
  String get reportDeleted;

  String get whatIsTheProblem;
  String get tapThePlace;
  String get sendReport;
  String get reportSent;
  String get reportKept;
  String get stillSending;
  String get formWillBeLost;

  /// The mark of a notice that was not read yet.
  String get newNotice;
  String newNotices(int count);
  String get noticesOnlyWhileOpen;
  String get noNoticesYet;

  /// [name] is null if the person is gone.
  String commentedOnYourReport(String? name);
  String yourReportIsNow(ReportStatus status);

  String get yourReports;
  String get editProfile;
  String get appearance;
  String get light;
  String get dark;
  String get appLanguage;

  /// For the appearance and the language.
  String get asThePhone;
  String get logOut;
  String get askLogOut;
  String get canLogInAgain;

  /// The user logs out, and [count] reports are not sent yet.
  String reportsStayOnPhone(int count);
  String get changePassword;
  String get currentPassword;
  String get enterCurrentPassword;
  String get newPassword;
  String get othersWillLogOut;
  String get passwordChanged;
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
