import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:unvindictive/vision.dart';

const _size = 320;
typedef _Dot = (int x, int y, int radius, int luma);

// An anti-aliased bullseye and three fine printed rings on pale paper.
Uint8List _frame({
  List<_Dot> dots = const [],
  int n = _size,
  double dx = 0,
  double dy = 0,
  int brightness = 0,
  int? noiseSeed,
}) {
  final pixels = Uint8List(n * n);
  final noise = noiseSeed == null ? null : Random(noiseSeed);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final u = x - dx, v = y - dy;
      final sx = u - n / 2, sy = v - n / 2;
      final d = sqrt(sx * sx + sy * sy);
      final ring = (d - (d / 36).round() * 36).abs();
      var value = d < 52
          ? 30
          : d < 147
          ? 30 + (186 * (ring - 1).clamp(0.0, 1.0)).round()
          : 216;
      for (final (cx, cy, radius, luma) in dots) {
        final rx = u - cx, ry = v - cy;
        if (rx * rx + ry * ry <= radius * radius) value = luma;
      }
      if (noise != null) value += noise.nextInt(13) - 6;
      pixels[y * n + x] = (value + brightness).clamp(0, 255);
    }
  }
  return pixels;
}

// Geometry and nominal gray levels of the three test strips on the supplied
// A4 printout. The camera sees a 210 mm square with a 448 px analysis crop.
Uint8List _controlSheet({required bool marked}) {
  const n = 448;
  final pixels = Uint8List(n * n)..fillRange(0, n * n, 255);
  int px(double mm) => (mm * n / 210).round();
  const strips = [(91, 255, 0), (132, 16, 255), (173, 36, 71)];
  for (final (center, bg, fg) in strips) {
    final cy = px(center - 37.0);
    for (var y = cy - px(17); y < cy + px(17); y++) {
      pixels.fillRange(y * n + px(37), y * n + px(187), bg);
    }
    if (!marked) continue;
    for (final (cx, mm) in [(61.0, 4.5), (112.0, 5.6), (163.0, 9.0)]) {
      final radius = px(mm / 2);
      for (var y = -radius; y <= radius; y++) {
        for (var x = -radius; x <= radius; x++) {
          if (x * x + y * y <= radius * radius) {
            pixels[(y + cy) * n + x + px(cx)] = fg;
          }
        }
      }
    }
  }
  return pixels;
}

