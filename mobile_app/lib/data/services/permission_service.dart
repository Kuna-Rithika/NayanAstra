import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Clean runtime permission result independent of platform exceptions.
enum PermissionOutcome {
  granted,
  denied,
  permanentlyDenied,
  unavailable,
}

/// Adapter wrapping `permission_handler` so unit tests never touch channels.
abstract interface class PermissionAdapter {
  Future<PermissionStatus> request(Permission permission);
  Future<bool> openSettings();
}

class PlatformPermissionAdapter implements PermissionAdapter {
  const PlatformPermissionAdapter();

  @override
  Future<PermissionStatus> request(Permission permission) {
    return permission.request();
  }

  @override
  Future<bool> openSettings() => openAppSettings();
}

/// Manages runtime permissions for microphone (Day 4), camera (Day 5), and GPS (Day 6).
class PermissionService {
  const PermissionService({
    this._adapter = const PlatformPermissionAdapter(),
  });

  final PermissionAdapter _adapter;

  Future<PermissionOutcome> requestMicrophone() =>
      _request(Permission.microphone);

  Future<PermissionOutcome> requestCamera() => _request(Permission.camera);

  Future<PermissionOutcome> requestLocation() =>
      _request(Permission.locationWhenInUse);

  Future<bool> openSystemSettings() async {
    try {
      return await _adapter.openSettings();
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<PermissionOutcome> _request(Permission permission) async {
    try {
      final status = await _adapter.request(permission);
      if (status.isGranted || status.isLimited) {
        return PermissionOutcome.granted;
      }
      if (status.isPermanentlyDenied || status.isRestricted) {
        return PermissionOutcome.permanentlyDenied;
      }
      return PermissionOutcome.denied;
    } on MissingPluginException {
      return PermissionOutcome.unavailable;
    } catch (_) {
      return PermissionOutcome.unavailable;
    }
  }
}
