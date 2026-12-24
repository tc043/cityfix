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
  // (end)

  // What lib/widgets and lib/data say.
  @override
  String get justNow => 'baru sahaja';
  @override
  String minutesAgo(int minutes) => '$minutes minit lalu';
  @override
  String hoursAgo(int hours) => '$hours jam lalu';
  @override
  String get somethingFailed => 'Ada masalah. Sila cuba lagi.';
  @override
  String get mayBeOutOfDate => 'Maklumat di sini mungkin bukan yang terkini.';
  @override
  String lengthOf(int length, int most) => '$length daripada $most';
  @override
  String get leaveThisPage => 'Tinggalkan halaman ini?';
  @override
  String get leave => 'Tinggalkan';
  @override
  String get entriesLost => 'Apa yang anda isi di sini akan hilang.';
  @override
  String get nameHint => 'Semua orang boleh melihatnya.';
  @override
  String get showPassword => 'Tunjukkan kata laluan';
  @override
  String get hidePassword => 'Sembunyikan kata laluan';
  @override
  String get repeatPassword => 'Ulang kata laluan';
  @override
  String get passwordsDiffer => 'Kedua-dua kata laluan tidak sama';
  @override
  String get yourPhoto => 'Foto anda';
  @override
  String get choosePhoto => 'Pilih foto';
  @override
  String get takePhoto => 'Ambil foto';
  @override
  String get removePhoto => 'Buang foto';
  @override
  String get photoNotReady => 'Foto itu belum sedia';
  @override
  String get noCamera => 'CityFix tidak menemui kamera di sini.';
  @override
  String get cameraDenied =>
      'CityFix tidak dibenarkan menggunakan kamera. Anda boleh membenarkannya dalam tetapan '
      'telefon anda.';
  @override
  String get photosDenied =>
      'CityFix tidak dibenarkan melihat foto anda. Anda boleh membenarkannya dalam tetapan '
      'telefon anda.';
  @override
  String get otherPhotoFirst => 'Sila habiskan memilih foto yang satu lagi dahulu.';
  @override
  String get photoNotOpened => 'Foto itu tidak dapat dibuka. Sila cuba lagi.';
  @override
  String get photoUnreadable => 'CityFix tidak dapat membuka foto ini. Sila pilih foto lain.';
  @override
  String get locationOff => 'Lokasi dimatikan pada peranti ini.';
  @override
  String get locationDenied =>
      'CityFix tidak dibenarkan menggunakan lokasi anda. Anda boleh membenarkannya dalam '
      'tetapan.';
  @override
  String get locationNotFound => 'Lokasi anda tidak dapat ditemui sekarang.';
  @override
  String get locating =>
      'Sedang mencari lokasi anda. Anda juga boleh mengetik peta di tempat masalah itu.';
  @override
  String get tapWhereProblemIs => 'Ketik peta di tempat masalah itu.';
  @override
  String get tapIfElsewhere => 'Ketik peta jika masalah itu di tempat lain.';
  @override
  String get thisIsWhereYouAre =>
      'Anda berada di sini. Ketik peta jika masalah itu di tempat lain.';
  @override
  String get tapToMovePin => 'Ketik peta sekali lagi untuk mengalihkan pin.';
  @override
  String get pinInTheMiddle => 'Letakkan pin di tengah';
  @override
  String get findMe => 'Lokasi saya';
  @override
  String get openLocationSettings => 'Buka tetapan';
  @override
  String get place => 'Tempat';
  @override
  String get placeOfProblem => 'Tempat masalah itu';
  @override
  String get openMap => 'Buka peta';
  @override
  String get mapPicture => 'Peta';
  @override
  String get mapCredit => '© Penyumbang OpenStreetMap';
  @override
  String get enterAddress => 'Sila masukkan alamat seperti cityfix.example.org';
  @override
  String get serverNotSafe =>
      'Kata laluan boleh dibaca oleh orang lain dalam perjalanan ke pelayan ini. Alamatnya '
      'mesti bermula dengan https.';
  @override
  String serverNotReached(Uri server) =>
      '$server tidak dapat dihubungi. Sila semak alamat itu dan sambungan anda.';
  @override
  String serverNotCityFix(Uri server) => 'Pelayan di $server bukan CityFix.';
  @override
  String serverIs(Uri server) => 'Pelayan: $server';
  @override
  String get change => 'Tukar';
  @override
  String get server => 'Pelayan';
  @override
  String get address => 'Alamat';
  @override
  String get addressHint => 'Pengendali pelayan itu mengetahuinya.';
  @override
  String get useThisServer => 'Guna pelayan ini';
  @override
  String get nothingReported => 'Belum ada laporan.';
  @override
  String get nothingReportedByYou => 'Anda belum membuat laporan.';
  @override
  String noReportsWith(ReportStatus status) =>
      'Tiada laporan dengan status “${this.status(status)}”.';
  @override
  String get photo => 'Foto';
  @override
  String get photoOfProblem => 'Foto masalah itu';
  @override
  String get photoNotLoaded => 'Foto itu tidak dapat dimuatkan.';
  @override
  String votes(int count) => '$count undian';
  @override
  String get voteForThis => 'Undi laporan ini';
  @override
  String get takeBackVote => 'Tarik balik undian anda';
  @override
  String numberHere(int number, int count) => '$number daripada $count di sini';
  @override
  String get previousReport => 'Laporan sebelumnya';
  @override
  String get nextReport => 'Laporan seterusnya';
  @override
  String get openReport => 'Buka laporan';
  @override
  String get beingSent => 'Sedang dihantar…';
  @override
  String get waitingToBeSent => 'Menunggu untuk dihantar';
  @override
  String notAccepted(String reason) => 'Tidak diterima: $reason';
  @override
  String get remove => 'Buang';
  @override
  String get removeWaiting => 'Buang laporan ini';
  @override
  String get removeWaitingQuestion => 'Buang laporan ini?';
  @override
  String get removeWaitingText => 'Laporan ini belum dihantar, dan tiada sesiapa akan melihatnya.';
  @override
  String get notRemoved =>
      'Laporan anda sudah mula dihantar, dan tidak dapat dibuang. Jika ada dalam senarai, sila '
      'padam laporan itu di sana.';
  @override
  String get comments => 'Komen';
  @override
  String commentsTitle(int count) => 'Komen ($count)';
  @override
  String get noComments => 'Belum ada komen.';
  @override
  String get writeComment => 'Tulis komen';
  @override
  String get commentBeingSent =>
      'Komen anda masih sedang dihantar. Jika gagal, komen itu akan hilang.';
  @override
  String get deleteComment => 'Padam komen';
  @override
  String get deleteCommentQuestion => 'Padam komen ini?';
  @override
  String get cantBeUndone => 'Tindakan ini tidak boleh dibatalkan.';
  @override
  String get week => 'Minggu';
  @override
  String get month => 'Bulan';
  @override
  String get year => 'Tahun';
  @override
  String get nothingInThisTime => 'Tiada laporan dalam tempoh ini.';
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}
