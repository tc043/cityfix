import '../models.dart';
import 'texts.dart';

class EnglishTexts extends Texts {
  const EnglishTexts();

  @override
  String get language => 'en';

  @override
  String status(ReportStatus status) => switch (status) {
    ReportStatus.pending => 'Pending',
    ReportStatus.inProgress => 'In progress',
    ReportStatus.resolved => 'Resolved',
    ReportStatus.rejected => 'Rejected',
    ReportStatus.other => 'Other',
  };
  @override
  String role(Role role) => switch (role) {
    Role.user => 'User',
    Role.moderator => 'Moderator',
    Role.admin => 'Admin',
  };

  @override
  String get enterName => 'Please enter your name';
  @override
  String get invalidEmail => 'Please enter a valid email address';
  @override
  String get emailTooLong => 'This email address is too long';
  @override
  String passwordTooShort(int least) => 'The password needs at least $least characters';
  @override
  String get passwordTooLong => 'This password is too long';
  @override
  String get describeProblem => 'Please describe the problem';
  @override
  String get writeSomething => 'Please write something';
  @override
  String get sayWhy => 'Please say why';
  @override
  String get placeNotOnMap => 'This place is not on the map';
  @override
  String tooLong(int most) => 'Please use at most $most characters';

  @override
  String get offline => "Can't reach CityFix. Please check your connection.";
  @override
  String get appTooOld => 'This version of CityFix is too old. Please update the app.';
  @override
  String get serverTooOld =>
      'This app is newer than the CityFix server. Please ask whoever runs the server to update it.';

  @override
  String get logInAgain => 'Please log in again';
  @override
  String get notAllowed => "You can't do that";
  @override
  String get reportGone => 'This report is no longer there';
  @override
  String get commentGone => 'This comment is no longer there';
  @override
  String get personGone => 'This person is no longer there';
  @override
  String get nothingHere => 'There is nothing here';
  @override
  String get busy => 'CityFix is very busy. Please try again in a minute.';
  @override
  String get somethingWrong => 'Something went wrong on the server. Please try again.';
  @override
  String get wrongLogin => 'The email or password is wrong';
  @override
  String suspended(String reason, String? contact) =>
      'Your account is suspended: $reason${contact == null ? '' : '\nQuestions? $contact'}';
  @override
  String get emailTaken => 'There is an account with this email already';
  @override
  String get wrongPassword => 'This is not your password';
  @override
  String get tooManyTries => 'Too many tries. Please wait a quarter of an hour.';
  @override
  String get tooMuchToday => 'This is a lot for one day. Please go on tomorrow.';
  @override
  String get choosePlace => 'Please choose a place';
  @override
  String get outsideArea => 'This place is outside the area that CityFix is for here';
  @override
  String get photoTooLarge => 'This photo is too large';
  @override
  String get notAPhoto => 'This is not a photo';
  @override
  String get wrongPhotoType => 'Please choose a JPEG, PNG or WebP photo';
  @override
  String get tooLarge => 'This is too large';
  @override
  String get ownVote => "You can't vote for your own report";
  @override
  String get voteTooSoon => 'You can vote one day after you registered';
  @override
  String get votesFromNetwork =>
      'There were many votes for this from your network today. Please try again tomorrow.';
  @override
  String get staffCantBlock => 'Staff have to see what everyone writes';
  @override
  String get cantBlockStaff => "You can't block staff";
  @override
  String get cantSuspendStaff => "Staff can't be suspended";
}
