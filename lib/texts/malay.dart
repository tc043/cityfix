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
  String get mostVotesFirst => 'Undi terbanyak dahulu';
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
      'Komen dan undinya juga akan dipadam. Tindakan ini tidak boleh dibuat asal.';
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
  String get stillSending => 'Laporan anda sedang dihantar. Jika gagal, laporan itu akan hilang.';
  @override
  String get newNotice => 'Baharu';
  @override
  String newNotices(int count) => count == 0 ? 'Tiada yang baharu' : '$count baharu';
  @override
  String get noticesOnlyWhileOpen =>
      'Makluman hanya masuk semasa CityFix dibuka. Semasa CityFix ditutup, tiada apa-apa '
      'dihantar ke telefon anda.';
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
  String get otherPhotoFirst => 'Sila selesaikan pemilihan foto yang satu lagi dahulu.';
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
      'Kata laluan yang dihantar ke pelayan ini boleh dibaca oleh orang lain. Alamatnya '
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
  String votes(int count) => '$count undi';
  @override
  String get voteForThis => 'Undi laporan ini';
  @override
  String get takeBackVote => 'Tarik balik undi anda';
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
  String get commentBeingSent => 'Komen anda sedang dihantar. Jika gagal, komen itu akan hilang.';
  @override
  String deleteComment(String name) => 'Padam komen $name';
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
  String get more => 'Lagi';
  @override
  String moreAboutComment(String name) => 'Lagi tentang komen $name';
  @override
  String atReport(String button, String name) => '$button: laporan $name';
  @override
  String atComment(String button, String name) => '$button: komen $name';
  @override
  String get staff => 'Kakitangan';
  @override
  String get reportToStaff => 'Adukan kandungan ini';
  @override
  String get whatIsWrong => 'Apakah yang tidak kena?';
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
  String get reportedToStaff => 'Aduan kandungan';
  @override
  String toLookAt(int count) => count == 0 ? 'Tiada yang perlu disemak' : '$count perlu disemak';
  @override
  String get nothingToLookAt =>
      'Tiada yang perlu disemak. Apabila seseorang mengadukan laporan atau komen kepada '
      'kakitangan, aduan itu akan muncul di sini.';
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
  String get yourNote => 'Keterangan';
  @override
  String get thanksForFlag => 'Terima kasih. Kakitangan akan menyemaknya.';
  @override
  String get block => 'Sekat';
  @override
  String blockSomebody(String name) => 'Sekat $name';
  @override
  String askBlock(String name) => 'Sekat $name?';
  @override
  String get blockingMeans =>
      'Anda tidak akan melihat laporan dan komen orang ini lagi, dan tidak akan menerima makluman '
      'tentangnya. Orang ini tidak diberitahu, dan masih boleh melihat apa yang anda tulis. Anda '
      'boleh membatalkan sekatan ini dalam profil anda.';
  @override
  String isBlocked(String name) => '$name sudah disekat';
  @override
  String get blockedPeople => 'Orang yang disekat';
  @override
  String get nobodyBlocked =>
      'Anda tidak menyekat sesiapa. Anda boleh berbuat demikian dalam menu laporan atau komen.';
  @override
  String get unblock => 'Nyahsekat';
  @override
  String unblockSomebody(String name) => 'Nyahsekat $name';
  @override
  String isUnblocked(String name) => '$name tidak lagi disekat';
  @override
  String get deleteAccount => 'Padam akaun';
  @override
  String get deletesAllYouWrote =>
      'Akaun anda akan dipadam bersama semua yang anda tulis: laporan anda dengan foto, undi '
      'dan komennya, serta komen dan undi anda pada laporan lain.';
  @override
  String get staffWorkStays =>
      'Apa yang anda lakukan sebagai kakitangan akan kekal, tanpa nama anda.';
  @override
  String waitingGoToo(int count) =>
      '$count laporan yang hanya ada dalam telefon ini juga akan dipadam. Laporan itu tidak akan '
      'dihantar.';
  @override
  String get accountDeleted => 'Akaun anda sudah dipadam, bersama semua yang anda tulis.';
  @override
  String get rules => 'Peraturan & privasi';
  @override
  String get registeringAccepts => 'Dengan mendaftar, anda menerima peraturan CityFix.';
  @override
  List<({String title, List<String> text})> get rulesText => [
    (
      title: 'Apa yang sesuai di sini',
      text: [
        'CityFix adalah untuk perkara yang rosak atau kotor di tempat awam, seperti lubang di '
            'jalan atau tong sampah yang penuh.',
        'Jangan hantar penghinaan, ancaman, kebencian, kebogelan, iklan, perkara yang anda tahu '
            'tidak benar atau perkara yang melanggar undang-undang. Jangan dedahkan perkara '
            'peribadi orang lain: nama, wajah, nombor plat dan nombor telefon.',
      ],
    ),
    (
      title: 'Jika anda ternampak sesuatu yang tidak patut',
      text: [
        'Apabila anda membuka laporan orang lain, laporan itu mempunyai menu dengan tiga titik, '
            'begitu juga setiap komen orang lain. “$reportToStaff” memberitahu kakitangan '
            'tentangnya. Mereka melihat sebab dan keterangan anda, tetapi CityFix tidak '
            'memberitahu mereka siapa anda.',
        'Jika anda menyekat seseorang, laporan dan komennya hilang daripada senarai dan peta anda, '
            'dan anda tidak menerima makluman tentangnya. Orang itu tidak diberitahu, dan masih '
            'boleh melihat apa yang anda tulis. Kakitangan tidak boleh menyekat sesiapa, dan tiada '
            'sesiapa boleh menyekat kakitangan.',
      ],
    ),
    (
      title: 'Apa yang dilakukan oleh kakitangan',
      text: [
        'Pengendali pelayan ini memilih kakitangan. Di sebelah nama mereka pada komen, tertulis '
            '“$staff”.',
        'Mereka boleh memadam apa yang ditulis oleh orang lain, tetapi mesti memberikan sebab, dan '
            'penulisnya diberitahu.',
        'Pentadbir juga boleh menggantung akaun orang yang melanggar peraturan ini. Orang itu '
            'tidak boleh log masuk, diberitahu sebabnya apabila cuba log masuk, dan kehilangan '
            'undinya. Pentadbir juga boleh memadam semua yang ditulis oleh orang itu.',
      ],
    ),
    (
      title: 'Apa yang disimpan oleh CityFix tentang anda',
      text: [
        'Pada pelayan: nama, alamat e-mel dan foto anda, masa anda mendaftar dan kali terakhir '
            'anda menggunakan CityFix, laporan, komen, undi dan makluman anda, siapa yang anda '
            'sekat, apa yang anda adukan kepada kakitangan, dan sebabnya jika akaun anda digantung. '
            'Kata laluan itu sendiri tidak disimpan, hanya apa yang diperlukan untuk menyemaknya.',
        'Untuk mencegah penyalahgunaan, pelayan juga mengira berapa kali satu alamat rangkaian '
            'mendaftar, mengundi atau memberikan kata laluan yang salah. Kiraan ini hanya ada dalam '
            'memori pelayan, dan bukan dalam fail.',
        'Jika anda membenarkannya, CityFix menggunakan lokasi peranti anda untuk meletakkan pin '
            'laporan dan memulakan peta di situ. Pelayan mengetahui tempat laporan yang anda '
            'hantar, dan bahagian peta yang anda lihat.',
        'Sebelum foto dihantar, CityFix membuang maklumat yang ditulis oleh kamera di dalamnya, '
            'seperti tempat dan masa foto itu diambil.',
        'Pada peranti ini: log masuk anda dengan nama dan alamat e-mel anda, tetapan anda, dan '
            'lokasi terakhir peranti ini. Aplikasi untuk telefon dan komputer juga menyimpan gambar '
            'peta, laporan terakhir yang ditunjukkan dalam senarai, dan laporan yang menunggu untuk '
            'dihantar.',
      ],
    ),
    (
      title: 'Siapa yang boleh melihatnya',
      text: [
        'Sesiapa sahaja boleh mendaftar. Orang yang mempunyai akaun boleh melihat nama, foto dan '
            'komen anda, serta laporan anda dengan foto, tempat dan masanya. Mereka boleh melihat '
            'jumlah undi sesuatu laporan, tetapi bukan siapa yang mengundi.',
        'Laporan yang ditolak hanya ditunjukkan kepada kakitangan dan orang yang menghantarnya. '
            'Alamat e-mel anda hanya ditunjukkan kepada anda dan pentadbir.',
        'Sesiapa yang mempunyai alamat sesuatu foto boleh melihatnya tanpa akaun, tetapi tiada '
            'sesiapa boleh meneka alamat itu.',
        'Pengendali pelayan ini boleh melihat semua yang disimpan di dalamnya.',
      ],
    ),
    (
      title: 'Apa yang diketahui oleh pihak lain',
      text: [
        'Gambar peta datang daripada OpenStreetMap. OpenStreetMap mengetahui alamat rangkaian anda '
            'dan bahagian peta yang anda lihat.',
        'Pada telefon, alamat sesuatu tempat dicari oleh perkhidmatan dalam telefon itu, '
            'selalunya milik Google atau Apple. Perkhidmatan itu mengetahui tempat tersebut.',
        'Dalam pelayar web, fon untuk sesetengah aksara, seperti aksara Cina dan emoji, datang '
            'daripada Google. Google mengetahui alamat rangkaian anda.',
        'CityFix tidak menghantar apa-apa kepada pihak lain, dan tidak menunjukkan iklan.',
      ],
    ),
    (
      title: 'Cara memadamnya',
      text: [
        'Anda boleh memadam laporan dan komen anda sendiri pada halaman laporan itu.',
        'Untuk memadam akaun anda, log masuk, pilih “$deleteAccount” dalam profil anda, dan '
            'masukkan kata laluan anda. Akaun itu dipadam serta-merta bersama semua yang anda '
            'tulis. Tindakan ini tidak boleh dibuat asal. Hanya apa yang anda lakukan sebagai '
            'kakitangan akan kekal, tanpa nama anda.',
        'Jika anda tidak dapat log masuk, sila tanya pengendali pelayan ini. Sandaran yang dibuat '
            'sebelum pemadaman masih mengandungi apa yang anda padam.',
      ],
    ),
  ];
  @override
  String get questions => 'Pertanyaan';
  @override
  String get askTheOperator => 'Begini cara menghubungi pengendali pelayan ini:';
  @override
  String get askWhoGaveAddress =>
      'Sila tanya orang yang memberikan alamat pelayan ini kepada anda.';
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
  String get suspend => 'Gantung akaun';
  @override
  String suspendQuestion(String name) => 'Gantung akaun $name?';
  @override
  String get suspendText =>
      'Orang ini akan dilog keluar daripada semua peranti dan tidak boleh log masuk lagi. '
      'Apabila mencuba, orang ini akan membaca sebab anda. Undi dan aduannya kepada '
      'kakitangan akan dibuang.';
  @override
  String get alsoDeleteAll => 'Padam juga semua yang ditulis oleh orang ini';
  @override
  String get letBackIn => 'Benarkan masuk semula';
  @override
  String suspendedBecause(String reason) => 'Akaun digantung: $reason';
  @override
  String get suspendedPeople => 'Akaun digantung';
  @override
  String get nobodySuspended => 'Tiada akaun yang digantung.';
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
