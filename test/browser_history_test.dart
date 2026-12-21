@TestOn('browser')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:unvindictive/main_web.dart';
import 'package:unvindictive/records.dart';
import 'package:unvindictive/targets.dart';
import 'package:web/web.dart' as web;

void main() {
  const key = 'com.unvindictive.target.demo.v1.test';
  final storage = web.window.localStorage;
  final sample = Series(
    id: 'test',
    started: DateTime.utc(2026),
    target: const TargetProfile(),
    shots: [
      Shot(x: .5, y: .5, score: 10, manual: true, time: DateTime.utc(2026)),
    ],
    demo: true,
  );

  tearDown(() {
    storage.removeItem(key);
    storage.removeItem(BrowserHistory.consentKey);
  });

  test('history stays in memory until explicitly allowed', () async {
    for (final choice in [null, 'decline', 'unknown']) {
      if (choice != null) storage.setItem(BrowserHistory.consentKey, choice);
      final history = BrowserHistory();
      await history.save(sample);
      expect(storage.getItem(key), isNull);
      expect((await history.load()).single.total, 10);
      expect(await BrowserHistory().load(), isEmpty);
      await history.delete(sample);
      expect(await history.load(), isEmpty);
    }
  });

  test(
    'existing v1 records survive declining and enabling storage again',
    () async {
      const legacy =
          '{"version":1,"id":"test","started":"2026-01-01T00:00:00Z",'
          '"target":{"kind":"rings","diameterMm":170,"holeMm":4.5,"edge":false},'
          '"shots":[],"demo":true,"frame":null}';
      storage.setItem(key, legacy);
      final history = BrowserHistory();
      expect(await history.load(), isEmpty);
      storage.setItem(BrowserHistory.consentKey, 'allow');
      expect((await history.load()).single.id, 'test');
      storage.setItem(BrowserHistory.consentKey, 'decline');
      expect(await history.load(), isEmpty);
      await history.save(sample);
      expect(storage.getItem(key), legacy);
      storage.setItem(BrowserHistory.consentKey, 'allow');
      expect((await history.load()).single.total, 10);
      await history.save(sample);
      expect(jsonDecode(storage.getItem(key)!), sample.toJson());
      expect((await BrowserHistory().load()).single.total, 10);
      storage.setItem(BrowserHistory.consentKey, 'decline');
      await expectLater(history.delete(sample), throwsStateError);
      expect(storage.getItem(key), isNotNull);
      storage.setItem(BrowserHistory.consentKey, 'allow');
      await history.delete(sample);
      expect(storage.getItem(key), isNull);
      expect(storage.getItem(BrowserHistory.consentKey), 'allow');
    },
  );
}
