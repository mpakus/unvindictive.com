import 'dart:math' as math;

import 'package:flutter/material.dart';

const _ink = Color(0xFF1C2229);
const _paper = Color(0xFFFAF7ED);
const _navy = Color(0xFF10151C);
const _surface = Color(0xFF1B242F);
const _accent = Color(0xFFC1F75C);
const _muted = Color(0xFFBAC4CF);

enum TargetKind {
  rings(
    'Rings',
    'Fit the outer circle to the frame. The ten equal rings score from 1 at the edge to 10 in the center.',
  ),
  multi(
    '4 centers',
    'Align all four circles with the guide. Each has ten equal rings. Enter the width of the entire frame.',
  ),
  zones(
    'Zones',
    'Align the octagons with the guide. The zones score 10, 7 and 4 from the center out. Enter the full frame width.',
  ),
  free(
    'Custom target',
    'Fit the target inside the frame. The app marks new holes. Enter scores manually.',
  );

  const TargetKind(this.title, this.hint);
  final String title;
  final String hint;
}

const _center = Offset(.5, .5);
const _centers = [
  Offset(.25, .25),
  Offset(.75, .25),
  Offset(.25, .75),
  Offset(.75, .75),
];
const _zones = {10: .15, 7: .30, 4: .48};

/// Clockwise vertices, relative to the centre. The same contour is drawn and
/// measured, including its bevels and vertices for edge-touch scoring.
List<Offset> _octagon(double radius) {
  final k = (math.sqrt2 - 1) * radius;
  return [
    Offset(-k, -radius),
    Offset(k, -radius),
    Offset(radius, -k),
    Offset(radius, k),
    Offset(k, radius),
    Offset(-k, radius),
    Offset(-radius, k),
    Offset(-radius, -k),
  ];
}

double _signedDistance(Offset point, List<Offset> polygon) {
  var inside = true;
  var nearest = double.infinity;
  var a = polygon.last;
  for (final b in polygon) {
    final side = b - a;
    final v = point - a;
    if (side.dx * v.dy < side.dy * v.dx) inside = false;
    final t = ((side.dx * v.dx + side.dy * v.dy) / side.distanceSquared).clamp(
      0.0,
      1.0,
    );
    nearest = math.min(nearest, (v - side * t).distance);
    a = b;
  }
  return inside ? -nearest : nearest;
}

/// Training templates use a unit square. For rings its side is the diameter
/// of the outer scoring circle. For multi and zones it is the whole frame.
@immutable
class TargetProfile {
  const TargetProfile({
    this.kind = TargetKind.rings,
    this.diameterMm = 170,
    this.holeMm = 4.5,
    this.edge = false,
  }) : assert(diameterMm > 0),
       assert(holeMm > 0);

  final TargetKind kind;
  final double diameterMm;
  final double holeMm;
  final bool edge;

  String get title => kind.title;
  double get _radius => kind == TargetKind.multi ? .225 : .5;
  List<Offset> get _origins =>
      kind == TargetKind.multi ? _centers : const [_center];

  Map<String, dynamic> toJson() => {
    'version': 1,
    'kind': kind.name,
    'diameterMm': diameterMm,
    'holeMm': holeMm,
    'edge': edge,
  };

  factory TargetProfile.fromJson(Map<String, dynamic> json) {
    double dimension(String key, double fallback) {
      final value = json[key];
      return value is num && value.isFinite && value > 0
          ? value.toDouble()
          : fallback;
    }

    final version = json['version'];
    return TargetProfile(
      kind: version == null || version == 1
          ? TargetKind.values.firstWhere(
              (v) => v.name == json['kind'],
              orElse: () => TargetKind.free,
            )
          : TargetKind.free,
      diameterMm: dimension('diameterMm', 170),
      holeMm: dimension('holeMm', 4.5),
      edge: json['edge'] == true,
    );
  }

  // Each distance is signed so a tangent earns the higher score. Visiting
  // the most valuable area first keeps scoring and review flags consistent.
  Iterable<(int, double)> _boundaries(Offset p) sync* {
    if (kind == TargetKind.free || !p.isFinite) return;
    final allowance = edge ? holeMm / (2 * diameterMm) : 0.0;
    if (kind == TargetKind.zones) {
      for (final entry in _zones.entries) {
        yield (
          entry.key,
          _signedDistance(p - _center, _octagon(entry.value)) - allowance,
        );
      }
    } else {
      final d = _origins.map((o) => (p - o).distance).reduce(math.min);
      for (var ring = 1; ring <= 10; ring++) {
        yield (11 - ring, d - _radius * ring / 10 - allowance);
      }
    }
  }

  /// Null means unscored. A known miss is worth zero.
  int? score(Offset p) {
    if (kind == TargetKind.free || !p.isFinite) return null;
    for (final (value, gap) in _boundaries(p)) {
      if (gap <= 1e-10) return value;
    }
    return 0;
  }

  /// Provisional review band, up to 1 mm or 10% of a ring width.
  bool borderline(Offset p) {
    final band = math.min(1 / diameterMm, _radius / 100);
    return _boundaries(p).any((b) => b.$2.abs() <= band + 1e-10);
  }

