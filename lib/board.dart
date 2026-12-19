import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'frames.dart';
import 'records.dart';
import 'targets.dart';

const ink = Color(0xff10151c);
const panel = Color(0xff1b242f);
const accent = Color(0xffc1f75c);
const muted = Color(0xffabb6c4);
const warning = Color(0xffffc363);

/// The same normalized square drives the image, calibration guide and taps.
class Board extends StatelessWidget {
  const Board({
    super.key,
    required this.target,
    required this.shots,
    this.image,
    this.crop,
    this.setup = false,
    this.onMove,
    this.onTap,
    this.onHold,
    this.moving = false,
  });
  final TargetProfile target;
  final List<Shot> shots;
  final ui.Image? image;
  final Crop? crop;
  final bool setup, moving;
  final ValueChanged<Offset>? onTap, onMove, onHold;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final side = c.maxWidth;
      return Semantics(
        label: setup
            ? 'Adjust target frame'
            : 'Hits on target, ${shots.length}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: onMove == null ? null : (d) => onMove!(d.delta / side),
          onTapUp: onTap == null ? null : (d) => onTap!(d.localPosition / side),
          onLongPressStart: onHold == null
              ? null
              : (d) => onHold!(d.localPosition / side),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: CustomPaint(
              size: Size.square(side),
              painter: _BoardPainter(target, shots, image, crop, setup, moving),
            ),
          ),
        ),
      );
    },
  );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(
    this.target,
    this.shots,
    this.image,
    this.crop,
    this.setup,
    this.moving,
  );
  final TargetProfile target;
  final List<Shot> shots;
  final ui.Image? image;
  final Crop? crop;
  final bool setup, moving;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final side = size.width;
    final brush = Paint();
    if (image != null) {
      canvas.drawImageRect(
        image!,
        Rect.fromLTWH(0, 0, image!.width.toDouble(), image!.height.toDouble()),
        bounds,
        brush..filterQuality = FilterQuality.medium,
      );
    } else if (!setup) {
      target.paint(canvas, bounds);
      if (target.kind == TargetKind.free) {
        for (int i = 1; i < 20; i++) {
          for (int j = 1; j < 20; j++) {
            canvas.drawCircle(
              Offset(side * i / 20, side * j / 20),
              .85,
              brush..color = const Color(0x332f3944),
            );
          }
        }
      }
    } else {
      canvas.drawRect(bounds, brush..color = panel);
    }
    if (crop != null) {
      final box = Rect.fromLTWH(
        crop!.left * side,
        crop!.top * side,
        crop!.width * side,
        crop!.width * side,
      );
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(bounds)
          ..addRect(box),
        brush..color = const Color(0x8f000000),
      );
      target.paint(canvas, box, guide: true);
      canvas.drawRect(
        box,
        brush
          ..style = PaintingStyle.stroke
          ..color = accent
          ..strokeWidth = 1,
      );
      final d = math.min(20.0, box.width * .15);
      for (final x in [-1, 1]) {
        for (final y in [-1, 1]) {
          final p = Offset(
            box.center.dx + x * box.width / 2,
            box.center.dy + y * box.height / 2,
          );
          canvas.drawPath(
            Path()
              ..moveTo(p.dx - d * x, p.dy)
              ..lineTo(p.dx, p.dy)
              ..lineTo(p.dx, p.dy - d * y),
            brush..strokeWidth = 3,
          );
        }
      }
    }
    if (moving) {
      canvas.drawRect(
        bounds.deflate(2),
        brush
          ..color = warning
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
    for (int i = 0; i < shots.length; i++) {
      final shot = shots[i];
      final p = Offset(shot.x * side, shot.y * side);
      final color = shot.pending
          ? warning
          : i == shots.length - 1
          ? accent
          : const Color(0xff78dcff);
      final r = (target.holeMm * side / target.diameterMm / 2 + 2).clamp(
        6.0,
        13.0,
      );
      canvas.drawCircle(
        p,
        r,
        brush
          ..style = PaintingStyle.stroke
          ..color = ink
          ..strokeWidth = 4,
      );
      canvas.drawCircle(
        p,
        r,
        brush
          ..color = color
          ..strokeWidth = 2,
      );
      final b = Offset(
        (p.dx + (p.dx > side - 33 ? -1 : 1) * (r + 8)).clamp(11.0, side - 11),
        (p.dy + (p.dy < 29 ? 1 : -1) * (r + 5)).clamp(11.0, side - 11),
      );
      final painter = TextPainter(
        text: TextSpan(
          text: shot.pending ? '?' : '${i + 1}',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.drawCircle(
        b,
        math.max(10.0, painter.width / 2 + 2),
        brush
          ..style = PaintingStyle.fill
          ..color = ink,
      );
      painter.paint(canvas, b - Offset(painter.width / 2, painter.height / 2));
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.image != image ||
      old.shots != shots ||
      old.target != target ||
      old.crop != crop ||
      old.setup != setup ||
      old.moving != moving;
}

class Logo extends StatelessWidget {
  const Logo({super.key});
  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.adjust_rounded, size: 30, color: accent),
      SizedBox(width: 8),
      Text(
        'Unvindictive',
        style: TextStyle(
          color: Colors.white,
          fontSize: 21,
          letterSpacing: -.7,
          fontWeight: FontWeight.w700,
        ),
      ),
      SizedBox(width: 8),
      Text(
        'BETA',
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1,
          fontWeight: FontWeight.w800,
          color: accent,
        ),
      ),
    ],
  );
}

class ShotEditor extends StatefulWidget {
  const ShotEditor({super.key, required this.shot, required this.number});
  final Shot shot;
  final int number;
  @override
  State<ShotEditor> createState() => _ShotEditorState();
}

class _ShotEditorState extends State<ShotEditor> {
  late int? score = widget.shot.score;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Hit #${widget.number}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            widget.shot.pending
                ? 'Check the location and score.'
                : 'Change the score or move the marker',
            style: const TextStyle(color: muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final n in <int?>[10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0, null])
                ChoiceChip(
                  label: Text(n?.toString() ?? 'No score'),
                  showCheckmark: false,
                  selected: n == score,
                  labelStyle: TextStyle(
                    color: n == score ? ink : Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  selectedColor: accent,
                  onSelected: (_) => setState(() => score = n),
                ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.pop(context, score ?? -1),
            child: const Text('Confirm'),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton.icon(
                onPressed: () => Navigator.pop(context, -2),
                icon: const Icon(Icons.open_with),
                label: const Text('Move'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.pop(context, -3),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xffffa797),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
