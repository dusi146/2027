import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../models/journal_models.dart';
import 'google_drive_service.dart';
import 'native_bridge.dart';

class JournalRepository extends ChangeNotifier {
  UserProfile _profile = UserProfile(createdAtUtc: DateTime.now().toUtc());
  AppSettings _settings = const AppSettings();
  DeviceProfile _deviceProfile = DeviceProfile.genericFallback;
  Map<String, bool> _permissions = {
    'camera': false,
    'location': false,
    'notifications': false,
  };
  final Map<String, DayEntry> _days = {};
  final List<PhotoItem> _photos = [];
  bool _initialized = false;
  bool _syncing = false;
  String? _lastSyncError;
  String? _lastCaptureWarning;

  UserProfile get profile => _profile;
  AppSettings get settings => _settings;
  DeviceProfile get deviceProfile => _deviceProfile;
  Map<String, bool> get permissions => _permissions;
  bool get hasMissingPermissions =>
      !(_permissions['camera'] ?? false) ||
      !(_permissions['location'] ?? false) ||
      !(_permissions['notifications'] ?? false);
  bool get initialized => _initialized;
  bool get syncing => _syncing;
  String? get lastSyncError => _lastSyncError;
  String? get lastCaptureWarning => _lastCaptureWarning;

  String get todayKey => formatDayKey(DateTime.now());

  List<PhotoItem> get activePhotos {
    final list = _photos.where((p) => !p.isDeleted).toList()
      ..sort((a, b) => b.capturedAtUtc.compareTo(a.capturedAtUtc));
    return list;
  }

  List<PhotoItem> photosForDay(String dayKey) {
    return activePhotos.where((p) => p.dayKey == dayKey).toList()
      ..sort((a, b) => a.capturedAtUtc.compareTo(b.capturedAtUtc));
  }

  int get todayPhotoCount => photosForDay(todayKey).length;
  bool get hasCapturedToday => todayPhotoCount > 0;

  DayEntry? dayEntry(String dayKey) => _days[dayKey];

  PhotoItem? coverForDay(String dayKey) {
    final dayPhotos = photosForDay(dayKey);
    if (dayPhotos.isEmpty) return null;
    final coverId = _days[dayKey]?.coverPhotoId;
    if (coverId != null) {
      for (final p in dayPhotos) {
        if (p.photoId == coverId) return p;
      }
    }
    return dayPhotos.first;
  }

  int get totalPhotos => activePhotos.length;
  int get activeDaysCount => activePhotos.map((p) => p.dayKey).toSet().length;
  int get pendingSyncCount =>
      activePhotos.where((p) => p.syncState != SyncState.synced).length;
  int get totalSizeBytes =>
      activePhotos.fold<int>(0, (sum, p) => sum + p.sizeBytes);

