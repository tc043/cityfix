import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:test/test.dart';

void main() {
  test('the language is the first one wanted that there is', () {
    for (final (wanted, language) in [
      (null, 'en'),
      ('', 'en'),
      ('ms', 'ms'),
      ('MS-my,ms;q=0.9,en;q=0.8', 'ms'),
      ('ms_MY', 'ms'),
      ('zh-CN, ms;q=0.8', 'ms'),
      ('en-GB,ms;q=0.5', 'en'),
      ('zh,ta;q=0.5', 'en'),
      ('msx', 'en'),
    ]) {
      expect(Texts.of(wanted).language, language, reason: '$wanted');
    }
  });
}
