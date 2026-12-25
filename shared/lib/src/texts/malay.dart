import '../models.dart';
import 'texts.dart';

class MalayTexts extends Texts {
  const MalayTexts();

  @override
  String get language => 'ms';

  @override
  String status(ReportStatus status) => switch (status) {
    ReportStatus.pending => 'Menunggu',
    ReportStatus.inProgress => 'Dalam tindakan',
    ReportStatus.resolved => 'Selesai',
    ReportStatus.rejected => 'Ditolak',
    ReportStatus.other => 'Lain-lain',
  };
  @override
  String role(Role role) => switch (role) {
    Role.user => 'Pengguna',
    Role.moderator => 'Moderator',
    Role.admin => 'Pentadbir',
  };

  @override
  String get enterName => 'Sila masukkan nama anda';
  @override
  String get invalidEmail => 'Sila masukkan alamat e-mel yang sah';
  @override
  String get emailTooLong => 'Alamat e-mel ini terlalu panjang';
  @override
  String passwordTooShort(int least) =>
      'Kata laluan mesti mempunyai sekurang-kurangnya $least aksara';
  @override
  String get passwordTooLong => 'Kata laluan ini terlalu panjang';
  @override
  String get describeProblem => 'Sila terangkan masalah itu';
  @override
  String get writeSomething => 'Sila tulis sesuatu';
  @override
  String get sayWhy => 'Sila nyatakan sebabnya';
  @override
  String get placeNotOnMap => 'Tempat ini tiada pada peta';
  @override
  String tooLong(int most) => 'Sila gunakan tidak lebih daripada $most aksara';

  @override
  String get offline => 'CityFix tidak dapat dihubungi. Sila semak sambungan anda.';
  @override
  String get appTooOld => 'Versi CityFix ini terlalu lama. Sila kemas kini aplikasi.';
  @override
  String get serverTooOld =>
      'Aplikasi ini lebih baharu daripada pelayan CityFix. Sila minta pengendali pelayan '
      'mengemas kininya.';

  @override
  String get logInAgain => 'Sila log masuk semula';
  @override
  String get notAllowed => 'Anda tidak boleh berbuat demikian';
  @override
  String get reportGone => 'Laporan ini sudah tiada';
  @override
  String get commentGone => 'Komen ini sudah tiada';
  @override
  String get personGone => 'Orang ini sudah tiada';
  @override
  String get nothingHere => 'Tiada apa-apa di sini';
  @override
  String get busy => 'CityFix sangat sibuk. Sila cuba lagi sebentar lagi.';
  @override
  String get somethingWrong => 'Ada masalah pada pelayan. Sila cuba lagi.';
  @override
  String get wrongLogin => 'E-mel atau kata laluan salah';
  @override
  String suspended(String reason, String? contact) =>
      'Akaun anda digantung: $reason${contact == null ? '' : '\nAda soalan? $contact'}';
  @override
  String get emailTaken => 'Sudah ada akaun dengan e-mel ini';
  @override
  String get wrongPassword => 'Ini bukan kata laluan anda';
  @override
  String get tooManyTries => 'Terlalu banyak percubaan. Sila tunggu suku jam.';
  @override
  String get tooMuchToday => 'Ini sudah banyak untuk satu hari. Sila sambung esok.';
  @override
  String get choosePlace => 'Sila pilih tempat';
  @override
  String get outsideArea => 'Tempat ini di luar kawasan CityFix di sini';
  @override
  String get photoTooLarge => 'Foto ini terlalu besar';
  @override
  String get notAPhoto => 'Ini bukan foto';
  @override
  String get wrongPhotoType => 'Sila pilih foto JPEG, PNG atau WebP';
  @override
  String get tooLarge => 'Ini terlalu besar';
  @override
  String get ownVote => 'Anda tidak boleh mengundi laporan sendiri';
  @override
  String get voteTooSoon => 'Anda boleh mengundi sehari selepas mendaftar';
  @override
  String get votesFromNetwork =>
      'Hari ini sudah banyak undian untuk laporan ini daripada rangkaian anda. Sila cuba lagi esok.';
  @override
  String get staffCantBlock => 'Kakitangan perlu melihat apa yang ditulis oleh semua orang';
  @override
  String get cantBlockStaff => 'Anda tidak boleh menyekat kakitangan';
  @override
  String get cantSuspendStaff => 'Akaun kakitangan tidak boleh digantung';
}
