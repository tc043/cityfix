import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:test/test.dart';

void main() {
  const texts = EnglishTexts();

  test('a text needs something to see, and has a longest length', () {
    for (final (check, max) in [
      (checkName, maxNameLength),
      (checkDescription, maxDescriptionLength),
      (checkComment, maxCommentLength),
      (checkReason, maxReasonLength),
    ]) {
      for (final nothing in [
        ...['', ' \n\t', '\u200B', ' \u0000\uFEFF\u2060 '],
        // These count as letters or signs, and show nothing all the same.
        ...['\u3164', '\u115F\u1160', '\uFE0F', '\u034F', '\u2800'],
      ]) {
        expect(check(nothing)!(texts), startsWith('Please '), reason: nothing);
      }
      for (final letter in ['a', 'ü', '😀', '👨‍👩‍👧‍👦', '🏴󠁧󠁢󠁥󠁮󠁧󠁿']) {
        expect(check(letter * max), isNull, reason: letter);
        expect(check('  ${letter * max}\n'), isNull, reason: letter);
        expect(
          check(letter * (max + 1))!(texts),
          'Please use at most $max characters',
          reason: letter,
        );
      }
      expect(check('e${'\u0301' * max * 16}')!(texts), 'Please use at most $max characters');
    }
  });

  test('an email address looks like one', () {
    for (final good in ['a@b.org', ' ann.marie+city@mail.example.org ', 'ü@exämple.org']) {
      expect(checkEmail(good), isNull, reason: good);
    }
    for (final bad in ['', 'ann', '@b.org', 'a@b', 'a@b.', 'a@@b.org', 'a b@c.org', 'a@b c.org']) {
      expect(checkEmail(bad)!(texts), 'Please enter a valid email address', reason: bad);
    }
    for (final unseen in ['\u0000', '\u001B', '\u00AD', '\u200B', '\u202E', '\uFE0F', '\u3164']) {
      for (final bad in ['a${unseen}b@c.org', 'ab@c${unseen}d.org', 'ab@cd.or${unseen}g']) {
        expect(checkEmail(bad), isNotNull, reason: Uri.encodeFull(bad));
      }
    }
    final longest = '${'a' * (maxEmailLength - 6)}@b.org';
    expect(checkEmail(longest), isNull);
    expect(checkEmail('a$longest')!(texts), 'This email address is too long');
    // Anyone can send this to the server, and it does nothing else meanwhile.
    final watch = Stopwatch()..start();
    expect(checkEmail('a@${'.' * 20000}@'), isNotNull);
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('a password is not too short, nor longer than bcrypt can take', () {
    expect(checkPassword('1234567')!(texts), contains('at least 8'));
    expect(checkPassword('12345678'), isNull);
    expect(checkPassword('a' * 72), isNull);
    expect(checkPassword('a' * 73)!(texts), 'This password is too long');
    expect(checkPassword('é' * 36), isNull);
    expect(checkPassword('é' * 37)!(texts), 'This password is too long');
  });

  test('a place is on the map', () {
    for (final (latitude, longitude) in [(0, 0), (90, 180), (-90, -180), (3.1, 101.6)]) {
      expect(checkPlace(latitude.toDouble(), longitude.toDouble()), isNull);
    }
    for (final (latitude, longitude) in [
      (90.1, 0.0),
      (0.0, -180.1),
      (double.nan, 0.0),
      (0.0, double.nan),
      (double.infinity, 0.0),
    ]) {
      expect(checkPlace(latitude, longitude), isNotNull);
    }
  });
}
