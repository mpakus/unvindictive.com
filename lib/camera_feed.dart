import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'frames.dart';

Future<ui.Image> _preview(ProcessedFrame frame) {
  final pixels = Uint32List(frame.gray.length);
  for (int i = 0; i < pixels.length; i++) {
    pixels[i] = 0xff000000 | (frame.gray[i] * 0x010101);
  }
  final result = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels.buffer.asUint8List(),
    frame.size,
    frame.size,
    ui.PixelFormat.rgba8888,
    result.complete,
  );
  return result.future;
}

class CameraFeed extends ChangeNotifier {
  CameraFeed(this.onHits);
  final Future<void> Function(ProcessedFrame) onHits;
  final FrameWorker _worker = FrameWorker();
  CameraController? _controller;
  final _timer = Stopwatch()..start();
  Timer? _watch;
  int _generation = 0, _last = -1000;
  bool _closed = false, _busy = false, _workerStarted = false;
  List<CameraDescription> lenses = [];
  int lens = 0;
  double zoom = 1, minZoom = 1, maxZoom = 1;
  bool starting = false, live = false, paused = false;
  String? error;
  int originalSize = 0;
  Crop crop = Crop.initial;
  ProcessedFrame? frame;
  ui.Image? image;
  Future<void> _pending = Future.value();
  bool get ready => frame?.detection?.ready ?? false;
  bool get unstable => frame?.detection?.unstable ?? false;
  bool get available => !starting && image != null && error == null;
  String get lensName => lenses.isEmpty
      ? 'Camera'
      : switch (lenses[lens].lensType) {
          CameraLensType.telephoto => 'Telephoto',
          CameraLensType.wide => 'Wide',
          CameraLensType.ultraWide => 'Ultra wide',
          _ => 'Camera ${lens + 1}',
        };

  void _update() {
    if (!_closed) notifyListeners();
  }

  void _clear() {
    _generation++;
    frame = null;
    image?.dispose();
    image = null;
  }

  Future<void> _release() async {
    final c = _controller;
    _controller = null;
    _watch?.cancel();
    if (c != null) {
      try {
        if (c.value.isStreamingImages) await c.stopImageStream();
      } catch (_) {}
      try {
        await c.dispose();
      } catch (_) {}
      try {
        await WakelockPlus.disable();
      } catch (_) {}
    }
  }

  void open({bool next = false}) {
    if (starting || _closed) return;
    _clear();
    starting = true;
    error = null;
    paused = false;
    live = false;
    crop = Crop.initial;
    final gen = _generation;
    _update();
    _pending = _pending.then((_) async {
      try {
        await _release();
        if (_closed || gen != _generation) return;
        if (lenses.isEmpty) {
          lenses = (await availableCameras().timeout(
            const Duration(seconds: 10),
          )).where((l) => l.lensDirection == CameraLensDirection.back).toList();
          final wide = lenses.indexWhere(
            (l) => l.lensType == CameraLensType.wide,
          );
          lens = math.max(0, wide);
        }
        if (lenses.isEmpty) {
          error = 'The rear camera is unavailable. Try demo mode instead.';
          return;
        }
        if (next) lens = (lens + 1) % lenses.length;
        if (!_workerStarted) {
          await _worker.start();
          _workerStarted = true;
        }
        for (final quality in [
          ResolutionPreset.veryHigh,
          ResolutionPreset.high,
        ]) {
          if (_closed || gen != _generation) return;
          final c = CameraController(
            lenses[lens],
            quality,
            enableAudio: false,
            imageFormatGroup: ImageFormatGroup.yuv420,
          );
          _controller = c;
          try {
            await c.initialize();
            if (_closed || gen != _generation) return;
            await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
            minZoom = await c.getMinZoomLevel();
            maxZoom = math.min(30, await c.getMaxZoomLevel());
            zoom = 1.0.clamp(minZoom, maxZoom);
            await c.setZoomLevel(zoom);
            try {
              await c.setFlashMode(FlashMode.off);
            } catch (_) {}
            try {
              await c.setFocusMode(FocusMode.auto);
            } catch (_) {}
            await c.startImageStream((img) {
              if (_controller == c) _receive(img);
            });
            _last = _timer.elapsedMilliseconds - 500;
            _watch = Timer.periodic(const Duration(seconds: 2), (_) {
              if (!_closed &&
                  !paused &&
                  !starting &&
                  _timer.elapsedMilliseconds - _last > 4500) {
                error =
                    'The camera stopped sending frames. Reopen it to continue.';
                _update();
              }
            });
            try {
              await WakelockPlus.enable();
            } catch (_) {}
            break;
          } on CameraException catch (e) {
            await _release();
            if (e.code.contains('Access') || quality == ResolutionPreset.high) {
              rethrow;
            }
          }
        }
      } catch (e) {
        error = e is CameraException && e.code.contains('Access')
            ? 'Allow camera access in your phone settings.'
            : 'Could not start the camera. Close any other apps using it and try again.';
        debugPrint('Camera start: $e');
        await _release();
      } finally {
        if (gen == _generation) {
          starting = false;
          _update();
        }
      }
    });
  }

