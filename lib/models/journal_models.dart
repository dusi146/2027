import 'package:material_ui/material_ui.dart';

enum MoodType {
  happy('happy', 'Vui tươi', Color(0xFF00A8FF)),
  chill('chill', 'Thư thái', Color(0xFF19D39E)),
  fire('fire', 'Năng lượng', Color(0xFFFF5E8A)),
  focused('focused', 'Tập trung', Color(0xFF8445FF)),
  warm('warm', 'Ấm áp', Color(0xFFFFB547)),
  calm('calm', 'Bình yên', Color(0xFF6B8AFF));

  const MoodType(this.id, this.label, this.color);

  final String id;
  final String label;
  final Color color;

  static MoodType fromId(String? id) =>
      MoodType.values.firstWhere((m) => m.id == id, orElse: () => MoodType.chill);
}

enum StorageMode {
  privateVault('private_vault', 'Vault riêng trong app'),
  vaultAndAlbum('vault_and_album', 'Vault + Album riêng 2027');

  const StorageMode(this.id, this.label);
  final String id;
  final String label;

  static StorageMode fromId(String? id) =>
      id == vaultAndAlbum.id ? vaultAndAlbum : privateVault;
}

enum SyncState {
  pending('pending', 'Chờ đồng bộ'),
  uploading('uploading', 'Đang tải lên'),
  synced('synced', 'Đã lưu Drive'),
  failed('failed', 'Cần thử lại');

  const SyncState(this.id, this.label);
  final String id;
  final String label;

  static SyncState fromId(String? id) =>
      SyncState.values.firstWhere((s) => s.id == id, orElse: () => SyncState.pending);
}

class LensPreset {
  const LensPreset({
    required this.label,
    required this.zoomRatio,
    required this.focalLengthMm,
    required this.description,
  });

  final String label;
  final double zoomRatio;
  final int focalLengthMm;
  final String description;
}

class DeviceProfile {
  const DeviceProfile({
    required this.id,
    required this.displayName,
    required this.platform,
    required this.isTargetFlagship,
    required this.lenses,
    required this.supportsRaw,
    required this.supportsHeif,
    required this.hdrLabel,
    required this.tuningSummary,
  });

  final String id;
  final String displayName;
  final String platform;
  final bool isTargetFlagship;
  final List<LensPreset> lenses;
  final bool supportsRaw;
  final bool supportsHeif;
  final String hdrLabel;
  final String tuningSummary;

  static const DeviceProfile vivoX200Pro = DeviceProfile(
    id: 'vivo_x200_pro',
    displayName: 'vivo X200 Pro',
    platform: 'android',
    isTargetFlagship: true,
    lenses: [
      LensPreset(label: '0.6x', zoomRatio: 0.6, focalLengthMm: 15, description: 'Góc siêu rộng 50MP'),
      LensPreset(label: '1x', zoomRatio: 1.0, focalLengthMm: 23, description: 'Sony LYT-818 50MP'),
      LensPreset(label: '2x', zoomRatio: 2.0, focalLengthMm: 46, description: 'Chân dung 46mm'),
      LensPreset(label: '3.7x', zoomRatio: 3.7, focalLengthMm: 85, description: 'ZEISS APO 200MP'),
    ],
    supportsRaw: true,
    supportsHeif: true,
    hdrLabel: 'CameraX HDR + OIS',
    tuningSummary: 'Ưu tiên MAXIMIZE_QUALITY, OIS bật, tắt EIS tĩnh, hỗ trợ Vendor Extensions.',
  );

  static const DeviceProfile iphone14ProMax = DeviceProfile(
    id: 'iphone_14_pm',
    displayName: 'iPhone 14 Pro Max',
    platform: 'ios',
    isTargetFlagship: true,
    lenses: [
      LensPreset(label: '0.5x', zoomRatio: 0.5, focalLengthMm: 13, description: 'Ultra Wide Macro'),
      LensPreset(label: '1x', zoomRatio: 1.0, focalLengthMm: 24, description: 'Main 48MP Quad-Pixel'),
      LensPreset(label: '2x', zoomRatio: 2.0, focalLengthMm: 48, description: 'Crop quang học 12MP'),
      LensPreset(label: '3x', zoomRatio: 3.0, focalLengthMm: 77, description: 'Telephoto OIS'),
    ],
    supportsRaw: true,
    supportsHeif: true,
    hdrLabel: 'Photonic Engine · P3',
    tuningSummary: 'builtInTripleCamera, photoQuality .quality, Display P3, ProMotion 120Hz.',
  );

