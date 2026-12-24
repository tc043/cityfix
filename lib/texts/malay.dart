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
  // (end)

  // What keeps order: staff, flags, blocks and the rules.
  // (end)

  // Links, the map and versions that do not fit.
  // (end)
}
