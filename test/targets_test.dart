import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unvindictive/targets.dart';

void main() {
  test('rings include exact touches and distinguish misses', () {
    const t = TargetProfile();
    expect(t.score(const Offset(.5, .5)), 10);
    for (var i = 1; i <= 10; i++) {
      final point = Offset(.5 + i * .05, .5);
      expect(t.score(point), 11 - i);
      expect(t.borderline(point), isTrue);
      expect(t.score(point - const Offset(.001, 0)), 11 - i);
      expect(t.score(point + const Offset(.001, 0)), 10 - i);
    }
    expect(t.score(Offset.zero), 0);
    expect(t.borderline(Offset.zero), isFalse);
    expect(t.score(Offset.infinite), isNull);
  });

  test('edge scoring shifts the decision and review band by a radius', () {
    const t = TargetProfile(edge: true, diameterMm: 200, holeMm: 4);
    const touch = Offset(.56, .5);
    expect(const TargetProfile().score(touch), 9);
    expect(t.score(touch), 10);
    expect(t.borderline(touch), isTrue);
    expect(t.borderline(const Offset(.55, .5)), isFalse);
    expect(t.score(const Offset(.561, .5)), 9);
  });

  test('four centres score independently, space between circles is zero', () {
    const t = TargetProfile(kind: TargetKind.multi);
    for (final x in [.25, .75]) {
      for (final y in [.25, .75]) {
        expect(t.score(Offset(x, y)), 10);
        expect(t.score(Offset(x + .225, y)), 1);
        expect(t.score(Offset(x + .23, y)), 0);
      }
    }
    expect(t.score(const Offset(.5, .5)), 0);
  });

  test(
    'zones include flat edges, bevels and rounded touch around a vertex',
    () {
      const t = TargetProfile(kind: TargetKind.zones);
      const physical = TargetProfile(
        kind: TargetKind.zones,
        edge: true,
        diameterMm: 200,
        holeMm: 4,
      );
      expect(t.score(const Offset(.5, .5)), 10);
      expect(t.score(const Offset(.65, .5)), 10);
      expect(t.score(const Offset(.66, .5)), 7);
      expect(t.score(const Offset(.8, .5)), 7);
      expect(t.score(const Offset(.98, .5)), 4);
      expect(t.score(const Offset(.9, .9)), 0);
      const bevel = Offset(.5 + .15 / math.sqrt2, .5 + .15 / math.sqrt2);
      expect(t.score(bevel), 10);
      expect(t.borderline(bevel), isTrue);
      const vertex = Offset(.65, .5 + (math.sqrt2 - 1) * .15);
      expect(physical.score(vertex + const Offset(.01, 0)), 10);
      expect(physical.score(vertex + const Offset(.01, .002)), 7);
    },
  );

  test('arbitrary paper is unscored and settings survive JSON', () {
    const t = TargetProfile(kind: TargetKind.free);
    expect(t.score(const Offset(.5, .5)), isNull);
    expect(t.borderline(const Offset(.5, .5)), isFalse);
    for (final kind in TargetKind.values) {
      final target = TargetProfile(
        kind: kind,
        diameterMm: 257.9,
        holeMm: 5.6,
        edge: true,
      );
      final copy = TargetProfile.fromJson(
        jsonDecode(jsonEncode(target.toJson())),
      );
      expect(copy.toJson(), target.toJson());
    }
    expect(TargetProfile.fromJson({'kind': 'unknown'}).kind, TargetKind.free);
  });

  testWidgets(
    'only the supplied square gets paper, guides preserve the background',
    (tester) async {
      for (final guide in [false, true]) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        const TargetProfile().paint(
          canvas,
          const Rect.fromLTWH(10, 20, 256, 256),
          guide: guide,
        );
        final picture = recorder.endRecording();
        final sample = await tester.runAsync(() async {
          final image = await picture.toImage(300, 310);
          final pixels = await image.toByteData();
          image.dispose();
          return pixels!;
        });
        picture.dispose();
        int alpha(int x, int y) => sample!.getUint8((y * 300 + x) * 4 + 3);
        expect(alpha(8, 50), 0);
        expect(alpha(12, 22), guide ? 0 : 255);
        expect(alpha(138, 148), guide ? 0 : 255);
      }
    },
  );

  Future<void> open(
    WidgetTester tester,
    ValueChanged<TargetProfile?> onResult, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  onResult(await chooseTarget(context, const TargetProfile())),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('small screen supports comma decimals and keyboard scrolling', (
    tester,
  ) async {
    TargetProfile? result;
    await open(tester, (profile) => result = profile);
    await tap(tester, '4 centers');
    final fields = find.byType(TextFormField);
    expect(find.text('4.5'), findsOneWidget);
    await tester.enterText(fields.first, '200,5');
    await tester.enterText(fields.last, '5.6');
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    await tap(tester, 'Count line touches');
    await tap(tester, 'Apply');
    expect(result?.kind, TargetKind.multi);
    expect(result?.diameterMm, 200.5);
    expect(result?.holeMm, 5.6);
    expect(result?.edge, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'invalid input keeps sheet open and arbitrary paper needs no dimensions',
    (tester) async {
      TargetProfile? result;
      await open(tester, (profile) => result = profile, scale: 1.4);
      await tester.enterText(find.byType(TextFormField).first, '0');
      await tap(tester, 'Apply');
      expect(result, isNull);
      expect(find.text('Enter a positive number'), findsOneWidget);
      await tap(tester, 'Custom');
      expect(find.byType(TextFormField), findsNothing);
      await tap(tester, 'Apply');
      expect(result?.kind, TargetKind.free);
      expect(tester.takeException(), isNull);
    },
  );
}