void main() {
  late HitDetector detector;
  setUp(() => detector = HitDetector());

  void calibrate(Uint8List frame, [int n = _size]) {
    expect(detector.process(frame, n).ready, isFalse);
    expect(detector.process(frame, n).ready, isFalse);
    final third = detector.process(frame, n);
    expect(third.ready, isTrue);
    expect(third.hits, isEmpty);
  }

  const dark = (94, 102, 3, 30);
  const pale = (160, 180, 3, 225);

  test('finds all nine ideal control marks and flags weak ones', () {
    calibrate(_controlSheet(marked: false), 448);
    final marked = _controlSheet(marked: true);
    detector.process(marked, 448);
    detector.process(marked, 448);
    final points = detector.process(marked, 448).hits;
    expect(points, hasLength(9));
    expect(points.where((p) => p.uncertain), hasLength(3));
    expect(detector.process(marked, 448).hits, isEmpty);
  });

  test('tracks light and dark changes, only after persistence, once', () {
    final image = _frame();
    calibrate(image);
    // Emulate a camera recycling the same pixel buffer.
    image.setAll(0, _frame(dots: [dark, pale]));
    expect(detector.process(image, _size).hits, isEmpty);
    expect(detector.process(image, _size).hits, isEmpty);
    final found = detector.process(image, _size).hits;
    expect(found, hasLength(2));
    expect(found.first.uncertain, isFalse);
    expect(found.first.x, closeTo(94.5 / _size, 0.001));
    expect(found.last.y, closeTo(180.5 / _size, 0.001));
    for (var i = 0; i < 5; i++) {
      expect(detector.process(image, _size).hits, isEmpty);
    }
  });

  test('recognizes a second change that was pending during the first', () {
    calibrate(_frame());
    detector.process(_frame(dots: [dark]), _size);
    final both = _frame(dots: [dark, pale]);
    detector.process(both, _size);
    expect(detector.process(both, _size).hits.single.x, lessThan(0.4));
    expect(detector.process(both, _size).hits.single.x, greaterThan(0.4));
  });

  test('survives brightness, noise and camera movement up to six pixels', () {
    calibrate(_frame(noiseSeed: 8));
    final hits = <DetectedPoint>[];
    for (var i = 0; i < 11; i++) {
      final result = detector.process(
        _frame(
          dots: i < 5 ? [] : [dark],
          brightness: i.isEven ? 18 : -15,
          dx: (i - 6).toDouble(),
          dy: (4 - i).toDouble(),
          noiseSeed: i,
        ),
        _size,
      );
      expect(result.ready, isTrue);
      hits.addAll(result.hits);
    }
    expect(hits, hasLength(1));
    expect(hits.single.x * _size, closeTo(94.5, 0.5));
    expect(hits.single.y * _size, closeTo(102.5, 0.5));
  });

  test('subpixel motion of printed edges never becomes a hit', () {
    calibrate(_frame());
    for (final dx in [0.2, 0.2, 0.2, -0.4, -0.4, -0.4]) {
      final frame = _frame(dx: dx, dy: dx / 2);
      expect(detector.process(frame, _size).hits, isEmpty);
    }
  });

  test('a single spot crossing a printed line is not counted twice', () {
    calibrate(_frame());
    final crossing = _frame(dots: [(52, 160, 6, 30)]);
    detector.process(crossing, _size);
    detector.process(crossing, _size);
    final point = detector.process(crossing, _size).hits.single;
    expect(point.x * _size, closeTo(52.5, 1));
    expect(point.uncertain, isTrue);
  });

  test(
    'aligned snapshot uses reference coordinates and pads missing edges',
    () {
      final reference = _frame();
      expect(detector.alignedFrame, isNull);
      calibrate(reference);
      final moved = _frame(dx: 6, dy: -4, dots: [dark]);
      expect(detector.process(moved, _size).ready, isTrue);
      final aligned = detector.alignedFrame!;
      expect(aligned[102 * _size + 94], 30);
      expect(aligned.first, reference.first);
      expect(aligned.last, reference.last);
      detector.process(_frame(dx: 24), _size);
      expect(detector.alignedFrame, isNull);
      detector.reset();
      expect(detector.alignedFrame, isNull);
    },
  );

  test('pauses on missing detail, large shifts, flashes and occlusion', () {
    final blank = Uint8List(_size * _size);
    expect(detector.process(blank, _size).unstable, isTrue);
    calibrate(_frame());
    final covered = _frame()..fillRange(0, _size * _size ~/ 8, 70);
    for (final frame in [
      blank,
      _frame(dx: 16),
      _frame(brightness: -55),
      covered,
    ]) {
      final result = detector.process(frame, _size);
      expect(result.ready, isFalse);
      expect(result.unstable, isTrue);
      expect(result.hits, isEmpty);
    }
    expect(detector.process(_frame(), _size).ready, isTrue);
  });

  test('ignores old holes after reset and starts a new baseline on resize', () {
    calibrate(_frame());
    final withHole = _frame(dots: [dark]);
    detector.process(withHole, _size);
    detector.reset();
    calibrate(withHole);
    for (var i = 0; i < 6; i++) {
      expect(detector.process(withHole, _size).hits, isEmpty);
    }
    calibrate(_frame(n: 512, dots: [pale]), 512);
  });

  test(
    'rejects transient or thin changes and flags faint spots for review',
    () {
      calibrate(_frame());
      final transient = _frame(dots: [dark]);
      for (var i = 0; i < 2; i++) {
        expect(detector.process(transient, _size).hits, isEmpty);
      }
      final scratch = _frame()..fillRange(87 * _size + 89, 87 * _size + 105, 0);
      for (var i = 0; i < 4; i++) {
        expect(detector.process(scratch, _size).hits, isEmpty);
      }
      final weak = _frame(dots: [(160, 180, 2, 66)]);
      detector.process(weak, _size);
      detector.process(weak, _size);
      expect(detector.process(weak, _size).hits.single.uncertain, isTrue);
    },
  );

  test('rejects malformed input', () {
    expect(() => detector.process(Uint8List(20), 320), throwsArgumentError);
    expect(() => detector.process(Uint8List(0), 0), throwsArgumentError);
  });
}
