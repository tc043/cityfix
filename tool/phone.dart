// Runs the app on an Android emulator, with the real server on this computer: first
// integration_test/app_test.dart, and then what only a phone can show. A report is written without the
// server, Android closes the app, and the app for release sends it when it opens again.
//
//     flutter pub get
//     dart tool/phone.dart
//
// It uses the emulator that runs, or makes a new one. ANDROID_HOME says where the Android SDK is. The
// pictures of the pages and what the phone wrote are in build/phone afterwards.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cityfix_shared/cityfix_shared.dart';

const _app = 'io.github.tc043.cityfix';
const _image = 'system-images;android-34;google_apis;x86_64';

/// Where the phone is.
const _latitude = 3.1579, _longitude = 101.7116;

final String _root = File.fromUri(Platform.script).absolute.parent.parent.path;
final _output = Directory('$_root/build/phone');
final String _sdk =
    Platform.environment['ANDROID_HOME'] ??
    Platform.environment['ANDROID_SDK_ROOT'] ??
    (throw 'ANDROID_HOME does not say where the Android SDK is');
final String _adb = '$_sdk/platform-tools/adb';

/// Where the key is that signs both apps. Or avdmanager makes a second folder for keys between them,
/// and Android does not let an app with another key take the place of the first.
final _keys = {'ANDROID_USER_HOME': '${_output.path}/keys'};

/// Which emulator, such as `emulator-5554`.
String? _phone;
var _pictures = 0;

Future<void> main() async {
  if (_output.existsSync()) _output.deleteSync(recursive: true);
  _output.createSync(recursive: true);
  Process? server;
  var isOurs = false;
  try {
    _say('Building the app for release');
    // For this processor only, and with a key that everyone has.
    await _run(
      'flutter',
      ['build', 'apk', '--target-platform', 'android-x64'],
      environment: {..._keys, 'CITYFIX_DEBUG_KEY': '1'},
    );
    await _run('dart', ['build', 'cli', '--output', '${_output.path}/server'], folder: 'server');

    _phone = await _findPhone();
    if (_phone == null) {
      isOurs = true;
      await _startPhone();
    }
    // Messages that another app does not answer would cover this one.
    await _shell(['settings', 'put', 'global', 'hide_error_dialogs', '1']);

    server = await _startServer();
    _say('Running integration_test/app_test.dart');
    await _runTest(stopServer: () => _stop(server!));

    server = await _startServer();
    final others = CityFixClient(Uri.parse('http://localhost:8080'));
    await others.register(name: 'Ben', email: 'ben@example.org', password: 'only for this check');
    final before = (await others.reports()).items;
    _expect(
      'the reports before',
      [for (final report in before) report.description],
      ['Pothole at the gate'],
    );
    _expectNear(before.single);

    _say('Opening the app for release, with the server back');
    final opened = DateTime.now();
    // It takes the place of the one from the test, and finds what that left on the phone.
    final apk = '$_root/build/app/outputs/flutter-apk/app-release.apk';
    await _run(_adb, ['-s', _phone!, 'install', '-r', apk]);
    await _shell(['am', 'start', '-W', '-n', '$_app/.MainActivity']);
    late Report late;
    await _until('the report arrives that was written without the server', () async {
      final found = (await others.reports()).items.where((r) => r.id != before.single.id);
      if (found.isEmpty) return false;
      late = found.single;
      return true;
    });
    _expect('the late report', late.description, 'Written without the server');
    _expect('that it has the time when it was written', late.createdAt.isBefore(opened), true);
    _expectNear(late);
    await Future<void>.delayed(const Duration(seconds: 5));
    await _takePicture('arrived');
    _say('All is well. The pictures are in ${_output.path}');
  } on Object catch (error) {
    _say('FAILED: $error');
    exitCode = 1;
    if (_phone != null) {
      await _takePicture('failed');
      final log = await Process.run(_adb, ['-s', _phone!, 'logcat', '-d']);
      File('${_output.path}/logcat.txt').writeAsStringSync('${log.stdout}');
    }
  } finally {
    if (server != null) await _stop(server);
    if (isOurs && _phone != null) await Process.run(_adb, ['-s', _phone!, 'emu', 'kill']);
  }
  // Connections that are still open would keep the program waiting.
  await stdout.flush();
  exit(exitCode);
}