  int get currentStreak {
    final daysSet = activePhotos.map((p) => p.dayKey).toSet();
    if (daysSet.isEmpty) return 0;
    var cursor = DateTime.now();
    if (!daysSet.contains(formatDayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!daysSet.contains(formatDayKey(cursor))) return 0;
    }
    var streak = 0;
    while (daysSet.contains(formatDayKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int get longestStreak {
    final sortedDays = activePhotos.map((p) => p.dayKey).toSet().toList()..sort();
    if (sortedDays.isEmpty) return 0;
    var best = 1;
    var run = 1;
    for (int i = 1; i < sortedDays.length; i++) {
      final prev = parseDayKey(sortedDays[i - 1]);
      final curr = parseDayKey(sortedDays[i]);
      if (curr.difference(prev).inDays == 1) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
    return best;
  }

  Map<MoodType, int> get moodCounts {
    final map = <MoodType, int>{};
    for (final p in activePhotos) {
      map[p.mood] = (map[p.mood] ?? 0) + 1;
    }
    return map;
  }

  Future<void> init() async {
    _deviceProfile = await DuvansiNativeBridge.detectDeviceProfile();
    _permissions = await DuvansiNativeBridge.getPermissionStatus();
    final raw = await DuvansiNativeBridge.loadVaultJson();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        if (decoded['profile'] is Map<String, dynamic>) {
          _profile = UserProfile.fromJson(decoded['profile'] as Map<String, dynamic>);
        }
        if (decoded['settings'] is Map<String, dynamic>) {
          _settings = AppSettings.fromJson(decoded['settings'] as Map<String, dynamic>);
        }
        if (decoded['days'] is Map<String, dynamic>) {
          _days.clear();
          (decoded['days'] as Map<String, dynamic>).forEach((k, v) {
            if (v is Map<String, dynamic>) _days[k] = DayEntry.fromJson(v);
          });
        }
        if (decoded['photos'] is List<dynamic>) {
          _photos.clear();
          for (final item in decoded['photos'] as List<dynamic>) {
            if (item is Map<String, dynamic>) {
              _photos.add(PhotoItem.fromJson(item));
            }
          }
        }
      } catch (_) {}
    }
    _initialized = true;
    notifyListeners();
    await _syncReminderSchedule();
  }

  Future<void> requestAllPermissionsOnce() async {
    _permissions = await DuvansiNativeBridge.requestAllPermissions();
    if (!_settings.permissionsPrompted) {
      _settings = _settings.copyWith(permissionsPrompted: true);
      await _persist();
    }
    notifyListeners();
    await _syncReminderSchedule();
  }

  Future<void> refreshPermissions() async {
    _permissions = await DuvansiNativeBridge.getPermissionStatus();
    notifyListeners();
  }

  Future<void> requestSinglePermission(String key) async {
    _permissions = await DuvansiNativeBridge.requestSinglePermission(key);
    notifyListeners();
    if (key == 'notifications') await _syncReminderSchedule();
  }

  Future<void> saveProfile({
    required String displayName,
    required String handle,
    required String vibeId,
  }) async {
    final cleanHandle = handle.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._]'), '');
    _profile = _profile.copyWith(
      displayName: displayName.trim().isEmpty ? 'Bạn' : displayName.trim(),
      handle: cleanHandle.isEmpty ? 'duvansi' : cleanHandle,
      vibeId: vibeId,
    );
    notifyListeners();
    await _persist();
  }

  Future<bool> pickAndSaveAvatar() async {
    final path = await DuvansiNativeBridge.pickAvatar();
    if (path == null || path.isEmpty) return false;
    _profile = _profile.copyWith(avatarPath: path);
    notifyListeners();
    await _persist();
    return true;
  }

  Future<void> resetAvatar() async {
    _profile = _profile.copyWith(clearAvatar: true);
    notifyListeners();
    await _persist();
  }

  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    notifyListeners();
    await _persist();
    await _syncReminderSchedule();
  }

  Future<void> updateCameraPreferences(AppSettings Function(AppSettings) updater) async {
    _settings = updater(_settings);
    notifyListeners();
    await _persist();
  }

  Future<void> addReminder(ReminderRule rule) async {
    final list = [..._settings.reminders, rule];
    await updateSettings(_settings.copyWith(reminders: list));
  }

  Future<void> updateReminder(ReminderRule rule) async {
    final list = _settings.reminders.map((r) => r.id == rule.id ? rule : r).toList();
    await updateSettings(_settings.copyWith(reminders: list));
  }

  Future<void> removeReminder(String id) async {
    final list = _settings.reminders.where((r) => r.id != id).toList();
    await updateSettings(_settings.copyWith(reminders: list));
  }

