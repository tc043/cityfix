import '../models.dart';
import 'english.dart';
import 'malay.dart';

/// Something to say, for whoever knows in which language.
typedef Words = String Function(Texts texts);

/// What the server says to people, and what both the server and the app do. The app has more to say:
/// see `lib/texts/texts.dart`.
///
/// Another language is one more class like [EnglishTexts], here and there, and a line in [_all].
/// The analyzer then names every text that it lacks.
abstract class Texts {
  const Texts();

  static const _all = <String, Texts>{'en': EnglishTexts(), 'ms': MalayTexts()};

  /// The first language in [wanted] that there is, or English. It is what a browser or a phone
  /// sends, such as `ms-MY,ms;q=0.9,en;q=0.8`: the most wanted one comes first.
  static Texts of(String? wanted) {
    for (final part in (wanted ?? '').split(',')) {
      final code = part.split(RegExp('[-_;]')).first.trim().toLowerCase();
      if (_all[code] case final texts?) return texts;
    }
    return const EnglishTexts();
  }

  /// The code of the language, such as `en`.
  String get language;

  String status(ReportStatus status);
  String role(Role role);

  // What is wrong with what somebody entered.
  String get enterName;
  String get invalidEmail;
  String get emailTooLong;
  String passwordTooShort(int least);
  String get passwordTooLong;
  String get describeProblem;
  String get writeSomething;
  String get sayWhy;
  String get placeNotOnMap;
  String tooLong(int most);

  // Between an app and a server that don't fit.
  String get offline;
  String get appTooOld;
  String get serverTooOld;

  // What the server refuses.
  String get logInAgain;
  String get notAllowed;
  String get reportGone;
  String get commentGone;
  String get personGone;
  String get nothingHere;
  String get busy;
  String get somethingWrong;
  String get wrongLogin;
  String suspended(String reason, String? contact);
  String get emailTaken;
  String get wrongPassword;
  String get tooManyTries;
  String get tooMuchToday;
  String get choosePlace;
  String get outsideArea;
  String get photoTooLarge;
  String get notAPhoto;
  String get wrongPhotoType;
  String get tooLarge;
  String get ownVote;
  String get voteTooSoon;
  String get votesFromNetwork;
  String get staffCantBlock;
  String get cantBlockStaff;
  String get cantSuspendStaff;
}
