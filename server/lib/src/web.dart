import 'dart:io';
import 'dart:isolate';

import 'package:shelf/shelf.dart';
import 'package:shelf_static/shelf_static.dart';

/// What gets much smaller when it is packed. Pictures are packed already.
final _packable = RegExp(r'\.(js|mjs|wasm|json|html|svg|ttf|otf)$');

/// Hands out the app for browsers from [folder], where "flutter build web" has put it.
Handler webHandler(String folder) {
  final files = createStaticHandler(folder, defaultDocument: 'index.html');

  /// The packed files, by their path, with the tag of the version that each was made from.
  final packed = <String, ({String? tag, Future<List<int>> bytes})>{};

  return (request) async {
    final found = await files(request);
    final plain = found.change(
      headers: const {
        // A new version of the app has the same file names, so a browser has to ask each time
        // whether the file that it has is still the right one.
        'cache-control': 'no-cache',
        'vary': 'accept-encoding',
      },
    );
    // Who asks for a part means one of the file as it is.
    if (found.statusCode != 200 || !_takesGzip(request)) return plain;
    final path = _fileOf([folder, ...request.url.pathSegments].join('/'));
    if (path == null || !_packable.hasMatch(path)) return plain;

    // The tag says how large the file is and when it was changed.
    final tag = found.headers['etag'];
    var file = packed[path];
    if (file == null || file.tag != tag) file = packed[path] = (tag: tag, bytes: _pack(path));
    final List<int> bytes;
    try {
      bytes = await file.bytes;
    } on FileSystemException {
      // It was taken away right now. The next one who asks tries again.
      if (packed[path] == file) packed.remove(path);
      return plain;
    }
    return plain.change(
      headers: {
        'content-encoding': 'gzip',
        'content-length': '${bytes.length}',
        'accept-ranges': 'none',
      },
      body: request.method == 'HEAD' ? null : bytes,
    );
  };
}

/// The one path of a file, however somebody asks for it. Or `a//b.js` and `a///b.js` would each be
/// packed and kept, until there is no memory left. Null if it was taken away right now.
String? _fileOf(String asked) {
  try {
    final file = FileSystemEntity.isDirectorySync(asked) ? '$asked/index.html' : asked;
    return File(file).resolveSymbolicLinksSync();
  } on FileSystemException {
    return null;
  }
}

/// Packs a long answer of the API, such as the pins of a map: that takes 3 ms and saves two thirds.
/// An answer to anything but a GET can hold a token. How well one is packed could give it away.
Future<Response> packAnswer(Request request, Response answer) async {
  if (request.method != 'GET' ||
      answer.mimeType != 'application/json' ||
      (answer.contentLength ?? 0) < 4096 ||
      !_takesGzip(request)) {
    return answer;
  }
  final bytes = gzip.encode([for (final part in await answer.read().toList()) ...part]);
  return answer.change(
    headers: {'content-encoding': 'gzip', 'content-length': '${bytes.length}'},
    body: bytes,
  );
}

/// Not on the thread that answers: this takes a quarter of a second for the largest one.
Future<List<int>> _pack(String path) =>
    Isolate.run(() => gzip.encode(File(path).readAsBytesSync()));

bool _takesGzip(Request request) {
  for (final way in (request.headers['accept-encoding'] ?? '').toLowerCase().split(',')) {
    final [name, ...rest] = [for (final word in way.split(';')) word.trim()];
    // "q=0" says that it doesn't.
    if (name == 'gzip') return !rest.any(RegExp(r'^q=0(\.0*)?$').hasMatch);
  }
  return false;
}