  /// Vietnamese diacritics-insensitive search across notes, tags, locations, moods, filters & dates.
  List<PhotoItem> searchPhotos(
    String query, {
    String mediaFilter = 'all', // 'all', 'photo', 'live', 'video'
    MoodType? moodFilter,
  }) {
    final q = foldVietnamese(query);
    return activePhotos.where((p) {
      if (mediaFilter == 'photo' && (p.isVideo || p.isLivePhoto)) return false;
      if (mediaFilter == 'live' && !p.isLivePhoto) return false;
      if (mediaFilter == 'video' && !p.isVideo) return false;
      if (moodFilter != null && p.mood != moodFilter) return false;
      if (q.isEmpty) return true;

      final dt = p.capturedAtUtc.toLocal();
      final filterPreset = CameraFilterPreset.byId(p.filterId);
      final haystack = foldVietnamese([
        p.note,
        p.tags.join(' '),
        p.locationLabel ?? '',
        p.mood.label,
        filterPreset.label,
        filterPreset.badge ?? '',
        p.lensLabel,
        p.dayKey,
        '${dt.day}/${dt.month}/${dt.year}',
        '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}',
        if (p.isVideo) 'video quay clip',
        if (p.isLivePhoto) 'live dong motion',
        if (p.isMakeup) 'chup bu makeup',
      ].join(' '));
      return q.split(RegExp(r'\s+')).every((tok) => tok.isEmpty || haystack.contains(tok));
    }).toList();
  }

  /// Captures a real photo (optionally Live/Motion photo) into the private vault.
  /// When [targetDayKey] is a past day, saves as a catch-up (`Chụp bù`) entry.
  Future<PhotoItem?> captureTodayPhoto({
    required LensPreset lens,
    required String aspectRatio,
    required bool qualityHigh,
    required double evBias,
    required String filterId,
    required String note,
    required MoodType mood,
    required List<String> tags,
    required bool setAsCover,
    bool livePhoto = false,
    String? targetDayKey,
  }) async {
    final now = DateTime.now();
    final today = formatDayKey(now);
    final dk = (targetDayKey != null && targetDayKey.isNotEmpty) ? targetDayKey : today;
    final isMakeup = dk != today;
    final targetDate = isMakeup ? parseDayKey(dk) : now;
    final captureDt = isMakeup
        ? DateTime(targetDate.year, targetDate.month, targetDate.day, now.hour, now.minute, now.second)
        : now;
    final photoId = 'ph_${now.millisecondsSinceEpoch}_${math.Random().nextInt(999)}';

    final locFuture = _settings.saveLocation
        ? DuvansiNativeBridge.getCurrentLocation()
        : Future<Map<String, dynamic>?>.value(null);

    final native = await DuvansiNativeBridge.captureNativePhoto(
      photoId: photoId,
      dayKey: dk,
      filterId: filterId,
      mirrorToAlbum: _settings.storageMode == StorageMode.vaultAndAlbum,
      livePhoto: livePhoto,
    );
    if (!kIsWeb && native == null) {
      return null;
    }

    final loc = await locFuture;

    final palette = [
      (0xFF00A8FF, 0xFF8445FF),
      (0xFFFF5E8A, 0xFFFFB547),
      (0xFF1D2FD1, 0xFF00D2A8),
      (0xFF8445FF, 0xFFFFA1E6),
    ];
    final pair = palette[math.Random().nextInt(palette.length)];
    final livePath = native?['liveVideoPath'] as String?;
    final hasLive = livePath != null && livePath.isNotEmpty;
    if (livePhoto && !hasLive && !kIsWeb) {
      final err = (native?['livePhotoError'] as String?)?.trim();
      _lastCaptureWarning = (err != null && err.isNotEmpty)
          ? 'Ảnh đã lưu nhưng Live chưa ghi được ($err)'
          : 'Ảnh đã lưu nhưng thiết bị chưa ghi được video Live';
    } else {
      _lastCaptureWarning = null;
    }

    final photo = PhotoItem(
      photoId: photoId,
      dayKey: dk,
      capturedAtUtc: captureDt.toUtc(),
      note: note.trim(),
      mood: mood,
      tags: tags,
      aspectRatio: aspectRatio,
      qualityHigh: qualityHigh,
      localPath: native?['path'] as String?,
      thumbPath: native?['thumbPath'] as String?,
      width: (native?['width'] as int?) ?? (qualityHigh ? 4032 : 3024),
      height: (native?['height'] as int?) ?? (qualityHigh ? 3024 : 4032),
      sizeBytes: (native?['sizeBytes'] as int?) ?? 0,
      sha256: (native?['sha256'] as String?) ?? '',
      lensLabel: lens.label,
      focalLengthMm: lens.focalLengthMm,
      iso: (native?['iso'] as int?) ?? 80,
      shutterSpeed: (native?['shutterSpeed'] as String?) ?? '1/120',
      evBias: evBias,
      latitude: (loc?['lat'] as num?)?.toDouble(),
      longitude: (loc?['lng'] as num?)?.toDouble(),
      locationLabel: loc?['label'] as String?,
      gradientA: pair.$1,
      gradientB: pair.$2,
      syncState: SyncState.pending,
      filterId: filterId,
      isLivePhoto: hasLive,
      liveVideoPath: hasLive ? livePath : null,
      isMakeup: isMakeup,
    );

    await _appendCapturedItem(photo, dk, captureDt, note, mood, tags, setAsCover, cancelToday: !isMakeup);
    return photo;
  }

