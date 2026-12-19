import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unvindictive/history.dart';
import 'package:unvindictive/records.dart';
import 'package:unvindictive/targets.dart';

final _start = DateTime(2026, 12, 19, 13, 10);

Series _series({
  String id = 'one',
  String? frame,
  int score = 8,
  int minute = 0,
}) {
  final start = _start.add(Duration(minutes: minute));
  return Series(
    id: id,
    started: start,
    target: const TargetProfile(diameterMm: 210, edge: true),
    demo: false,
    frame: frame,
    shots: [
      Shot(
        x: .25,
        y: .75,
        score: score,
        manual: false,
        time: start,
        frame: frame,
      ),
      Shot(
        x: .35,
        y: .55,
        score: 10,
        manual: false,
        time: start,
        frame: frame,
        pending: true,
      ),
      Shot(x: .4, y: .7, score: null, manual: true, time: start),
    ],
  );
}

class _MemoryHistory extends LocalHistory {
  final items = [_series()];
  @override
  Future<List<Series>> load() async => List.of(items);
  @override
  Future<void> delete(Series series) async => items.remove(series);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('On-device series storage', () {
    late Directory root;
    late LocalHistory store;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('unvindictive-test-');
      store = LocalHistory(directory: root);
    });
    tearDown(() => root.delete(recursive: true));

    test(
      'restores edits, pending state, manual marks and photos after restart',
      () async {
        final bytes = img.encodeJpg(img.Image(width: 20, height: 20));
        final frame = await store.saveFrame('one', bytes);
        expect(frame, isNot(contains(root.path)));
        final updated = _series(score: 9, frame: frame);
        await Future.wait([
          store.save(_series(frame: frame)),
          store.save(updated),
          store.save(_series(id: 'two', minute: 5)),
        ]);
        final reopened = LocalHistory(directory: root);
        final items = await reopened.load();
        expect(items.map((item) => item.id), ['two', 'one']);
        expect(items.last.toJson(), updated.toJson());
        expect(items.last.total, 9);
        expect(await reopened.readFrame(items.last.shots.first.frame!), bytes);
        await reopened.delete(items.last);
        expect((await store.load()).single.id, 'two');
        expect(File('${root.path}/$frame').existsSync(), isFalse);
      },
    );

    test(
      'corrupt, partial or unsupported records do not hide good entries',
      () async {
        await store.save(_series());
        for (final id in ['bad', 'newer', 'unfinished']) {
          final folder = await Directory('${root.path}/series/$id').create();
          final name = id == 'unfinished' ? 'series.json.part' : 'series.json';
          await File(
            '${folder.path}/$name',
          ).writeAsString(id == 'newer' ? '{"version":2}' : '{');
        }
        expect((await store.load()).single.id, 'one');
        expect(store.unreadable, 2);
        expect(
          File('${root.path}/series/bad/series.json').existsSync(),
          isTrue,
        );
      },
    );

    test(
      'path validation confines deletion and reading to the series folder',
      () async {
        await expectLater(store.delete(_series(id: '..')), throwsArgumentError);
        await expectLater(
          store.readFrame('../private.jpg'),
          throwsFormatException,
        );
        await store.save(_series());
        expect((await store.load()).single.id, 'one');
      },
    );

    test(
      'full export and per-shot PNG mark the same crop coordinates',
      () async {
        final crop = img.Image(width: 100, height: 100);
        img.fill(crop, color: img.ColorRgb8(24, 38, 172));
        final frame = await store.saveFrame('one', img.encodeJpg(crop));
        final series = _series(frame: frame);
        final png = img.decodePng(await renderSeries(store, series))!;
        expect((png.width, png.height), (1080, 1380));
        // Centre is visible. The circumference is 17 pixels from each hole.
        expect(png.getPixel(290, 904).b, greaterThan(150));
        expect(png.getPixel(307, 904).g, greaterThan(200));
        expect(png.getPixel(407, 704).r, greaterThan(220)); // pending mark
        final single = img.decodePng(
          await renderSeries(store, series, shotIndex: 0),
        )!;
        expect(single.getPixel(307, 904).g, greaterThan(200));
        expect(single.getPixel(407, 704).r, lessThan(50));
        await store.delete(series);
        expect(
          await renderSeries(store, series),
          isNotEmpty,
        ); // diagram fallback
      },
    );
  });

  testWidgets('history requires explicit deletion and shows empty state', (
    tester,
  ) async {
    final store = _MemoryHistory();
    await tester.binding.setSurfaceSize(const Size(320, 570));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: HistoryPage(store: store)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Кольца'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Поделиться снимком'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    await tester.tap(find.byTooltip('Удалить серию'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(store.items, hasLength(1));
    await tester.tap(find.text('Удалить'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Пока нет серий'), findsOneWidget);
    expect(store.items, isEmpty);
  });

  testWidgets('can inspect a pending shot without deleting a live series', (
    tester,
  ) async {
    final store = _MemoryHistory();
    await tester.pumpWidget(
      MaterialApp(
        home: HistoryPage(store: store, activeSeriesId: 'one'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Кольца'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Удалить серию'), findsNothing);
    final pending = find.widgetWithText(ChoiceChip, '№2  ·  ?');
    await tester.ensureVisible(pending);
    await tester.pump();
    await tester.tap(pending);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(pending).selected, isTrue);
    expect(store.items.single.total, 8);
  });
}
