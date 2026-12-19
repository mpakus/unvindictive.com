import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'vision.dart';

/// A square relative to the center square of the upright, uncropped feed.
class Crop {
  const Crop(this.left, this.top, this.width);
  final double left, top, width;
  static const full = Crop(0, 0, 1);
  static const initial = Crop(.1, .1, .8);

  factory Crop.centered(double x, double y, double size) {
    final s = size.clamp(.12, 1.0);
    return Crop((x - s / 2).clamp(0, 1 - s), (y - s / 2).clamp(0, 1 - s), s);
  }
}

/// Plane 0 of YUV420. Keep padding out of the visible pixels.
class Luma {
  Luma(
    this.data,
    this.width,
    this.height,
    this.stride,
    this.step,
    this.rotation,
  );
  final Uint8List data;
  final int width, height, stride, step, rotation;
  int get side => math.min(width, height);

  Uint8List crop(Crop box, int size) {
    final result = Uint8List(size * size);
    final xs = Int32List(size);
    final ys = Int32List(size);
    final x0 = (width - side) ~/ 2;
    final y0 = (height - side) ~/ 2;
    for (int i = 0; i < size; i++) {
      final pos = (i + .5) * box.width / size;
      final x = ((box.left + pos) * side).floor().clamp(0, side - 1);
      final y = ((box.top + pos) * side).floor().clamp(0, side - 1);
      switch (rotation) {
        case 90:
          xs[i] = (side - 1 - x) * stride;
          ys[i] = y * step;
        case 180:
          xs[i] = (side - 1 - x) * step;
          ys[i] = (side - 1 - y) * stride;
        case 270:
          xs[i] = x * stride;
          ys[i] = (side - 1 - y) * step;
        default:
          xs[i] = x * step;
          ys[i] = y * stride;
      }
    }
    for (int y = 0; y < size; y++) {
      final row = y0 * stride + x0 * step + ys[y];
      for (int x = 0; x < size; x++) {
        result[y * size + x] = data[row + xs[x]];
      }
    }
    return result;
  }
}

class ProcessedFrame {
  ProcessedFrame(this.gray, this.size, this.detection);
  final Uint8List gray;
  final int size;
  final Detection? detection;
}

Uint8List encodeFrame(ProcessedFrame f) => img.encodeJpg(
  img.Image.fromBytes(
    width: f.size,
    height: f.size,
    numChannels: 1,
    bytes: f.gray.buffer,
    bytesOffset: f.gray.offsetInBytes,
  ),
  quality: 95,
);

/// Fit a high-contrast printed design on a light background. The user sees
/// the guide and can always refine it before starting a series.
Crop? findPrint(Uint8List gray, int size) {
  final bins = List.filled(256, 0);
  for (final v in gray) {
    bins[v]++;
  }
  int quantile(double part) {
    int n = 0;
    for (int i = 0; i < 256; i++) {
      n += bins[i];
      if (n >= part * gray.length) return i;
    }
    return 255;
  }

  final lo = quantile(.02), hi = quantile(.8);
  if (hi - lo < 40) return null;
  final mid = (hi + lo) ~/ 2;
  final xs = Int32List(size), ys = Int32List(size);
  // Scan the light region around the target, ignoring dark outer margins.
  int edge(int start, int delta) {
    int count = 0;
    for (int i = start; i >= 0 && i < size; i += delta) {
      if (gray[(size ~/ 2) * size + i] >= mid) {
        count++;
      } else {
        count = 0;
      }
      if (count >= size * .025) return i;
    }
    return start;
  }

  final l = edge(0, 1), r = edge(size - 1, -1);
  if (r - l < size * .12) return null;
  for (int y = 0; y < size; y++) {
    for (int x = l; x <= r; x++) {
      if (gray[y * size + x] < mid) {
        xs[x]++;
        ys[y]++;
      }
    }
  }
  final cut = (size * .014).ceil();
  final left = xs.indexWhere((v) => v >= cut && v < size * .94);
  final right = xs.lastIndexWhere((v) => v >= cut && v < size * .94);
  final top = ys.indexWhere((v) => v >= cut && v < (r - l) * .96);
  final bottom = ys.lastIndexWhere((v) => v >= cut && v < (r - l) * .96);
  final width = right - left + 1, height = bottom - top + 1;
  if (left < 0 ||
      top < 0 ||
      width < size * .12 ||
      height < size * .12 ||
      width / height < .78 ||
      width / height > 1.28) {
    return null;
  }
  return Crop.centered(
    (left + right + 1) / (2 * size),
    (top + bottom + 1) / (2 * size),
    math.max(width, height) / size,
  );
}

typedef _Request = ({
  SendPort reply,
  Luma plane,
  Crop crop,
  bool active,
  int generation,
});

void _analyze(SendPort host) {
  final port = ReceivePort();
  host.send(port.sendPort);
  final detector = HitDetector();
  var current = -1;
  port.listen((message) {
    final m = message as _Request;
    try {
      if (m.generation != current) {
        detector.reset();
        current = m.generation;
      }
      final n = m.active ? 448 : 576;
      final gray = m.plane.crop(m.crop, n);
      final d = m.active ? detector.process(gray, n) : null;
      final aligned = d?.ready == true ? detector.alignedFrame : null;
      m.reply.send(
        ProcessedFrame(
          aligned == null ? gray : Uint8List.fromList(aligned),
          n,
          d,
        ),
      );
    } catch (e) {
      m.reply.send(e.toString());
    }
  });
}

/// Only one frame may be in flight. A persistent worker keeps the reference
/// image across frames without running the detector on Flutter's UI isolate.
class FrameWorker {
  Isolate? _worker;
  SendPort? _port;
  Future<void> start() async {
    final channel = ReceivePort();
    _worker = await Isolate.spawn(_analyze, channel.sendPort);
    _port = await channel.first as SendPort;
    channel.close();
  }

  Future<ProcessedFrame> process(
    Luma input,
    Crop crop,
    bool active,
    int generation,
  ) async {
    final response = ReceivePort();
    try {
      _port!.send((
        reply: response.sendPort,
        plane: input,
        crop: crop,
        active: active,
        generation: generation,
      ));
      final value = await response.first.timeout(const Duration(seconds: 4));
      if (value is ProcessedFrame) return value;
      throw StateError(value.toString());
    } finally {
      response.close();
    }
  }

  void close() {
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    _port = null;
  }
}