  static DeviceProfile genericFallback({
    String model = 'Thiết bị của bạn',
    String platform = 'android',
  }) =>
      DeviceProfile(
        id: 'generic_fallback',
        displayName: model,
        platform: platform,
        isTargetFlagship: false,
        lenses: const [
          LensPreset(label: '0.5x', zoomRatio: 0.5, focalLengthMm: 14, description: 'Góc rộng'),
          LensPreset(label: '1x', zoomRatio: 1.0, focalLengthMm: 24, description: 'Camera chính'),
          LensPreset(label: '2x', zoomRatio: 2.0, focalLengthMm: 48, description: 'Zoom 2x'),
        ],
        supportsRaw: false,
        supportsHeif: false,
        hdrLabel: 'Auto HDR',
        tuningSummary: 'Tự dò ống kính, độ phân giải & chống rung an toàn theo phần cứng máy.',
      );
}

class PhotoItem {
  const PhotoItem({
    required this.photoId,
    required this.dayKey,
    required this.capturedAtUtc,
    this.timeSource = 'device_clock',
    this.note = '',
    this.mood = MoodType.chill,
    this.tags = const [],
    this.aspectRatio = '4:3',
    this.qualityHigh = true,
    this.localPath,
    this.thumbPath,
    this.width = 4032,
    this.height = 3024,
    this.sizeBytes = 0,
    this.sha256 = '',
    this.deviceModel = 'DUVANSI Camera',
    this.lensLabel = '1x',
    this.focalLengthMm = 24,
    this.iso = 80,
    this.shutterSpeed = '1/120',
    this.evBias = 0.0,
    this.gradientA = 0xFF00A8FF,
    this.gradientB = 0xFF8445FF,
    this.syncState = SyncState.pending,
    this.driveFileId,
    this.isDeleted = false,
    this.isSample = false,
  });

  final String photoId;
  final String dayKey;
  final DateTime capturedAtUtc;
  final String timeSource;
  final String note;
  final MoodType mood;
  final List<String> tags;
  final String aspectRatio;
  final bool qualityHigh;
  final String? localPath;
  final String? thumbPath;
  final int width;
  final int height;
  final int sizeBytes;
  final String sha256;
  final String deviceModel;
  final String lensLabel;
  final int focalLengthMm;
  final int iso;
  final String shutterSpeed;
  final double evBias;
  final int gradientA;
  final int gradientB;
  final SyncState syncState;
  final String? driveFileId;
  final bool isDeleted;
  final bool isSample;

  PhotoItem copyWith({
    String? note,
    MoodType? mood,
    List<String>? tags,
    SyncState? syncState,
    String? driveFileId,
    bool? isDeleted,
  }) =>
      PhotoItem(
        photoId: photoId,
        dayKey: dayKey,
        capturedAtUtc: capturedAtUtc,
        timeSource: timeSource,
        note: note ?? this.note,
        mood: mood ?? this.mood,
        tags: tags ?? this.tags,
        aspectRatio: aspectRatio,
        qualityHigh: qualityHigh,
        localPath: localPath,
        thumbPath: thumbPath,
        width: width,
        height: height,
        sizeBytes: sizeBytes,
        sha256: sha256,
        deviceModel: deviceModel,
        lensLabel: lensLabel,
        focalLengthMm: focalLengthMm,
        iso: iso,
        shutterSpeed: shutterSpeed,
        evBias: evBias,
        gradientA: gradientA,
        gradientB: gradientB,
        syncState: syncState ?? this.syncState,
        driveFileId: driveFileId ?? this.driveFileId,
        isDeleted: isDeleted ?? this.isDeleted,
        isSample: isSample,
      );

  Map<String, dynamic> toJson() => {
        'photoId': photoId,
        'dayKey': dayKey,
        'capturedAtUtc': capturedAtUtc.toIso8601String(),
        'timeSource': timeSource,
        'note': note,
        'mood': mood.id,
        'tags': tags,
        'aspectRatio': aspectRatio,
        'qualityHigh': qualityHigh,
        'localPath': localPath,
        'thumbPath': thumbPath,
        'width': width,
        'height': height,
        'sizeBytes': sizeBytes,
        'sha256': sha256,
        'deviceModel': deviceModel,
        'lensLabel': lensLabel,
        'focalLengthMm': focalLengthMm,
        'iso': iso,
        'shutterSpeed': shutterSpeed,
        'evBias': evBias,
        'gradientA': gradientA,
        'gradientB': gradientB,
        'syncState': syncState.id,
        'driveFileId': driveFileId,
        'isDeleted': isDeleted,
        'isSample': isSample,
      };

