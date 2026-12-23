import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/data/services/camera_service.dart';

class FakeCameraAdapter implements CameraAdapter {
  FakeCameraAdapter({
    List<CameraDescription>? cameras,
    this.throwMissingPlugin = false,
    this.throwCameraException = false,
    Uint8List? frameBytes,
  })  : cameras = cameras ??
            const [
              CameraDescription(
                name: 'front',
                lensDirection: CameraLensDirection.front,
                sensorOrientation: 270,
              ),
              CameraDescription(
                name: 'back',
                lensDirection: CameraLensDirection.back,
                sensorOrientation: 90,
              ),
            ],
        frameBytes = frameBytes ??
            Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

  List<CameraDescription> cameras;
  bool throwMissingPlugin;
  bool throwCameraException;
  Uint8List frameBytes;
  bool initialized = false;
  CameraDescription? initializedCamera;
  int takePictureCalls = 0;
  int disposeCalls = 0;
  Completer<CapturedFrame>? pendingCapture;
  Completer<void>? pendingInit;
  double? aspectRatio = 4 / 3;
  Widget? previewWidget = const ColoredBox(color: Colors.blueGrey);

  @override
  Future<List<CameraDescription>> listCameras() async {
    if (throwMissingPlugin) {
      throw MissingPluginException('No camera plugin');
    }
    return cameras;
  }

  @override
  Future<void> initializeController(CameraDescription description) async {
    if (pendingInit != null) {
      await pendingInit!.future;
    }
    if (throwCameraException) {
      throw CameraException('CameraAccessDenied', 'Camera busy');
    }
    initializedCamera = description;
    initialized = true;
  }

  @override
  Future<CapturedFrame> takePicture() async {
    takePictureCalls += 1;
    if (pendingCapture != null) {
      return pendingCapture!.future;
    }
    if (throwCameraException) {
      throw CameraException('CaptureFailed', 'Shutter error');
    }
    return CapturedFrame(bytes: frameBytes, filename: 'rear_frame.jpg');
  }

  @override
  Widget? buildPreview() => initialized ? previewWidget : null;

  @override
  double? get previewAspectRatio => initialized ? aspectRatio : null;

  @override
  Future<void> disposeController() async {
    initialized = false;
    disposeCalls += 1;
  }
}

void main() {
  group('CameraService', () {
    test('prefers rear camera and initializes cleanly', () async {
      final adapter = FakeCameraAdapter();
      final service = CameraService(adapter: adapter);

      final ok = await service.initialize();
      expect(ok, isTrue);
      expect(service.isInitialized, isTrue);
      expect(adapter.initializedCamera?.lensDirection, CameraLensDirection.back);
      expect(service.buildPreview(), isNotNull);

      await service.dispose();
      expect(service.isInitialized, isFalse);
      expect(adapter.disposeCalls, 1);
    });

    test('falls back to first available camera when no rear lens exists',
        () async {
      final adapter = FakeCameraAdapter(
        cameras: const [
          CameraDescription(
            name: 'front-only',
            lensDirection: CameraLensDirection.front,
            sensorOrientation: 270,
          ),
        ],
      );
      final service = CameraService(adapter: adapter);

      expect(await service.initialize(), isTrue);
      expect(adapter.initializedCamera?.name, 'front-only');
    });

    test('blocks overlapping takePicture calls and rejects empty bytes',
        () async {
      final completer = Completer<CapturedFrame>();
      final adapter = FakeCameraAdapter()..pendingCapture = completer;
      final service = CameraService(adapter: adapter);
      await service.initialize();

      final first = service.captureFrame();
      final second = await service.captureFrame();
      expect(second, isNull);
      expect(adapter.takePictureCalls, 1);

      completer.complete(
        CapturedFrame(bytes: Uint8List(0), filename: 'empty.jpg'),
      );
      final emptyResult = await first;
      expect(emptyResult, isNull);
      expect(service.lastError, contains('empty'));
    });

    test('handles empty camera list, CameraException, and MissingPluginException',
        () async {
      final noCam = CameraService(adapter: FakeCameraAdapter(cameras: const []));
      expect(await noCam.initialize(), isFalse);
      expect(noCam.lastError, contains('No camera found'));

      final missing = CameraService(
        adapter: FakeCameraAdapter(throwMissingPlugin: true),
      );
      expect(await missing.initialize(), isFalse);
      expect(missing.lastError, contains('unavailable'));

      final errCam = CameraService(
        adapter: FakeCameraAdapter(throwCameraException: true),
      );
      expect(await errCam.initialize(), isFalse);
      expect(errCam.lastError, contains('Camera busy'));
    });

    test('dispose during pending initialize never leaves camera initialized',
        () async {
      final initCompleter = Completer<void>();
      final adapter = FakeCameraAdapter()..pendingInit = initCompleter;
      final service = CameraService(adapter: adapter);

      final initFuture = service.initialize();
      await Future<void>.delayed(Duration.zero);
      await service.dispose();
      initCompleter.complete();

      expect(await initFuture, isFalse);
      expect(service.isInitialized, isFalse);
      expect(service.previewAspectRatio, isNull);
      expect(adapter.disposeCalls, greaterThanOrEqualTo(2));
    });
  });
}
