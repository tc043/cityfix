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
      'Komen dan undiannya juga akan dipadam. Tindakan ini tidak boleh dibuat asal.';
  @override
  String get reportDeleted => 'Laporan sudah dipadam';
  @override
  String get whatIsTheProblem => 'Apakah masalahnya?';
  @override
  String get tapThePlace => 'Sila ketik peta di tempat masalah itu.';
  @override
  String get sendReport => 'Hantar laporan';
  @override
  String get reportSent => 'Laporan sudah dihantar. Terima kasih!';
  @override
  String get reportKept =>
      'Laporan anda tidak dapat dihantar sekarang. CityFix menyimpannya dan akan menghantarnya '
      'kemudian.';
  @override
  String get stillSending => 'Laporan anda masih dihantar. Jika gagal, laporan itu akan hilang.';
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
  String get place => 'Tempat';
  @override
  String get placeOfProblem => 'Tempat masalah itu';
  @override
  String get openMap => 'Buka peta';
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
  String get commentBeingSent => 'Komen anda masih dihantar. Jika gagal, komen itu akan hilang.';
  @override
  String get deleteComment => 'Padam komen';
  @override
  String get deleteCommentQuestion => 'Padam komen ini?';
  @override
  String get cantBeUndone => 'Tindakan ini tidak boleh dibuat asal.';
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
  @override
  String get reason => 'Sebab';
  @override
  String get note => 'Catatan';
  @override
  String get everyoneReadsReason =>
      'Semua orang yang dapat melihat laporan ini boleh membaca sebab anda.';
  @override
  String get everyoneReadsNote =>
      'Anda boleh menambah catatan untuk semua orang yang dapat melihat laporan ini.';
  @override
  String get authorReadsReason => 'Penulisnya akan membaca sebab anda.';
  @override
  String changedBy(String name) => 'oleh $name';
  @override
  String get staffDeletedReport => 'Kakitangan telah memadam laporan anda:';
  @override
  String get staffDeletedComment => 'Kakitangan telah memadam komen anda:';
  @override
  String get newsAboutYours => 'Ada perkembangan tentang apa yang anda tulis:';
  @override
  String staffSay(String note) => 'Kakitangan: $note';
  @override
  String get reportedToStaff => 'Aduan pengguna';
  @override
  String toLookAt(int count) => count == 0 ? 'Tiada yang perlu disemak' : '$count perlu disemak';
  @override
  String get nothingToLookAt =>
      'Tiada yang perlu disemak. Apabila seseorang membuat aduan kepada kakitangan, aduan itu '
      'akan muncul di sini.';
  @override
  String get commentOnReport => 'Komen pada laporan ini:';
  @override
  String flagReason(FlagReason reason) => switch (reason) {
    FlagReason.spam => 'Iklan atau spam',
    FlagReason.offensive => 'Menghina atau mengancam seseorang',
    FlagReason.private => 'Mendedahkan perkara peribadi',
    FlagReason.wrong => 'Tidak benar, atau di tempat yang salah',
    FlagReason.other => 'Sebab lain',
  };
  @override
  String get nothingWrong => 'Tiada masalah';
  @override
  String get nothingWrongQuestion => 'Tiada masalah dengan ini?';
  @override
  String get nothingWrongText =>
      'Ini akan dikekalkan, dan aduan tentangnya akan dibuang daripada senarai ini.';
  @override
  String get aboutPerson => 'Tentang orang ini';
  @override
  String about(String name) => 'Tentang $name';
  @override
  String registeredOn(String date) => 'Mendaftar pada $date';
  @override
  String hasWritten(int reports, int comments) => '$reports laporan, $comments komen';
  @override
  String get suspend => 'Gantung';
  @override
  String suspendQuestion(String name) => 'Gantung $name?';
  @override
  String get suspendText =>
      'Orang ini akan dilog keluar daripada semua peranti dan tidak boleh log masuk lagi. '
      'Apabila mencuba, orang ini akan membaca sebab anda. Undian dan aduannya kepada '
      'kakitangan akan dibuang.';
  @override
  String get alsoDeleteAll => 'Padam juga semua yang ditulis oleh orang ini';
  @override
  String get letBackIn => 'Benarkan masuk semula';
  @override
  String suspendedBecause(String reason) => 'Digantung: $reason';
  @override
  String get suspendedPeople => 'Orang digantung';
  @override
  String get nobodySuspended => 'Tiada sesiapa yang digantung.';
  // (end)

  // Links, the map and versions that do not fit.
  @override
  String get copyLink => 'Salin pautan';
  @override
  String get linkCopied => 'Pautan sudah disalin';
  @override
  String nothingHereThatIs(Iterable<ReportStatus> statuses) =>
      'Tiada laporan di sini dengan status ${statuses.map((one) => '“${status(one)}”').join(' atau ')}.';
  @override
  String get loadNewVersion => 'Muatkan versi baharu';
  // (end)
}