void _say(String text) => stdout.writeln('\n== $text');

void _expect(String what, Object found, Object expected) {
  if ('$found' != '$expected') throw '$what: $found, but it should be $expected';
}

void _expectNear(Report report) {
  final far = (report.latitude - _latitude).abs() + (report.longitude - _longitude).abs();
  if (far > 0.001) {
    throw '"${report.description}" is at ${report.latitude}, ${report.longitude}, but the phone is '
        'at $_latitude, $_longitude';
  }
}

Future<void> _until(
  String what,
  Future<bool> Function() isSo, {
  Duration limit = const Duration(minutes: 2),
}) async {
  final end = DateTime.now().add(limit);
  while (!await isSo()) {
    if (DateTime.now().isAfter(end)) throw 'It took too long until $what';
    await Future<void>.delayed(const Duration(seconds: 1));
  }
}

/// Runs a program and shows what it prints.
Future<void> _run(
  String program,
  List<String> arguments, {
  String folder = '.',
  Map<String, String> environment = const {},
}) async {
  final process = await Process.start(
    program,
    arguments,
    workingDirectory: '$_root/$folder',
    environment: environment,
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  final code = await process.exitCode;
  if (code != 0) throw '${[program, ...arguments].join(' ')} ended with $code';
}

// ---------------------------------------------------------------------------- the server

Future<Process> _startServer() async {
  final program = '${_output.path}/server/bundle/bin/cityfix_server';
  final data = '${_output.path}/cityfix.db';
  final process = await Process.start(program, [
    ...['--data', data, 'serve', '--host', '127.0.0.1', '--port', '8080'],
  ]);
  process.stderr.transform(utf8.decoder).listen(stderr.write);
  final started = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .firstWhere((line) => line.startsWith('CityFix answers'));
  _say(await started.timeout(const Duration(seconds: 30)));
  return process;
}

Future<void> _stop(Process server) async {
  server.kill(ProcessSignal.sigint);
  await server.exitCode;
}

// ---------------------------------------------------------------------------- the phone

Future<String?> _findPhone() async {
  final found = await Process.run(_adb, ['devices']);
  return RegExp(r'^(emulator-\d+)\s+device$', multiLine: true).firstMatch('${found.stdout}')?[1];
}

Future<void> _startPhone() async {
  _say('Making an emulator');
  final tools = '$_sdk/cmdline-tools/latest/bin';
  // The tools and the emulator do not agree on where it is by default.
  final folder = {'ANDROID_AVD_HOME': '${_output.path}/avd'};
  Directory(folder.values.single).createSync();
  Future<void> ask(String program, List<String> arguments, String answer) async {
    final process = await Process.start(program, arguments, environment: folder);
    unawaited(stderr.addStream(process.stderr));
    // Not what sdkmanager prints: that is a line for each percent.
    final printed = process.stdout.transform(utf8.decoder).join();
    process.stdin.write(answer);
    await process.stdin.flush().catchError((_) {});
    unawaited(process.stdin.close().catchError((_) {}));
    if (await process.exitCode case final code when code != 0) {
      throw '$program ended with $code:\n${await printed}';
    }
  }

  await ask('$tools/sdkmanager', ['--install', 'platform-tools', 'emulator', _image], 'y\n' * 9);
  const which = ['--name', 'cityfix', '--package', _image, '--device', 'pixel_6'];
  await ask('$tools/avdmanager', ['create', 'avd', ...which], 'no\n');

  final log = File('${_output.path}/emulator.txt').openWrite();
  final emulator = await Process.start('$_sdk/emulator/emulator', [
    ...['-avd', 'cityfix', '-memory', '4096', '-no-window', '-no-audio', '-no-boot-anim'],
    ...['-no-snapshot', '-gpu', 'swiftshader_indirect'],
  ], environment: folder);
  for (final stream in [emulator.stdout, emulator.stderr]) {
    stream.listen(log.add);
  }
  int? ended;
  unawaited(emulator.exitCode.then((code) => ended = code));
  await _until('the emulator has started', () async {
    if (ended != null) throw 'The emulator ended with $ended. See ${_output.path}/emulator.txt';
    _phone ??= await _findPhone();
    if (_phone == null) return false;
    return (await _shell(['getprop', 'sys.boot_completed'])).trim() == '1';
  }, limit: const Duration(minutes: 10));
}

/// What the phone answers. It says nothing if it can't do that, and goes on.
Future<String> _shell(List<String> words) async =>
    '${(await Process.run(_adb, ['-s', _phone!, 'exec-out', ...words])).stdout}';

Future<void> _takePicture(String name) async {
  final number = '${++_pictures}'.padLeft(2, '0');
  final picture = await Process.run(_adb, [
    ...['-s', _phone!, 'exec-out', 'screencap', '-p'],
  ], stdoutEncoding: null);
  File('${_output.path}/$number-$name.png').writeAsBytesSync(picture.stdout as List<int>);
}

/// Runs the test, and does what whoever owns the phone does meanwhile. It ends when the app has
/// written its last report and Android has closed it.
Future<void> _runTest({required Future<void> Function() stopServer}) async {
  final test = await Process.start('flutter', [
    'run',
    '-d',
    _phone!,
    '--dart-define=SERVER_STOPS=true',
    'integration_test/app_test.dart',
  ], workingDirectory: _root, environment: _keys);
  unawaited(stderr.addStream(test.stderr));
  final closed = Completer<void>();
  final reading = () async {
    final lines = test.stdout.transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lines) {
      stdout.writeln(line);
      if (RegExp(r'Page: (\w+)$').firstMatch(line) case final page?) await _takePicture(page[1]!);
      if (line.endsWith('Now: stop the server')) await stopServer();
      if (line.endsWith('Now: close the app')) {
        await _shell(['am', 'force-stop', _app]);
        closed.complete();
      }
      if (line.contains('Some tests failed')) throw 'The test failed, see above';
    }
    if (!closed.isCompleted) throw 'The test ended too soon, see above';
  }();
  var isOver = false;
  final owner = () async {
    while (!isOver) {
      await _allow();
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }();
  try {
    await Future.any([reading, closed.future])
        .timeout(const Duration(minutes: 20), onTimeout: () => throw 'The test does not end');
  } finally {
    isOver = true;
    await owner;
    test.kill();
  }
}

/// The phone is always at the same place, and the app may know it.
Future<void> _allow() async {
  await Process.run(_adb, ['-s', _phone!, 'emu', 'geo', 'fix', '$_longitude', '$_latitude']);
  for (final kind in ['FINE', 'COARSE']) {
    await _shell(['pm', 'grant', _app, 'android.permission.ACCESS_${kind}_LOCATION']);
  }
  // The first time, Google asks whether its service may help to find the phone.
  final windows = await _shell(['dumpsys', 'window']);
  if (!windows.contains(RegExp(r'mCurrentFocus=.*com\.google\.android\.gms/'))) return;
  final page = await _shell(['uiautomator', 'dump', '/dev/tty']);
  final yes = RegExp(
    r'text="(?:OK|Turn on|Yes[^"]*)"[^>]*? bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',
    caseSensitive: false,
  ).firstMatch(page);
  if (yes == null) return;
  final [left, top, right, bottom] = [for (var i = 1; i <= 4; i++) int.parse(yes[i]!)];
  await _shell(['input', 'tap', '${(left + right) ~/ 2}', '${(top + bottom) ~/ 2}']);
}
