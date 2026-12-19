import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'records.dart';
import 'targets.dart' show TargetKind;

/// Each session owns its frames. Relative references survive an iOS container move.
class LocalHistory {
  LocalHistory({Directory? directory}) : _override = directory;

  final Directory? _override;
  late final Future<Directory> _directory = _override == null
      ? getApplicationDocumentsDirectory()
      : Future.value(_override);
  Future<void> _writes = Future.value();
  int unreadable = 0;
  static final _validId = RegExp(r'^[a-zA-Z0-9_-]+$');
  static final _validFrame = RegExp(r'^series/[a-zA-Z0-9_-]+/[0-9]+\.jpg$');

  Future<Directory> _folder(String id) async {
    if (!_validId.hasMatch(id)) throw ArgumentError.value(id, 'id');
    return Directory('${(await _directory).path}/series/$id');
  }

  // A later save must not finish before an earlier save of the same series.
  Future<T> _write<T>(Future<T> Function() action) {
    final result = _writes.then((_) => action());
    _writes = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<String> saveFrame(String seriesId, Uint8List jpeg) => _write(() async {
    final folder = await _folder(seriesId);
    await folder.create(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}.jpg';
    final partial = File('${folder.path}/$name.part');
    await partial.writeAsBytes(jpeg, flush: true);
    await partial.rename('${folder.path}/$name');
    return 'series/$seriesId/$name';
  });

  Future<Uint8List> readFrame(String frame) async {
    if (!_validFrame.hasMatch(frame)) {
      throw const FormatException('Invalid frame path');
    }
    return File('${(await _directory).path}/$frame').readAsBytes();
  }

  Future<void> save(Series series) {
    final snapshot = jsonEncode(series.toJson());
    return _write(() async {
      final folder = await _folder(series.id);
      await folder.create(recursive: true);
      final partial = File('${folder.path}/series.json.part');
      await partial.writeAsString(snapshot, flush: true);
      await partial.rename('${folder.path}/series.json');
    });
  }

  Future<List<Series>> load() async {
    await _writes;
    unreadable = 0;
    final root = Directory('${(await _directory).path}/series');
    final result = <Series>[];
    if (!await root.exists()) return result;
    await for (final folder in root.list(followLinks: false)) {
      if (folder is! Directory) continue;
      final file = File('${folder.path}/series.json');
      if (!await file.exists()) continue;
      try {
        final series = Series.fromJson(jsonDecode(await file.readAsString()));
        if ((await _folder(series.id)).path != folder.path) {
          throw const FormatException('Invalid series ID');
        }
        result.add(series);
      } catch (_) {
        // Keep incompatible or damaged sessions intact, and show the others.
        unreadable++;
      }
    }
    return result..sort((a, b) => b.started.compareTo(a.started));
  }

  Future<void> delete(Series series) => _write(() async {
    final folder = await _folder(series.id);
    if (await folder.exists()) await folder.delete(recursive: true);
  });
}

const _ink = Color(0xFF10151C);
const _accent = Color(0xFFC1F75C);
const _secondary = Color(0xFFB8C2D0);
const _warning = Color(0xFFFFC363);

String _date(DateTime value) {
  final d = value.toLocal();
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${pad(d.month)}-${pad(d.day)}   ${pad(d.hour)}:${pad(d.minute)}';
}

String _score(Shot shot) => shot.pending ? '?' : shot.score?.toString() ?? '—';

String _total(Series series) =>
    series.target.kind != TargetKind.free ||
        series.shots.any((s) => s.score != null)
    ? series.total.toString()
    : '—';

String? _frameFor(Series series, int? index) {
  if (index != null) return series.shots[index].frame;
  return series.frame ?? series.shots.lastOrNull?.frame;
}

// Render from the crop and current coordinates. No camera metadata or controls
// are copied to the output. This exact image also backs the in-app preview.
Future<Uint8List> renderSeries(
  LocalHistory store,
  Series series, {
  int? shotIndex,
}) async {
  const width = 1080;
  const height = 1380;
  const target = Rect.fromLTWH(40, 154, 1000, 1000);
  final frame = _frameFor(series, shotIndex);
  ui.Image? crop;
  if (frame != null) {
    try {
      crop = await decodeImageFromList(await store.readFrame(frame));
    } catch (_) {
      // A missing photo must not prevent reviewing the score and coordinates.
    }
  }
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(_ink, BlendMode.src);
  final selected = shotIndex == null ? null : series.shots[shotIndex];
  final label = series.demo
      ? 'DEMO'
      : crop == null
      ? 'DIAGRAM'
      : 'PRACTICE';
  _text(
    canvas,
    'UNVINDICTIVE    /    $label',
    const Offset(40, 32),
    25,
    _accent,
  );
  _text(
    canvas,
    _date(selected?.time ?? series.started),
    const Offset(1040, 32),
    25,
    _secondary,
    align: TextAlign.right,
  );
  _text(canvas, series.target.title, const Offset(40, 74), 46, Colors.white);
  if (crop != null) {
    paintImage(canvas: canvas, rect: target, image: crop, fit: BoxFit.cover);
    crop.dispose();
  } else {
    series.target.paint(canvas, target);
  }
  final numbers = shotIndex == null
      ? List.generate(series.shots.length, (i) => i)
      : [shotIndex];
  _mark(canvas, target, series, numbers);
  final pending = series.shots.where((s) => s.pending).length;
  final detail = selected == null
      ? 'Hits  ${series.shots.length}'
      : 'Hit  #${shotIndex! + 1}';
  final status = selected == null
      ? (pending > 0 ? 'Unconfirmed  $pending' : 'Full series')
      : selected.pending
      ? 'Needs review'
      : selected.manual
      ? 'Manual'
      : 'Camera';
  _text(canvas, detail, const Offset(40, 1210), 40, Colors.white);
  _text(
    canvas,
    status,
    const Offset(40, 1272),
    30,
    (selected?.pending ?? (pending > 0)) ? _warning : _secondary,
  );
  _text(
    canvas,
    'SCORE',
    const Offset(1040, 1198),
    23,
    _secondary,
    align: TextAlign.right,
  );
  _text(
    canvas,
    selected == null ? _total(series) : _score(selected),
    const Offset(1040, 1230),
    78,
    _accent,
    align: TextAlign.right,
  );

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Could not create PNG');
      return Uint8List.sublistView(data);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void _text(
  Canvas canvas,
  String value,
  Offset at,
  double size,
  Color color, {
  TextAlign align = TextAlign.left,
}) {
  final text = TextPainter(
    text: TextSpan(
      text: value,
      style: TextStyle(
        fontSize: size,
        color: color,
        fontWeight: FontWeight.w700,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: 1000);
  final offset = switch (align) {
    TextAlign.center => Offset(text.width / 2, text.height / 2),
    TextAlign.right => Offset(text.width, 0),
    _ => Offset.zero,
  };
  text.paint(canvas, at - offset);
  text.dispose();
}

void _mark(Canvas canvas, Rect target, Series series, List<int> numbers) {
  final points = <Offset>[
    for (final index in numbers)
      target.topLeft +
          Offset(
            series.shots[index].x * target.width,
            series.shots[index].y * target.height,
          ),
  ];
  final radius =
      (target.width * series.target.holeMm / series.target.diameterMm / 2 + 6)
          .clamp(14.0, 42.0);
  final clear = radius + 29;
  final labels = <Offset>[];
  final pen = Paint();
  for (final (i, point) in points.indexed) {
    final index = numbers[i];
    final color = series.shots[index].pending ? _warning : _accent;
    // Try nearby locations first, avoiding holes, existing labels and edges.
    Offset? label;
    for (final distance in [clear + 12, clear + 64, clear + 116]) {
      for (int dir = 0; dir < 8; dir++) {
        final pos =
            point + Offset.fromDirection((dir - 1) * math.pi / 4, distance);
        if (target.deflate(28).contains(pos) &&
            !labels.any((other) => (pos - other).distanceSquared < 54 * 54) &&
            !points.any((p) => (pos - p).distanceSquared < clear * clear)) {
          label = pos;
          break;
        }
      }
      if (label != null) break;
    }
    if (label != null) {
      labels.add(label);
      final start = Offset.lerp(
        point,
        label,
        radius / (label - point).distance,
      )!;
      canvas.drawLine(
        start,
        label,
        pen
          ..color = _ink
          ..strokeWidth = 5,
      );
      canvas.drawLine(
        start,
        label,
        pen
          ..color = color
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        label,
        26,
        pen
          ..color = _ink
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(label, 23, pen..color = color);
      _text(
        canvas,
        '${index + 1}',
        label,
        index < 99 ? 25 : 18,
        _ink,
        align: TextAlign.center,
      );
    }
    pen.style = PaintingStyle.stroke;
    canvas.drawCircle(
      point,
      radius,
      pen
        ..color = _ink
        ..strokeWidth = 8,
    );
    canvas.drawCircle(
      point,
      radius,
      pen
        ..color = color
        ..strokeWidth = 4,
    );
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.store, this.activeSeriesId});

  final LocalHistory store;
  final String? activeSeriesId;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<Series>> _series = widget.store.load();

  void _reload() => setState(() {
    _series = widget.store.load();
  });

  Future<void> _open(Series series) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PreviewPage(
          store: widget.store,
          series: series,
          allowDelete: series.id != widget.activeSeriesId,
        ),
      ),
    );
    if (mounted && deleted == true) _reload();
  }

  Widget _seriesRow(Series item) {
    final needsReview = item.shots.any((s) => s.pending);
    const caption = TextStyle(color: _secondary, fontSize: 12);
    final info = [
      if (item.demo) 'Demo',
      if (item.id == widget.activeSeriesId) 'Current',
      'Hits  ${item.shots.length}',
      if (needsReview) 'Needs review',
    ].join(' · ');
    return InkWell(
      onTap: () => _open(item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: CustomPaint(
                size: const Size.square(64),
                painter: _Thumbnail(item),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_date(item.started), style: caption),
                  Text(
                    item.target.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    info,
                    style: TextStyle(
                      color: needsReview ? _warning : _secondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                Text(
                  _total(item),
                  style: const TextStyle(
                    color: _accent,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text('score', style: caption),
              ],
            ),
            const Icon(Icons.chevron_right_rounded, color: _secondary),
          ],
        ),
      ),
    );
  }

  Widget _entries(BuildContext context, AsyncSnapshot<List<Series>> snapshot) {
    if (snapshot.hasError) {
      return Center(
        child: TextButton.icon(
          onPressed: _reload,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Reload history'),
        ),
      );
    }
    final items = snapshot.data;
    if (items == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (items.isEmpty && widget.store.unreadable == 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_rounded, size: 54, color: _accent),
              SizedBox(height: 18),
              Text(
                'No series yet',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8),
              Text(
                'Your scores and marked images will appear here.',
                style: TextStyle(color: _secondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        if (widget.store.unreadable > 0)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Some entries could not be opened. The files are still on this device.',
              style: TextStyle(color: _warning),
            ),
          ),
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const Divider(indent: 18, endIndent: 18, height: 1),
            itemBuilder: (_, i) => _seriesRow(items[i]),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('History')),
    body: SafeArea(
      child: FutureBuilder<List<Series>>(future: _series, builder: _entries),
    ),
  );
}

class _Thumbnail extends CustomPainter {
  const _Thumbnail(this.series);
  final Series series;