  /// Persists a freshly recorded video clip from the native camera into the private vault.
  Future<PhotoItem?> saveRecordedVideo({
    required String videoId,
    required String dayKey,
    required Map<String, dynamic> native,
    required LensPreset lens,
    required String aspectRatio,
    required bool qualityHigh,
    required double evBias,
    required String filterId,
    required bool setAsCover,
  }) async {
    final now = DateTime.now();
    final isMakeup = dayKey != formatDayKey(now);
    final targetDate = isMakeup ? parseDayKey(dayKey) : now;
    final captureDt = isMakeup
        ? DateTime(targetDate.year, targetDate.month, targetDate.day, now.hour, now.minute, now.second)
        : now;
    final loc = _settings.saveLocation
        ? await DuvansiNativeBridge.getCurrentLocation()
        : null;
    final videoPath = native['path'] as String?;
    final thumbPath = native['thumbPath'] as String?;
    final item = PhotoItem(
      photoId: videoId,
      dayKey: dayKey,
      capturedAtUtc: captureDt.toUtc(),
      mood: MoodType.happy,
      aspectRatio: aspectRatio,
      qualityHigh: qualityHigh,
      localPath: thumbPath ?? videoPath,
      thumbPath: thumbPath,
      width: (native['width'] as num?)?.toInt() ?? 1080,
      height: (native['height'] as num?)?.toInt() ?? 1920,
      sizeBytes: (native['sizeBytes'] as num?)?.toInt() ?? 0,
      sha256: (native['sha256'] as String?) ?? '',
      lensLabel: lens.label,
      focalLengthMm: lens.focalLengthMm,
      evBias: evBias,
      latitude: (loc?['lat'] as num?)?.toDouble(),
      longitude: (loc?['lng'] as num?)?.toDouble(),
      locationLabel: loc?['label'] as String?,
      gradientA: 0xFFFF5E8A,
      gradientB: 0xFF8445FF,
      syncState: SyncState.pending,
      filterId: filterId,
      isVideo: true,
      videoPath: videoPath,
      durationMs: (native['durationMs'] as num?)?.toInt() ?? 0,
      isMakeup: isMakeup,
    );
    await _appendCapturedItem(
      item,
      dayKey,
      captureDt,
      '',
      MoodType.happy,
      const [],
      setAsCover,
      cancelToday: !isMakeup,
    );
    return item;
  }

  Future<void> _appendCapturedItem(
    PhotoItem photo,
    String dk,
    DateTime now,
    String note,
    MoodType mood,
    List<String> tags,
    bool setAsCover, {
    bool cancelToday = true,
  }) async {
    _photos.add(photo);
    final existing = _days[dk];
    if (existing == null) {
      _days[dk] = DayEntry(
        dayKey: dk,
        coverPhotoId: photo.photoId,
        dailyNote: note.trim(),
        mood: mood,
        tags: tags,
        updatedAtUtc: now.toUtc(),
      );
    } else {
      _days[dk] = existing.copyWith(
        coverPhotoId: setAsCover ? photo.photoId : existing.coverPhotoId,
        dailyNote: note.trim().isNotEmpty ? note.trim() : existing.dailyNote,
        mood: mood,
        tags: {...existing.tags, ...tags}.toList(),
        updatedAtUtc: now.toUtc(),
      );
    }

    notifyListeners();
    await _persist();
    if (cancelToday) {
      await DuvansiNativeBridge.cancelTodayReminders();
    }
  }

