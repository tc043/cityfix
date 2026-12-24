import 'dart:typed_data';

import 'package:cityfix/data/session.dart';
import 'package:cityfix/widgets/avatar.dart';
import 'package:cityfix/widgets/report_photo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/harness.dart';

/// The harness has to be right, or the tests that use it say nothing.
void main() {
  /// Opens a page above the app.
  Future<void> open(Harness harness, Widget page) async {
    harness.tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => page))
        .ignore();
    await harness.settle();
  }

  Future<String> sendPhoto(Harness harness) async {
    final report = await harness.session.client.send(
      NewReport(
        id: '0123456789abcdef',
        description: 'Pothole',
        latitude: 3,
        longitude: 101,
        createdAt: DateTime.now(),
        photo: Uint8List.fromList(image.encodePng(image.Image(width: 30, height: 20))),
      ),
    );
    return report.photo!;
  }

  int? widthOfPhoto(WidgetTester tester) =>
      tester.widget<RawImage>(find.byType(RawImage)).image?.width;

  testWidgets('photos come from the server', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    await open(harness, ReportPhoto(await sendPhoto(harness)));
    expect(widthOfPhoto(tester), 30);
    expect(find.byIcon(Icons.broken_image), findsNothing);
  });

  testWidgets('photos are missing if they are not there', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    await open(harness, const ReportPhoto('/photos/none'));
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });

  testWidgets('photos are missing without a network', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final photo = await sendPhoto(harness);
    harness.goOffline();
    await open(harness, ReportPhoto(photo));
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });

  testWidgets('waits for a photo while something moves', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final photo = await sendPhoto(harness);
    final start = tester.binding.clock.now();
    await open(
      harness,
      Builder(
        builder: (context) => Image.network(
          '${context.read<Session>().client.photoUrl(photo)}',
          frameBuilder: (_, child, frame, _) =>
              frame == null ? const CircularProgressIndicator() : child,
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(widthOfPhoto(tester), 30);
    expect(
      tester.binding.clock.now().difference(start),
      lessThan(const Duration(seconds: 2)),
      reason: 'A message at the bottom would be gone otherwise',
    );
  });

  testWidgets('avatars come from the server', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final account = await harness.session.client.setAvatar(onePixel);
    await open(harness, Center(child: Avatar(account)));
    expect(imageCache.liveImageCount, greaterThan(0));
    expect(imageCache.pendingImageCount, 0);
    expect(harness.server.requests['GET ${account.avatar}'], 1);
  });

  testWidgets('letters are as wide as in the app', (tester) async {
    final harness = await Harness.start(tester);
    await open(
      harness,
      const Center(
        child: Text('iiii WWWW', style: TextStyle(fontSize: 20, fontFamily: 'Roboto')),
      ),
    );
    // In the font for tests, each of the nine is a square of 20.
    expect(tester.getSize(find.text('iiii WWWW')).width, inInclusiveRange(80, 120));
  });

  testWidgets('starts and changes what the screen is like', (tester) async {
    final harness = await Harness.start(
      tester,
      size: const Size(360, 640),
      textScale: 2,
      theme: ThemeMode.dark,
    );
    await open(harness, const Scaffold(body: Text('Page')));
    BuildContext page() => tester.element(find.text('Page'));
    expect(MediaQuery.sizeOf(page()), const Size(360, 640));
    expect(MediaQuery.textScalerOf(page()).scale(10), 20);
    expect(Theme.of(page()).brightness, Brightness.dark);
    await harness.show(size: const Size(1280, 800), textScale: 1, theme: ThemeMode.light);
    expect(MediaQuery.sizeOf(page()), const Size(1280, 800));
    expect(MediaQuery.textScalerOf(page()).scale(10), 10);
    expect(Theme.of(page()).brightness, Brightness.light);
    await harness.leave();
    expect(tester.binding.lifecycleState, AppLifecycleState.paused);
  });

  testWidgets('leaves nothing of that for the next test', (tester) async {
    expect(tester.view.physicalSize, isNot(const Size(1280, 800)));
    expect(tester.platformDispatcher.textScaleFactor, 1);
    expect(tester.binding.lifecycleState, isNot(AppLifecycleState.paused));
  });

  testWidgets('knows users with long names', (tester) async {
    const name = 'Maria Aurelia Wolfeschlegelsteinhausenbergerdorff the Third';
    final harness = await Harness.start(tester, name: name);
    expect(harness.session.account!.name, name);
    expect(harness.session.account!.email, 'maria@example.org');
  });
}
