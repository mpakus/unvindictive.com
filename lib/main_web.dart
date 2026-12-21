import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'history.dart';
import 'main.dart' show Unvindictive;
import 'records.dart';

void main() => runApp(Unvindictive(store: BrowserHistory()));

/// Browser series contain manual markers only. No camera frames leave the app.
class BrowserHistory extends LocalHistory {
  static const _prefix = 'com.unvindictive.target.demo.v1.';
  static const consentKey = 'com.unvindictive.target.historyConsent.v1';
  final _temporary = <String, Series>{};

  // Recheck on each operation so opting out in another tab takes effect too.
  web.Storage? get _storage {
    try {
      final storage = web.window.localStorage;
      return storage.getItem(consentKey) == 'allow' ? storage : null;
    } catch (_) {
      // Browsers can block access to localStorage entirely.
      return null;
    }
  }

  @override
  Future<void> save(Series series) async {
    final storage = _storage;
    if (storage == null) {
      _temporary[series.id] = series;
      return;
    }
    storage.setItem('$_prefix${series.id}', jsonEncode(series.toJson()));
    _temporary.remove(series.id);
  }

  @override
  Future<void> delete(Series series) async {
    final storage = _storage;
    if (storage != null) {
      storage.removeItem('$_prefix${series.id}');
    } else if (series.shots.isNotEmpty && !_temporary.containsKey(series.id)) {
      // A saved preview may still be open when another tab turns saving off.
      throw StateError('Saved history is disabled');
    }
    _temporary.remove(series.id);
  }

  @override
  Future<List<Series>> load() async {
    unreadable = 0;
    final storage = _storage;
    final items = _temporary.values.toList();
    if (storage == null) {
      return items..sort((a, b) => b.started.compareTo(a.started));
    }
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
        if (!_temporary.containsKey(series.id)) items.add(series);
      } catch (_) {
        unreadable++;
      }
    }
    return items..sort((a, b) => b.started.compareTo(a.started));
  }
}
