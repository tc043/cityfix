import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/photo.dart';
import 'package:cityfix/data/server_address.dart';
import 'package:cityfix/screens/edit_profile_screen.dart';
import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/notices_screen.dart';
import 'package:cityfix/screens/password_screen.dart';
import 'package:cityfix/screens/profile_tab.dart';
import 'package:cityfix/screens/register_screen.dart';
import 'package:cityfix/texts/english.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/contrast.dart';
import 'support/harness.dart';

/// A server that can wait before it answers, or let something else answer in its place.
class _Server extends TestServer {
  /// What the answers wait for.
  Completer<void>? gate;

  /// Gives another answer to a request, or null to leave it to the server.
  http.StreamedResponse? Function(http.BaseRequest request)? instead;

  /// The hosts that were asked for anything.
  final hosts = <String>{};

  late final _client = _Client(this, super.httpClient);

  @override
  http.Client get httpClient => _client;
}

class _Client extends http.BaseClient {
  _Client(this._server, this._next);

  final _Server _server;
  final http.Client _next;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    _server.hosts.add(request.url.host);
    final other = _server.instead?.call(request);
    if (other != null) return other;
    final response = await _next.send(request);
    await _server.gate?.future;
    return response;
  }
}

/// An answer that came from another address than the one that was asked.
class _Redirected extends http.StreamedResponse implements http.BaseResponseWithUrl {
  _Redirected(this.url) : super(Stream.value('{"ok":true}'.codeUnits), 200);

  @override
  final Uri url;
}

http.StreamedResponse _answer(String body, {int status = 200}) =>
    http.StreamedResponse(Stream.value(body.codeUnits), status);

Finder _button(String label) => find.widgetWithText(FilledButton, label);
bool _isOn(WidgetTester tester, Finder button) =>
    tester.widget<FilledButton>(button).onPressed != null;

/// The field with this label, to see what is in it and whether it can be read.
EditableText _field(WidgetTester tester, String label) => tester.widget(
  find.descendant(
    of: find.widgetWithText(TextFormField, label),
    matching: find.byType(EditableText),
  ),
);

/// What Enter does.
Future<void> _enter(Harness app, TextInputAction action) async {
  await app.tester.testTextInput.receiveAction(action);
  await app.settle();
}

NewReport _report(String id) => NewReport(
  id: id,
  description: 'A deep pothole',
  latitude: 3.139,
  longitude: 101.6869,
  createdAt: DateTime.now(),
);

