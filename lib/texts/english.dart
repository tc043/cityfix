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
  @override
  String get justNow => 'just now';
  @override
  String minutesAgo(int minutes) => '$minutes min ago';
  @override
  String hoursAgo(int hours) => '$hours h ago';
  @override
  String get somethingFailed => 'Something went wrong. Please try again.';
  @override
  String get mayBeOutOfDate => 'What you see here may be out of date.';
  @override
  String lengthOf(int length, int most) => '$length of $most';
  @override
  String get leaveThisPage => 'Leave this page?';
  @override
  String get leave => 'Leave';
  @override
  String get entriesLost => 'What you entered here will be lost.';
  @override
  String get nameHint => 'Everyone can see it.';
  @override
  String get showPassword => 'Show the password';
  @override
  String get hidePassword => 'Hide the password';
  @override
  String get repeatPassword => 'Repeat password';
  @override
  String get passwordsDiffer => 'The passwords are not the same';
  @override
  String get yourPhoto => 'Your photo';
  @override
  String get choosePhoto => 'Choose a photo';
  @override
  String get takePhoto => 'Take a photo';
  @override
  String get removePhoto => 'Remove the photo';
  @override
  String get photoNotReady => 'The photo is not ready yet';
  @override
  String get noCamera => 'CityFix finds no camera here.';
  @override
  String get cameraDenied =>
      'CityFix may not use the camera. You can allow it in the settings of your phone.';
  @override
  String get photosDenied =>
      'CityFix may not see your photos. You can allow it in the settings of your phone.';
  @override
  String get otherPhotoFirst => 'Please finish choosing the other photo first.';
  @override
  String get photoNotOpened => "The photo can't be opened. Please try again.";
  @override
  String get photoUnreadable => "CityFix can't open this photo. Please choose another one.";
  @override
  String get locationOff => 'Location is turned off on this device.';
  @override
  String get locationDenied =>
      'CityFix may not use your location. You can allow it in the settings.';
  @override
  String get locationNotFound => "Your location can't be found right now.";
  @override
  String get locating =>
      'Looking for your location. You can also tap the map where the problem is.';
  @override
  String get tapWhereProblemIs => 'Tap the map where the problem is.';
  @override
  String get tapIfElsewhere => 'Tap the map if the problem is somewhere else.';
  @override
  String get thisIsWhereYouAre =>
      'This is where you are. Tap the map if the problem is somewhere else.';
  @override
  String get tapToMovePin => 'Tap the map again to move the pin.';
  @override
  String get pinInTheMiddle => 'Put the pin in the middle';
  @override
  String get place => 'Place';
  @override
  String get placeOfProblem => 'The place of the problem';
  @override
  String get openMap => 'Open the map';
  @override
  String get mapCredit => '© OpenStreetMap contributors';
  @override
  String get enterAddress => 'Please enter an address such as cityfix.example.org';
  @override
  String get serverNotSafe =>
      'Passwords could be read on the way to this server. Its address has to start with https.';
  @override
  String serverNotReached(Uri server) =>
      "Can't reach $server. Is the address right, and is there a network?";
  @override
  String serverNotCityFix(Uri server) => 'What answers at $server is not CityFix.';
  @override
  String serverIs(Uri server) => 'Server: $server';
  @override
  String get change => 'Change';
  @override
  String get server => 'Server';
  @override
  String get address => 'Address';
  @override
  String get addressHint => 'Whoever runs the server knows it.';
  @override
  String get useThisServer => 'Use this server';
  @override
  String get nothingReported => 'Nothing has been reported yet.';
  @override
  String get nothingReportedByYou => 'You have not reported anything yet.';
  @override
  String noReportsWith(ReportStatus status) =>
      'No reports are ${this.status(status).toLowerCase()}.';
  @override
  String get photo => 'Photo';
  @override
  String get photoOfProblem => 'Photo of the problem';
  @override
  String get photoNotLoaded => "The photo can't be loaded.";
  @override
  String votes(int count) => count == 1 ? '1 vote' : '$count votes';
  @override
  String get voteForThis => 'Vote for this';
  @override
  String get takeBackVote => 'Take back your vote';
  @override
  String numberHere(int number, int count) => '$number of $count here';
  @override
  String get previousReport => 'The report before';
  @override
  String get nextReport => 'The next report';
  @override
  String get openReport => 'Open report';
  @override
  String get beingSent => 'Being sent…';
  @override
  String get waitingToBeSent => 'Waiting to be sent';
  @override
  String notAccepted(String reason) => 'Not accepted: $reason';
  @override
  String get remove => 'Remove';
  @override
  String get removeWaiting => 'Remove this report';
  @override
  String get removeWaitingQuestion => 'Remove this report?';
  @override
  String get removeWaitingText => 'It has not been sent yet, and nobody will see it.';
  @override
  String get notRemoved =>
      'Your report was on its way already, and could not be removed. If it is in the list, '
      'please delete it there.';
  @override
  String get comments => 'Comments';
  @override
  String commentsTitle(int count) => 'Comments ($count)';
  @override
  String get noComments => 'No comments yet.';
  @override
  String get writeComment => 'Write a comment';
  @override
  String get commentBeingSent =>
      'Your comment is still being sent. If that fails, it will be lost.';
  @override
  String deleteComment(String name) => 'Delete comment of $name';
  @override
  String get deleteCommentQuestion => 'Delete this comment?';
  @override
  String get cantBeUndone => "This can't be undone.";
  @override
  String get week => 'Week';
  @override
  String get month => 'Month';
  @override
  String get year => 'Year';
  @override
  String get nothingInThisTime => 'Nobody reported anything in this time.';
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  @override
  String get more => 'More';
  @override
  String moreAboutComment(String name) => 'More about the comment of $name';
  @override
  String atReport(String button, String name) => '$button: report of $name';
  @override
  String atComment(String button, String name) => '$button: comment of $name';
  @override
  String get staff => 'Staff';
  @override
  String get reportToStaff => 'Report to staff';
  @override
  String get whatIsWrong => 'What is wrong with it?';
  @override
  String get reason => 'Reason';
  @override
  String get note => 'Note';
  @override
  String get everyoneReadsReason => 'Everyone who can see the report can read your reason.';
  @override
  String get everyoneReadsNote => 'You can add a note for everyone who can see the report.';
  @override
  String get authorReadsReason => 'Whoever wrote it will read your reason.';
  @override
  String changedBy(String name) => 'by $name';
  @override
  String get staffDeletedReport => 'The staff deleted your report:';
  @override
  String get staffDeletedComment => 'The staff deleted your comment:';
  @override
  String get newsAboutYours => 'There is news about what you wrote:';
  @override
  String staffSay(String note) => 'Staff: $note';
  @override
  String get reportedToStaff => 'Reported to staff';
  @override
  String toLookAt(int count) => count == 0 ? 'Nothing to look at' : '$count to look at';
  @override
  String get nothingToLookAt =>
      'Nothing to look at. When somebody reports a post to the staff, you find it here.';
  @override
  String get commentOnReport => 'Comment on this report:';
  @override
  String flagReason(FlagReason reason) => switch (reason) {
    FlagReason.spam => 'It is advertising or spam',
    FlagReason.offensive => 'It insults or threatens somebody',
    FlagReason.private => 'It shows something private',
    FlagReason.wrong => 'It is not true, or in the wrong place',
    FlagReason.other => 'Something else',
  };
  @override
  String get yourNote => 'Your note';
  @override
  String get thanksForFlag => 'Thank you. The staff will look at it.';
  @override
  String get block => 'Block';
  @override
  String blockSomebody(String name) => 'Block $name';
  @override
  String askBlock(String name) => 'Block $name?';
  @override
  String get blockingMeans =>
      'You will no longer see their reports and comments, nor get notices of them. They are not '
      'told, and still see what you write. You can take this back in your profile.';
  @override
  String isBlocked(String name) => '$name is blocked';
  @override
  String get blockedPeople => 'Blocked people';
  @override
  String get nobodyBlocked =>
      'You have blocked nobody. You can do that in the menu of a report or a comment.';
  @override
  String get unblock => 'Unblock';
  @override
  String unblockSomebody(String name) => 'Unblock $name';
  @override
  String isUnblocked(String name) => '$name is no longer blocked';
  @override
  String get deleteAccount => 'Delete account';
  @override
  String get deletesAllYouWrote =>
      'This deletes your account and all that you wrote: your reports with their photos, votes '
      'and comments, and what you wrote and voted for elsewhere.';
  @override
  String get staffWorkStays => 'What you did as one of the staff stays, without your name.';
  @override
  String waitingGoToo(int count) => count == 1
      ? 'One report that is only on this phone goes too. It will not be sent.'
      : '$count reports that are only on this phone go too. They will not be sent.';
  @override
  String get accountDeleted => 'Your account is deleted, with all that you wrote.';
  @override
  String get rules => 'Rules and privacy';
  @override
  String get registeringAccepts => 'By registering, you accept the rules.';
  @override
  List<({String title, List<String> text})> get rulesText => [
    (
      title: 'What belongs here',
      text: [
        'CityFix is for what is broken or dirty in public places, such as a hole in the road or a '
            'full bin.',
        'Please post no insults, threats, hate, nudity or advertising, nothing that you know is '
            'untrue, and nothing against the law. Leave out what is private about others: names, '
            'faces, number plates, phone numbers.',
      ],
    ),
    (
      title: 'What you can do about bad posts',
      text: [
        'When you open a report of somebody else, it has a menu with three dots, and so has each '
            'comment of others. “$reportToStaff” tells the staff about it. They see the reason and '
            'your note, but CityFix does not tell them who you are.',
        'If you block somebody, their reports and comments are gone from your lists and your map, '
            'and you get no notices of them. They are not told, and still see what you write. Staff '
            "can't block anybody, and nobody can block staff.",
      ],
    ),
    (
      title: 'What the staff do',
      text: [
        'Whoever runs this server chooses the staff. Next to their names at comments, it says '
            '“$staff”.',
        'They can delete what others wrote, but have to give a reason, and the author is told.',
        "Admins can also suspend people who break these rules. Whoever is suspended can't log in, "
            'is told the reason when they try, and loses their votes. Admins can also delete all '
            'that they wrote.',
      ],
    ),
    (
      title: 'What CityFix keeps about you',
      text: [
        'On the server: your name, email address and photo, when you registered and last used '
            'CityFix, your reports, comments, votes and notices, whom you block, what you report to '
            'the staff, and the reason if you are suspended. Your password itself is not kept, but '
            'only what it takes to check it.',
        'To stop abuse, the server also counts how often one network address registers, votes or '
            'gets a password wrong. This is only in its memory, and not in a file.',
        'If you allow it, CityFix uses the location of your device to put the pin of a report '
            'there, and to start the map there. The server learns the place of the reports that you '
            'send, and which part of the map you look at.',
        'Before a photo is sent, CityFix takes out what the camera wrote into it, such as where and '
            'when it was taken.',
        'On this device: your login with your name and email address, your settings, and where the '
            'device was found last. The app for phones and computers also keeps pictures of the map, '
            'the reports that the list showed last, and those that wait to be sent.',
      ],
    ),
    (
      title: 'Who sees it',
      text: [
        'Anyone can register. Whoever has an account sees your name, your photo, your comments, '
            'and your reports with their photo, place and time. They see how many votes a report '
            'has, but not whose.',
        'A report that was rejected is only shown to the staff and to whoever sent it. Your email '
            'address is only shown to you and to admins.',
        'Whoever has the address of a photo can see it without an account, but nobody can guess '
            'that address.',
        'Whoever runs this server can see all that is kept on it.',
      ],
    ),
    (
      title: 'What others learn',
      text: [
        'The pictures of the map come from OpenStreetMap. It learns your network address and which '
            'part of the map you look at.',
        'On a phone, a service of the phone finds the address of a place, often one of Google or '
            'Apple. It learns that place.',
        'In a browser, the font for some letters, such as Chinese ones and emoji, comes from '
            'Google. It learns your network address.',
        'CityFix sends nothing to anybody else, and shows no advertising.',
      ],
    ),
    (
      title: 'How to delete it',
      text: [
        'You can delete your own reports and comments on the page of the report.',
        'To delete your account, log in, choose “$deleteAccount” in your profile, and enter your '
            "password. It goes at once, with all that you wrote. This can't be undone. Only what you "
            'did as one of the staff stays, without your name.',
        "If you can't log in, ask whoever runs this server. Backups that they made before still "
            'have what you deleted.',
      ],
    ),
  ];
  @override
  String get questions => 'Questions';
  @override
  String get askTheOperator => 'This is how you reach whoever runs this server:';
  @override
  String get askWhoGaveAddress => 'Please ask whoever gave you the address of this server.';
  @override
  String get nothingWrong => 'Nothing wrong';
  @override
  String get nothingWrongQuestion => 'Is nothing wrong with this?';
  @override
  String get nothingWrongText =>
      'It stays where it is, and what people have reported about it goes from this list.';
  @override
  String get aboutPerson => 'About this person';
  @override
  String about(String name) => 'About $name';
  @override
  String registeredOn(String date) => 'Registered on $date';
  @override
  String hasWritten(int reports, int comments) =>
      '$reports ${reports == 1 ? 'report' : 'reports'}, '
      '$comments ${comments == 1 ? 'comment' : 'comments'}';
  @override
  String get suspend => 'Suspend';
  @override
  String suspendQuestion(String name) => 'Suspend $name?';
  @override
  String get suspendText =>
      "They are logged out everywhere and can't log in any more. When they try, they read your "
      'reason. Their votes go, and what they have reported to the staff.';
  @override
  String get alsoDeleteAll => 'Also delete all that they wrote';
  @override
  String get letBackIn => 'Let them back in';
  @override
  String suspendedBecause(String reason) => 'Suspended: $reason';
  @override
  String get suspendedPeople => 'Suspended people';
  @override
  String get nobodySuspended => 'Nobody is suspended.';
  // (end)

  // Links, the map and versions that do not fit.
  @override
  String get copyLink => 'Copy link';
  @override
  String get linkCopied => 'Link copied';
  @override
  String nothingHereThatIs(Iterable<ReportStatus> statuses) =>
      'Nothing here is ${statuses.map((one) => status(one).toLowerCase()).join(' or ')}.';
  @override
  String get loadNewVersion => 'Load the new version';
  // (end)
}