  Future<void> setCoverPhoto(String dayKey, String photoId) async {
    final existing = _days[dayKey];
    if (existing == null) return;
    _days[dayKey] = existing.copyWith(
      coverPhotoId: photoId,
      updatedAtUtc: DateTime.now().toUtc(),
    );
    notifyListeners();
    await _persist();
  }

  Future<void> updatePhotoNote(
    String photoId, {
    required String note,
    required MoodType mood,
    required List<String> tags,
  }) async {
    final idx = _photos.indexWhere((p) => p.photoId == photoId);
    if (idx == -1) return;
    _photos[idx] = _photos[idx].copyWith(
      note: note.trim(),
      mood: mood,
      tags: tags,
      syncState: SyncState.pending,
    );
    final dk = _photos[idx].dayKey;
    final day = _days[dk];
    if (day != null && (day.coverPhotoId == photoId || day.dailyNote.isEmpty)) {
      _days[dk] = day.copyWith(
        dailyNote: note.trim(),
        mood: mood,
        tags: tags,
        updatedAtUtc: DateTime.now().toUtc(),
      );
    }
    notifyListeners();
    await _persist();
  }

  Future<void> softDeletePhoto(String photoId) async {
    final idx = _photos.indexWhere((p) => p.photoId == photoId);
    if (idx == -1) return;
    final target = _photos[idx];
    _photos[idx] = target.copyWith(isDeleted: true, syncState: SyncState.pending);
    final remaining = photosForDay(target.dayKey);
    if (remaining.isEmpty) {
      _days.remove(target.dayKey);
    } else if (_days[target.dayKey]?.coverPhotoId == photoId) {
      _days[target.dayKey] = _days[target.dayKey]!.copyWith(
        coverPhotoId: remaining.first.photoId,
      );
    }
    notifyListeners();
    await _persist();
  }

  Future<void> restorePhoto(String photoId) async {
    final idx = _photos.indexWhere((p) => p.photoId == photoId);
    if (idx == -1) return;
    final target = _photos[idx];
    _photos[idx] = target.copyWith(isDeleted: false, syncState: SyncState.pending);
    _days.putIfAbsent(
      target.dayKey,
      () => DayEntry(
        dayKey: target.dayKey,
        coverPhotoId: target.photoId,
        dailyNote: target.note,
        mood: target.mood,
        tags: target.tags,
        updatedAtUtc: DateTime.now().toUtc(),
      ),
    );
    notifyListeners();
    await _persist();
  }

  Future<bool> connectGoogleDrive() async {
    _lastSyncError = null;
    notifyListeners();
    try {
      final account = await GoogleDriveService.signInInteractive();
      if (account == null) {
        _lastSyncError = 'Đã hủy đăng nhập Google.';
        notifyListeners();
        return false;
      }
      _settings = _settings.copyWith(
        driveConnected: true,
        driveEmail: account.email,
      );
      await _persist();
      notifyListeners();
      return true;
    } catch (e) {
      if (e is StateError) {
        _lastSyncError = e.message;
      } else {
        _lastSyncError = 'Không đăng nhập được Google: $e';
      }
      notifyListeners();
      return false;
    }
  }

