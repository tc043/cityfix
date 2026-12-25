// Checks the whole repository: the app, the server, what they share, and the documents.
//
//     dart tool/check.dart                  everything but Android and Docker, in a few minutes
//     dart tool/check.dart --android        that too
//     dart tool/check.dart analyze docs     only these parts
//     dart tool/check.dart --list           what the parts are
//
// It needs Flutter and git, and nothing from pub.dev for itself. "browser" needs Chrome as well, and
// "docker" the ports 80 and 443.
// A part whose tools are missing is skipped, or fails if it was named. The parts run at the same
// time as far as the processors allow.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// One thing to check.
class Part {
  const Part(this.name, this.about, this.check, {this.cores = 1, this.after = const {}});

  final String name;
  final String about;

  /// Answers with a note on what was checked, or throws [Failed] or [Skipped].
  final Future<String> Function() check;

  /// How many processors it keeps busy.
  final int cores;

  /// The parts that have to be over before it starts, if they run too.
  final Set<String> after;
}

// They start in this order: what takes a second, and then the longest first.
const _parts = [
  Part('format', 'dart format has nothing to change', _format),
  Part('tree', 'no Firebase and no keys in the files', _tree),
  Part('docs', 'the links and paths in the documents lead somewhere', _docs),
  Part('test-app', 'flutter test', _testApp, cores: 2),
  Part('web', 'the app for browsers builds, and has all it needs with it', _web, cores: 2),
  Part(
    'browser',
    'that app starts in Chrome, from the real server, a screen reader can log in, and links work',
    _browser,
    after: {'web'},
  ),
  Part('analyze', 'the analyzer has nothing to say in all three packages', _analyze, cores: 2),
  Part('test-server', 'dart test in server/', _testServer),
  Part('test-shared', 'dart test in shared/', _testShared),
  Part('real', 'the server as a program: users, a report, a restart, a backup', _real),
  Part(
    'android',
    'the app for Android builds and asks for no more than it should',
    _android,
    cores: 4,
    after: {'test-app', 'web'},
  ),
  Part(
    'docker',
    'the server with Docker and HTTPS, as server/README.md says: a restart, a backup, and back',
    _docker,
    cores: 4,
    after: {'test-app', 'web'},
  ),
];

/// `--android` adds the first. Otherwise, they only run if they are named.
const _onlyIfAsked = {'android', 'docker'};

const _packages = ['.', 'server', 'shared'];
const _code = ['integration_test', 'lib', 'server', 'shared', 'test', 'tool'];

/// Never another one: docs/decisions.md, D-17.
const _appId = 'io.github.tc043.cityfix';

/// What the app may ask an Android phone for.
const _permissions = {
  'android.permission.INTERNET',
  'android.permission.ACCESS_FINE_LOCATION',
  'android.permission.ACCESS_COARSE_LOCATION',
};

