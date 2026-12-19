import 'dart:math' as math;
import 'dart:typed_data';

/// Coordinates are relative to the original, upright square used for scoring.
class DetectedPoint {
  const DetectedPoint(this.x, this.y, {required this.uncertain});

  final double x;
  final double y;
  final bool uncertain;
}

class Detection {
  const Detection({
    required this.ready,
    this.unstable = false,
    this.hits = const [],
  });

  final bool ready;
  final bool unstable;
  final List<DetectedPoint> hits;
}

/// Finds compact changes to a stationary printed target. One instance per
/// series, called in chronological order from a worker isolate. Call [reset]
/// whenever the lens, crop, or physical target changes.
class HitDetector {
  static const _baselineFrames = 3;
  static const _confirmationFrames = 3;
  static const _maxShift = 6;
  static const _minDelta = 22;

  int _size = 0;
  int _frames = 0;
  int _brightness = 0;
  late Uint8List _reference;
  late Uint8List _aligned;
  Uint8List? _lastFrame;
  late Uint8List _mask;
  late Int32List _queue;
  List<int> _anchors = [];
  List<_Spot> _pending = [];
  final List<_Spot> _accepted = [];

  /// The most recent aligned, exposure-corrected image when ready. This
  /// buffer is recycled on the next [process] call, so copy it to keep it.
  Uint8List? get alignedFrame => _lastFrame;

  void reset() {
    _lastFrame = null;
    _frames = 0;
    _pending.clear();
    _accepted.clear();
  }

  Detection _unstable() {
    if (_frames < _baselineFrames) reset();
    _pending.clear();
    return const Detection(ready: false, unstable: true);
  }

  /// [gray] contains one unsigned luma byte per pixel, with no row padding.
  /// The caller may reuse the input immediately after this call.
  Detection process(Uint8List gray, int size) {
    _lastFrame = null;
    if (size < 32 || gray.length != size * size) {
      throw ArgumentError('Expected a tightly packed square of at least 32px');
    }
    if (_size != size) {
      reset();
      _size = size;
      _reference = Uint8List(gray.length);
      _aligned = Uint8List(gray.length);
      _mask = Uint8List(gray.length);
      _queue = Int32List(gray.length);
    }

    // Sample printed edges for image registration. A blank, badly defocused
    // or covered target must not quietly become our reference image.
    final edges = <int>[];
    var sum = 0;
    var squares = 0;
    var samples = 0;
    const margin = _maxShift + 2;
    for (var y = margin; y < size - margin; y += 3) {
      for (var x = margin; x < size - margin; x += 3) {
        final i = y * size + x;
        final value = gray[i];
        sum += value;
        squares += value * value;
        samples++;
        if ((gray[i - 1] - gray[i + 1]).abs() +
                (gray[i - size] - gray[i + size]).abs() >
            32) {
          edges.add(i);
        }
      }
    }
    final mean = sum / samples;
    if (squares / samples - mean * mean < 49 ||
        edges.length < math.max(8, samples ~/ 500)) {
      return _unstable();
    }
    if (_frames == 0) {
      _anchors = edges.length <= 768
          ? edges
          : List.generate(768, (i) => edges[i * edges.length ~/ 768]);
      _brightness = mean.round();
      _reference.setAll(0, gray);
      _frames++;
      return const Detection(ready: false);
    }
    final offset = _brightness - mean.round();
    if (offset.abs() > 30) return _unstable();
    final shift = _register(gray, offset);
    if (shift == null) return _unstable();
    final (dx, dy) = shift;
    final startX = math.max(1, -dx);
    final endX = size - math.max(1, dx);
    final startY = math.max(1, -dy);
    final endY = size - math.max(1, dy);
    final delta = dy * size + dx;
    var changed = 0;
    // Preserve the strip lost to translation from the reference image.
    _aligned.setAll(0, _reference);
    _mask.fillRange(0, gray.length, 0);
    for (var y = startY; y < endY; y++) {
      final end = y * size + endX;
      for (var i = y * size + startX; i < end; i++) {
        final v = (gray[i + delta] + offset).clamp(0, 255);
        _aligned[i] = v;
        final diff = (_reference[i] - v).abs();
        if (diff < _minDelta) continue;
        // A subpixel movement of a printed edge gives high residuals.
        // Require a stronger change at just these pixels.
        final edge = math.max(
          (_reference[i + 1] - _reference[i - 1]).abs(),
          (_reference[i + size] - _reference[i - size]).abs(),
        );
        if (diff >= _minDelta + (edge >> 2)) {
          _mask[i] = 1;
          _queue[changed++] = i;
        }
      }
    }
    if (changed > gray.length ~/ 40) return _unstable();

    final spots = changed >= 4 ? _components(changed) : <_Spot>[];
    if (_frames < _baselineFrames) {
      if (spots.isNotEmpty) return _unstable();
      _frames++;
      if (_frames == _baselineFrames) _lastFrame = _aligned;
      return Detection(ready: _frames == _baselineFrames);
    }
    if (spots.length > 12) return _unstable();
    final hits = <DetectedPoint>[];
    final next = <_Spot>[];
    for (final spot in spots) {
      if (_accepted.any(spot.near)) continue;
      final match = _pending.indexWhere(
        (p) => spot.near(p) && p.bright == spot.bright,
      );
      if (match >= 0) {
        final previous = _pending.removeAt(match);
        spot.count = previous.count + 1;
        spot.uncertain |= previous.uncertain;
      }
      if (spot.count < _confirmationFrames) {
        next.add(spot);
        continue;
      }
      hits.add(
        DetectedPoint(
          (spot.x + 0.5) / size,
          (spot.y + 0.5) / size,
          uncertain: spot.uncertain,
        ),
      );
      _accepted.add(spot);
      // Update only the accepted patch. A second, still unconfirmed change
      // elsewhere must survive into the next frame.
      for (var y = spot.top; y <= spot.bottom; y++) {
        final start = y * size + spot.left;
        final end = y * size + spot.right + 1;
        _reference.setRange(start, end, _aligned, start);
      }
    }
    _pending = next;
    _lastFrame = _aligned;
    return Detection(ready: true, hits: hits);
  }