  @override
  void paint(Canvas canvas, Size size) {
    series.target.paint(canvas, Offset.zero & size);
    final pen = Paint();
    for (final shot in series.shots) {
      final point = Offset(shot.x * size.width, shot.y * size.height);
      canvas.drawCircle(point, 2.6, pen..color = _ink);
      canvas.drawCircle(
        point,
        1.9,
        pen..color = shot.pending ? _warning : _accent,
      );
    }
  }

  @override
  bool shouldRepaint(_Thumbnail oldDelegate) => oldDelegate.series != series;
}

/// Show the exact image before the athlete opens the system share sheet.
Future<void> shareSeries(
  BuildContext context,
  LocalHistory store,
  Series series, {
  int? shotIndex,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          _PreviewPage(store: store, series: series, initialIndex: shotIndex),
    ),
  );
}

class _PreviewPage extends StatefulWidget {
  const _PreviewPage({
    required this.store,
    required this.series,
    this.initialIndex,
    this.allowDelete = false,
  });
  final LocalHistory store;
  final Series series;
  final int? initialIndex;
  final bool allowDelete;

  @override
  State<_PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<_PreviewPage> {
  late int? _selected = widget.initialIndex;
  late Future<Uint8List> _image = _render();
  bool _sharing = false;

  Future<Uint8List> _render() =>
      renderSeries(widget.store, widget.series, shotIndex: _selected);

  void _select(int? index) => setState(() {
    _selected = index;
    _image = _render();
  });

  void _error(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this series?'),
        content: const Text(
          'This will delete all images and markers in this series from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: Color(0xFFFF8686)),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await widget.store.delete(widget.series);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      _error('Could not delete the series');
    }
  }

  Future<void> _share(BuildContext button, Uint8List png) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    Directory? temp;
    try {
      if (kIsWeb) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(png, mimeType: 'image/png')],
            fileNameOverrides: ['unvindictive.png'],
          ),
        );
        return;
      }
      temp = await (await getTemporaryDirectory()).createTemp('unvindictive-');
      final file = await File(
        '${temp.path}/unvindictive.png',
      ).writeAsBytes(png);
      if (!button.mounted) return;
      final box = button.findRenderObject()! as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      _error('Could not share the image. Try again.');
    } finally {
      if (mounted) setState(() => _sharing = false);
      try {
        await temp?.delete(recursive: true);
      } on FileSystemException {
        // The OS can also purge the app's temporary directory.
      }
    }
  }

  Widget _choice(String label, int? index) {
    final active = _selected == index;
    return ChoiceChip(
      selected: active,
      showCheckmark: false,
      selectedColor: _accent,
      label: Text(label),
      labelStyle: TextStyle(
        color: active ? _ink : Theme.of(context).colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      onSelected: _sharing ? null : (_) => _select(index),
    );
  }

  Widget _preview(Uint8List? png, bool failed) {
    if (failed) {
      return Center(
        child: TextButton(
          onPressed: () => _select(_selected),
          child: const Text('Recreate image'),
        ),
      );
    }
    if (png == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final image = Image.memory(png, semanticLabel: 'Target with hit markers');
    return Semantics(
      button: true,
      label: 'Zoom in on the image',
      child: GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  InteractiveViewer(maxScale: 5, child: image),
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton.filledTonal(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        child: image,
      ),
    );
  }

  Widget _content(BuildContext context, AsyncSnapshot<Uint8List> snapshot) {
    final png = snapshot.connectionState == ConnectionState.done
        ? snapshot.data
        : null;
    final choices = Wrap(
      spacing: 8,
      children: [
        _choice('Full series', null),
        for (final (i, shot) in widget.series.shots.indexed)
          _choice('#${i + 1}  ·  ${_score(shot)}', i),
      ],
    );
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  children: [
                    AspectRatio(
                      aspectRatio: 1080 / 1380,
                      child: _preview(png, snapshot.hasError),
                    ),
                    choices,
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: Builder(
              builder: (button) => FilledButton.icon(
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text(
                  kIsWeb ? 'Share or download image' : 'Share image',
                ),
                onPressed: png == null || _sharing
                    ? null
                    : () => _share(button, png),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Series images'),
      actions: [
        if (widget.allowDelete)
          IconButton(
            tooltip: 'Delete series',
            onPressed: _sharing ? null : _delete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<Uint8List>(future: _image, builder: _content),
    ),
  );
}
