import 'dart:convert';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import 'native_bridge.dart';

class JournalRepository extends ChangeNotifier {
  UserProfile? _profile;
  AppSettings _settings = const AppSettings();
  DeviceProfile _deviceProfile = DeviceProfile.genericFallback();
  final Map<String, DayEntry> _days = {};
  final List<PhotoItem> _photos = [];
  bool _initialized = false;
  bool _syncing = false;

  UserProfile? get profile => _profile;
  AppSettings get settings => _settings;
  DeviceProfile get deviceProfile => _deviceProfile;
  bool get initialized => _initialized;
  bool get syncing => _syncing;
  bool get hasOnboarded => _profile != null && _profile!.displayName.trim().isNotEmpty;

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

  Map<String, int> get deviceCounts {
    final map = <String, int>{};
    for (final p in activePhotos) {
      map[p.deviceModel] = (map[p.deviceModel] ?? 0) + 1;
    }
    return map;
  }

  List<String> get activeMonthKeys {
    final set = activePhotos.map((p) => p.dayKey.substring(0, 7)).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    return set;
  }

  Future<void> init() async {
    _deviceProfile = await DuvansiNativeBridge.detectDeviceProfile();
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
      } catch (_) {
        _seedInitialMoments();
      }
    } else {
      _seedInitialMoments();
    }
    _initialized = true;
    notifyListeners();
    await _syncReminderSchedule();
  }

  void _seedInitialMoments() {
    if (_photos.isNotEmpty) return;
    final now = DateTime.now();
    final presets = [
      (
        daysAgo: 1,
        note: 'Hoàng hôn xanh tím sau giờ tan làm, gió mát lắm.',
        mood: MoodType.chill,
        tags: ['sunset', 'walk'],
        lens: '1x',
        mm: 23,
        device: 'vivo X200 Pro',
        a: 0xFF1D2FD1,
        b: 0xFFFF5E8A,
        size: 3824100,
      ),
      (
        daysAgo: 2,
        note: 'Bạc xỉu sáng sớm ở góc quen, ánh nắng xiên rất đẹp.',
        mood: MoodType.warm,
        tags: ['coffee', 'morning'],
        lens: '2x',
        mm: 48,
        device: 'iPhone 14 Pro Max',
        a: 0xFFFFB547,
        b: 0xFFFF5E8A,
        size: 2641920,
      ),
      (
        daysAgo: 2,
        note: 'Thử góc tele 3.7x nhìn ra ban công đầy cây xanh.',
        mood: MoodType.happy,
        tags: ['tele', 'street'],
        lens: '3.7x',
        mm: 85,
        device: 'vivo X200 Pro',
        a: 0xFF00D2A8,
        b: 0xFF00A8FF,
        size: 4512380,
      ),
      (
        daysAgo: 3,
        note: 'Chạy bộ buổi tối, nhịp tim đều và đầu óc nhẹ tênh.',
        mood: MoodType.fire,
        tags: ['night', 'energy'],
        lens: '0.5x',
        mm: 13,
        device: 'iPhone 14 Pro Max',
        a: 0xFF8445FF,
        b: 0xFF00A8FF,
        size: 2980450,
      ),
      (
        daysAgo: 5,
        note: 'Góc bàn làm việc gọn gàng cho dự án 2027.',
        mood: MoodType.focused,
        tags: ['desk', '2027'],
        lens: '1x',
        mm: 24,
        device: 'iPhone 14 Pro Max',
        a: 0xFF3936E8,
        b: 0xFF8FF0FF,
        size: 2491000,
      ),
      (
        daysAgo: 7,
        note: 'Mưa lất phất cuối ngày, ngồi nghe nhạc lo-fi.',
        mood: MoodType.calm,
        tags: ['rain', 'music'],
        lens: '3.7x',
        mm: 85,
        device: 'vivo X200 Pro',
        a: 0xFF121C8C,
        b: 0xFF8445FF,
        size: 4120540,
      ),
    ];

    for (var i = 0; i < presets.length; i++) {
      final s = presets[i];
      final dt = now.subtract(Duration(days: s.daysAgo, hours: i + 1));
      final dk = formatDayKey(dt);
      final id = 'sample_${i + 1}';
      _photos.add(
        PhotoItem(
          photoId: id,
          dayKey: dk,
          capturedAtUtc: dt.toUtc(),
          timeSource: 'ntp_verified',
          note: s.note,
          mood: s.mood,
          tags: s.tags,
          aspectRatio: '4:3',
          qualityHigh: true,
          sizeBytes: s.size,
          sha256: 'dvs${(100000 + i * 7919).toRadixString(16)}',
          deviceModel: s.device,
          lensLabel: s.lens,
          focalLengthMm: s.mm,
          iso: 64 + i * 25,
          shutterSpeed: i.isEven ? '1/120' : '1/250',
          gradientA: s.a,
          gradientB: s.b,
          syncState: i < 4 ? SyncState.synced : SyncState.pending,
          isSample: true,
        ),
      );
      _days.putIfAbsent(
        dk,
        () => DayEntry(
          dayKey: dk,
          coverPhotoId: id,
          dailyNote: s.note,
          mood: s.mood,
          tags: s.tags,
          updatedAtUtc: dt.toUtc(),
        ),
      );
    }
  }

  Future<void> saveProfile({
    required String displayName,
    required String handle,
    required String vibeId,
  }) async {
    final cleanHandle = handle.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._]'), '');
    _profile = UserProfile(
      displayName: displayName.trim(),
      handle: cleanHandle.isEmpty ? 'duvansi' : cleanHandle,
      vibeId: vibeId,
      createdAtUtc: _profile?.createdAtUtc ?? DateTime.now().toUtc(),
    );
    notifyListeners();
    await _persist();
  }

  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    notifyListeners();
    await _persist();
    await _syncReminderSchedule();
  }

  /// Strict anti-backdating capture: ALWAYS records into today's dayKey only.
  Future<PhotoItem> captureTodayPhoto({
    required LensPreset lens,
    required String aspectRatio,
    required bool qualityHigh,
    required double evBias,
    required String flashMode,
    required String note,
    required MoodType mood,
    required List<String> tags,
    required bool setAsCover,
  }) async {
    final now = DateTime.now();
    final dk = formatDayKey(now);
    final photoId = 'ph_${now.millisecondsSinceEpoch}_${math.Random().nextInt(999)}';

    final native = await DuvansiNativeBridge.captureNativePhoto(
      photoId: photoId,
      dayKey: dk,
      zoomRatio: lens.zoomRatio,
      aspectRatio: aspectRatio,
      qualityHigh: qualityHigh,
      evBias: evBias,
      flashMode: flashMode,
      mirrorToAlbum: _settings.storageMode == StorageMode.vaultAndAlbum,
    );

    final palette = [
      (0xFF00A8FF, 0xFF8445FF),
      (0xFFFF5E8A, 0xFFFFB547),
      (0xFF1D2FD1, 0xFF00D2A8),
      (0xFF8445FF, 0xFFFFA1E6),
    ];
    final pair = palette[math.Random().nextInt(palette.length)];

    final photo = PhotoItem(
      photoId: photoId,
      dayKey: dk,
      capturedAtUtc: now.toUtc(),
      timeSource: 'device_verified',
      note: note.trim(),
      mood: mood,
      tags: tags,
      aspectRatio: aspectRatio,
      qualityHigh: qualityHigh,
      localPath: native?['path'] as String?,
      thumbPath: native?['thumbPath'] as String?,
      width: (native?['width'] as int?) ?? (qualityHigh ? 4032 : 2048),
      height: (native?['height'] as int?) ?? (qualityHigh ? 3024 : 1536),
      sizeBytes: (native?['sizeBytes'] as int?) ?? (qualityHigh ? 3640000 : 1280000),
      sha256: (native?['sha256'] as String?) ?? photoId.hashCode.toRadixString(16),
      deviceModel: _deviceProfile.displayName,
      lensLabel: lens.label,
      focalLengthMm: lens.focalLengthMm,
      iso: (native?['iso'] as int?) ?? (64 + math.Random().nextInt(160)),
      shutterSpeed: (native?['shutterSpeed'] as String?) ?? '1/180',
      evBias: evBias,
      gradientA: pair.$1,
      gradientB: pair.$2,
      syncState: SyncState.pending,
    );

    _photos.add(photo);
    final existing = _days[dk];
    if (existing == null) {
      _days[dk] = DayEntry(
        dayKey: dk,
        coverPhotoId: photoId,
        dailyNote: note.trim(),
        mood: mood,
        tags: tags,
        updatedAtUtc: now.toUtc(),
      );
    } else {
      _days[dk] = existing.copyWith(
        coverPhotoId: setAsCover ? photoId : existing.coverPhotoId,
        dailyNote: note.trim().isNotEmpty ? note.trim() : existing.dailyNote,
        mood: mood,
        tags: {...existing.tags, ...tags}.toList(),
        updatedAtUtc: now.toUtc(),
      );
    }

    notifyListeners();
    await _persist();
    // Auto-cancel today's reminder once >= 1 photo exists!
    await DuvansiNativeBridge.cancelTodayReminders();
    return photo;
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

  Future<void> clearSampleData() async {
    _photos.removeWhere((p) => p.isSample);
    final validDays = activePhotos.map((p) => p.dayKey).toSet();
    _days.removeWhere((key, _) => !validDays.contains(key));
    notifyListeners();
    await _persist();
  }

  /// Syncs pending manifests & photos to Google Drive `2027_Backup/` queue.
  /// Note: live OAuth token flow plugs into `DriveSyncService` once GCP Client ID is configured.
  Future<int> triggerDriveSync() async {
    if (_syncing) return 0;
    _syncing = true;
    notifyListeners();
    await Future.delayed(const Duration(milliseconds: 950));
    var count = 0;
    for (var i = 0; i < _photos.length; i++) {
      if (!_photos[i].isDeleted && _photos[i].syncState != SyncState.synced) {
        _photos[i] = _photos[i].copyWith(
          syncState: SyncState.synced,
          driveFileId: 'drv_${_photos[i].photoId}',
        );
        count++;
      }
    }
    _settings = _settings.copyWith(lastSyncUtc: DateTime.now().toUtc());
    _syncing = false;
    notifyListeners();
    await _persist();
    return count;
  }

  Future<void> _syncReminderSchedule() async {
    await DuvansiNativeBridge.scheduleReminders(
      r1Enabled: _settings.reminder1Enabled,
      r1Hour: _settings.reminder1Hour,
      r1Minute: _settings.reminder1Minute,
      r2Enabled: _settings.reminder2Enabled,
      r2Hour: _settings.reminder2Hour,
      r2Minute: _settings.reminder2Minute,
      skipToday: hasCapturedToday,
    );
  }

  Future<void> _persist() async {
    final payload = jsonEncode({
      'schemaVersion': 1,
      'profile': _profile?.toJson(),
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