  factory PhotoItem.fromJson(Map<String, dynamic> json) => PhotoItem(
        photoId: json['photoId'] as String,
        dayKey: json['dayKey'] as String,
        capturedAtUtc: DateTime.tryParse(json['capturedAtUtc'] as String? ?? '') ?? DateTime.now().toUtc(),
        timeSource: json['timeSource'] as String? ?? 'device_clock',
        note: json['note'] as String? ?? '',
        mood: MoodType.fromId(json['mood'] as String?),
        tags: (json['tags'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        aspectRatio: json['aspectRatio'] as String? ?? '4:3',
        qualityHigh: json['qualityHigh'] as bool? ?? true,
        localPath: json['localPath'] as String?,
        thumbPath: json['thumbPath'] as String?,
        width: json['width'] as int? ?? 4032,
        height: json['height'] as int? ?? 3024,
        sizeBytes: json['sizeBytes'] as int? ?? 0,
        sha256: json['sha256'] as String? ?? '',
        deviceModel: json['deviceModel'] as String? ?? 'DUVANSI Camera',
        lensLabel: json['lensLabel'] as String? ?? '1x',
        focalLengthMm: json['focalLengthMm'] as int? ?? 24,
        iso: json['iso'] as int? ?? 80,
        shutterSpeed: json['shutterSpeed'] as String? ?? '1/120',
        evBias: (json['evBias'] as num?)?.toDouble() ?? 0.0,
        gradientA: json['gradientA'] as int? ?? 0xFF00A8FF,
        gradientB: json['gradientB'] as int? ?? 0xFF8445FF,
        syncState: SyncState.fromId(json['syncState'] as String?),
        driveFileId: json['driveFileId'] as String?,
        isDeleted: json['isDeleted'] as bool? ?? false,
        isSample: json['isSample'] as bool? ?? false,
      );
}

class DayEntry {
  const DayEntry({
    required this.dayKey,
    this.coverPhotoId,
    this.dailyNote = '',
    this.mood = MoodType.chill,
    this.tags = const [],
    required this.updatedAtUtc,
  });

  final String dayKey;
  final String? coverPhotoId;
  final String dailyNote;
  final MoodType mood;
  final List<String> tags;
  final DateTime updatedAtUtc;

  DayEntry copyWith({
    String? coverPhotoId,
    String? dailyNote,
    MoodType? mood,
    List<String>? tags,
    DateTime? updatedAtUtc,
  }) =>
      DayEntry(
        dayKey: dayKey,
        coverPhotoId: coverPhotoId ?? this.coverPhotoId,
        dailyNote: dailyNote ?? this.dailyNote,
        mood: mood ?? this.mood,
        tags: tags ?? this.tags,
        updatedAtUtc: updatedAtUtc ?? DateTime.now().toUtc(),
      );

  Map<String, dynamic> toJson() => {
        'dayKey': dayKey,
        'coverPhotoId': coverPhotoId,
        'dailyNote': dailyNote,
        'mood': mood.id,
        'tags': tags,
        'updatedAtUtc': updatedAtUtc.toIso8601String(),
      };

  factory DayEntry.fromJson(Map<String, dynamic> json) => DayEntry(
        dayKey: json['dayKey'] as String,
        coverPhotoId: json['coverPhotoId'] as String?,
        dailyNote: json['dailyNote'] as String? ?? '',
        mood: MoodType.fromId(json['mood'] as String?),
        tags: (json['tags'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        updatedAtUtc: DateTime.tryParse(json['updatedAtUtc'] as String? ?? '') ?? DateTime.now().toUtc(),
      );
}

class UserProfile {
  const UserProfile({
    required this.displayName,
    required this.handle,
    this.vibeId = 'ocean',
    required this.createdAtUtc,
  });

  final String displayName;
  final String handle;
  final String vibeId;
  final DateTime createdAtUtc;

  UserProfile copyWith({
    String? displayName,
    String? handle,
    String? vibeId,
  }) =>
      UserProfile(
        displayName: displayName ?? this.displayName,
        handle: handle ?? this.handle,
        vibeId: vibeId ?? this.vibeId,
        createdAtUtc: createdAtUtc,
      );

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'handle': handle,
        'vibeId': vibeId,
        'createdAtUtc': createdAtUtc.toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        displayName: json['displayName'] as String? ?? '',
        handle: json['handle'] as String? ?? '',
        vibeId: json['vibeId'] as String? ?? 'ocean',
        createdAtUtc: DateTime.tryParse(json['createdAtUtc'] as String? ?? '') ?? DateTime.now().toUtc(),
      );
}

class AppSettings {
  const AppSettings({
    this.storageMode = StorageMode.privateVault,
    this.themeModeIndex = 0, // 0 system, 1 light, 2 dark
    this.reminder1Enabled = true,
    this.reminder1Hour = 20,
    this.reminder1Minute = 0,
    this.reminder2Enabled = true,
    this.reminder2Hour = 22,
    this.reminder2Minute = 30,
    this.driveConnected = false,
    this.driveEmail,
    this.wifiOnlySync = true,
    this.autoSyncEnabled = true,
    this.defaultQualityHigh = true,
    this.gridEnabled = true,
    this.hapticsEnabled = true,
    this.lastSyncUtc,
  });

  final StorageMode storageMode;
  final int themeModeIndex;
  final bool reminder1Enabled;
  final int reminder1Hour;
  final int reminder1Minute;
  final bool reminder2Enabled;
  final int reminder2Hour;
  final int reminder2Minute;
  final bool driveConnected;
  final String? driveEmail;
  final bool wifiOnlySync;
  final bool autoSyncEnabled;
  final bool defaultQualityHigh;
  final bool gridEnabled;
  final bool hapticsEnabled;
  final DateTime? lastSyncUtc;

  ThemeMode get themeMode => switch (themeModeIndex) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  AppSettings copyWith({
    StorageMode? storageMode,
    int? themeModeIndex,
    bool? reminder1Enabled,
    int? reminder1Hour,
    int? reminder1Minute,
    bool? reminder2Enabled,
    int? reminder2Hour,
    int? reminder2Minute,
    bool? driveConnected,
    String? driveEmail,
    bool? wifiOnlySync,
    bool? autoSyncEnabled,
    bool? defaultQualityHigh,
    bool? gridEnabled,
    bool? hapticsEnabled,
    DateTime? lastSyncUtc,
  }) =>
      AppSettings(
        storageMode: storageMode ?? this.storageMode,
        themeModeIndex: themeModeIndex ?? this.themeModeIndex,
        reminder1Enabled: reminder1Enabled ?? this.reminder1Enabled,
        reminder1Hour: reminder1Hour ?? this.reminder1Hour,
        reminder1Minute: reminder1Minute ?? this.reminder1Minute,
        reminder2Enabled: reminder2Enabled ?? this.reminder2Enabled,
        reminder2Hour: reminder2Hour ?? this.reminder2Hour,
        reminder2Minute: reminder2Minute ?? this.reminder2Minute,
        driveConnected: driveConnected ?? this.driveConnected,
        driveEmail: driveEmail ?? this.driveEmail,
        wifiOnlySync: wifiOnlySync ?? this.wifiOnlySync,
        autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
        defaultQualityHigh: defaultQualityHigh ?? this.defaultQualityHigh,
        gridEnabled: gridEnabled ?? this.gridEnabled,
        hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
        lastSyncUtc: lastSyncUtc ?? this.lastSyncUtc,
      );

  Map<String, dynamic> toJson() => {
        'storageMode': storageMode.id,
        'themeModeIndex': themeModeIndex,
        'reminder1Enabled': reminder1Enabled,
        'reminder1Hour': reminder1Hour,
        'reminder1Minute': reminder1Minute,
        'reminder2Enabled': reminder2Enabled,
        'reminder2Hour': reminder2Hour,
        'reminder2Minute': reminder2Minute,
        'driveConnected': driveConnected,
        'driveEmail': driveEmail,
        'wifiOnlySync': wifiOnlySync,
        'autoSyncEnabled': autoSyncEnabled,
        'defaultQualityHigh': defaultQualityHigh,
        'gridEnabled': gridEnabled,
        'hapticsEnabled': hapticsEnabled,
        'lastSyncUtc': lastSyncUtc?.toIso8601String(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        storageMode: StorageMode.fromId(json['storageMode'] as String?),
        themeModeIndex: json['themeModeIndex'] as int? ?? 0,
        reminder1Enabled: json['reminder1Enabled'] as bool? ?? true,
        reminder1Hour: json['reminder1Hour'] as int? ?? 20,
        reminder1Minute: json['reminder1Minute'] as int? ?? 0,
        reminder2Enabled: json['reminder2Enabled'] as bool? ?? true,
        reminder2Hour: json['reminder2Hour'] as int? ?? 22,
        reminder2Minute: json['reminder2Minute'] as int? ?? 30,
        driveConnected: json['driveConnected'] as bool? ?? false,
        driveEmail: json['driveEmail'] as String?,
        wifiOnlySync: json['wifiOnlySync'] as bool? ?? true,
        autoSyncEnabled: json['autoSyncEnabled'] as bool? ?? true,
        defaultQualityHigh: json['defaultQualityHigh'] as bool? ?? true,
        gridEnabled: json['gridEnabled'] as bool? ?? true,
        hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
        lastSyncUtc: DateTime.tryParse(json['lastSyncUtc'] as String? ?? ''),
      );
}

String formatDayKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseDayKey(String dayKey) {
  final parts = dayKey.split('-');
  if (parts.length != 3) return DateTime.now();
  return DateTime(
    int.tryParse(parts[0]) ?? 2027,
    int.tryParse(parts[1]) ?? 1,
    int.tryParse(parts[2]) ?? 1,
  );
}
