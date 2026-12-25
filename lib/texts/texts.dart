import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/widgets.dart';

import 'english.dart';
import 'malay.dart';

/// All that the app says, together with what it shares with the server. Nothing that people read is
/// written anywhere else in `lib/`.
///
/// Another language is one more class like [EnglishAppTexts], here and in `shared/lib/src/texts/`,
/// and a line in [_all]. The analyzer then names every text that it lacks. Only `web/index.html` has
/// words of its own, for while the app loads.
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
  String get place;
  String get placeOfProblem;
  String get openMap;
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
  String deleteComment(String name);
  String get deleteCommentQuestion;
  String get cantBeUndone;

  String get week;
  String get month;
  String get year;
  String get nothingInThisTime;
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  /// The menu of a report.
  String get more;
  String moreAboutComment(String name);

  // The same button is at every report or comment in a list. These are for a screen reader, and
  // start with the [button], which is what somebody says who controls the phone by voice.
  String atReport(String button, String name);
  String atComment(String button, String name);

  /// Next to the name of somebody who speaks for the city.
  String get staff;
  String get reportToStaff;
  String get whatIsWrong;
  String flagReason(FlagReason reason);
  String get yourNote;
  String get thanksForFlag;

  String get block;
  String blockSomebody(String name);
  String askBlock(String name);
  String get blockingMeans;
  String isBlocked(String name);
  String get blockedPeople;
  String get nobodyBlocked;
  String get unblock;
  String unblockSomebody(String name);
  String isUnblocked(String name);

  String get deleteAccount;
  String get deletesAllYouWrote;

  /// For staff, below [deletesAllYouWrote].
  String get staffWorkStays;

  /// [count] reports are only on this phone.
  String waitingGoToo(int count);
  String get accountDeleted;

  String get rules;
  String get registeringAccepts;

  /// All of the page but the contact, each part with its title. Every sentence has to be true of the
  /// code: if you change what CityFix keeps, shows or sends, look here.
  List<({String title, List<String> text})> get rulesText;
  String get questions;

  /// Above how to reach whoever runs the server.
  String get askTheOperator;

  /// The server does not say how to reach whoever runs it.
  String get askWhoGaveAddress;

  // Asked of staff who change or delete something. A note need not be there, but a reason does.
  String get reason;
  String get note;
  String get everyoneReadsReason;
  String get everyoneReadsNote;
  String get authorReadsReason;

  /// Who of the staff changed a status, for the others of them.
  String changedBy(String name);

  // Notices about what staff did.
  String get staffDeletedReport;
  String get staffDeletedComment;

  /// For a notice of a kind that this version does not know.
  String get newsAboutYours;
  String staffSay(String note);

  // What people have reported to the staff.
  String get reportedToStaff;
  String toLookAt(int count);
  String get nothingToLookAt;
  String get commentOnReport;
  String get nothingWrong;
  String get nothingWrongQuestion;
  String get nothingWrongText;

  // Somebody else, as admins see them.
  String get aboutPerson;
  String about(String name);
  String registeredOn(String date);
  String hasWritten(int reports, int comments);
  String get suspend;
  String suspendQuestion(String name);
  String get suspendText;
  String get alsoDeleteAll;
  String get letBackIn;
  String suspendedBecause(String reason);
  String get suspendedPeople;
  String get nobodySuspended;
  // (end)

  // Links, the map and versions that do not fit.
  String get copyLink;
  String get linkCopied;

  /// There is no report in this part of the map with one of these statuses. The user has turned the
  /// others off.
  String nothingHereThatIs(Iterable<ReportStatus> statuses);

  /// Only in a browser, where the app is too old.
  String get loadNewVersion;
  // (end)
}

extension TextsOfContext on BuildContext {
  /// What the app says, in the language of the user. Whoever asks for it in `build` is built again
  /// when that changes.
  AppTexts get texts => AppTexts.of(Localizations.localeOf(this));
}