void main() {
  // A tap that hits nothing would make a test pass that should not.
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  group('login', () {
    Future<Harness> start(WidgetTester tester, {_Server? server}) async {
      server ??= _Server();
      await server.join('Ann');
      server.requests.clear();
      return Harness.start(tester, server: server);
    }

    testWidgets('logs in with Enter, from field to field', (tester) async {
      final app = await start(tester);
      await app.type('Email', ' ann@example.org ');
      await _enter(app, TextInputAction.next);
      expect(_field(tester, 'Password').focusNode.hasFocus, isTrue);
      tester.testTextInput.enterText('password of Ann');
      await _enter(app, TextInputAction.done);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(app.session.account!.name, 'Ann');
    });

    testWidgets('can show the password', (tester) async {
      final app = await start(tester);
      expect(_field(tester, 'Password').obscureText, isTrue);
      await app.tap(find.byTooltip('Show the password'));
      expect(_field(tester, 'Password').obscureText, isFalse);
      await app.tap(find.byTooltip('Hide the password'));
      expect(_field(tester, 'Password').obscureText, isTrue);
    });

    testWidgets('checks the fields before it asks the server', (tester) async {
      final app = await start(tester);
      await app.type('Email', 'ann');
      await app.tap('Log in');
      expect(find.text('Please enter a valid email address'), findsOneWidget);
      expect(find.text('Please enter your password'), findsOneWidget);
      expect(app.server.requests, isEmpty);
      await app.type('Email', 'ann@example.org');
      expect(find.text('Please enter a valid email address'), findsNothing);
    });

    testWidgets('says that the password is wrong, and lets the user try again', (tester) async {
      final app = await start(tester);
      await app.type('Email', 'ann@example.org');
      await app.type('Password', 'password of Bob');
      await app.tap('Log in');
      expect(find.text('The email or password is wrong'), findsOneWidget);
      await app.type('Password', 'password of Ann');
      await app.tap('Log in');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('says that there is no network', (tester) async {
      final app = await start(tester);
      app.server.offline = true;
      await app.type('Email', 'ann@example.org');
      await app.type('Password', 'password of Ann');
      await app.tap('Log in');
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      app.server.offline = false;
      await app.tap('Log in');
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('sends once, however often the button is pressed', (tester) async {
      final server = _Server();
      final app = await start(tester, server: server);
      await app.type('Email', 'ann@example.org');
      await app.type('Password', 'password of Ann');
      server.gate = Completer();
      final button = find.byType(FilledButton);
      await tester.tap(button);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_isOn(tester, button), isFalse);
      await tester.tap(button, warnIfMissed: false);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      server.gate!.complete();
      await app.settle();
      expect(server.requests['POST /api/login'], 1);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('says who can help with a forgotten password', (tester) async {
      final app = await start(tester);
      await app.tap('Forgot your password?');
      expect(find.textContaining('ask whoever runs your CityFix server'), findsOneWidget);
      await app.tap('OK');
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('server', () {
    test('understands an address', () {
      const https = 'https';
      final cases = {
        'cityfix.example.org': 'https://cityfix.example.org',
        ' CityFix.example.org/ ': 'https://cityfix.example.org',
        'cityfix.example.org:8443': 'https://cityfix.example.org:8443',
        'cityfix.example.org:80': 'https://cityfix.example.org:80',
        'https://cityfix.example.org/some/page?a=b#c': 'https://cityfix.example.org',
        'HTTPS://cityfix.example.org': 'https://cityfix.example.org',
        'http://cityfix.example.org': https,
        '192.168.1.5:8080': 'http://192.168.1.5:8080',
        'http://192.168.1.5:8080': 'http://192.168.1.5:8080',
        'https://192.168.1.5:8080': 'https://192.168.1.5:8080',
        '10.0.2.2:8080': 'http://10.0.2.2:8080',
        '127.0.0.1:8080': 'http://127.0.0.1:8080',
        '169.254.3.4': 'http://169.254.3.4',
        '172.15.0.1': 'https://172.15.0.1',
        '172.16.0.1': 'http://172.16.0.1',
        '172.31.255.1': 'http://172.31.255.1',
        'http://172.32.0.1': https,
        'http://192.169.1.5': https,
        'http://8.8.8.8': https,
        'localhost:8080': 'http://localhost:8080',
        'office-pc:8080': 'http://office-pc:8080',
        'office-pc.local': 'http://office-pc.local',
        'http://local.example.org': https,
        // These begin like a local number, but are names on the internet.
        'http://10.example.org': https,
        'http://192.168.1.5.example.org': https,
        '[::1]:8080': 'http://[::1]:8080',
        '[fe80::1]': 'http://[fe80::1]',
        '[fd12:3456::1]': 'http://[fd12:3456::1]',
        'http://[2001:db8::1]': https,
        '': null,
        '   ': null,
        'my server': null,
        'http://': null,
        'ftp://cityfix.example.org': null,
        'cityfix..example.org': null,
        'cityfix.example.org:99999': null,
        'cityfix.example.org:port': null,
      };
      cases.forEach((typed, expected) {
        final problem = checkServer(typed)?.call(const EnglishAppTexts());
        if (expected == null) {
          expect(problem, contains('enter an address'), reason: typed);
          expect(parseServer(typed), isNull, reason: typed);
        } else if (expected == https) {
          expect(problem, contains('has to start with https'), reason: typed);
        } else {
          expect(problem, isNull, reason: typed);
          expect('${parseServer(typed)}', expected, reason: typed);
        }
      });
    });

    Future<(Harness, _Server)> open(WidgetTester tester) async {
      final server = _Server();
      final app = await Harness.start(tester, server: server);
      await app.tap('Change');
      return (app, server);
    }

    testWidgets('changes, and stays changed', (tester) async {
      final (app, server) = await open(tester);
      await app.type('Address', 'cityfix.example.org');
      await app.tap('Use this server');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Server: https://cityfix.example.org'), findsOneWidget);
      expect(server.requests, {'GET /api/health': 1});
      await app.open();
      expect(find.text('Server: https://cityfix.example.org'), findsOneWidget);
    });

    testWidgets('takes http only nearby', (tester) async {
      final (app, server) = await open(tester);
      await app.type('Address', 'http://cityfix.example.org');
      await app.tap('Use this server');
      expect(find.textContaining('Passwords could be read'), findsOneWidget);
      expect(server.hosts, isEmpty);
      await app.type('Address', 'http://192.168.1.5:8080');
      await app.tap('Use this server');
      expect(find.text('Server: http://192.168.1.5:8080'), findsOneWidget);
    });

    testWidgets('goes on to where the server sends it, but not to http', (tester) async {
      final (app, server) = await open(tester);
      server.instead = (_) => _Redirected(Uri.parse('http://cityfix.example.org/api/health'));
      await app.type('Address', '192.168.1.5');
      await app.tap('Use this server');
      expect(find.textContaining('Passwords could be read'), findsOneWidget);
      server.instead = (_) => _Redirected(Uri.parse('https://cityfix.example.org/api/health'));
      await app.tap('Use this server');
      expect(find.text('Server: https://cityfix.example.org'), findsOneWidget);
    });

    testWidgets('says what is wrong with an address, and keeps the old one', (tester) async {
      final (app, server) = await open(tester);
      await app.type('Address', 'my server');
      await app.tap('Use this server');
      expect(find.textContaining('Please enter an address'), findsOneWidget);

      await app.type('Address', 'example.org');
      for (final answer in [
        () => _answer('<html>Welcome</html>'),
        () => _answer('{"ok":false}'),
        () => _answer('[]'),
        () => _answer('{"ok":true}', status: 502),
      ]) {
        server.instead = (_) => answer();
        await app.tap('Use this server');
        expect(find.text('What answers at https://example.org is not CityFix.'), findsOneWidget);
      }

      server
        ..instead = null
        ..offline = true;
      await app.tap('Use this server');
      expect(find.textContaining("Can't reach https://example.org"), findsOneWidget);
      await app.tap('Cancel');
      expect(find.text('Server: ${TestServer.address}'), findsOneWidget);
    });

    testWidgets('says all that is wrong, also in large letters', (tester) async {
      final app = await Harness.start(tester, size: const Size(360, 640), textScale: 2);
      await app.tap('Change');
      app.goOffline();
      await app.type('Address', 'cityfix.streets-and-lamps.kuala-lumpur.example.org');
      await app.tap('Use this server');
      final problem = find.textContaining('and is there a network?');
      expect(tester.renderObject<RenderParagraph>(problem).didExceedMaxLines, isFalse);
    });

    testWidgets('gives up on a server that never answers', (tester) async {
      final (app, server) = await open(tester);
      server.gate = Completer();
      await app.type('Address', 'example.org');
      await tester.tap(find.text('Use this server'));
      await tester.pump(const Duration(seconds: 11));
      await app.settle();
      expect(find.textContaining("Can't reach https://example.org"), findsOneWidget);
    });

    testWidgets('stays as it is when the user cancels before the answer', (tester) async {
      final (app, server) = await open(tester);
      server.gate = Completer();
      await app.type('Address', 'example.org');
      await tester.tap(find.text('Use this server'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      // The answer comes while the dialog fades out.
      await tester.pump();
      server.gate!.complete();
      await app.settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Server: ${TestServer.address}'), findsOneWidget);
    });
  });

  group('register', () {
    Future<Harness> start(WidgetTester tester, {_Server? server}) async {
      final app = await Harness.start(tester, server: server ?? _Server());
      await app.tap('Register');
      return app;
    }

    Future<void> fill(Harness app) async {
      await app.type('Name', 'Ann Lee');
      await app.type('Email', 'ann@example.org');
      await app.type('Password', 'a good password');
      await app.type('Repeat password', 'a good password');
    }

    testWidgets('makes an account, and tells nobody else', (tester) async {
      final server = _Server();
      final app = await start(tester, server: server);
      await fill(app);
      // Without a photo, there is the letter.
      expect(find.widgetWithText(CircleAvatar, 'A'), findsOneWidget);
      await app.tap(_button('Register'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(RegisterScreen), findsNothing);
      expect(app.session.account!.name, 'Ann Lee');
      expect(app.session.account!.avatar, isNull);
      expect(server.hosts, {TestServer.address.host});
    });

    testWidgets('goes from field to field with Enter', (tester) async {
      final app = await start(tester);
      await app.type('Name', 'Ann Lee');
      for (final (label, text) in [
        ('Email', 'ann@example.org'),
        ('Password', 'a good password'),
        ('Repeat password', 'a good password'),
      ]) {
        await _enter(app, TextInputAction.next);
        expect(_field(tester, label).focusNode.hasFocus, isTrue, reason: label);
        tester.testTextInput.enterText(text);
      }
      await _enter(app, TextInputAction.done);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('checks the fields before it asks the server', (tester) async {
      final app = await start(tester);
      await app.type('Password', 'short');
      await app.type('Repeat password', 'other');
      await app.tap(_button('Register'));
      expect(find.text('Please enter your name'), findsOneWidget);
      expect(find.text('Please enter a valid email address'), findsOneWidget);
      expect(find.text('The password needs at least 8 characters'), findsOneWidget);
      expect(find.text('The passwords are not the same'), findsOneWidget);
      expect(app.server.requests, isEmpty);
      // The second one is right as soon as the first one is.
      await app.type('Password', 'other');
      expect(find.text('The passwords are not the same'), findsNothing);
    });

    testWidgets('shows at the email that it is taken', (tester) async {
      final server = _Server();
      await server.join('Ann');
      // So small that the field is far above the button.
      final app = await Harness.start(tester, server: server, size: const Size(640, 360));
      await app.tap('Register');
      await fill(app);
      await app.tap(_button('Register'));
      const taken = 'There is an account with this email already';
      expect(find.text(taken).hitTestable(), findsOneWidget);
      expect(_isOn(tester, _button('Register')), isTrue);
      await app.type('Email', 'ann.lee@example.org');
      expect(find.text(taken), findsNothing);
      await app.tap(_button('Register'));
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('stores a photo', (tester) async {
      final app = await start(tester);
      await fill(app);
      await app.tap('Choose a photo');
      expect(find.widgetWithText(CircleAvatar, 'A'), findsNothing);
      await app.tap('Remove the photo');
      expect(find.widgetWithText(CircleAvatar, 'A'), findsOneWidget);
      await app.tap('Take a photo');
      await app.tap(_button('Register'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(app.session.account!.avatar, startsWith('/photos/'));
    });

    testWidgets('goes on without the photo if that is refused', (tester) async {
      final server = _Server();
      final app = await start(tester, server: server);
      server.instead = (request) =>
          request.method == 'PUT' ? _answer('{"error":"Too large"}', status: 413) : null;
      await fill(app);
      await app.tap('Choose a photo');
      await app.tap(_button('Register'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.textContaining('your photo could not be stored'), findsOneWidget);
      expect(app.session.account!.name, 'Ann Lee');
    });

    testWidgets('gives the photo to nobody else who logs in meanwhile', (tester) async {
      final server = _Server();
      final bob = await server.join('Bob');
      final app = await start(tester, server: server);
      await fill(app);
      await app.tap('Choose a photo');
      final gate = server.gate = Completer();
      await tester.ensureVisible(_button('Register'));
      await tester.tap(_button('Register'));
      await tester.pump();
      server.gate = null;
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await app.type('Email', 'bob@example.org');
      await app.type('Password', 'password of Bob');
      await app.tap('Log in');
      gate.complete();
      await app.settle();
      expect(app.session.account!.name, 'Bob');
      expect((await bob.me()).avatar, isNull);
      expect(find.textContaining('your photo'), findsNothing);
    });

    testWidgets('sends once, also while the page goes away', (tester) async {
      final server = _Server();
      final app = await start(tester, server: server);
      await fill(app);
      final button = _button('Register');
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (find.byType(RegisterScreen).evaluate().isEmpty) break;
        await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      }
      await app.settle();
      expect(server.requests['POST /api/register'], 1);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('says that there is no network, and keeps what was typed', (tester) async {
      final app = await start(tester);
      app.server.offline = true;
      await fill(app);
      await app.tap(_button('Register'));
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(_field(tester, 'Name').controller.text, 'Ann Lee');
    });
  });

  group('profile', () {
    Future<Harness> start(WidgetTester tester, {Role role = Role.user, _Server? server}) async {
      final app = await Harness.start(tester, name: 'Ann', role: role, server: server);
      await app.tap('Profile');
      return app;
    }

    testWidgets('shows who is logged in', (tester) async {
      await start(tester);
      expect(find.text('Ann'), findsOneWidget);
      expect(find.text('ann@example.org'), findsOneWidget);
      expect(find.byType(Chip), findsNothing);
    });

    for (final (role, name) in [(Role.moderator, 'Moderator'), (Role.admin, 'Admin')]) {
      testWidgets('shows that the user is $name', (tester) async {
        final semantics = tester.ensureSemantics();
        await start(tester, role: role);
        expect(find.widgetWithText(Chip, name), findsOneWidget);
        final node = tester.getSemantics(find.widgetWithText(Chip, name)).getSemanticsData();
        expect(node.label, contains(name));
        expect(node.flagsCollection.isSelected, Tristate.none, reason: 'there is no choice');
        semantics.dispose();
      });
    }

    testWidgets('shows how many notices are new, and opens them', (tester) async {
      final app = await start(tester);
      expect(find.text('Nothing new'), findsOneWidget);
      await app.session.client.send(_report('a-report-of-ann-1'));
      final bob = await app.server.join('Bob');
      await bob.addComment('a-report-of-ann-1', 'I saw it too');
      await bob.addComment('a-report-of-ann-1', 'It is still there');
      await app.open();
      await app.tap('Profile');
      expect(find.text('2 new'), findsOneWidget);
      await app.tap('Notices');
      expect(find.byType(NoticesScreen), findsOneWidget);
    });

    testWidgets('changes to dark and back, and remembers it', (tester) async {
      final app = await start(tester);
      Brightness now() => Theme.of(tester.element(find.byType(ProfileTab))).brightness;
      expect(now(), Brightness.light);
      await app.tap('Dark');
      expect(now(), Brightness.dark);
      await app.open();
      await app.tap('Profile');
      expect(now(), Brightness.dark);
      await app.tap('Light');
      expect(now(), Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await app.settle();
      expect(now(), Brightness.light);
      await app.tap('System');
      expect(now(), Brightness.dark);
    });

    testWidgets('logs out after a question', (tester) async {
      final app = await start(tester);
      await app.tap('Log out');
      expect(find.textContaining('not sent yet'), findsNothing);
      await app.tap('Cancel');
      expect(find.byType(ProfileTab), findsOneWidget);
      await app.tap('Log out');
      await app.tap(_button('Log out'));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.server.requests['POST /api/logout'], 1);
      await app.open();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('does not say of a refused report that it will be sent', (tester) async {
      final app = await start(tester);
      app.server.offline = true;
      final outbox = tester.element(find.byType(MaterialApp)).read<Outbox>();
      await outbox.send(_report('too short'));
      app.server.offline = false;
      await outbox.sendWaiting();
      expect(outbox.refused, hasLength(1));
      await app.tap('Log out');
      expect(find.textContaining('not sent yet'), findsNothing);
    });

    testWidgets('logs out without a network, and keeps the reports that wait', (tester) async {
      final app = await start(tester);
      app.server.offline = true;
      Outbox outbox() => tester.element(find.byType(MaterialApp)).read<Outbox>();
      expect(await outbox().send(_report('a-report-that-waits-1')), isFalse);
      await app.tap('Log out');
      expect(find.textContaining('One of your reports is not sent yet'), findsOneWidget);
      await app.tap('Cancel');
      expect(await outbox().send(_report('a-report-that-waits-2')), isFalse);
      await app.tap('Log out');
      expect(find.textContaining('2 of your reports are not sent yet'), findsOneWidget);
      await app.tap(_button('Log out'));
      expect(find.byType(LoginScreen), findsOneWidget);

      app.server.offline = false;
      await app.type('Email', 'ann@example.org');
      await app.type('Password', 'password of Ann');
      await app.tap('Log in');
      expect(outbox().waiting, isEmpty);
      expect((await app.session.client.reports(mine: true)).items, hasLength(2));
    });
  });

  group('edit profile', () {
    Future<Harness> start(WidgetTester tester, {_Server? server, bool photo = false}) async {
      final app = await Harness.start(tester, name: 'Ann', server: server);
      if (photo) app.session.accountChanged(await app.session.client.setAvatar(onePixel));
      await app.tap('Profile');
      await app.tap('Edit profile');
      app.server.requests.clear();
      return app;
    }

    List<String> changes(Harness app) => [
      for (final request in app.server.requests.keys)
        if (!request.startsWith('GET ')) request,
    ];

    testWidgets('saves only the name if only that changed', (tester) async {
      final app = await start(tester);
      expect(_isOn(tester, _button('Save')), isFalse);
      await app.type('Name', 'Ann ');
      expect(_isOn(tester, _button('Save')), isFalse);
      await app.type('Name', 'Ann Lee');
      await app.tap('Save');
      expect(changes(app), ['PATCH /api/me']);
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.text('Ann Lee'), findsOneWidget);
      // The lists show the name as well.
      expect(app.server.requests, contains('GET /api/reports'));
    });

    testWidgets('saves only the photo if only that changed', (tester) async {
      final app = await start(tester);
      expect(find.text('Remove the photo'), findsNothing);
      await app.tap('Choose a photo');
      await app.tap('Save');
      expect(changes(app), ['PUT /api/me/avatar']);
      expect(app.session.account!.avatar, isNotNull);
    });

    testWidgets('removes the photo', (tester) async {
      final app = await start(tester, photo: true);
      await app.tap('Remove the photo');
      expect(find.text('Remove the photo'), findsNothing);
      await app.tap('Save');
      expect(changes(app), ['DELETE /api/me/avatar']);
      expect(app.session.account!.avatar, isNull);
    });

    testWidgets('has nothing to save when the user chose no photo', (tester) async {
      final app = await start(tester);
      app.device.photo = null;
      await app.tap('Choose a photo');
      expect(_isOn(tester, _button('Save')), isFalse);
      app.device.photo = onePixel;
      await app.tap('Choose a photo');
      expect(_isOn(tester, _button('Save')), isTrue);
      await app.tap('Remove the photo');
      expect(_isOn(tester, _button('Save')), isFalse);
    });

    testWidgets('checks the name', (tester) async {
      final app = await start(tester);
      await app.type('Name', ' ');
      await app.tap('Save');
      expect(find.text('Please enter your name'), findsOneWidget);
      expect(app.server.requests, isEmpty);
    });

    testWidgets('asks before it leaves something unsaved', (tester) async {
      final app = await start(tester);
      await app.type('Name', 'Ann Lee');
      await app.tap(find.byTooltip('Back'));
      expect(find.text('Leave this page?'), findsOneWidget);
      await app.tap('Cancel');
      expect(_field(tester, 'Name').controller.text, 'Ann Lee');
      await tester.binding.handlePopRoute();
      await app.settle();
      await app.tap('Leave');
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(app.server.requests, isEmpty);
    });

    testWidgets('leaves without a question when nothing changed', (tester) async {
      final app = await start(tester);
      await app.tap(find.byTooltip('Back'));
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('keeps what the server took when the rest fails', (tester) async {
      final server = _Server();
      final app = await start(tester, server: server);
      server.instead = (request) =>
          request.method == 'PUT' ? (throw http.ClientException('No network')) : null;
      await app.type('Name', 'Ann Lee');
      await app.tap('Choose a photo');
      await app.tap('Save');
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(app.session.account!.name, 'Ann Lee');
      server
        ..instead = null
        ..requests.clear();
      await app.tap('Save');
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(server.requests.keys, isNot(contains('PATCH /api/me')));
      expect(app.session.account!.avatar, isNotNull);
    });

    testWidgets('closes only itself when it is saved during the question', (tester) async {
      final server = _Server();
      final app = await start(tester, server: server);
      await app.type('Name', 'Ann Lee');
      server.gate = Completer();
      await tester.tap(_button('Save'));
      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Leave this page?'), findsOneWidget);
      server.gate!.complete();
      await app.settle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.byType(ProfileTab), findsOneWidget);
    });

    testWidgets('leads to the login when the user is logged out meanwhile', (tester) async {
      final app = await start(tester);
      await app.type('Name', 'Ann Lee');
      app.server.db.execute('DELETE FROM sessions');
      await app.tap('Save');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(EditProfileScreen), findsNothing);
    });

    testWidgets('says what is wrong with a photo', (tester) async {
      final app = await start(tester);
      app.device.photoProblem = PhotoException((_) => 'CityFix may not use the camera.');
      await app.tap('Take a photo');
      expect(find.text('CityFix may not use the camera.'), findsOneWidget);
      expect(_isOn(tester, _button('Save')), isFalse);
      app.device.photoProblem = null;
      await app.tap('Take a photo');
      expect(_isOn(tester, _button('Save')), isTrue);
    });

    testWidgets('takes no photo where there is no camera', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      app.device.hasCamera = false;
      await app.tap('Profile');
      await app.tap('Edit profile');
      expect(find.text('Choose a photo'), findsOneWidget);
      expect(find.text('Take a photo'), findsNothing);
    });
  });

  group('password', () {
    Future<Harness> start(WidgetTester tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await app.tap('Profile');
      await app.tap('Edit profile');
      await app.tap('Change password');
      return app;
    }

    testWidgets('changes, and logs out the other devices', (tester) async {
      final app = await start(tester);
      final other = app.server.client();
      await other.login(email: 'ann@example.org', password: 'password of Ann');
      expect(find.text('All your other devices will be logged out.'), findsOneWidget);
      expect(_isOn(tester, _button('Change password')), isFalse);
      await app.type('Current password', 'password of Ann');
      await app.type('New password', 'another password');
      await app.type('Repeat password', 'another password');
      await app.tap(_button('Change password'));
      expect(find.textContaining('Your password is changed'), findsOneWidget);
      expect(find.byType(PasswordScreen), findsNothing);
      expect(find.byType(EditProfileScreen), findsOneWidget);
      await expectLater(other.me(), throwsA(isA<ApiException>()));
      expect((await app.session.client.me()).name, 'Ann');
      await other.login(email: 'ann@example.org', password: 'another password');
    });

    testWidgets('shows at the field what is wrong', (tester) async {
      final app = await start(tester);
      await app.type('Current password', 'password of Bob');
      await app.type('New password', 'another password');
      await app.type('Repeat password', 'another');
      await app.tap(_button('Change password'));
      expect(find.text('The passwords are not the same'), findsOneWidget);
      await app.type('Repeat password', 'another password');
      await app.tap(_button('Change password'));
      expect(find.text('This is not your password'), findsOneWidget);
      await app.type('Current password', 'password of Ann');
      expect(find.text('This is not your password'), findsNothing);
      await app.tap(_button('Change password'));
      expect(find.byType(PasswordScreen), findsNothing);
    });
  });

  group('every size', () {
    final long = 'Wolfeschlegelsteinhausenbergerdorff ' * 2;
    for (final size in const [Size(360, 640), Size(640, 360), Size(1280, 800)]) {
      for (final scale in [1.0, 2.0]) {
        for (final theme in [ThemeMode.light, ThemeMode.dark]) {
          testWidgets('${size.width.round()} wide, text × $scale, ${theme.name}', (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            final semantics = tester.ensureSemantics();

            Future<void> look() async {
              expectReadable(tester);
              await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
              // Where a page scrolls, this complains about what is half out of sight. So none does here.
              if (size.width == 1280) {
                tester.view.physicalSize = const Size(1280, 1600);
                await tester.pump();
                await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
                tester.view.physicalSize = size;
                await tester.pump();
              }
            }

            final server = _Server();
            await server.join('Bob');
            final app = await Harness.start(tester, server: server, size: size, theme: theme);
            await look();
            await app.tap('Log in');
            await look();
            await app.tap('Forgot your password?');
            await look();
            await app.tap('OK');
            await app.tap('Change');
            await app.type('Address', 'http://${'long-name.' * 20}example.org');
            await app.tap('Use this server');
            await look();
            await app.type('Address', '${'long-name.' * 20}example.org');
            await app.tap('Use this server');
            await look();

            await app.tap('Register');
            await app.tap(_button('Register'));
            await look();
            await app.type('Name', long);
            await app.type('Email', '${'long-name.' * 20}ann@example.org');
            await app.type('Password', 'a good password');
            await app.type('Repeat password', 'a good password');
            await app.tap('Choose a photo');
            server.offline = true;
            await app.tap(_button('Register'));
            await look();
            server.offline = false;
            await app.tap(_button('Register'));

            server.db.execute("UPDATE users SET role = 'moderator'");
            await app.session.refresh();
            server.offline = true;
            await app.tap('Profile');
            await look();
            await app.tap('Log out');
            await look();
            await app.tap('Cancel');
            await app.tap('Edit profile');
            await app.type('Name', '$long.');
            await app.tap('Save');
            await look();
            await app.tap('Change password');
            await app.type('New password', 'short');
            await app.tap(_button('Change password'));
            await look();
            await app.tap(find.byTooltip('Back'));
            await look();
            await app.tap('Leave');
            semantics.dispose();
          });
        }
      }
    }
  });
}
