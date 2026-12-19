// Run with "dart run tool/check_sheets.dart" from project root. Requires Poppler.
// This exercises the rendered templates. It cannot predict optical resolution.
import 'dart:io';
import 'dart:typed_data';

import 'package:unvindictive/frames.dart';
import 'package:unvindictive/vision.dart';

Future<void> main() async {
  final tmp = await Directory.systemTemp.createTemp('unvindictive-sheets-');
  try {
    final prefix = '${tmp.path}/sheet';
    // At 3 px/mm, A4 is 630x891. Center a 576 px square on the layout.
    final render = await Process.run('pdftoppm', [
      '-gray',
      '-r',
      '76.2',
      '-x',
      '27',
      '-y',
      '157',
      '-W',
      '576',
      '-H',
      '576',
      'output/pdf/training-sheets.pdf',
      prefix,
    ]);
    if (render.exitCode != 0) throw StateError(render.stderr.toString());
    int total = 0;
    for (var sheet = 1; sheet <= 3; sheet++) {
      final bytes = await File('$prefix-$sheet.pgm').readAsBytes();
      const n = 576;
      final input = Uint8List.sublistView(bytes, bytes.length - n * n);
      final crop = findPrint(input, n);
      if (crop == null ||
          (crop.width * n - 510).abs() > 6 ||
          (crop.left * n - 33).abs() > 4 ||
          (crop.top * n - 33.5).abs() > 4) {
        throw StateError('Sheet $sheet: check framing');
      }
      final gray = Luma(input, n, n, n, 1, 0).crop(crop, 448);
      final detector = HitDetector();
      for (int j = 0; j < 5; j++) {
        if (detector.process(gray, 448).hits.isNotEmpty) {
          throw StateError('False hit during calibration');
        }
      }
      for (final (x, y) in [(132, 115), (353, 269), (245, 234)]) {
        // A 12 px dot on a 448 px image corresponds to about 4.5 mm here.
        // Sample the center only. A white printed stroke in a black region
        // can lead to a mostly invisible black dot, a deliberate stress case.
        final ink = gray[y * 448 + x] > 128 ? 0 : 255;
        for (int dy = -6; dy <= 6; dy++) {
          for (int dx = -6; dx <= 6; dx++) {
            if (dx * dx + dy * dy < 36) gray[(y + dy) * 448 + x + dx] = ink;
          }
        }
        final hits = <DetectedPoint>[];
        for (int j = 0; j < 5; j++) {
          hits.addAll(detector.process(gray, 448).hits);
        }
        if (hits.length > 1 ||
            hits.any(
              (h) => (h.x * 448 - x).abs() > 4 || (h.y * 448 - y).abs() > 4,
            )) {
          throw StateError(
            'Unexpected location or duplicate on sheet $sheet at $x,$y',
          );
        }
        if (hits.isNotEmpty) total++;
        final result = hits.isEmpty
            ? 'missed'
            : hits.single.uncertain
            ? 'review'
            : 'accepted';
        stdout.writeln('Sheet $sheet · ($x, $y) · $result');
      }
    }
    stdout.writeln(
      'Located $total/9 synthetic changes, including review candidates.',
    );
    if (total < 8) exitCode = 1;
  } finally {
    await tmp.delete(recursive: true);
  }
}
