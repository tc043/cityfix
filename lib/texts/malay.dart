import 'package:cityfix_shared/cityfix_shared.dart';

import 'texts.dart';

class MalayAppTexts extends MalayTexts implements AppTexts {
  const MalayAppTexts();

  @override
  String get languageName => 'Bahasa Melayu';

  // Words on many pages.
  @override
  String get cancel => 'Batal';
  @override
  String get ok => 'OK';
  @override
  String get close => 'Tutup';
  @override
  String get tryAgain => 'Cuba lagi';
  @override
  String get refresh => 'Muat semula';
  @override
  String get delete => 'Padam';
  @override
  String get send => 'Hantar';
  @override
  String get save => 'Simpan';
  @override
  String get email => 'E-mel';
  @override
  String get password => 'Kata laluan';
  @override
  String get name => 'Nama';

  // What the pages in lib/screens say.
  @override
  String get home => 'Utama';
  @override
  String get reports => 'Laporan';
  @override
  String get map => 'Peta';
  @override
  String get profile => 'Profil';
  @override
  String get notices => 'Makluman';
  @override
  String get reportProblem => 'Laporkan masalah';
  @override
  String get logIn => 'Log masuk';
  @override
  String get register => 'Daftar';
  @override
  String get enterPassword => 'Sila masukkan kata laluan anda';
  @override
  String get forgotPassword => 'Lupa kata laluan?';
  @override
  String get askForNewPassword =>
      'CityFix tidak menghantar e-mel. Sila minta kata laluan baharu daripada pengendali '
      'pelayan CityFix anda.';
  @override
  String get photoNotStored =>
      'Akaun anda sudah sedia, tetapi foto anda tidak dapat disimpan. Anda boleh menambahnya '
      'dalam profil anda.';
  @override
  String get unresolved => 'Belum selesai';
  @override
  String get reportedLastDay => 'Dilaporkan dalam 24 jam lalu';
  @override
  String get resolvedLastDay => 'Diselesaikan dalam 24 jam lalu';
  @override
  String get nothingReportedYet => 'Belum ada laporan';
  @override
  String get beTheFirst =>
      'Ternampak lubang di jalan atau lampu yang rosak? Jadilah orang pertama yang '
      'melaporkannya supaya dapat dibaiki.';
  @override
  String get byStatus => 'Mengikut status';
  @override
  String get newReports => 'Laporan baharu';
  @override
  String reportsInDays(String count, int days, {required String? perDay}) =>
      '$count dalam $days hari: purata ${perDay ?? 'kurang daripada 0.1'} sehari.';
  @override
  String get monthsNotWhole => 'Bulan pertama dan bulan terakhir mungkin tidak penuh.';
  @override
  String get sort => 'Isih';
  @override
  String get newestFirst => 'Terbaharu dahulu';
  @override
  String get mostVotesFirst => 'Undian terbanyak dahulu';
  @override
  String get allReports => 'Semua';
  @override
  String get myRejected => 'Laporan saya yang ditolak';
  @override
  String get nothingReportedHere => 'Tiada laporan di sini.';
  @override
  String onlyNewestOnMap(int count) =>
      'Ini $count laporan terbaharu. Zum masuk untuk melihat semuanya.';
  @override
  String reportOnMap(ReportStatus status) => 'Laporan, ${this.status(status)}';
  @override
  String reportsOnMap(int count) => '$count laporan';
  @override
  String get youAreHere => 'Anda di sini';
  @override
  String get myLocation => 'Lokasi saya';
  @override
  String get openSettings => 'Buka tetapan';
  @override
  String get report => 'Laporan';
  @override
  String resolvedOn(String time) => 'Selesai pada $time';
  @override
  String get openPhoto => 'Buka foto';
  @override
  String get changeStatus => 'Tukar status';
  @override
  String get deleteReport => 'Padam laporan ini';
  @override
  String get askDeleteReport => 'Padam laporan ini?';
  @override
  String get deletesCommentsToo =>
      'Komen dan undiannya juga akan dipadam. Tindakan ini tidak boleh dibatalkan.';
  @override
  String get reportDeleted => 'Laporan sudah dipadam';
  @override
  String get whatIsTheProblem => 'Apakah masalahnya?';
  @override
  String get tapThePlace => 'Sila ketik tempat masalah itu pada peta.';
  @override
  String get sendReport => 'Hantar laporan';
  @override
  String get reportSent => 'Laporan sudah dihantar. Terima kasih!';
  @override
  String get reportKept =>
      'Laporan anda tidak dapat dihantar sekarang. CityFix menyimpannya dan akan menghantarnya '
      'kemudian.';
  @override
  String get stillSending =>
      'Laporan anda masih sedang dihantar. Jika gagal, laporan itu akan hilang.';
  @override
  String get formWillBeLost => 'Apa yang anda isi di sini akan hilang.';
  @override
  String get newNotice => 'Baharu';
  @override
  String newNotices(int count) => count == 0 ? 'Tiada yang baharu' : '$count baharu';
  @override
  String get noticesOnlyWhileOpen =>
      'Makluman hanya masuk semasa CityFix dibuka. CityFix tidak menghantar apa-apa ke telefon '
      'anda semasa ditutup.';
  @override
  String get noNoticesYet =>
      'Belum ada apa-apa. Anda akan nampak di sini apabila status laporan anda berubah atau '
      'laporan anda mendapat komen.';
  @override
  String commentedOnYourReport(String? name) =>
      '${name ?? 'Seseorang'} memberikan komen pada laporan anda:';
  @override
  String yourReportIsNow(ReportStatus status) =>
      'Status laporan anda sekarang: ${this.status(status)}';
  @override
  String get yourReports => 'Laporan anda';
  @override
  String get editProfile => 'Edit profil';
  @override
  String get appearance => 'Penampilan';
  @override
  String get light => 'Cerah';
  @override
  String get dark => 'Gelap';
  @override
  String get appLanguage => 'Bahasa';
  @override
  String get asThePhone => 'Sistem';
  @override
  String get logOut => 'Log keluar';
  @override
  String get askLogOut => 'Log keluar?';
  @override
  String get canLogInAgain => 'Anda boleh log masuk semula pada bila-bila masa.';
  @override
  String reportsStayOnPhone(int count) =>
      '$count laporan anda belum dihantar. Laporan itu kekal dalam telefon ini sehingga anda '
      'log masuk semula di sini.';
  @override
  String get changePassword => 'Tukar kata laluan';
  @override
  String get currentPassword => 'Kata laluan semasa';
  @override
  String get enterCurrentPassword => 'Sila masukkan kata laluan semasa anda';
  @override
  String get newPassword => 'Kata laluan baharu';
  @override
  String get othersWillLogOut => 'Semua peranti anda yang lain akan dilog keluar.';
  @override
  String get passwordChanged =>
      'Kata laluan anda sudah ditukar. Peranti anda yang lain sudah dilog keluar.';
  // (end)

  // What lib/widgets and lib/data say.
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}
