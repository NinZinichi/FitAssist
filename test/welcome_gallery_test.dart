import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/features/auth/presentation/widgets/welcome_gallery.dart';

import 'app_test_helpers.dart';

/// Which picture the big dot points to; fails unless exactly one dot is big.
int shownPicture(WidgetTester tester) {
  final big = [
    for (var i = 0; i < WelcomeGallery.pictures.length; i++)
      if (tester.getSize(find.byKey(Key('welcome-dot-$i'))).width == 10) i,
  ];
  expect(big, hasLength(1));
  return big.single;
}

/// The picture that is really in the middle of the screen.
String middlePicture(WidgetTester tester) {
  final middle = tester.getCenter(find.byType(WelcomeGallery)).dx;
  for (final element in find.byType(Image).evaluate()) {
    final box = find.byElementPredicate((e) => e == element);
    if ((tester.getCenter(box).dx - middle).abs() < 1) {
      return ((element.widget as Image).image as AssetImage).assetName;
    }
  }
  fail('No picture in the middle');
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 300));
}

void expectShown(WidgetTester tester, int picture) {
  expect(shownPicture(tester), picture);
  expect(middlePicture(tester), WelcomeGallery.pictures[picture]);
}

Future<void> startGallery(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: WelcomeGallery())),
  );
  await tester.pump();
}

/// The real letters: the test ones are wider than on a phone.
Future<void> loadInter() async {
  final font = FontLoader('Inter');
  for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
    font.addFont(rootBundle.load('assets/fonts/inter/Inter-$weight.ttf'));
  }
  await font.load();
}

void main() {
  setUpAll(loadInter);

  testWidgets('Moves on every 4 seconds and loops; the big dot follows', (
    tester,
  ) async {
    await startGallery(tester);
    expectShown(tester, 0);
    await tester.pump(const Duration(milliseconds: 3900));
    expectShown(tester, 0);
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester);
    expectShown(tester, 1);
    for (final next in [2, 0, 1]) {
      await tester.pump(const Duration(milliseconds: 3100));
      await settle(tester);
      expectShown(tester, next);
    }
  });

  testWidgets('Can be swiped both ways, also back from the first picture', (
    tester,
  ) async {
    await startGallery(tester);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await settle(tester);
    expectShown(tester, 2);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await settle(tester);
    expectShown(tester, 0);
  });

  testWidgets('Waits while a finger is on it, then a fresh 4 seconds', (
    tester,
  ) async {
    await startGallery(tester);
    await tester.pump(const Duration(milliseconds: 3500));
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expectShown(tester, 0);
    await finger.up();
    await tester.pump(const Duration(milliseconds: 3900));
    expectShown(tester, 0);
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester);
    expectShown(tester, 1);
  });

  testWidgets('Stops while another screen covers it', (tester) async {
    await startApp(tester);
    await tapText(tester, 'Log In');
    int hidden() {
      final dots = [
        for (var i = 0; i < 3; i++)
          tester
              .getSize(find.byKey(Key('welcome-dot-$i'), skipOffstage: false))
              .width,
      ];
      return dots.indexOf(10);
    }

    final before = hidden();
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(hidden(), before);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915)]) {
    testWidgets('Fits a ${size.width.toInt()} x ${size.height.toInt()} phone', (
      tester,
    ) async {
      await startApp(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsWidgets);
      expect(
        tester.getBottomLeft(find.text('Forgot your password?')).dy,
        lessThan(size.height),
      );
    });
  }

  testWidgets('Held sideways: no room, so no pictures and no dots', (
    tester,
  ) async {
    await startApp(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(915, 412);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsNothing);
    expect(find.byKey(const Key('welcome-dot-0')), findsNothing);
    expect(
      tester.getBottomLeft(find.text('Forgot your password?')).dy,
      lessThan(412),
    );
  });
}