  Future<void> _receive(CameraImage img) async {
    if (_busy ||
        paused ||
        _closed ||
        starting ||
        error != null ||
        _timer.elapsedMilliseconds - _last < (live ? 125 : 90)) {
      return;
    }
    _last = _timer.elapsedMilliseconds;
    _busy = true;
    final gen = _generation;
    try {
      if (img.format.group != ImageFormatGroup.yuv420 &&
          img.format.group != ImageFormatGroup.nv21) {
        error = 'This camera does not support the required image format.';
        _update();
        return;
      }
      final plane = img.planes.first;
      final input = Luma(
        plane.bytes,
        img.width,
        img.height,
        plane.bytesPerRow,
        plane.bytesPerPixel ?? 1,
        Platform.isIOS ? 0 : lenses[lens].sensorOrientation,
      );
      final next = await _worker.process(
        input,
        live ? crop : Crop.full,
        live,
        gen,
      );
      if (_closed || gen != _generation || paused) return;
      final visual = await _preview(next);
      if (_closed || gen != _generation || paused) {
        visual.dispose();
        return;
      }
      originalSize = input.side;
      image?.dispose();
      image = visual;
      frame = next;
      _update();
      if (next.detection?.hits.isNotEmpty ?? false) await onHits(next);
    } catch (e) {
      if (!_closed && gen == _generation) {
        error = 'Could not process the frame. Reopen the camera.';
        debugPrint('Image stream: $e');
        _update();
      }
    } finally {
      _busy = false;
    }
  }

  void start() {
    _clear();
    live = true;
    paused = false;
    _last = _timer.elapsedMilliseconds;
    _update();
  }

  void pause() {
    if (!live) return;
    paused = true;
    _update();
  }

  void resume() {
    if (!live) return;
    paused = false;
    _last = _timer.elapsedMilliseconds;
    _update();
  }

  void align() {
    _clear();
    live = false;
    paused = false;
    _last = _timer.elapsedMilliseconds;
    _update();
  }

  void adjust(Crop value) {
    if (!live) {
      crop = value;
      _update();
    }
  }

  double? _desired;
  bool _zooming = false;
  Future<void> setZoom(double value) async {
    if (live || starting || _closed) return;
    _desired = zoom = value.clamp(minZoom, maxZoom);
    _update();
    if (_zooming) return;
    _zooming = true;
    try {
      while (_desired != null && !_closed && !live) {
        final v = _desired!;
        _desired = null;
        await _controller?.setZoomLevel(v);
      }
    } catch (e) {
      debugPrint('Zoom: $e');
    } finally {
      _zooming = false;
    }
  }

  Future<void> focus() async {
    final c = _controller;
    if (live || c == null || !c.value.isInitialized) return;
    final preview = c.value.previewSize!;
    final aspect =
        math.min(preview.width, preview.height) /
        math.max(preview.width, preview.height);
    final p = Offset(
      crop.left + crop.width / 2,
      .5 + (crop.top + crop.width / 2 - .5) * aspect,
    );
    try {
      await c.setFocusMode(FocusMode.auto);
    } catch (_) {}
    if (c.value.focusPointSupported) {
      try {
        await c.setFocusPoint(p);
      } catch (_) {}
    }
    if (c.value.exposurePointSupported) {
      try {
        await c.setExposurePoint(p);
      } catch (_) {}
    }
  }

  void stop() {
    _clear();
    _watch?.cancel();
    starting = false;
    live = false;
    paused = false;
    error = null;
    _desired = null;
    _pending = _pending.then((_) => _release());
    _update();
  }

  @override
  void dispose() {
    _closed = true;
    stop();
    _pending.whenComplete(_worker.close);
    super.dispose();
  }
}
