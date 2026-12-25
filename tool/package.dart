// Builds what people download, into dist/, and looks whether it is all there. GitHub does it on each
// system for every pull request, and makes a release of the files for a tag.
//
//     dart tool/package.dart server linux
//
//     server         for Linux, with the app for browsers. On Linux
//     linux          the app. On Linux
//     windows        the app. On Windows
//     macos          the app. On a Mac
//     iphone         only sees that the app builds: Apple gives nobody one without an account. On a Mac
//     android        the app, if CITYFIX_KEYSTORE has the key, as README.md says
//     notes TAG      what the release for a tag says about them, into dist/notes.md
//
// CITYFIX_SERVER is the address of the server for the apps. Without it, everyone has to type it.
import 'dart:convert';
import 'dart:io';

final String _root = File.fromUri(Platform.script).absolute.parent.parent.path;
final String _dist = '$_root/dist';

/// The files that people download. The address of the newest one never changes.
const _files = {
  'server': 'cityfix-server-linux-x64.tar.gz',
  'linux': 'cityfix-linux-x64.tar.gz',
  'windows': 'cityfix-windows-x64.zip',
  'macos': 'cityfix-macos.zip',
  'android': 'cityfix-android.apk',
};

Future<void> main(List<String> arguments) async {
  Directory(_dist).createSync();
  try {
    await _flutter(['pub', 'get', '--enforce-lockfile']);
    for (var i = 0; i < arguments.length; i++) {
      await switch (arguments[i]) {
        'server' => _server(),
        'linux' => _linux(),
        'windows' => _windows(),
        'macos' => _macos(),
        'iphone' => _iphone(),
        'android' => _android(),
        'notes' => _notes(arguments[++i]),
        final other => throw 'There is no $other',
      };
    }
  } on String catch (problem) {
    stderr.writeln('\n$problem');
    exitCode = 1;
  }
}

