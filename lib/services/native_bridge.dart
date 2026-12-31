import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/journal_models.dart';

/// Unified bridge to Android (Kotlin CameraX/Camera2 + MediaStore + AlarmManager)
/// and iOS (Swift AVFoundation + PHPhotoLibrary + UNUserNotificationCenter).
/// Falls back cleanly on Web/desktop/emulators without native camera hardware.
class DuvansiNativeBridge {
  DuvansiNativeBridge._();

  static const MethodChannel _deviceChannel = MethodChannel('com.duvansi.app/device');
  static const MethodChannel _vaultChannel = MethodChannel('com.duvansi.app/vault');
  static const MethodChannel _cameraChannel = MethodChannel('com.duvansi.app/camera');
  static const MethodChannel _notifChannel = MethodChannel('com.duvansi.app/notifications');

  static Future<DeviceProfile> detectDeviceProfile() async {
    if (kIsWeb) {
      return DeviceProfile.genericFallback(
        model: 'Web Preview',
        platform: 'web',
      );
    }
    try {
      final info = await _deviceChannel.invokeMapMethod<String, dynamic>('getDeviceInfo');
      if (info == null) return DeviceProfile.genericFallback();
      final model = (info['model'] ?? '').toString();
      final brand = (info['brand'] ?? '').toString().toLowerCase();
      final platform = (info['platform'] ?? 'android').toString();
      final upper = model.toUpperCase();

      if (upper.contains('V2405A') ||
          upper.contains('V2405DA') ||
          upper.contains('V2413') ||
          (brand.contains('vivo') && upper.contains('X200') && upper.contains('PRO'))) {
        return DeviceProfile.vivoX200Pro;
      }
      if (upper.contains('IPHONE15,3') || upper.contains('14 PRO MAX')) {
        return DeviceProfile.iphone14ProMax;
      }
      return DeviceProfile.genericFallback(
        model: model.isEmpty ? 'Thiết bị của bạn' : model,
        platform: platform,
      );
    } catch (_) {
      return DeviceProfile.genericFallback(
        model: defaultTargetPlatform == TargetPlatform.iOS ? 'iPhone' : 'Android',
        platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      );
    }
  }

  static Future<String?> loadVaultJson() async {
    if (kIsWeb) return null;
    try {
      return await _vaultChannel.invokeMethod<String>('readState');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> saveVaultJson(String payload) async {
    if (kIsWeb) return false;
    try {
      final ok = await _vaultChannel.invokeMethod<bool>('writeState', {'json': payload});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> getVaultStats() async {
    if (kIsWeb) return null;
    try {
      return await _vaultChannel.invokeMapMethod<String, dynamic>('getVaultStats');
    } catch (_) {
      return null;
    }
  }

  /// Launches the native full-resolution capture pipeline into the private vault.
  /// Returns metadata map (`path`, `thumbPath`, `width`, `height`, `sizeBytes`, `sha256`, `iso`, `shutterSpeed`).
  static Future<Map<String, dynamic>?> captureNativePhoto({
    required String photoId,
    required String dayKey,
    required double zoomRatio,
    required String aspectRatio,
    required bool qualityHigh,
    required double evBias,
    required String flashMode,
    required bool mirrorToAlbum,
  }) async {
    if (kIsWeb) return null;
    try {
      return await _cameraChannel.invokeMapMethod<String, dynamic>('capturePhoto', {
        'photoId': photoId,
        'dayKey': dayKey,
        'zoomRatio': zoomRatio,
        'aspectRatio': aspectRatio,
        'qualityHigh': qualityHigh,
        'evBias': evBias,
        'flashMode': flashMode,
        'mirrorToAlbum': mirrorToAlbum,
      });
    } catch (_) {
      return null;
    }
  }

  static Future<bool> scheduleReminders({
    required bool r1Enabled,
    required int r1Hour,
    required int r1Minute,
    required bool r2Enabled,
    required int r2Hour,
    required int r2Minute,
    required bool skipToday,
  }) async {
    if (kIsWeb) return false;
    try {
      final ok = await _notifChannel.invokeMethod<bool>('scheduleDailyReminders', {
        'r1Enabled': r1Enabled,
        'r1Hour': r1Hour,
        'r1Minute': r1Minute,
        'r2Enabled': r2Enabled,
        'r2Hour': r2Hour,
        'r2Minute': r2Minute,
        'skipToday': skipToday,
      });
      return ok ?? false;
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
}
