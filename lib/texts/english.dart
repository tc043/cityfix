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
  String get findMe => 'My location';
  @override
  String get openLocationSettings => 'Open settings';
  @override
  String get place => 'Place';
  @override
  String get placeOfProblem => 'The place of the problem';
  @override
  String get openMap => 'Open the map';
  @override
  String get mapPicture => 'Map';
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
  String get deleteComment => 'Delete comment';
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
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}
