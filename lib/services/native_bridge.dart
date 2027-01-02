import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/journal_models.dart';

class DuvansiNativeBridge {
  DuvansiNativeBridge._();

  static const MethodChannel _deviceChannel = MethodChannel('com.duvansi.app/device');
  static const MethodChannel _vaultChannel = MethodChannel('com.duvansi.app/vault');
  static const MethodChannel _cameraChannel = MethodChannel('com.duvansi.app/camera');
  static const MethodChannel _notifChannel = MethodChannel('com.duvansi.app/notifications');
  static const MethodChannel _permChannel = MethodChannel('com.duvansi.app/permissions');
  static const MethodChannel _locationChannel = MethodChannel('com.duvansi.app/location');

  /// Silently selects tuned hardware parameters without displaying model clutter.
  static Future<DeviceProfile> detectDeviceProfile() async {
    if (kIsWeb) return DeviceProfile.genericFallback;
    try {
      final info = await _deviceChannel.invokeMapMethod<String, dynamic>('getDeviceInfo');
      if (info == null) return DeviceProfile.genericFallback;
      final model = (info['model'] ?? '').toString().toUpperCase();
      final brand = (info['brand'] ?? '').toString().toLowerCase();
      if (model.contains('V2405A') ||
          model.contains('V2405DA') ||
          model.contains('V2413') ||
          (brand.contains('vivo') && model.contains('X200') && model.contains('PRO'))) {
        return DeviceProfile.vivoX200Pro;
      }
      if (model.contains('IPHONE15,3') || model.contains('14 PRO MAX')) {
        return DeviceProfile.iphone14ProMax;
      }
      return DeviceProfile.genericFallback;
    } catch (_) {
      return DeviceProfile.genericFallback;
    }
  }

