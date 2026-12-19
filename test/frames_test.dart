import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unvindictive/frames.dart';

void main() {
  test(
    'Y plane crop accounts for padding, center offset, pixel stride and rotation',
    () {
      final data = Uint8List.fromList([
        0,
        9,
        1,
        9,
        2,
        9,
        0,
        9,
        8,
        8,
        0,
        9,
        3,
        9,
        4,
        9,
        0,
        9,
        8,
        8,
      ]);
      for (final (rot, values) in [
        (0, [1, 2, 3, 4]),
        (90, [3, 1, 4, 2]),
        (180, [4, 3, 2, 1]),
        (270, [2, 4, 1, 3]),
      ]) {
        expect(Luma(data, 4, 2, 10, 2, rot).crop(Crop.full, 2), values);
      }
      expect(Luma(data, 4, 2, 10, 2, 0).crop(const Crop(.5, 0, .5), 1), [2]);
    },
  );
  test(
    'Automatic framing finds high contrast rings and rejects flat frames',
    () {
      final data = Uint8List(400 * 400)..fillRange(0, 400 * 400, 212);
      expect(findPrint(data, 400), isNull);
      for (var y = 0; y < 400; y++) {
        for (var x = 0; x < 400; x++) {
          final r = math.sqrt(math.pow(220 - x, 2) + math.pow(188 - y, 2));
          if (r <= 60 || (r <= 120 && ((120 - r) % 12) < 1.5)) {
            data[y * 400 + x] = 30;
          }
        }
      }
      final roi = findPrint(data, 400)!;
      expect(roi.width, closeTo(.6, .025));
      expect(roi.left, closeTo(.25, .025));
      expect(roi.top, closeTo(.17, .025));
    },
  );
  test(
    'Real worker processes padded luma, finds one change, saves JPEG and resets',
    () async {
      final worker = FrameWorker();
      await worker.start();
      addTearDown(worker.close);
      final buffer = Uint8List(480 * 448)..fillRange(0, 480 * 448, 225);
      for (int y = 0; y < 448; y++) {
        for (int x = 0; x < 448; x++) {
          final r = math.sqrt(math.pow(224 - x, 2) + math.pow(224 - y, 2));
          if (r < 93 || r % 40 < 2) buffer[y * 480 + x] = 22;
        }
      }
      final plane = Luma(buffer, 448, 448, 480, 1, 0);
      for (var i = 0; i < 4; i++) {
        final f = await worker.process(plane, Crop.full, true, 1);
        expect(f.detection!.hits, isEmpty);
      }
      for (int y = 220; y < 228; y++) {
        buffer.fillRange(y * 480 + 364, y * 480 + 372, 20);
      }
      int count = 0;
      for (var i = 0; i < 6; i++) {
        final f = await worker.process(plane, Crop.full, true, 1);
        count += f.detection!.hits.length;
        if (f.detection!.hits.isNotEmpty) {
          final decoded = img.decodeJpg(encodeFrame(f))!;
          expect(decoded.width, 448);
          expect(decoded.getPixel(368, 224).r, lessThan(60));
          expect(f.detection!.hits.first.x, closeTo(368 / 448, .01));
        }
      }
      expect(count, 1);
      for (var i = 0; i < 5; i++) {
        final f = await worker.process(plane, Crop.full, true, 2);
        expect(f.detection!.hits, isEmpty);
      }
    },
  );
}