/// The check found something wrong. [message] says what.
class Failed implements Exception {
  const Failed(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The check could not run. [message] says why.
class Skipped implements Exception {
  const Skipped(this.message);
  final String message;
}

final String _root = File.fromUri(Platform.script).absolute.parent.parent.path;
final Directory _work = Directory.systemTemp.createTempSync('cityfix-check-');

Future<void> main(List<String> arguments) async {
  final names = {for (final part in _parts) part.name};
  final options = arguments.where((a) => a.startsWith('-')).toSet();
  final asked = arguments.where((a) => !a.startsWith('-')).toSet();
  final unknown = {
    ...asked.difference(names),
    ...options.difference(const {'--android', '--list'}),
  };
  if (unknown.isNotEmpty) {
    stderr.writeln('There is no ${unknown.join(', ')}. The parts are: ${names.join(', ')}');
    stderr.writeln('Options: --android, --list');
    exitCode = 64;
    return;
  }
  if (options.contains('--list')) {
    for (final part in _parts) {
      final note = _onlyIfAsked.contains(part.name) ? '. Only if it is named' : '';
      stdout.writeln('${part.name.padRight(12)}${part.about}$note');
    }
    return;
  }
  bool isChosen(String name) =>
      asked.contains(name) ||
      asked.isEmpty && !_onlyIfAsked.contains(name) ||
      name == 'android' && options.contains('--android');
  final watch = Stopwatch()..start();
  try {
    final failed = await _runAll([..._parts.where((part) => isChosen(part.name))], asked);
    stdout.writeln('\n${watch.elapsed.inSeconds} seconds');
    stdout.writeln(failed.isEmpty ? 'All is well.' : 'FAILED: ${failed.join(', ')}');
    exitCode = failed.isEmpty ? 0 : 1;
  } finally {
    _work.deleteSync(recursive: true);
  }
}

/// Runs the parts and gives the names of those that failed.
Future<List<String>> _runAll(List<Part> parts, Set<String> named) async {
  if (parts.any((part) => !{'format', 'tree', 'docs'}.contains(part.name))) {
    // Once and first: two at the same time get into each other's way.
    try {
      await _run(_flutter, ['pub', 'get', '--enforce-lockfile']);
      await _run(_dart, ['pub', 'get', '--enforce-lockfile'], folder: 'server');
      await _run(_dart, ['pub', 'get'], folder: 'shared');
    } on Failed catch (problem) {
      stdout.writeln('Getting the packages failed.\n$problem');
      return ['pub get'];
    }
  }
  final waiting = List.of(parts);
  final running = <Part, Future<Part>>{};
  final failed = <String>[];
  while (waiting.isNotEmpty || running.isNotEmpty) {
    for (final part in List.of(waiting)) {
      final busy = running.keys.fold(0, (sum, other) => sum + other.cores);
      final fits = running.isEmpty || busy + part.cores <= max(2, Platform.numberOfProcessors);
      final unfinished = {for (final other in waiting.followedBy(running.keys)) other.name};
      if (!fits || part.after.intersection(unfinished).isNotEmpty) continue;
      waiting.remove(part);
      running[part] = _play(part, named.contains(part.name)).then((good) {
        if (!good) failed.add(part.name);
        return part;
      });
    }
    unawaited(running.remove(await Future.any(running.values)));
  }
  return failed;
}

/// Runs one part, says how it went, and gives whether it went well.
Future<bool> _play(Part part, bool named) async {
  final watch = Stopwatch()..start();
  var word = 'passed';
  String text;
  try {
    text = await part.check();
  } on Skipped catch (reason) {
    word = named ? 'FAILED' : 'skipped';
    text = reason.message;
  } on Failed catch (problem) {
    word = 'FAILED';
    text = problem.message;
  } on Object catch (error, stack) {
    word = 'FAILED';
    text = '$error\n$stack'; // So that the other parts go on.
  }
  final seconds = (watch.elapsedMilliseconds / 1000).toStringAsFixed(1).padLeft(6);
  final lines = [if (word == 'FAILED') part.about, ...text.trimRight().split('\n')];
  stdout.writeln('${word.padRight(8)} ${part.name.padRight(12)}$seconds s  ${lines.first}');
  for (final line in lines.skip(1)) {
    stdout.writeln('    $line');
  }
  return word != 'FAILED';
}

// ---------------------------------------------------------------------------- running programs

/// The Dart that runs this, and the Flutter that it came with.
final String _dart = Platform.resolvedExecutable;
final String _flutter = () {
  final name = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final beside = File('${File(_dart).parent.path}/../../../$name');
  return beside.existsSync() ? beside.absolute.path : name;
}();

/// What the program printed. It fails if the program does, or takes too long.
Future<String> _run(
  String program,
  List<String> arguments, {
  String folder = '.',
  Map<String, String> environment = const {},
  Duration limit = const Duration(minutes: 10),
}) async {
  final process = await Process.start(
    program,
    arguments,
    workingDirectory: '$_root/$folder',
    environment: {'CI': 'true', ...environment},
    runInShell: Platform.isWindows,
  );
  unawaited(process.stdin.close());
  final output = StringBuffer();
  Future<void> read(Stream<List<int>> stream) =>
      stream.transform(const Utf8Decoder(allowMalformed: true)).forEach(output.write);
  final reading = Future.wait([read(process.stdout), read(process.stderr)]);
  var inTime = true;
  final code = await process.exitCode.timeout(
    limit,
    onTimeout: () {
      inTime = false;
      process.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  // Something that the program started may hold on to the output.
  await reading.timeout(const Duration(seconds: 5), onTimeout: () => const []);
  if (code == 0) return '$output';
  final name = program.split(RegExp(r'[/\\]')).last;
  throw Failed(
    '\$ $name ${arguments.join(' ')}${folder == '.' ? '' : '   (in $folder/)'}\n'
    '${_useful('$output')}\n'
    '${inTime ? 'exit status $code' : 'stopped after ${limit.inMinutes} minutes'}',
  );
}

/// The output without what says that all is well, and not too long.
String _useful(String output, {int most = 60}) {
  final noise = RegExp(r'^\d\d:\d\d \+\d+[^:]*: (?!.*\[E\]|Some tests)|^\s*$|^Picked up ');
  final lines = [...output.split(RegExp(r'[\r\n]+')).where((line) => !noise.hasMatch(line))];
  if (lines.length <= most) return lines.join('\n');
  return [
    ...lines.take(most ~/ 2),
    '... ${lines.length - most} lines left out ...',
    ...lines.skip(lines.length - most ~/ 2),
  ].join('\n');
}

/// The files that are in git, or would be with the next commit.
Future<List<String>> _files() async {
  final found = await _run('git', ['ls-files', '-z', '-co', '--exclude-standard']);
  return [
    for (final file in found.split('\u0000'))
      if (file.isNotEmpty && File('$_root/$file').existsSync()) file,
  ];
}

// ---------------------------------------------------------------------------- the code

Future<String> _format() async {
  const change = ['--output=none', '--set-exit-if-changed'];
  final output = await _run(_dart, ['format', ...change, ..._code]);
  return RegExp(r'\d+ files').firstMatch(output)?[0] ?? output.trim();
}

Future<String> _analyze() async {
  await _run(_flutter, ['analyze', '--no-pub']);
  for (final package in _packages.skip(1)) {
    await _run(_dart, ['analyze', '--fatal-infos'], folder: package);
  }
  return '${_packages.length} packages';
}

/// Without what the tests that pass print, or nobody finds the others.
const _quiet = ['--reporter', 'failures-only'];

Future<String> _testApp() async => _passed(
  await _run(_flutter, [
    'test',
    '--no-pub',
    // By itself, it leaves two of them out, and takes twice as long.
    '--concurrency=${Platform.numberOfProcessors}',
    ..._quiet,
  ]),
);

Future<String> _testServer() async =>
    _passed(await _run(_dart, ['test', ..._quiet], folder: 'server'));

Future<String> _testShared() async {
  if (!Directory('$_root/shared/test').existsSync()) throw const Skipped('it has no tests');
  return _passed(await _run(_dart, ['test', ..._quiet], folder: 'shared'));
}

String _passed(String output) {
  final counts = RegExp(r'\+(\d+)(?: ~(\d+))?: All tests passed!').allMatches(output).lastOrNull;
  if (counts == null) throw Failed('No test ran.\n${_useful(output)}');
  return '${counts[1]} tests${counts[2] == null ? '' : ', and ${counts[2]} left out'}';
}

Future<String> _tree() async {
  // In pieces, or this file would find itself.
  final leftover = RegExp(
    ['fire', 'base|goo', 'gle-services|Goo', 'gleService'].join(),
    caseSensitive: false,
  );
  final key = RegExp(
    r'AIza[\w-]{35}|AKIA[0-9A-Z]{16}|gh[pousr]_\w{36}|xox[abp]-[\w-]{10}|"private_key"\s*:|'
    '-----BEGIN [A-Z ]*PRIVATE'
    ' KEY',
  );
  final secretFile = RegExp(
    r'(^|/)(\.env(\..*)?|key\.properties|.*\.(jks|keystore|p12|pem|mobileprovision|db))$',
  );
  final problems = <String>[];
  final files = await _files();
  for (final file in files) {
    if (secretFile.hasMatch(file)) problems.add('$file does not belong in git');
    if (leftover.hasMatch(file)) problems.add('$file is a leftover');
    final String text;
    try {
      text = File('$_root/$file').readAsStringSync();
    } on FileSystemException {
      continue; // A picture.
    }
    if (key.hasMatch(text)) problems.add('$file has something that looks like a key');
    // The documents and this file say that it is gone.
    if (file.endsWith('.md') || file == 'tool/check.dart') continue;
    if (leftover.firstMatch(text) case final found?) problems.add('$file still has ${found[0]}');
  }
  if (problems.isNotEmpty) throw Failed(problems.join('\n'));
  return '${files.length} files';
}

// ---------------------------------------------------------------------------- the real thing

/// The server as a program, made once.
final Future<String> _program = () async {
  await _run(_dart, ['build', 'cli', '--output', '${_work.path}/server'], folder: 'server');
  return '${_work.path}/server/bundle/bin/cityfix_server${Platform.isWindows ? '.exe' : ''}';
}();

/// The running server, on a port that is free.
class _Server {
  _Server._(this._process, this.address, this._output);

  static Future<_Server> start(String data, [List<String> options = const []]) async {
    final process = await Process.start(await _program, [
      ...['--data', '${_work.path}/$data', 'serve', '--host', '127.0.0.1', '--port', '0'],
      ...options,
    ]);
    final (output, address) = (StringBuffer(), Completer<Uri>());
    for (final stream in [process.stdout, process.stderr]) {
      stream.transform(utf8.decoder).listen((text) {
        output.write(text);
        final found = RegExp(r'http://localhost:\d+').firstMatch('$output');
        if (found != null && !address.isCompleted) address.complete(Uri.parse(found[0]!));
      });
    }
    final code = process.exitCode.then<Uri>(
      (code) => throw Failed('The server ended with $code.\n$output'),
    );
    try {
      final found = await Future.any([address.future, code]).timeout(const Duration(minutes: 3));
      code.ignore();
      return _Server._(process, found, output);
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      throw Failed('The server did not say where it answers.\n$output');
    }
  }

  final Process _process;
  final Uri address;
  final StringBuffer _output;

  /// Stops it as `Ctrl+C` does.
  Future<void> stop() async {
    _process.kill(ProcessSignal.sigint);
    final code = await _process.exitCode.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        throw Failed('The server does not stop.\n$_output');
      },
    );
    if (code != 0 && !Platform.isWindows) throw Failed('The server ended with $code.\n$_output');
  }
}

Future<String> _real() async {
  final program = await _program;
  Future<String> command(List<String> words) =>
      _run(program, ['--data', '${_work.path}/real.db', ...words]);
  Future<String> client(_Server server, String step) =>
      _run(_dart, ['tool/try_server.dart', '${server.address}', step]);

  final first = await _Server.start('real.db');
  try {
    await client(first, 'before');
    // Both work while the server runs.
    await command(['role', 'mod@example.org', 'moderator']);
    await command(['backup', '${_work.path}/copy.db']);
  } finally {
    await first.stop();
  }
  // The copy has everything, so the rest goes on with it.
  final second = await _Server.start('copy.db');
  try {
    return (await client(second, 'after')).trim();
  } finally {
    await second.stop();
  }
}

String get _webFolder => '${_work.path}/web';

Future<String> _web() async {
  const options = ['--wasm', '--no-pub', '--no-web-resources-cdn', '--output'];
  await _run(_flutter, ['build', 'web', ...options, _webFolder]);
  // Chrome gets the first two, other browsers the others: docs/decisions.md, D-10. If one of
  // Flutter's own files were missing, the browser would ask Google for it.
  const wasm = ['main.dart.wasm', 'canvaskit/skwasm.wasm'];
  const javaScript = ['main.dart.js', 'canvaskit/canvaskit.wasm'];
  for (final file in ['index.html', ...wasm, ...javaScript]) {
    if (!File('$_webFolder/$file').existsSync()) throw Failed('There is no $file.');
  }
  final files = Directory(_webFolder).listSync(recursive: true).whereType<File>();
  final bytes = files.fold(0, (sum, file) => sum + file.lengthSync());
  return '${(bytes / 1e6).toStringAsFixed(0)} MB';
}

Future<String> _browser() async {
  final chrome = _chrome();
  if (chrome == null) throw const Skipped('there is no Chrome. CHROME_EXECUTABLE can name it');
  if (!File('$_webFolder/index.html').existsSync()) await _web();
  // What a browser other than Chrome gets.
  const noWasm = '<script>WebAssembly.validate = () => false;</script>';
  final start = File('$_webFolder/index.html').readAsStringSync();
  File('$_webFolder/js.html').writeAsStringSync(start.replaceFirst('<body>', '<body>$noWasm'));
  // What one sees with a slow network, here in Malay.
  final noApp = start.replaceFirst('<script src="flutter_bootstrap.js" async></script>', '');
  File('$_webFolder/slow.html').writeAsStringSync(noApp);
  final server = await _Server.start('browser.db', ['--web', _webFolder]);
  try {
    final (waiting, colors) = await _open(chrome, server.address.resolve('slow.html'), 'ms');
    if (!RegExp('<html[^>]* lang="ms"').hasMatch(waiting) || !waiting.contains('id="loading"')) {
      throw const Failed('It does not say in Malay that it is loading.');
    }
    if (colors < 5) throw Failed('It is blank until it is there, with only $colors colors.');
    await _loginPage(chrome, server.address, 'skwasm');
    await _loginPage(chrome, server.address.resolve('js.html'), 'canvaskit');
    await _addresses(chrome, server.address);
    return 'its login is there for a screen reader too, without the rest of the internet, and so is '
        'the page of a link';
  } finally {
    await server.stop();
  }
}

/// Opens [address] in Chrome, presses nothing, and gives what is there then, and how many colors one
/// sees.
Future<(String, int)> _open(String chrome, Uri address, String language) async {
  final picture = File('${_work.path}/browser.png');
  final page = await _run(chrome, [
    ...['--headless', '--no-sandbox', '--no-first-run', '--window-size=390,844'],
    ...['--user-data-dir=${_work.path}/chrome', '--enable-logging=stderr'],
    // A graphics card that is only a program, for computers without one.
    ...['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
    // The app has to do without the rest of the internet.
    ...['--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost', '--no-proxy-server'],
    ...['--virtual-time-budget=20000', '--screenshot=${picture.path}', '--dump-dom'],
    ...['--accept-lang=$language', '$address'],
  ], limit: const Duration(minutes: 3));
  return (page, _colorsIn(picture.readAsBytesSync()));
}

/// Looks at the login of the app at [address]. [renderer] tells which of the two apps it has to be:
/// the one in WebAssembly has "skwasm".
Future<void> _loginPage(String chrome, Uri address, String renderer) async {
  var (page, colors) = await _open(chrome, address, 'en');
  // Chrome's clock runs ahead here, so on a busy computer it is sometimes done just before the
  // first frame is.
  for (var left = 3; page.contains('id="loading"') && left > 0; left--) {
    (page, colors) = await _open(chrome, address, 'en');
  }
  final errors = RegExp(r'"(Uncaught[^\n]*)').allMatches(page).map((found) => found[1]);
  if (errors.isNotEmpty) throw Failed(errors.join('\n'));
  if (!page.contains('<flutter-view')) throw Failed('It did not start.\n${_useful(page)}');
  if (!page.contains('flt-renderer="$renderer"')) throw Failed('$address is not with $renderer.');
  if (page.contains('id="loading"')) throw const Failed('"Loading" is still over the app.');
  // A screen reader reads these, and not the picture that the app draws.
  final elements = {
    'the field for the email': RegExp('<input[^>]* aria-label="Email"'),
    'the field for the password': RegExp('<input[^>]* aria-label="Password"'),
    'the button': RegExp('<[^>]* role="button"[^>]*>Log in<'),
  };
  for (final MapEntry(key: what, value: element) in elements.entries) {
    if (!element.hasMatch(page)) throw Failed('A screen reader does not find $what of the login.');
  }
  if (colors < 20) throw Failed('The page is blank: it has only $colors colors.');
}

String? _chrome() {
  final folders = (Platform.environment['PATH'] ?? '').split(Platform.isWindows ? ';' : ':');
  return [
    ?Platform.environment['CHROME_EXECUTABLE'],
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    r'C:\Program Files\Google\Chrome\Application\chrome.exe',
    for (final folder in folders)
      for (final name in ['google-chrome', 'chromium', 'chromium-browser']) '$folder/$name',
  ].where((path) => File(path).existsSync()).firstOrNull;
}

/// Opens the link to a report without a login, logs in, loads the page again, and goes back.
Future<void> _addresses(String chrome, Uri server) async {
  await _run(_dart, ['tool/try_server.dart', '$server', 'before']);
  const report = '#/report/report-of-the-check';
  String at(String address, String words) =>
      '!window.isOld && location.hash == "$address" && document.body.innerHTML.includes("$words")';

  final page = await _Page.open(chrome);
  try {
    await page.tell('Page.navigate', {'url': '$server/$report'});
    await page.until('the login, at the address of the report', at(report, 'Password'));
    for (final (label, text) in [
      ('Email', 'ann@example.org'),
      ('Password', 'only for this check'),
    ]) {
      await page.run('document.querySelector(`input[aria-label="$label"]`).focus()');
      // Flutter gives a field its name once it listens to it.
      await page.until('the field "$label"', 'document.activeElement.name != ""');
      await page.tell('Input.insertText', {'text': text});
    }
    await page.run(
      'for (const b of document.querySelectorAll("[role=button]")) '
      'if (b.textContent == "Log in") b.click()',
    );
    await page.until('the report after the login', at(report, 'Pothole'));
    await page.run('window.isOld = true');
    await page.tell('Page.reload');
    await page.until('the report after a reload', at(report, 'Pothole'));
    await page.run('history.back()');
    await page.until('Home below the report', at('', 'Report a problem'));
  } finally {
    await page.close();
  }
}

/// A page in Chrome that does what this program says, with the protocol of Chrome's DevTools.
class _Page {
  _Page._(this._process, this._socket) {
    _socket.listen((message) {
      final answer = jsonDecode(message as String) as Map<String, Object?>;
      _waiting.remove(answer['id'])?.complete(answer);
    });
  }

  static Future<_Page> open(String chrome) async {
    final process = await Process.start(chrome, [
      ...['--headless', '--no-sandbox', '--no-first-run', '--window-size=390,844'],
      ...['--user-data-dir=${_work.path}/chrome-page', '--accept-lang=en', '--no-proxy-server'],
      ...['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
      ...['--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost, EXCLUDE 127.0.0.1'],
      ...['--remote-debugging-port=0', 'about:blank'],
    ]);
    unawaited(process.stdout.drain<void>());
    final port = Completer<String>();
    process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final found = RegExp(r'^DevTools listening on ws://127\.0\.0\.1:(\d+)/').firstMatch(line);
      if (found != null) port.complete(found[1]);
    });
    final http = HttpClient();
    try {
      final list = Uri.parse(
        'http://127.0.0.1:${await port.future.timeout(const Duration(minutes: 1))}/json/list',
      );
      final answer = await (await http.getUrl(list)).close();
      final pages = jsonDecode(await utf8.decodeStream(answer)) as List<Object?>;
      final page = pages.cast<Map<String, Object?>>().firstWhere((page) => page['type'] == 'page');
      final address = page['webSocketDebuggerUrl']! as String;
      final opened = _Page._(process, await WebSocket.connect(address));
      // Or its window is in the background, and no field gets the focus.
      await opened.tell('Emulation.setFocusEmulationEnabled', {'enabled': true});
      return opened;
    } on Object {
      process.kill();
      rethrow;
    } finally {
      http.close();
    }
  }

  final Process _process;
  final WebSocket _socket;
  final _waiting = <int, Completer<Map<String, Object?>>>{};
  int _last = 0;

  Future<Map<String, Object?>> tell(String method, [Map<String, Object?> how = const {}]) {
    final answer = _waiting[++_last] = Completer();
    _socket.add(jsonEncode({'id': _last, 'method': method, 'params': how}));
    return answer.future.timeout(const Duration(minutes: 1));
  }

  /// Runs JavaScript. Null too if the page goes away meanwhile.
  Future<Object?> run(String script) async {
    final answer = await tell('Runtime.evaluate', {'expression': script, 'returnByValue': true});
    return switch (answer) {
      {'result': {'result': {'value': final Object value}}} => value,
      _ => null,
    };
  }

  /// Waits until the JavaScript [isSo] is true.
  Future<void> until(String what, String isSo) async {
    for (var left = 300; left > 0; left--) {
      if (await run(isSo) == true) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw Failed('Chrome does not show $what. It is at ${await run('location.href')}.');
  }

  Future<void> close() async {
    await _socket.close();
    _process.kill();
    await _process.exitCode;
  }
}

/// How many colors are in a PNG as Chrome writes it, up to 100.
int _colorsIn(List<int> png) {
  int number(int at) => png[at] << 24 | png[at + 1] << 16 | png[at + 2] << 8 | png[at + 3];
  final channels = png[25] == 6 ? 4 : 3;
  final row = number(16) * channels;
  final packed = <int>[];
  for (var at = 8; at < png.length; at += number(at) + 12) {
    if (ascii.decode(png.sublist(at + 4, at + 8)) == 'IDAT') {
      packed.addAll(png.sublist(at + 8, at + 8 + number(at)));
    }
  }
  final bytes = zlib.decode(packed);
  final colors = <int>{};
  var above = List.filled(row, 0);
  for (var at = 0; at < bytes.length && colors.length < 100; at += row + 1) {
    final line = bytes.sublist(at + 1, at + 1 + row);
    // Each value is what it adds to a guess from its neighbors.
    for (var i = 0; i < row; i++) {
      final (left, corner) = i < channels ? (0, 0) : (line[i - channels], above[i - channels]);
      final up = above[i];
      final guess = switch (bytes[at]) {
        1 => left,
        2 => up,
        3 => (left + up) ~/ 2,
        4 => _nearest(left, up, corner),
        _ => 0,
      };
      line[i] = (line[i] + guess) & 255;
    }
    for (var i = 0; i < row; i += channels) {
      colors.add(line[i] << 16 | line[i + 1] << 8 | line[i + 2]);
    }
    above = line;
  }
  return colors.length;
}

int _nearest(int left, int up, int corner) {
  final (a, b, c) = ((up - corner).abs(), (left - corner).abs(), (left + up - 2 * corner).abs());
  if (a <= b && a <= c) return left;
  return b <= c ? up : corner;
}

Future<String> _android() async {
  final environment = Platform.environment;
  if (environment['ANDROID_HOME'] == null && environment['ANDROID_SDK_ROOT'] == null) {
    throw const Skipped('ANDROID_HOME does not say where the Android SDK is');
  }
  // The first time, it fetches the tools.
  const options = ['build', 'apk', '--debug', '--no-pub'];
  await _run(_flutter, options, limit: const Duration(minutes: 30));
  final manifest = Directory('$_root/build/app/intermediates/merged_manifests/debug')
      .listSync(recursive: true)
      .whereType<File>()
      .firstWhere((file) => file.path.endsWith('AndroidManifest.xml'))
      .readAsStringSync();
  if (!manifest.contains('package="$_appId"')) throw const Failed('Its ID is not $_appId.');
  final asks = {
    for (final found in RegExp(
      r'<uses-permission\S*\s[^>]*?android:name="([^"]+)"',
    ).allMatches(manifest))
      found[1]!,
  };
  // Android makes this one for the app itself.
  asks.removeWhere((name) => name.endsWith('.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'));
  final (more, less) = (asks.difference(_permissions), _permissions.difference(asks));
  if (more.isNotEmpty) throw Failed('It also asks for ${more.join(', ')}');
  if (less.isNotEmpty) throw Failed('It does not ask for ${less.join(', ')}');
  final apk = File('$_root/build/app/outputs/flutter-apk/app-debug.apk');
  return '${(apk.lengthSync() / 1e6).toStringAsFixed(0)} MB, and ${asks.length} permissions';
}

/// Everything has a name of its own here, so that a server that runs on this computer is left alone.
Future<String> _docker() async {
  Future<String> compose(List<String> words) => _run(
    'docker',
    ['compose', '--project-name', 'cityfix-check', ...words],
    folder: 'server',
    environment: const {'DOMAIN': 'localhost', 'CITYFIX_CONTACT': 'whoever runs this check'},
    limit: const Duration(minutes: 30),
  );
  Future<String> server(List<String> words) =>
      compose(['exec', '-T', 'cityfix', 'cityfix_server', ...words]);
  // Nobody gives a certificate for localhost, so Caddy signs it itself, with this.
  final signedBy = '${_work.path}/caddy.crt';
  Future<String> client(String step) async {
    await _untilHttps(signedBy);
    return _run(_dart, [
      ...['--root-certs-file=$signedBy', 'tool/try_server.dart', 'https://localhost', step],
    ]);
  }

  try {
    await compose(['version']);
  } on ProcessException {
    throw const Skipped('there is no Docker');
  }
  try {
    await compose(['up', '--detach', '--build']);
    const certificate = 'caddy:/data/caddy/pki/authorities/local/root.crt';
    await _until('Caddy has made a certificate', () async {
      await compose(['cp', certificate, signedBy]);
    });
    await client('before');
    await compose(['exec', '-T', 'cityfix', 'printenv', 'CITYFIX_CONTACT']);
    await server(['role', 'mod@example.org', 'moderator']);
    await server(['backup', '/backups/copy.db']);
    await compose(['restart']);
    final found = await client('after');
    // What "after" did is not in the backup, so it finds everything as it was before.
    await compose(['stop', 'cityfix']);
    const back = 'rm /data/cityfix.db* && cp /backups/copy.db /data/cityfix.db';
    await compose(['run', '--rm', '--entrypoint', 'sh', 'cityfix', '-c', back]);
    await compose(['start', 'cityfix']);
    await client('after');
    await compose(['cp', 'cityfix:/backups', '${_work.path}/backups']);
    if (!File('${_work.path}/backups/copy.db').existsSync()) throw const Failed('No backup.');
    return found.trim();
  } on Failed catch (problem) {
    final logs = await compose(['logs', '--no-color', '--tail', '30']);
    throw Failed('$problem\n${_useful(logs)}');
  } finally {
    await compose(['down', '--volumes', '--rmi', 'local']);
  }
}

/// Waits until the server answers behind Caddy, and has the app for browsers.
Future<void> _untilHttps(String signedBy) => _until('the server answers with HTTPS', () async {
  final http = HttpClient(context: SecurityContext()..setTrustedCertificates(signedBy));
  try {
    for (final path in ['api/health', 'flutter_bootstrap.js']) {
      final response = await (await http.getUrl(Uri.parse('https://localhost/$path'))).close();
      if (response.statusCode != 200) throw Failed('/$path gives ${response.statusCode}');
    }
  } finally {
    http.close(force: true);
  }
});

/// Tries [what] once a second, for a minute.
Future<void> _until(String what, Future<void> Function() isSo) async {
  for (var left = 60; ; left--) {
    try {
      return await isSo();
    } on Exception catch (error) {
      if (left == 0) throw Failed('It took too long until $what: $error');
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}

// ---------------------------------------------------------------------------- the documents

const _wiki = 'docs/agent/wiki/';
const _map = '${_wiki}code-map.md';

Future<String> _docs() async {
  final files = await _files();
  final pages = files.where((file) => file.endsWith('.md')).toList();
  final problems = <String>[];
  final onMap = <String>{};
  var links = 0;
  for (final page in pages) {
    for (final target in _linksIn(page)) {
      links++;
      final [path, ...anchor] = target.split('#');
      final other = path.isEmpty ? page : _from(page, path);
      if (page == _map) onMap.add(other);
      if (!_isThere(other)) {
        problems.add('$page: there is no $target');
      } else if (anchor.isNotEmpty && other.endsWith('.md')) {
        if (!_anchorsIn(other).contains(anchor.first)) {
          problems.add('$page: no heading for $target');
        }
      }
    }
  }

  // Paths that are only named, such as `lib/data`.
  final folders = {for (final file in files) file.split('/').first};
  for (final page in pages.where((page) => page == 'AGENTS.md' || page.startsWith(_wiki))) {
    for (final found in RegExp('`([^`\n]+)`').allMatches(_withoutBlocks(page))) {
      final path = found[1]!.replaceFirst(RegExp(r'/$'), '');
      if (!RegExp(r'^[\w.-]+(/[\w.-]+)+$').hasMatch(path)) continue;
      if (!folders.contains(path.split('/').first) || _isThere(path)) continue;
      // Such as what holds the keys.
      final ignored = await Process.run('git', [
        ...['check-ignore', '-q', path],
      ], workingDirectory: _root);
      if (ignored.exitCode != 0) problems.add('$page: there is no $path');
    }
  }

  final code = files.where((f) => f.endsWith('.dart') && _code.contains(f.split('/').first));
  for (final file in code.where((file) => !onMap.contains(file))) {
    problems.add('$_map: $file is missing');
  }

  // Every page of the wiki says what it is and where it has it from.
  for (final page in pages.where((page) => page.startsWith(_wiki))) {
    final head = RegExp(r'^---\n(.*?)\n---\n', dotAll: true).firstMatch(_text(page))?[1] ?? '';
    for (final key in page == '${_wiki}index.md' ? ['okf_version'] : ['type', 'sources']) {
      if (!RegExp('^$key:', multiLine: true).hasMatch(head)) problems.add('$page: no $key');
    }
    for (final source in RegExp(r'^  - resource: ([^"\s]\S*)$', multiLine: true).allMatches(head)) {
      if (!_isThere(_from(page, source[1]!))) problems.add('$page: no source ${source[1]}');
    }
  }
  if (problems.isNotEmpty) throw Failed(problems.join('\n'));
  return '$links links in ${pages.length} pages, and ${code.length} files on the map';
}

String _text(String page) => File('$_root/$page').readAsStringSync().replaceAll('\r\n', '\n');

bool _isThere(String path) =>
    FileSystemEntity.typeSync('$_root/$path') != FileSystemEntityType.notFound;

/// Where [path] leads from [page].
String _from(String page, String path) =>
    Uri.decodeFull(Uri.parse('/$page').resolve(path).path).replaceAll(RegExp(r'^/|/$'), '');

String _withoutBlocks(String page) =>
    _text(page).replaceAll(RegExp(r'^ *(```|~~~).*?^ *\1 *$', multiLine: true, dotAll: true), '');

/// Where the links and pictures of a page lead, but for those on the web.
Iterable<String> _linksIn(String page) {
  final text = _withoutBlocks(page).replaceAll(RegExp('`[^`\n]*`'), '');
  final onTheWeb = RegExp(r'^[a-z][a-z0-9+.-]*:');
  return [
        RegExp(r'\]\(<?([^)>\s]+)>?(?:\s+"[^"]*")?\)'),
        RegExp(r'^\[[^\]]+\]:\s*(\S+)', multiLine: true),
        RegExp('(?:href|src)="([^"]+)"'),
      ]
      .expand((kind) => kind.allMatches(text))
      .map((found) => found[1]!)
      .where((target) => !onTheWeb.hasMatch(target));
}

/// The names that GitHub gives the headings of a page.
Set<String> _anchorsIn(String page) {
  final anchors = <String>{};
  final headings = RegExp(r'^#{1,6} +(.*?)(?: +#+)? *$', multiLine: true);
  for (final heading in headings.allMatches(_withoutBlocks(page))) {
    final words = heading[1]!.replaceAllMapped(
      RegExp(r'\[([^\]]*)\]\([^)]*\)'),
      (link) => link[1]!,
    );
    final plain = words
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}_\- ]', unicode: true), '')
        .replaceAll(' ', '-');
    var name = plain;
    for (var again = 1; !anchors.add(name); again++) {
      name = '$plain-$again';
    }
  }
  return anchors;
}