/// Runs a program and shows what it prints.
Future<void> _run(
  String program,
  List<String> arguments, {
  String folder = '.',
  Map<String, String> environment = const {},
}) async {
  stdout.writeln('\n\$ $program ${arguments.join(' ')}');
  final process = await Process.start(
    program,
    arguments,
    workingDirectory: '$_root/$folder',
    environment: environment,
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  if (await process.exitCode case final code when code != 0) throw '$program ended with $code';
}

Future<void> _flutter(List<String> arguments, {Map<String, String> environment = const {}}) =>
    _run('flutter', arguments, environment: environment);

/// Builds the app with the address of the server, if there is one.
Future<void> _build(
  String what, {
  List<String> options = const [],
  Map<String, String> environment = const {},
}) {
  final server = Platform.environment['CITYFIX_SERVER'] ?? '';
  return _flutter([
    // Not with --no-pub, which leaves the plugins for tests in.
    ...['build', what, '--release', ...options],
    if (server.isNotEmpty) '--dart-define=CITYFIX_SERVER=$server',
  ], environment: environment);
}

/// An empty folder with this name in build/, for what goes into a file. It is the folder that
/// people get when they unpack it.
Directory _folder(String name) {
  final folder = Directory('$_root/build/package/$name');
  if (folder.existsSync()) folder.deleteSync(recursive: true);
  folder.parent.createSync(recursive: true);
  return folder;
}

void _mustHave(Directory folder, List<String> files) {
  for (final file in files) {
    if (FileSystemEntity.typeSync('${folder.path}/$file') == FileSystemEntityType.notFound) {
      throw 'There is no $file in ${folder.path}';
    }
  }
}

/// Starts the program and sees whether it still runs a while later. One that misses something ends
/// at once.
Future<void> _mustRun(String program) async {
  stdout.writeln('\nStarting $program');
  final process = await Process.start(program, const []);
  final printed = Future.wait([
    for (final stream in [process.stdout, process.stderr])
      stream.transform(const Utf8Decoder(allowMalformed: true)).join(),
  ]);
  int? ended;
  final code = process.exitCode.then((code) => ended = code);
  await Future.any([code, Future<void>.delayed(const Duration(seconds: 15))]);
  if (ended != null) throw 'It ended with $ended.\n${(await printed).join()}';
  process.kill();
  await code;
}

Future<void> _server() async {
  final folder = _folder('cityfix-server');
  final made = _folder('server');
  await _run('dart', ['pub', 'get', '--enforce-lockfile'], folder: 'server');
  await _run('dart', ['build', 'cli', '--output', made.path], folder: 'server');
  Directory('${made.path}/bundle').renameSync(folder.path);
  await _flutter([
    ...[
      'build',
      'web',
      '--wasm',
      '--no-pub',
      '--no-web-resources-cdn',
      '--output',
      '${folder.path}/web',
    ],
  ]);
  _mustHave(folder, ['bin/cityfix_server', 'lib/libsqlite3.so', 'web/index.html']);
  await _tar(folder, _files['server']!);
}

Future<void> _linux() async {
  await _build('linux');
  final folder = _folder('cityfix');
  Directory('$_root/build/linux/x64/release/bundle').renameSync(folder.path);
  _mustHave(folder, ['cityfix', 'lib/libsqlite3.so']);
  await _mustRun('${folder.path}/cityfix');
  await _tar(folder, _files['linux']!);
}

Future<void> _tar(Directory folder, String file) {
  final name = folder.uri.pathSegments.where((part) => part.isNotEmpty).last;
  // Without the user that builds it: whoever unpacks it as root gets files that are their own.
  const nobody = ['--owner=0', '--group=0'];
  return _run('tar', [...nobody, '-czf', '$_dist/$file', '-C', folder.parent.path, name]);
}

Future<void> _windows() async {
  await _build('windows');
  final folder = _folder('cityfix');
  Directory('$_root/build/windows/x64/runner/Release').renameSync(folder.path);
  // The last one comes from Visual Studio. Not every Windows has it: see windows/CMakeLists.txt.
  _mustHave(folder, ['cityfix.exe', 'sqlite3.dll', 'vcruntime140.dll']);
  await _mustRun('${folder.path}/cityfix.exe');
  // The tar of Windows itself, which can write a zip. Git brings another one.
  await _run('${Platform.environment['SystemRoot']}/System32/tar.exe', [
    ...['-a', '-c', '-f', '$_dist/${_files['windows']}', '-C', folder.parent.path, 'cityfix'],
  ]);
}

Future<void> _macos() async {
  await _build('macos');
  final app = Directory('$_root/build/macos/Build/Products/Release/cityfix.app');
  // The questions of the system in Malay.
  _mustHave(app, ['Contents/Resources/ms.lproj/InfoPlist.strings']);
  await _run('codesign', ['--verify', '--deep', '--strict', app.path]);
  await _mustRun('${app.path}/Contents/MacOS/cityfix');
  // An app has links in it, which zip would follow.
  await _run('ditto', ['-c', '-k', '--keepParent', app.path, '$_dist/${_files['macos']}']);
}

Future<void> _iphone() async {
  // Or Apple asks why the app wants the location all the time.
  const never = {'BYPASS_PERMISSION_LOCATION_ALWAYS': '1'};
  await _build('ios', options: ['--no-codesign'], environment: never);
  final app = Directory('$_root/build/ios/iphoneos/Runner.app');
  _mustHave(app, ['Runner', 'Info.plist', 'ms.lproj/InfoPlist.strings']);
  final found = await Process.run('grep', ['-rl', 'requestAlwaysAuthorization', app.path]);
  if (found.exitCode != 1) throw 'It can ask for the location all the time: ${found.stdout}';
}

Future<void> _android() async {
  final environment = Platform.environment;
  if ((environment['CITYFIX_KEYSTORE'] ?? '').isEmpty) {
    stdout.writeln('CITYFIX_KEYSTORE has no key, so there is no app for Android.');
    return;
  }
  String setting(String name) {
    final value = environment[name] ?? '';
    if (value.isEmpty) throw '$name is not set';
    // In such a file, \ says that something special comes.
    return value.replaceAll(r'\', r'\\');
  }

  final keystore = File('$_root/android/release.jks');
  final properties = File('$_root/android/key.properties');
  if (properties.existsSync()) throw 'There is a key in ${properties.path} already';
  try {
    keystore.writeAsBytesSync(
      base64.decode(environment['CITYFIX_KEYSTORE']!.replaceAll(RegExp(r'\s'), '')),
    );
    properties.writeAsStringSync(
      'storeFile=release.jks\n'
      'storePassword=${setting('CITYFIX_KEYSTORE_PASSWORD')}\n'
      'keyAlias=${setting('CITYFIX_KEY_ALIAS')}\n'
      'keyPassword=${setting('CITYFIX_KEY_PASSWORD')}\n',
    );
    await _build('apk');
  } finally {
    for (final file in [keystore, properties]) {
      if (file.existsSync()) file.deleteSync();
    }
  }
  File('$_root/build/app/outputs/flutter-apk/app-release.apk')
      .copySync('$_dist/${_files['android']}');
}

Future<void> _notes(String tag) async {
  final version = RegExp(
    r'^version: ([^+\s]+)',
    multiLine: true,
  ).firstMatch(File('$_root/pubspec.yaml').readAsStringSync())![1];
  if (tag != 'v$version') throw 'The tag is $tag, but the version in pubspec.yaml is $version';
  final server = Platform.environment['CITYFIX_SERVER'] ?? '';
  final repository = Platform.environment['GITHUB_REPOSITORY'] ?? 'tc043/cityfix';
  final hasAndroid = File('$_dist/${_files['android']}').existsSync();
  File('$_dist/notes.md').writeAsStringSync(
    '''
| File | What it is |
| --- | --- |
| `${_files['server']}` | The server for Linux, with the app for browsers. [How to run it](https://github.com/$repository/blob/$tag/server/README.md) |
| `${_files['linux']}` | The app for Linux. Unpack it and start `cityfix/cityfix` |
| `${_files['windows']}` | The app for Windows. Unpack it and start `cityfix\\cityfix.exe` |
| `${_files['macos']}` | The app for macOS |
${hasAndroid ? '| `${_files['android']}` | The app for Android |\n' : ''}
${server.isEmpty ? 'The apps ask for the address of your server.' : 'The apps talk to <$server>.'}

- **Windows and macOS warn** about their apps, since they are not signed by a developer that Microsoft or Apple knows. On Windows, choose **More info** and then **Run anyway**. On a Mac, open the app once, then go to **System Settings > Privacy & Security** and choose **Open Anyway**.
- **There is no app for the iPhone** here: Apple only lets it in through its own store.
${hasAndroid ? '' : '- **There is no app for Android** here, since this repository has no key to sign it with.\n'}''',
  );
}
