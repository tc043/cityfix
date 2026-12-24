import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Loads the fonts of Flutter, so that texts are as wide as in the app. Without them, every letter
/// is a square.
Future<void> loadFonts() => _fonts;

final _fonts = () async {
  // flutter_tester is in bin/cache/artifacts/engine/PLATFORM.
  final folder = '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts';
  for (final (family, files) in const [
    ('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']),
    ('MaterialIcons', ['MaterialIcons-Regular.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(File('$folder/$file').readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }
}();

/// Lets [NetworkImage] load the photos with another client, such as that of the test server. In
/// other tests, every photo is an error.
class PhotosFrom extends HttpOverrides {
  PhotosFrom._();

  static final _overrides = PhotosFrom._();
  static http.Client? _client;

  // Flutter makes one client for all photos and keeps it, so this can change without a new one.
  static set client(http.Client client) {
    HttpOverrides.global = _overrides;
    _client = client;
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) => _HttpClient();
}

class _HttpClient extends Fake implements HttpClient {
  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request(url);
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.url);

  final Uri url;

  @override
  Future<HttpClientResponse> close() async => _Response(await PhotosFrom._client!.get(url));
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  _Response(this._response) : super(Stream.value(_response.bodyBytes));

  final http.Response _response;

  @override
  int get statusCode => _response.statusCode;
  @override
  int get contentLength => _response.bodyBytes.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
