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
  /// How long ago something was, from a minute to an hour and from an hour to a day.
  String get justNow;
  String minutesAgo(int minutes);
  String hoursAgo(int hours);
  String get somethingFailed;
  String get mayBeOutOfDate;

  /// Such as "980 of 1000", below a text that is nearly too long.
  String lengthOf(int length, int most);
  String get leaveThisPage;
  String get leave;
  String get entriesLost;
  String get nameHint;
  String get showPassword;
  String get hidePassword;
  String get repeatPassword;
  String get passwordsDiffer;

  String get yourPhoto;
  String get choosePhoto;
  String get takePhoto;
  String get removePhoto;
  String get photoNotReady;
  String get noCamera;
  String get cameraDenied;
  String get photosDenied;
  String get otherPhotoFirst;
  String get photoNotOpened;
  String get photoUnreadable;

  String get locationOff;
  String get locationDenied;
  String get locationNotFound;
  String get locating;
  String get tapWhereProblemIs;
  String get tapIfElsewhere;
  String get thisIsWhereYouAre;
  String get tapToMovePin;
  String get pinInTheMiddle;
  String get findMe;
  String get openLocationSettings;
  String get place;
  String get placeOfProblem;
  String get openMap;
  String get mapPicture;
  String get mapCredit;

  String get enterAddress;
  String get serverNotSafe;
  String serverNotReached(Uri server);
  String serverNotCityFix(Uri server);
  String serverIs(Uri server);
  String get change;
  String get server;
  String get address;
  String get addressHint;
  String get useThisServer;

  String get nothingReported;
  String get nothingReportedByYou;
  String noReportsWith(ReportStatus status);
  String get photo;
  String get photoOfProblem;
  String get photoNotLoaded;
  String votes(int count);
  String get voteForThis;
  String get takeBackVote;

  /// Which one is shown of the reports at one place.
  String numberHere(int number, int count);
  String get previousReport;
  String get nextReport;
  String get openReport;

  String get beingSent;
  String get waitingToBeSent;
  String notAccepted(String reason);
  String get remove;
  String get removeWaiting;
  String get removeWaitingQuestion;
  String get removeWaitingText;
  String get notRemoved;

  String get comments;
  String commentsTitle(int count);
  String get noComments;
  String get writeComment;
  String get commentBeingSent;
  String get deleteComment;
  String get deleteCommentQuestion;
  String get cantBeUndone;

  String get week;
  String get month;
  String get year;
  String get nothingInThisTime;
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
