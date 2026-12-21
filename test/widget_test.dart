import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unvindictive/board.dart';
import 'package:unvindictive/history.dart';
import 'package:unvindictive/main.dart';
import 'package:unvindictive/records.dart';

class _Memory extends LocalHistory {
  _Memory() : super(directory: Directory.systemTemp);
  final saved = <String, Series>{};
  bool broken = false;
  @override
  Future<List<Series>> load() async => saved.values.toList();
  @override
  Future<void> save(Series item) async {
    if (broken) throw const FileSystemException();
    saved[item.id] = item;
  }

  @override
  Future<void> delete(Series item) async {
    saved.remove(item.id);
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<_Memory> _demo(
  WidgetTester t, {
  Size size = const Size(390, 844),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = _Memory();
  await t.pumpWidget(Unvindictive(store: store));
  await t.pumpAndSettle();
  expect(
    Localizations.localeOf(t.element(find.text('New series'))).languageCode,
    'en',
  );
  await _tap(t, find.text('Try without a camera'));
  return store;
}

void main() {
  testWidgets('Privacy policy is available offline before camera access', (
    t,
  ) async {
    await t.pumpWidget(Unvindictive(store: _Memory()));
    await t.pumpAndSettle();
    await _tap(t, find.byTooltip('Privacy policy'));
    expect(find.text('Camera access'), findsOneWidget);
    expect(find.textContaining('without an account'), findsOneWidget);
    final cookies = find.text('Cookies and browser storage');
    await t.scrollUntilVisible(
      cookies,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(cookies, findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Open camera'), findsOneWidget);
  });

  testWidgets(
    'Mark, correct, move, reset and recover saved series from history',
    (t) async {
      final store = await _demo(t);
      await _tap(t, find.byType(Board));
      expect(store.saved.values.single.total, 10);
      await _tap(t, find.text('#1 · M'));
      await _tap(t, find.widgetWithText(ChoiceChip, '8'));
      await _tap(t, find.text('Confirm'));
      expect(store.saved.values.single.total, 8);
      await _tap(t, find.text('#1 · M'));
      await _tap(t, find.text('Move'));
      final box = t.getRect(find.byType(Board));
      await t.tapAt(box.center + Offset(box.width * .23, 0));
      await t.pumpAndSettle();
      expect(store.saved.values.single.total, 6);
      await _tap(t, find.byTooltip('New series'));
      await _tap(t, find.text('Start over'));
      expect(find.text('#1 · M'), findsNothing);
      expect(store.saved.values.single.total, 6);
      await _tap(t, find.text('Finish'));
      await _tap(t, find.byTooltip('History'));
      expect(find.textContaining('Demo'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Compact display and recoverable storage error', (t) async {
    final store = await _demo(t, size: const Size(320, 568));
    store.broken = true;
    await _tap(t, find.byType(Board));
    expect(find.textContaining('Could not save the series'), findsOneWidget);
    store.broken = false;
    await _tap(t, find.text('Retry save'));
    expect(store.saved.values.single.total, 10);
    expect(t.takeException(), isNull);
  });
  testWidgets('Long press adds another shot at the same spot', (t) async {
    final store = await _demo(t);
    await _tap(t, find.byType(Board));
    await t.longPress(find.byType(Board));
    await t.pumpAndSettle();
    expect(store.saved.values.single.total, 20);
    expect(store.saved.values.single.shots.length, 2);
    await _tap(t, find.text('#2 · M'));
    await _tap(t, find.text('Delete'));
    expect(store.saved.values.single.total, 10);
    await _tap(t, find.text('#1 · M'));
    await _tap(t, find.text('Delete'));
    expect(store.saved, isEmpty);
  });
  testWidgets('Camera unavailable shows real error and offers return', (
    t,
  ) async {
    const camera = MethodChannel('plugins.flutter.io/camera');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      camera,
      (call) async => <Object>[],
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        camera,
        null,
      ),
    );
    final store = _Memory();
    await t.pumpWidget(Unvindictive(store: store));
    await _tap(t, find.text('Open camera'));
    expect(find.text('Retry'), findsOneWidget);
    await _tap(t, find.text('Go back'));
    expect(find.text('New series'), findsOneWidget);
  });
}