  void paint(Canvas canvas, Rect rect, {bool guide = false}) {
    if (rect.isEmpty) return;
    canvas.save();
    canvas.clipRect(rect);
    if (!guide) canvas.drawRect(rect, Paint()..color = _paper);
    final side = rect.shortestSide;
    canvas.translate(rect.center.dx - side / 2, rect.center.dy - side / 2);
    canvas.scale(side);
    final width = math.max(.002, .8 / side);
    final line = Paint()..style = PaintingStyle.stroke;
    void contour(Path path, Color color) {
      if (guide) {
        canvas.drawPath(
          path,
          line
            ..strokeWidth = 2.2 / side
            ..color = const Color(0x5C000000),
        );
      }
      canvas.drawPath(
        path,
        line
          ..strokeWidth = guide ? 1 / side : width
          ..color = guide ? const Color(0xAAFFFFFF) : color,
      );
    }

    void label(int value, Offset point, Color color) {
      if (guide || side * _radius < 95) return;
      final painter = TextPainter(
        text: TextSpan(
          text: '$value',
          style: TextStyle(
            color: color,
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.scale(_radius / 400);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
      painter.dispose();
    }

    if (kind == TargetKind.zones) {
      for (final entry in _zones.entries) {
        final path = Path()
          ..addPolygon(
            _octagon(entry.value).map((p) => p + _center).toList(),
            true,
          );
        if (!guide && entry.key == 10) {
          canvas.drawPath(path, Paint()..color = _ink);
        }
        contour(path, _ink);
        label(
          entry.key,
          entry.key == 10 ? _center : Offset(.5 + entry.value - .08, .5),
          entry.key == 10 ? _paper : _ink,
        );
      }
    } else if (kind != TargetKind.free) {
      for (final o in _origins) {
        final step = _radius / 10;
        if (!guide) canvas.drawCircle(o, 5 * step, Paint()..color = _ink);
        for (var i = 1; i <= 10; i++) {
          contour(
            Path()..addOval(Rect.fromCircle(center: o, radius: step * i)),
            i < 5 ? _paper : _ink,
          );
          label(
            11 - i,
            i == 1 ? o : o + Offset((i - .5) * step, 0),
            i <= 5 ? _paper : _ink,
          );
        }
      }
    }
    canvas.restore();
  }
}

Future<TargetProfile?> chooseTarget(
  BuildContext context,
  TargetProfile initial,
) => showModalBottomSheet<TargetProfile>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: _navy,
  constraints: const BoxConstraints(maxWidth: 540),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _Picker(initial: initial),
);

class _Picker extends StatefulWidget {
  const _Picker({required this.initial});
  final TargetProfile initial;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _form = GlobalKey<FormState>();
  late TargetKind _kind = widget.initial.kind;
  late bool _edge = widget.initial.edge;
  late final _diameter = TextEditingController(
    text: _format(widget.initial.diameterMm),
  );
  late final _hole = TextEditingController(
    text: _format(widget.initial.holeMm),
  );

  static String _format(double d) =>
      d.toString().replaceFirst(RegExp(r'\.0$'), '');

  static double? _parse(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    return value != null && value.isFinite && value > 0 ? value : null;
  }

  @override
  void dispose() {
    _diameter.dispose();
    _hole.dispose();
    super.dispose();
  }

  void _apply() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      TargetProfile(
        kind: _kind,
        edge: _edge,
        diameterMm: _parse(_diameter.text) ?? widget.initial.diameterMm,
        holeMm: _parse(_hole.text) ?? widget.initial.holeMm,
      ),
    );
  }

  Widget _input(TextEditingController controller, String label) {
    final hole = controller == _hole;
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: hole ? TextInputAction.done : TextInputAction.next,
      onFieldSubmitted: hole ? (_) => _apply() : null,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        suffixText: 'mm',
        labelStyle: const TextStyle(color: _muted),
        suffixStyle: const TextStyle(color: _muted),
        errorMaxLines: 2,
        filled: true,
        fillColor: _surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _accent),
        ),
      ),
      validator: (text) {
        final n = _parse(text ?? '');
        if (n == null) return 'Enter a positive number';
        if (hole && n >= (_parse(_diameter.text) ?? double.infinity)) {
          return 'Use a smaller value than the target size';
        }
        return null;
      },
    );
  }

  Widget _choice(TargetKind kind) {
    final selected = _kind == kind;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: _surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? _accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            FocusScope.of(context).unfocus();
            setState(() => _kind = kind);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                kind == TargetKind.free
                    ? const Icon(
                        Icons.crop_free_rounded,
                        size: 44,
                        color: _paper,
                      )
                    : CustomPaint(
                        painter: _Thumbnail(kind),
                        size: const Size.square(44),
                      ),
                const SizedBox(height: 8),
                Text(
                  kind == TargetKind.free ? 'Custom' : kind.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? _accent : Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Target and scoring',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      color: _muted,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (_, box) {
                    final cols = box.maxWidth < 256 * scale ? 2 : 4;
                    final width = (box.maxWidth - 8 * (cols - 1)) / cols;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final k in TargetKind.values)
                          SizedBox(width: width, child: _choice(k)),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  _kind.hint,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: _muted,
                  ),
                ),
                if (_kind != TargetKind.free) ...[
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (_, box) {
                      final width = box.maxWidth < 275 * scale
                          ? box.maxWidth
                          : (box.maxWidth - 12) / 2;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: width,
                            child: _input(
                              _diameter,
                              _kind == TargetKind.rings
                                  ? 'Ring diameter'
                                  : 'Frame width',
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _input(_hole, 'Hole diameter'),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _edge,
                    activeTrackColor: _accent,
                    activeThumbColor: _navy,
                    title: const Text(
                      'Count line touches',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      _edge
                          ? 'Award the higher score when the edge of the hole touches a line.'
                          : 'Score by the center of the hole.',
                      style: const TextStyle(color: _muted),
                    ),
                    onChanged: (value) => setState(() => _edge = value),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _navy,
                    minimumSize: const Size(0, 54),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: _apply,
                  child: const Text('Apply'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends CustomPainter {
  const _Thumbnail(this.kind);
  final TargetKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)));
    canvas.drawRect(rect, Paint()..color = _paper);
    TargetProfile(kind: kind).paint(canvas, rect.deflate(2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Thumbnail oldDelegate) => oldDelegate.kind != kind;
}