  /// Checks whether iOS `Info.plist` contains `GIDClientID` and its reversed URL scheme.
  /// Prevents `GIDSignIn` from throwing an uncaught native crash when unconfigured.
  static Future<({String clientId, bool hasUrlScheme})> getIosGoogleSignInConfig() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return (clientId: '', hasUrlScheme: false);
    }
    try {
      final res = await _deviceChannel.invokeMapMethod<String, dynamic>('getGoogleSignInConfig');
      final id = (res?['clientId'] ?? '').toString().trim();
      final scheme = res?['hasUrlScheme'] == true;
      return (clientId: id, hasUrlScheme: scheme);
    } catch (_) {
      return (clientId: '', hasUrlScheme: false);
    }
  }

  // === Permissions ===
  static Future<Map<String, bool>> getPermissionStatus() async {
    if (kIsWeb) {
      return {'camera': true, 'location': true, 'notifications': true};
    }
    try {
      final res = await _permChannel.invokeMapMethod<String, bool>('getStatus');
      return res ?? {'camera': false, 'location': false, 'notifications': false};
    } catch (_) {
      return {'camera': false, 'location': false, 'notifications': false};
    }
  }

  static Future<Map<String, bool>> requestAllPermissions() async {
    if (kIsWeb) {
      return {'camera': true, 'location': true, 'notifications': true};
    }
    try {
      final res = await _permChannel.invokeMapMethod<String, bool>('requestAll');
      return res ?? {'camera': false, 'location': false, 'notifications': false};
    } catch (_) {
      return {'camera': false, 'location': false, 'notifications': false};
    }
  }

  static Future<Map<String, bool>> requestSinglePermission(String key) async {
    if (kIsWeb) return {'camera': true, 'location': true, 'notifications': true};
    try {
      final res = await _permChannel.invokeMapMethod<String, bool>(
        'requestSingle',
        {'key': key},
      );
      return res ?? {'camera': false, 'location': false, 'notifications': false};
    } catch (_) {
      return {'camera': false, 'location': false, 'notifications': false};
    }
  }

  static Future<void> openAppSettings() async {
    if (kIsWeb) return;
    try {
      await _permChannel.invokeMethod<bool>('openAppSettings');
    } catch (_) {}
  }

  // === Location ===
  static Future<Map<String, dynamic>?> getCurrentLocation() async {
    if (kIsWeb) return null;
    try {
      return await _locationChannel.invokeMapMethod<String, dynamic>('getCurrentLocation');
    } catch (_) {
      return null;
    }
  }

  // === Vault ===
  static Future<String?> loadVaultJson() async {
    if (kIsWeb) return null;
    try {
      return await _vaultChannel.invokeMethod<String>('readState');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickAvatar() async {
    if (kIsWeb) return null;
    try {
      return await _vaultChannel.invokeMethod<String>('pickAvatar');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> saveVaultJson(String payload) async {
    if (kIsWeb) return false;
    try {
      return (await _vaultChannel.invokeMethod<bool>('writeState', {'json': payload})) ?? false;
    } catch (_) {
      return false;
    }
  }

  // === Real CameraX Controls & Capture ===
  static Future<void> setZoom(double ratio) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setZoom', {'zoomRatio': ratio});
    } catch (_) {}
  }

  static Future<void> setEv(double ev) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setEv', {'evBias': ev});
    } catch (_) {}
  }

  static Future<void> setFlash(String flashMode) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setFlash', {'flashMode': flashMode});
    } catch (_) {}
  }

  static Future<void> setCameraConfig(String aspectRatio, bool qualityHigh) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setConfig', {
        'aspectRatio': aspectRatio,
        'qualityHigh': qualityHigh,
      });
    } catch (_) {}
  }

  static Future<void> switchFacing() async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('switchFacing');
    } catch (_) {}
  }

  static Future<void> setFacing(bool front) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setFacing', {'front': front});
    } catch (_) {}
  }

  static Future<void> focusAt(double nx, double ny, {bool lock = false}) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('focusAt', {
        'nx': nx,
        'ny': ny,
        'lock': lock,
      });
    } catch (_) {}
  }

  static Future<void> setFilter(String filterId) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setFilter', {'filterId': filterId});
    } catch (_) {}
  }

  static Future<void> setLivePhoto(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setLivePhoto', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> setCameraMode(String mode) async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('setMode', {'mode': mode});
    } catch (_) {}
  }

  static Future<void> restartCamera() async {
    if (kIsWeb) return;
    try {
      await _cameraChannel.invokeMethod<void>('restartCamera');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> captureNativePhoto({
    required String photoId,
    required String dayKey,
    required String filterId,
    required bool mirrorToAlbum,
    bool livePhoto = false,
  }) async {
    if (kIsWeb) return null;
    try {
      return await _cameraChannel.invokeMapMethod<String, dynamic>('capturePhoto', {
        'photoId': photoId,
        'dayKey': dayKey,
        'filterId': filterId,
        'mirrorToAlbum': mirrorToAlbum,
        'livePhoto': livePhoto,
      });
    } catch (_) {
      return null;
    }
  }

  static Future<bool> startVideoRecording({
    required String videoId,
    required String dayKey,
    required String filterId,
    required bool mirrorToAlbum,
  }) async {
    if (kIsWeb) return false;
    try {
      return (await _cameraChannel.invokeMethod<bool>('startVideoRecording', {
        'videoId': videoId,
        'dayKey': dayKey,
        'filterId': filterId,
        'mirrorToAlbum': mirrorToAlbum,
      })) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> stopVideoRecording() async {
    if (kIsWeb) return null;
    try {
      return await _cameraChannel.invokeMapMethod<String, dynamic>('stopVideoRecording');
    } catch (_) {
      return null;
    }
  }

  // === Dynamic Custom Reminders ===
  static Future<bool> scheduleCustomReminders({
    required List<ReminderRule> items,
    required bool skipToday,
  }) async {
    if (kIsWeb) return false;
    try {
      return (await _notifChannel.invokeMethod<bool>('scheduleCustomReminders', {
        'items': items.map((r) => r.toJson()).toList(),
        'skipToday': skipToday,
      })) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelTodayReminders() async {
    if (kIsWeb) return;
    try {
      await _notifChannel.invokeMethod<void>('cancelTodayReminders');
    } catch (_) {}
  }

  static Future<bool> sendTestNotification() async {
    if (kIsWeb) return false;
    try {
      return (await _notifChannel.invokeMethod<bool>('sendTestNotification')) ?? false;
    } catch (_) {
      return false;
    }
  }
}
