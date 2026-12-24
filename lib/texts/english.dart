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
  @override
  String get home => 'Home';
  @override
  String get reports => 'Reports';
  @override
  String get map => 'Map';
  @override
  String get profile => 'Profile';
  @override
  String get notices => 'Notices';
  @override
  String get reportProblem => 'Report a problem';
  @override
  String get logIn => 'Log in';
  @override
  String get register => 'Register';
  @override
  String get enterPassword => 'Please enter your password';
  @override
  String get forgotPassword => 'Forgot your password?';
  @override
  String get askForNewPassword =>
      'CityFix sends no email. Please ask whoever runs your CityFix server for a new password.';
  @override
  String get photoNotStored =>
      'Your account is ready, but your photo could not be stored. You can add it in your '
      'profile.';
  @override
  String get unresolved => 'Unresolved';
  @override
  String get reportedLastDay => 'Reported in the last 24 hours';
  @override
  String get resolvedLastDay => 'Resolved in the last 24 hours';
  @override
  String get nothingReportedYet => 'Nothing is reported yet';
  @override
  String get beTheFirst =>
      'Have you seen a hole in the road, or a lamp that is broken? Be the first to report it, '
      'so that it gets fixed.';
  @override
  String get byStatus => 'By status';
  @override
  String get newReports => 'New reports';
  @override
  String reportsInDays(String count, int days, {required String? perDay}) =>
      '$count in $days days: ${perDay ?? 'less than 0.1'} a day on average.';
  @override
  String get monthsNotWhole => 'The first and the last month may not be whole.';
  @override
  String get sort => 'Sort';
  @override
  String get newestFirst => 'Newest first';
  @override
  String get mostVotesFirst => 'Most votes first';
  @override
  String get allReports => 'All';
  @override
  String get myRejected => 'My rejected';
  @override
  String get nothingReportedHere => 'Nothing is reported here.';
  @override
  String onlyNewestOnMap(int count) => 'These are the newest $count. Go closer for all.';
  @override
  String reportOnMap(ReportStatus status) => 'Report, ${this.status(status)}';
  @override
  String reportsOnMap(int count) => '$count reports';
  @override
  String get youAreHere => 'You are here';
  @override
  String get myLocation => 'My location';
  @override
  String get openSettings => 'Open settings';
  @override
  String get report => 'Report';
  @override
  String resolvedOn(String time) => 'Resolved on $time';
  @override
  String get openPhoto => 'Open the photo';
  @override
  String get changeStatus => 'Change status';
  @override
  String get deleteReport => 'Delete this report';
  @override
  String get askDeleteReport => 'Delete this report?';
  @override
  String get deletesCommentsToo => "Its comments and votes go with it. This can't be undone.";
  @override
  String get reportDeleted => 'Report deleted';
  @override
  String get whatIsTheProblem => 'What is the problem?';
  @override
  String get tapThePlace => 'Please tap the map where the problem is.';
  @override
  String get sendReport => 'Send report';
  @override
  String get reportSent => 'Reported. Thank you!';
  @override
  String get reportKept =>
      "Your report can't be sent right now. CityFix keeps it and sends it later.";
  @override
  String get stillSending => 'Your report is still being sent. If that fails, it will be lost.';
  @override
  String get formWillBeLost => 'What you entered here will be lost.';
  @override
  String get newNotice => 'New';
  @override
  String newNotices(int count) => count == 0 ? 'Nothing new' : '$count new';
  @override
  String get noticesOnlyWhileOpen =>
      'Notices come while CityFix is open. It sends nothing to your phone when it is closed.';
  @override
  String get noNoticesYet =>
      'Nothing yet. You will see here when one of your reports gets another status or a '
      'comment.';
  @override
  String commentedOnYourReport(String? name) => '${name ?? 'Somebody'} commented on your report:';
  @override
  String yourReportIsNow(ReportStatus status) => 'Your report is now: ${this.status(status)}';
  @override
  String get yourReports => 'Your reports';
  @override
  String get editProfile => 'Edit profile';
  @override
  String get appearance => 'Appearance';
  @override
  String get light => 'Light';
  @override
  String get dark => 'Dark';
  @override
  String get appLanguage => 'Language';
  @override
  String get asThePhone => 'System';
  @override
  String get logOut => 'Log out';
  @override
  String get askLogOut => 'Log out?';
  @override
  String get canLogInAgain => 'You can log in again at any time.';
  @override
  String reportsStayOnPhone(int count) => count == 1
      ? 'One of your reports is not sent yet. It stays on this phone until you log in here again.'
      : '$count of your reports are not sent yet. They stay on this phone until you log in here '
            'again.';
  @override
  String get changePassword => 'Change password';
  @override
  String get currentPassword => 'Current password';
  @override
  String get enterCurrentPassword => 'Please enter your current password';
  @override
  String get newPassword => 'New password';
  @override
  String get othersWillLogOut => 'All your other devices will be logged out.';
  @override
  String get passwordChanged => 'Your password is changed. Your other devices are logged out.';
  // (end)

  // What lib/widgets and lib/data say.
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}
