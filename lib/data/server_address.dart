import 'dart:convert';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:http/http.dart' as http;

const _noAddress = 'Please enter an address such as cityfix.example.org';
const _notSafe =
    'Passwords could be read on the way to this server. Its address has to start with https.';

final _name = RegExp(r'^[a-z0-9_-]+(\.[a-z0-9_-]+)*\.?$');

/// What is wrong with the address of a server that the user typed, or null.
String? checkServer(String text) {
  final server = parseServer(text);
  if (server == null) return _noAddress;
  return _isSafe(server) ? null : _notSafe;
}

/// The server that the user means, or null if [text] is no address. Without `http://` or
/// `https://` in front, it is https for all but local addresses.
Uri? parseServer(String text) {
  final typed = text.trim();
  final hasScheme = typed.contains('://');
  final uri = Uri.tryParse(hasScheme ? typed : '//$typed');
  if (uri == null || hasScheme && !uri.isScheme('http') && !uri.isScheme('https')) return null;
  if (!uri.host.contains(':') && !_name.hasMatch(uri.host) || uri.port > 65535) return null;
  return _root(uri, scheme: hasScheme ? uri.scheme : (isLocal(uri.host) ? 'http' : 'https'));
}

/// The API is at the root of a server, so the rest of an address is of no use.
Uri _root(Uri uri, {required String scheme}) =>
    Uri(scheme: scheme, host: uri.host, port: uri.hasPort ? uri.port : null);

/// An office network often has no certificate. On the internet, there is no reason to go without.
bool _isSafe(Uri server) => server.isScheme('https') || isLocal(server.host);

/// Whether a host is this device or in the same network, going by its name or number.
bool isLocal(String host) {
  if (host.contains(':')) {
    final [first, second, ...] = Uri.parseIPv6Address(host);
    return host == '::1' || first & 0xfe == 0xfc || first == 0xfe && second & 0xc0 == 0x80;
  }
  try {
    return switch (Uri.parseIPv4Address(host)) {
      [10 || 127, ...] || [192, 168, ...] || [169, 254, ...] => true,
      [172, final second, ...] => second >= 16 && second < 32,
      _ => false,
    };
  } on FormatException {
    return !host.contains('.') || host.endsWith('.local');
  }
}

/// Makes sure that CityFix answers at an address. What this gives can be another one: many servers
/// send whoever comes over http on to https. What is wrong comes as if the server had said it
/// about the field `address`, so that a form shows it there.
Future<Uri> findServer(Uri server, {http.Client? client}) async {
  final asked = server.resolve('/api/health');
  final used = client ?? http.Client();
  try {
    final (response, body) = await _get(used, asked).timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) {
      if (jsonDecode(utf8.decode(body)) case {'ok': true}) {
        final from = switch (response as http.BaseResponse) {
          http.BaseResponseWithUrl(:final url) => asked.resolveUri(url),
          _ => asked,
        };
        final found = _root(from, scheme: from.scheme);
        if (_isSafe(found)) return found;
        throw const ApiException(400, _notSafe, field: 'address');
      }
    }
  } on FormatException {
    // Something else answers.
  } on ApiException {
    rethrow;
  } on Exception {
    throw ApiException(
      404,
      "Can't reach $server. Is the address right, and is there a network?",
      field: 'address',
    );
  } finally {
    if (client == null) used.close();
  }
  throw ApiException(404, 'What answers at $server is not CityFix.', field: 'address');
}

Future<(http.StreamedResponse, List<int>)> _get(http.Client client, Uri uri) async {
  final response = await client.send(http.Request('GET', uri));
  return (response, await response.stream.toBytes());
}