  // Match a sparse set of printed edges to compensate small camera shifts.
  // Clip outlier costs so a few new holes cannot pull the whole target.
  (int, int)? _register(Uint8List gray, int offset) {
    var best = 26 * _anchors.length;
    (int, int)? shift;
    for (var dy = -_maxShift; dy <= _maxShift; dy++) {
      for (var dx = -_maxShift; dx <= _maxShift; dx++) {
        final delta = dy * _size + dx;
        var cost = (dx.abs() + dy.abs()) * _anchors.length ~/ 4;
        for (final i in _anchors) {
          cost += math.min(
            80,
            (gray[i + delta] + offset - _reference[i]).abs(),
          );
          if (cost >= best) break;
        }
        if (cost < best) {
          shift = (dx, dy);
          best = cost;
          if (best == 0) return shift;
        }
      }
    }
    return shift;
  }

  // A hole crossing a narrow printed line of similar color can leave two
  // distinct lobes. Join them only if the new image is continuous across
  // the gap, and flag the result for review.
  void _bridge(int i, int stride, int available) {
    if (_mask[i + stride] != 0) return;
    final limit = math.min(available, 1 + (_size ~/ 75).clamp(2, 6));
    for (var n = 1; n <= limit; n++) {
      final j = i + n * stride;
      if ((_aligned[i] - _aligned[j]).abs() > 22) break;
      if (_mask[j] == 0) continue;
      if (_mask[j] == 1 &&
          (_aligned[i] > _reference[i]) == (_aligned[j] > _reference[j])) {
        for (var k = i + stride; k < j; k += stride) {
          _mask[k] = 2;
        }
      }
      break;
    }
  }

  // Flood fill 8-connected changes. The one-pixel zero border means that all
  // neighbours of a marked pixel are valid indices, even on a shifted frame.
  List<_Spot> _components(int changed) {
    final spots = <_Spot>[];
    final size = _size;
    final maxDiameter = math.max(8, size ~/ 10);
    for (var n = 0; n < changed; n++) {
      final i = _queue[n];
      _bridge(i, 1, size - 2 - (i % size));
      _bridge(i, size, size - 2 - (i ~/ size));
    }
    for (var seed = size; seed < _mask.length - size; seed++) {
      if (_mask[seed] == 0) continue;
      _queue[0] = seed;
      _mask[seed] = 0;
      var count = 1;
      var crossesLine = false;
      var novel = 0;
      var left = size, right = 0, top = size, bottom = 0;
      var signedWeight = 0, weight = 0, sumX = 0, sumY = 0;
      for (var n = 0; n < count; n++) {
        final i = _queue[n];
        final x = i % size;
        final y = i ~/ size;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
        final diff = _aligned[i] - _reference[i];
        signedWeight += diff;
        weight += diff.abs();
        sumX += diff.abs() * x;
        sumY += diff.abs() * y;
        // Small fractional movements can leave compact residuals along a
        // printed curve. A true change has pixels outside the *entire*
        // previous 3x3 brightness range near the same position.
        var low = 255, high = 0;
        for (var row = i - size; row <= i + size; row += size) {
          for (var j = row - 1; j <= row + 1; j++) {
            low = math.min(low, _reference[j]);
            high = math.max(high, _reference[j]);
            if (_mask[j] == 0) continue;
            if (_mask[j] == 2) crossesLine = true;
            _mask[j] = 0;
            _queue[count++] = j;
          }
        }
        if (_aligned[i] < low - 14 || _aligned[i] > high + 14) novel++;
      }
      final width = right - left + 1, height = bottom - top + 1;
      final diameter = math.max(width, height);
      final fill = count / (width * height);
      if (count < 4 ||
          novel * 8 < count ||
          diameter > maxDiameter ||
          diameter > math.min(width, height) * 2.25 ||
          fill < 0.36 ||
          signedWeight.abs() < weight * 0.55) {
        continue;
      }
      spots.add(
        _Spot(
          sumX / weight,
          sumY / weight,
          left,
          right,
          top,
          bottom,
          bright: signedWeight > 0,
          uncertain:
              crossesLine || count < 8 || weight < 44 * count || fill < 0.5,
        ),
      );
    }
    return spots;
  }
}

class _Spot {
  _Spot(
    this.x,
    this.y,
    this.left,
    this.right,
    this.top,
    this.bottom, {
    required this.bright,
    required this.uncertain,
  });
  final double x, y;
  final int left, right, top, bottom;
  final bool bright;
  bool uncertain;
  int count = 1;

  bool near(_Spot other) {
    final radius = math.max(2.5, math.max(right - left, bottom - top) * 0.55);
    final dx = other.x - x, dy = other.y - y;
    return dx * dx + dy * dy <= radius * radius;
  }
}