  Future<void> disconnectGoogleDrive() async {
    await GoogleDriveService.signOut();
    _lastSyncError = null;
    _settings = AppSettings(
      storageMode: _settings.storageMode,
      themeModeIndex: _settings.themeModeIndex,
      reminders: _settings.reminders,
      saveLocation: _settings.saveLocation,
      driveConnected: false,
      driveEmail: null,
      wifiOnlySync: _settings.wifiOnlySync,
      defaultQualityHigh: _settings.defaultQualityHigh,
      gridEnabled: _settings.gridEnabled,
      lastSyncUtc: _settings.lastSyncUtc,
      permissionsPrompted: _settings.permissionsPrompted,
      livePhotoEnabled: _settings.livePhotoEnabled,
      lastFilterId: _settings.lastFilterId,
      lastFilterCategory: _settings.lastFilterCategory,
      lastAspectRatio: _settings.lastAspectRatio,
      lastFlashMode: _settings.lastFlashMode,
      lastTimerSec: _settings.lastTimerSec,
      lastEvBias: _settings.lastEvBias,
      lastZoomRatio: _settings.lastZoomRatio,
      lastCameraMode: _settings.lastCameraMode,
      lastFrontCamera: _settings.lastFrontCamera,
    );
    notifyListeners();
    await _persist();
  }

  Future<int> triggerDriveSync() async {
    if (_syncing) return 0;
    _syncing = true;
    _lastSyncError = null;
    notifyListeners();

    try {
      await GoogleDriveService.ensureInitialized();
      if (!GoogleDriveService.isSignedIn) {
        final acc = await GoogleDriveService.signInInteractive();
        if (acc == null) {
          _lastSyncError = 'Cần đăng nhập Google trước khi sao lưu.';
          return 0;
        }
        _settings = _settings.copyWith(driveConnected: true, driveEmail: acc.email);
      }

      final headers = await GoogleDriveService.getAuthHeaders(prompt: true);
      if (headers == null) {
        _lastSyncError = 'Chưa được cấp quyền Google Drive.';
        return 0;
      }

      final folders = await GoogleDriveService.ensureBackupFolders(headers);
      if (folders == null) {
        _lastSyncError = 'Không tạo được thư mục 2027_Backup trên Drive.';
        return 0;
      }
      final (rootId, photosFolderId) = folders;

      var uploadedCount = 0;
      for (var i = 0; i < _photos.length; i++) {
        final p = _photos[i];
        if (p.isDeleted || p.syncState == SyncState.synced) continue;
        final path = p.localPath;
        if (path == null || path.isEmpty) continue;

        final fileId = await GoogleDriveService.uploadPhotoBytes(
          localPath: path,
          fileName: '${p.photoId}.jpg',
          photosFolderId: photosFolderId,
          headers: headers,
          existingFileId: p.driveFileId,
        );
        if (fileId != null) {
          _photos[i] = p.copyWith(
            syncState: SyncState.synced,
            driveFileId: fileId,
          );
          uploadedCount++;
          notifyListeners();
        } else {
          _photos[i] = p.copyWith(syncState: SyncState.failed);
        }
      }

      final manifestJson = jsonEncode({
        'schemaVersion': 2,
        'profile': _profile.toJson(),
        'settings': _settings.toJson(),
        'days': _days.map((k, v) => MapEntry(k, v.toJson())),
        'photos': _photos.map((p) => p.toJson()).toList(),
      });
      await GoogleDriveService.uploadManifestJson(
        jsonPayload: manifestJson,
        rootFolderId: rootId,
        headers: headers,
      );

      _settings = _settings.copyWith(lastSyncUtc: DateTime.now().toUtc());
      await _persist();
      return uploadedCount;
    } catch (e) {
      _lastSyncError = 'Lỗi sao lưu Drive: $e';
      return 0;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncReminderSchedule() async {
    await DuvansiNativeBridge.scheduleCustomReminders(
      items: _settings.reminders,
      skipToday: hasCapturedToday,
    );
  }

  Future<void> _persist() async {
    final payload = jsonEncode({
      'schemaVersion': 2,
      'profile': _profile.toJson(),
      'settings': _settings.toJson(),
      'days': _days.map((k, v) => MapEntry(k, v.toJson())),
      'photos': _photos.map((p) => p.toJson()).toList(),
    });
    await DuvansiNativeBridge.saveVaultJson(payload);
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
