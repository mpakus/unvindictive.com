import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'history.dart';
import 'main.dart' show Unvindictive;
import 'records.dart';

void main() => runApp(Unvindictive(store: _BrowserHistory()));

/// Browser series contain manual markers only. No camera frames leave the app.
class _BrowserHistory extends LocalHistory {
  static const _prefix = 'com.unvindictive.target.demo.v1.';

  @override
  Future<void> save(Series series) async {
    web.window.localStorage.setItem(
      '$_prefix${series.id}',
      jsonEncode(series.toJson()),
    );
  }

  @override
  Future<void> delete(Series series) async {
    web.window.localStorage.removeItem('$_prefix${series.id}');
  }

  @override
  Future<List<Series>> load() async {
    unreadable = 0;
    final storage = web.window.localStorage;
    final items = <Series>[];
    for (var i = 0; i < storage.length; i++) {
      final key = storage.key(i);
      if (key == null || !key.startsWith(_prefix)) continue;
      try {
        final series = Series.fromJson(jsonDecode(storage.getItem(key)!));
        if (key != '$_prefix${series.id}' ||
            !series.demo ||
            series.frame != null ||
            series.shots.any((shot) => shot.frame != null)) {
          throw const FormatException('Invalid demo record');
        }
        items.add(series);
      } catch (_) {
        unreadable++;
      }
    }
    return items..sort((a, b) => b.started.compareTo(a.started));
  }
}
