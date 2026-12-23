import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Immutable JPEG snapshot captured from the device camera.
class CapturedFrame {
  const CapturedFrame({
    required this.bytes,
    required this.filename,
  });

  final Uint8List bytes;
  final String filename;
}

/// Thin adapter wrapping `package:camera` so unit tests run with zero hardware.
abstract interface class CameraAdapter {
  Future<List<CameraDescription>> listCameras();
  Future<void> initializeController(CameraDescription description);
  Future<CapturedFrame> takePicture();
  Widget? buildPreview();
  double? get previewAspectRatio;
  Future<void> disposeController();
}

/// Real Android/platform camera implementation backed by `camera_android_camerax`.
///
/// Important safety choices:
/// - `ResolutionPreset.medium` (~480p–720p) gives clear frames for YOLO/depth
///   models while keeping uploads small and fast over Wi-Fi.
/// - `enableAudio: false` prevents conflicts with Day 4 `RECORD_AUDIO` mic STT.
class PlatformCameraAdapter implements CameraAdapter {
  CameraController? _controller;

  @override
  Future<List<CameraDescription>> listCameras() => availableCameras();

  @override
  Future<void> initializeController(CameraDescription description) async {
    await disposeController();
    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await controller.initialize();
      _controller = controller;
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
  }

  @override
  Future<CapturedFrame> takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw StateError('Camera is not initialized.');
    }
    final file = await controller.takePicture();
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } finally {
      if (!kIsWeb && file.path.isNotEmpty) {
        try {
          await File(file.path).delete();
        } catch (_) {
          // Best-effort cleanup so continuous guidance never fills app cache.
        }
      }
    }
    final rawName = file.name.trim();
    final filename = rawName.isEmpty ||
            (!rawName.toLowerCase().endsWith('.jpg') &&
                !rawName.toLowerCase().endsWith('.jpeg') &&
                !rawName.toLowerCase().endsWith('.png') &&
                !rawName.toLowerCase().endsWith('.webp'))
        ? 'frame_${DateTime.now().millisecondsSinceEpoch}.jpg'
        : rawName;
    return CapturedFrame(bytes: bytes, filename: filename);
  }

  @override
  Widget? buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return null;
    }
    return CameraPreview(controller);
  }

  @override
  double? get previewAspectRatio {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return null;
    }
    final ratio = controller.value.aspectRatio;
    return ratio.isFinite && ratio > 0 ? ratio : null;
  }

  @override
  Future<void> disposeController() async {
    final existing = _controller;
    _controller = null;
    if (existing != null) {
      await existing.dispose();
    }
  }
}

/// Manages camera lifecycle, back-lens selection, preview, and safe JPEG capture.
class CameraService {
  CameraService({CameraAdapter? adapter})
      : _adapter = adapter ?? PlatformCameraAdapter();

  final CameraAdapter _adapter;

  bool _isInitialized = false;
  bool _isInitializing = false;
  bool _isCapturing = false;
  int _initToken = 0;
  CameraDescription? _activeCamera;
  String? _lastError;

  bool get isInitialized => _isInitialized;
  bool get isInitializing => _isInitializing;
  bool get isCapturing => _isCapturing;
  CameraDescription? get activeCamera => _activeCamera;
  String? get lastError => _lastError;
  double? get previewAspectRatio =>
      _isInitialized ? _adapter.previewAspectRatio : null;

  /// Picks the rear camera (or first available on emulator) and initializes it.
  Future<bool> initialize() async {
    if (_isInitialized) {
      return true;
    }
    if (_isInitializing) {
      return false;
    }

    final token = ++_initToken;
    _isInitializing = true;
    _lastError = null;
    try {
      final cameras = await _adapter.listCameras();
      if (token != _initToken) {
        return false;
      }
      if (cameras.isEmpty) {
        _lastError =
            'No camera found on this device. Continuing in metadata-only mode.';
        return false;
      }

      final selected = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      await _adapter.initializeController(selected);
      if (token != _initToken) {
        await _adapter.disposeController();
        return false;
      }
      _activeCamera = selected;
      _isInitialized = true;
      _lastError = null;
      return true;
    } on MissingPluginException {
      if (token == _initToken) {
        _lastError =
            'Camera plugin is unavailable on this platform. Continuing in metadata-only mode.';
      }
      return false;
    } on CameraException catch (e) {
      if (token == _initToken) {
        _lastError = e.description?.trim().isNotEmpty == true
            ? 'Camera error: ${e.description}'
            : 'Camera error (${e.code}). Continuing in metadata-only mode.';
      }
      return false;
    } catch (_) {
      if (token == _initToken) {
        _lastError =
            'Could not start the camera. Continuing in metadata-only mode.';
      }
      return false;
    } finally {
      if (token == _initToken) {
        _isInitializing = false;
      }
    }
  }

  /// Captures one JPEG frame safely, blocking overlapping `takePicture()` calls.
  Future<CapturedFrame?> captureFrame() async {
    if (!_isInitialized || _isCapturing) {
      return null;
    }

    _isCapturing = true;
    try {
      final frame = await _adapter.takePicture();
      if (frame.bytes.isEmpty) {
        _lastError = 'Captured camera frame was empty.';
        return null;
      }
      _lastError = null;
      return frame;
    } on CameraException catch (e) {
      _lastError = e.description?.trim().isNotEmpty == true
          ? 'Frame capture failed: ${e.description}'
          : 'Frame capture failed (${e.code}).';
      return null;
    } catch (_) {
      _lastError = 'Could not capture a camera frame.';
      return null;
    } finally {
      _isCapturing = false;
    }
  }

  Widget? buildPreview() {
    if (!_isInitialized) {
      return null;
    }
    return _adapter.buildPreview();
  }

  Future<void> dispose() async {
    _initToken += 1;
    _isInitialized = false;
    _isInitializing = false;
    _isCapturing = false;
    _activeCamera = null;
    try {
      await _adapter.disposeController();
    } catch (_) {
      // Safe no-op during teardown.
    }
  }
}
