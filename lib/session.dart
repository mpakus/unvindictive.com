import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'board.dart';
import 'camera_feed.dart';
import 'frames.dart';
import 'history.dart';
import 'records.dart';
import 'targets.dart';

class SessionPage extends StatefulWidget {
  const SessionPage({
    super.key,
    required this.store,
    required this.target,
    required this.demo,
  });
  final LocalHistory store;
  final TargetProfile target;
  final bool demo;
  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> with WidgetsBindingObserver {
  late final feed = CameraFeed(_auto);
  final row = ScrollController();
  DateTime started = DateTime.now();
  List<Shot> shots = [];
  bool writing = false, failed = false, reopen = false, automaticFit = false;
  int? moving;
  String? frame;
  bool get setup => !widget.demo && !feed.live;
  bool get paused => !widget.demo && feed.paused;
  bool get camera => !widget.demo;
  bool get pending => shots.any((s) => s.pending);
  TargetProfile get target => widget.target;
  Series get series => Series(
    id: started.microsecondsSinceEpoch.toString(),
    started: started,
    target: target,
    shots: shots,
    demo: widget.demo,
    frame: frame,
  );

  @override
  void initState() {
    super.initState();
    if (camera) {
      WidgetsBinding.instance.addObserver(this);
      feed.open();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !reopen) {
      reopen = true;
      feed.stop();
    } else if (state == AppLifecycleState.resumed && reopen) {
      reopen = false;
      feed.open();
      _tell('Realign the frame. Your score is saved.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    row.dispose();
    feed.dispose();
    super.dispose();
  }

  void _tell(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _persist() async {
    try {
      if (shots.isEmpty) {
        await widget.store.delete(series);
        frame = null;
      } else {
        await widget.store.save(series);
      }
      if (mounted) setState(() => failed = false);
    } catch (_) {
      if (mounted) setState(() => failed = true);
      feed.pause();
    } finally {
      if (mounted) setState(() => writing = false);
    }
  }

  Future<void> _auto(ProcessedFrame f) async {
    if (writing || !mounted || !feed.live || feed.paused) return;
    final hits = f.detection!.hits;
    if (hits.isEmpty) return;
    await _add(
      [for (final h in hits) (Offset(h.x, h.y), h.uncertain)],
      false,
      f,
    );
  }

  Future<void> _add(
    List<(Offset, bool)> points,
    bool manual,
    ProcessedFrame? f,
  ) async {
    if (writing) return;
    final now = DateTime.now();
    setState(() => writing = true);
    String? saved;
    if (f != null) {
      try {
        final jpeg = await compute(encodeFrame, f);
        saved = await widget.store.saveFrame(series.id, jpeg);
      } catch (_) {
        _tell('Could not save the image. Check available storage.');
      }
    }
    if (!mounted) return;
    setState(() {
      frame = saved ?? frame;
      shots = [
        ...shots,
        for (final (p, uncertain) in points)
          Shot(
            x: p.dx,
            y: p.dy,
            score: target.score(p),
            manual: manual,
            time: now,
            frame: saved,
            pending: !manual && (uncertain || target.borderline(p)),
          ),
      ];
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (row.hasClients) row.jumpTo(row.position.maxScrollExtent);
    });
    await _persist();
    if (mounted &&
        manual &&
        target.kind == TargetKind.free &&
        shots.isNotEmpty) {
      await _edit(shots.length - 1);
    }
  }

  Future<void> _tap(Offset p) async {
    if (writing) return;
    if (setup) {
      feed.adjust(Crop.centered(p.dx, p.dy, feed.crop.width));
      await feed.focus();
      return;
    }
    if (moving != null) {
      await _replace(moving!, p: p, score: target.score(p));
      return;
    }
    for (int i = shots.length - 1; i >= 0; i--) {
      if ((Offset(shots[i].x, shots[i].y) - p).distance < .029) {
        await _edit(i);
        return;
      }
    }
    if (camera && !paused) {
      _tell('Tap Pause to mark a hit manually.');
      return;
    }
    if (camera && feed.frame == null) return;
    await _add([(p, false)], true, feed.frame);
  }

  Future<void> _replace(
    int i, {
    Offset? p,
    int? score,
    bool remove = false,
  }) async {
    if (writing) return;
    final old = shots[i];
    final updated = [...shots];
    if (remove) {
      updated.removeAt(i);
    } else {
      updated[i] = Shot(
        x: p?.dx ?? old.x,
        y: p?.dy ?? old.y,
        score: score,
        manual: true,
        time: old.time,
        frame: old.frame,
      );
    }
    setState(() {
      moving = null;
      shots = updated;
      writing = true;
    });
    await _persist();
  }

  Future<void> _edit(int i) async {
    if (writing) return;
    feed.pause();
    final result = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ShotEditor(shot: shots[i], number: i + 1),
    );
    if (!mounted || result == null) return;
    if (result == -2) {
      setState(() => moving = i);
      return;
    }
    await _replace(i, score: result < 0 ? null : result, remove: result == -3);
  }

  Future<void> _reset() async {
    if (writing || failed) return;
    final running = feed.live && !paused;
    feed.pause();
    if (shots.isNotEmpty) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Start a new series?'),
          content: Text(
            'This series will stay in History.${pending ? ' Unconfirmed hits will earn no points. You cannot edit them after the reset.' : ''}${camera ? ' The camera will take a new reference image.' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start over'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (confirm != true) {
        if (running) feed.resume();
        return;
      }
    }
    setState(() {
      started = DateTime.now();
      frame = null;
      shots = [];
      moving = null;
    });
    if (feed.live) feed.start();
  }

  Future<void> _share() async {
    if (shots.isEmpty || writing) return;
    feed.pause();
    await shareSeries(context, widget.store, series);
  }

  Future<void> _confirmExit() async {
    feed.pause();
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Some hits still need review'),
        content: const Text(
          'These hits will stay in History without scores. You can only edit them before you finish this series.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finish'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Review'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (leave == true) {
      Navigator.pop(context);
    }
    if (leave == false && !setup) {
      await _edit(shots.indexWhere((s) => s.pending));
    }
  }

  Future<void> _autoFit() async {
    final f = feed.frame;
    if (f == null || automaticFit) return;
    setState(() => automaticFit = true);
    try {
      final result = findPrint(f.gray, f.size);
      if (result == null) {
        _tell('Could not find the target outline. Move and resize the frame.');
        await feed.focus();
        return;
      }
      feed.adjust(result);
      final offset = math.max(
        (result.left + result.width / 2 - .5).abs(),
        (result.top + result.width / 2 - .5).abs(),
      );
      final scale = math.min(
        .83 / result.width,
        .45 / (offset + result.width / 2),
      );
      if (scale > 1.2 && feed.zoom < feed.maxZoom) {
        final old = feed.zoom;
        await feed.setZoom(old * scale);
        await Future<void>.delayed(const Duration(milliseconds: 550));
        if (!mounted || !setup || !feed.available) return;
        final fresh = feed.frame!;
        final ratio = feed.zoom / old;
        feed.adjust(
          findPrint(fresh.gray, fresh.size) ??
              Crop.centered(
                .5 + (result.left + result.width / 2 - .5) * ratio,
                .5 + (result.top + result.width / 2 - .5) * ratio,
                result.width * ratio,
              ),
        );
      }
      await feed.focus();
      _tell('Check that the guide lines match the printed target.');
    } finally {
      if (mounted) setState(() => automaticFit = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, child) {
      final blocked = writing || failed;
      return PopScope(
        canPop: !blocked && !pending,
        onPopInvokedWithResult: (ok, _) {
          if (!ok && failed) {
            _tell('Try saving again or exit without saving.');
          } else if (!ok && !blocked && pending) {
            _confirmExit();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.demo
                  ? 'Demo mode'
                  : setup
                  ? 'Camera setup'
                  : target.title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
            ),
            actions: [
              if (!setup)
                IconButton(
                  tooltip: 'New series',
                  onPressed: blocked ? null : _reset,
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
              IconButton(
                tooltip: 'Share',
                onPressed: shots.isEmpty || blocked ? null : _share,
                icon: const Icon(Icons.ios_share_rounded),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, c) {
                final side = math.min(
                  540.0,
                  math.min(
                    c.maxWidth - 32,
                    math.max(225.0, c.maxHeight - (setup ? 312 : 302)),
                  ),
                );
                return SingleChildScrollView(
                  child: Center(
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: 580,
                        minHeight: c.maxHeight,
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          if (failed) _failure(),
                          if (feed.error != null) ...[
                            const Icon(
                              Icons.no_photography_outlined,
                              size: 54,
                              color: muted,
                            ),
                            Text(
                              feed.error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 17),
                            ),
                            FilledButton(
                              onPressed: () => feed.open(),
                              child: const Text('Retry'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.maybePop(context),
                              child: const Text('Go back'),
                            ),
                          ] else ...[
                            if (setup) _setupTitle() else _stats(),
                            const SizedBox(height: 12),
                            Center(
                              child: SizedBox.square(
                                dimension: side,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Board(
                                      target: target,
                                      shots: setup ? [] : shots,
                                      setup: camera,
                                      image: feed.image,
                                      crop: setup ? feed.crop : null,
                                      onMove: setup
                                          ? (d) {
                                              final old = feed.crop;
                                              feed.adjust(
                                                Crop.centered(
                                                  old.left +
                                                      old.width / 2 +
                                                      d.dx,
                                                  old.top +
                                                      old.width / 2 +
                                                      d.dy,
                                                  old.width,
                                                ),
                                              );
                                            }
                                          : null,
                                      onTap: _tap,
                                      onHold:
                                          !setup &&
                                              (!camera || paused) &&
                                              !writing &&
                                              moving == null
                                          ? (p) => _add(
                                              [(p, false)],
                                              true,
                                              feed.frame,
                                            )
                                          : null,
                                      moving: moving != null,
                                    ),
                                    if (camera && feed.image == null)
                                      const Center(
                                        child: CircularProgressIndicator(),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (setup) ..._controls() else ..._training(),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    },
  );

  Widget _failure() => Column(
    children: [
      const Text(
        'Could not save the series. Check available storage.',
        style: TextStyle(color: warning),
      ),
      TextButton(
        onPressed: () async {
          setState(() => writing = true);
          await _persist();
        },
        child: const Text('Retry save'),
      ),
      TextButton(
        onPressed: () {
          setState(() => failed = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.maybePop(context);
          });
        },
        child: const Text('Exit without saving'),
      ),
    ],
  );

  Widget _setupTitle() => Row(
    children: [
      Expanded(
        child: Text(
          target.title,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ),
      if (feed.frame != null)
        Text(
          '${(feed.originalSize * feed.crop.width).round()} px',
          style: const TextStyle(color: muted),
        ),
      const SizedBox(width: 6),
      if (feed.lenses.length > 1)
        TextButton.icon(
          onPressed: feed.available && !automaticFit
              ? () => feed.open(next: true)
              : null,
          icon: const Icon(Icons.cameraswitch_outlined, size: 18),
          label: Text(feed.lensName),
        ),
    ],
  );

  List<Widget> _controls() {
    final enabled = feed.available && !automaticFit;
    final diameterPx =
        math.min(448, feed.originalSize * feed.crop.width) *
        target.holeMm /
        target.diameterMm;
    return [
      const Text(
        'Hold your phone upright. Drag the frame to align the guide with the target.',
        style: TextStyle(color: muted, height: 1.35),
      ),
      if (enabled && diameterPx < 4)
        const Text(
          'Small holes may be hard to see. Try a telephoto lens.',
          style: TextStyle(color: warning),
        ),
      Row(
        children: [
          const SizedBox(width: 68, child: Text('Zoom')),
          Expanded(
            child: Slider(
              min: feed.minZoom,
              max: feed.maxZoom,
              value: feed.zoom,
              onChanged: enabled && feed.maxZoom > feed.minZoom
                  ? feed.setZoom
                  : null,
              onChangeEnd: (_) => feed.focus(),
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '${feed.zoom.toStringAsFixed(1)}×',
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
      Row(
        children: [
          const SizedBox(width: 68, child: Text('Frame')),
          Expanded(
            child: Slider(
              min: .12,
              max: 1,
              value: feed.crop.width,
              onChanged: enabled
                  ? (v) {
                      final box = feed.crop;
                      feed.adjust(
                        Crop.centered(
                          box.left + box.width / 2,
                          box.top + box.width / 2,
                          v,
                        ),
                      );
                    }
                  : null,
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '${(feed.crop.width * 100).round()}%',
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
      Row(
        children: [
          OutlinedButton(
            onPressed: enabled ? _autoFit : null,
            child: const Text('Auto'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: enabled && !writing && !failed ? feed.start : null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(shots.isEmpty ? 'Start series' : 'Resume'),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _stats() {
    final last = shots.lastOrNull;
    final hasScore =
        target.kind != TargetKind.free || shots.any((s) => s.score != null);
    Widget stat(String label, String value, {Color color = Colors.white}) =>
        Expanded(
          child: Column(
            children: [
              FittedBox(
                child: Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 30,
                    color: color,
                    height: 1.15,
                  ),
                ),
              ),
              Text(label, style: const TextStyle(color: muted, fontSize: 12)),
            ],
          ),
        );
    return Row(
      children: [
        stat('Hits', '${shots.length}'),
        stat('Score', hasScore ? '${series.total}' : '—', color: accent),
        stat(
          'Last hit',
          last?.pending == true ? '?' : last?.score?.toString() ?? '—',
        ),
      ],
    );
  }

  List<Widget> _training() {
    final review = shots.indexWhere((s) => s.pending);
    final text = moving != null
        ? 'Tap the new location for hit #${moving! + 1}'
        : widget.demo
        ? 'Tap the target to add a hit'
        : paused
        ? 'Paused · Tap to add a hit. Hold to add another in the same spot.'
        : feed.unstable
        ? 'Check focus and target alignment'
        : !feed.ready
        ? 'Capturing reference image…'
        : 'Detecting hits';
    return [
      Row(
        children: [
          Icon(
            feed.unstable
                ? Icons.warning_amber_rounded
                : widget.demo || paused
                ? Icons.touch_app_outlined
                : Icons.circle,
            size: widget.demo || paused || feed.unstable ? 18 : 10,
            color: feed.unstable || paused ? warning : accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: feed.unstable ? warning : muted),
            ),
          ),
        ],
      ),
      if (review != -1)
        TextButton.icon(
          onPressed: writing ? null : () => _edit(review),
          icon: const Icon(Icons.help_outline, color: warning),
          label: Text(
            'Review hit #${review + 1}',
            style: const TextStyle(color: warning),
          ),
        ),
      SizedBox(
        height: 76,
        child: shots.isEmpty
            ? const Center(
                child: Text(
                  'Your hits will appear here',
                  style: TextStyle(color: muted),
                ),
              )
            : ListView.separated(
                controller: row,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: shots.length,
                separatorBuilder: (_, _) => const SizedBox(width: 7),
                itemBuilder: (_, i) {
                  final s = shots[i];
                  final color = s.pending ? warning : Colors.white;
                  return Material(
                    color: panel,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: writing ? null : () => _edit(i),
                      child: SizedBox(
                        width: 68,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '#${i + 1}${s.manual ? ' · M' : ''}',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                s.pending ? '?' : s.score?.toString() ?? '—',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                  color: color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
      if (moving != null)
        OutlinedButton(
          onPressed: () => setState(() => moving = null),
          child: const Text('Cancel move'),
        )
      else if (camera)
        Row(
          children: [
            if (paused || feed.unstable) ...[
              OutlinedButton(
                onPressed: writing ? null : feed.align,
                child: const Text('Frame'),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FilledButton.icon(
                onPressed: writing || failed
                    ? null
                    : paused
                    ? feed.resume
                    : feed.pause,
                icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                label: Text(paused ? 'Resume' : 'Pause'),
              ),
            ),
          ],
        ),
      TextButton(
        onPressed: writing || failed ? null : () => Navigator.maybePop(context),
        child: Text(shots.isEmpty ? 'Finish' : 'Finish and return home'),
      ),
    ];
  }
}
