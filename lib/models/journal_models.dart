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
  privateVault('private_vault', 'Trong app'),
  vaultAndAlbum('vault_and_album', 'Album 2027');

  const StorageMode(this.id, this.label);
  final String id;
  final String label;

  static StorageMode fromId(String? id) =>
      id == vaultAndAlbum.id ? vaultAndAlbum : privateVault;
}

enum SyncState {
  pending('pending', 'Chờ đồng bộ'),
  uploading('uploading', 'Đang tải lên'),
  synced('synced', 'Đã đồng bộ'),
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
  });

  final String label;
  final double zoomRatio;
  final int focalLengthMm;
}

/// Hardware optimization runs silently under the hood without cluttering the UI.
class DeviceProfile {
  const DeviceProfile({
    required this.id,
    required this.lenses,
    required this.supportsRaw,
    required this.supportsHeif,
  });

  final String id;
  final List<LensPreset> lenses;
  final bool supportsRaw;
  final bool supportsHeif;

  static const DeviceProfile vivoX200Pro = DeviceProfile(
    id: 'vivo_x200_pro',
    lenses: [
      LensPreset(label: '0.6x', zoomRatio: 0.6, focalLengthMm: 15),
      LensPreset(label: '1x', zoomRatio: 1.0, focalLengthMm: 23),
      LensPreset(label: '2x', zoomRatio: 2.0, focalLengthMm: 46),
      LensPreset(label: '3.7x', zoomRatio: 3.7, focalLengthMm: 85),
      LensPreset(label: '10x', zoomRatio: 10.0, focalLengthMm: 230),
    ],
    supportsRaw: true,
    supportsHeif: true,
  );

  static const DeviceProfile iphone14ProMax = DeviceProfile(
    id: 'iphone_14_pm',
    lenses: [
      LensPreset(label: '0.5x', zoomRatio: 0.5, focalLengthMm: 13),
      LensPreset(label: '1x', zoomRatio: 1.0, focalLengthMm: 24),
      LensPreset(label: '2x', zoomRatio: 2.0, focalLengthMm: 48),
      LensPreset(label: '3x', zoomRatio: 3.0, focalLengthMm: 77),
      LensPreset(label: '10x', zoomRatio: 10.0, focalLengthMm: 240),
    ],
    supportsRaw: true,
    supportsHeif: true,
  );

  static const DeviceProfile genericFallback = DeviceProfile(
    id: 'generic_fallback',
    lenses: [
      LensPreset(label: '0.5x', zoomRatio: 0.5, focalLengthMm: 14),
      LensPreset(label: '1x', zoomRatio: 1.0, focalLengthMm: 24),
      LensPreset(label: '2x', zoomRatio: 2.0, focalLengthMm: 48),
      LensPreset(label: '5x', zoomRatio: 5.0, focalLengthMm: 120),
      LensPreset(label: '10x', zoomRatio: 10.0, focalLengthMm: 240),
    ],
    supportsRaw: false,
    supportsHeif: false,
  );
}

class CameraFilterPreset {
  const CameraFilterPreset({
    required this.id,
    required this.label,
    required this.swatch,
    required this.matrix,
    this.category = 'film',
    this.badge,
  });

  final String id;
  final String label;
  final List<Color> swatch;
  final List<double> matrix;
  final String category; // 'base', 'fuji', 'film', 'mood'
  final String? badge;

  bool get isFuji => category == 'fuji';

  static CameraFilterPreset byId(String id) =>
      all.firstWhere((f) => f.id == id, orElse: () => all.first);

  static const List<CameraFilterPreset> all = [
    CameraFilterPreset(
      id: 'original',
      label: 'Gốc',
      category: 'base',
      swatch: [Color(0xFF8FF0FF), Color(0xFF1D2FD1)],
      matrix: [
        1, 0, 0, 0, 0,
        0, 1, 0, 0, 0,
        0, 0, 1, 0, 0,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_classic_chrome',
      label: 'Classic Chrome',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFF7CA4A8), Color(0xFF3E4E56)],
      matrix: [
        0.92, 0.14, -0.02, 0, 4,
        0.04, 0.9, 0.06, 0, 2,
        -0.02, 0.12, 0.86, 0, 8,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_velvia',
      label: 'Velvia',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFF28C76F), Color(0xFF1D52E6)],
      matrix: [
        1.26, -0.08, -0.04, 0, -10,
        -0.06, 1.24, -0.04, 0, -8,
        -0.04, -0.06, 1.28, 0, -6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_provia',
      label: 'Provia',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFF56CCF2), Color(0xFF2F80ED)],
      matrix: [
        1.08, -0.02, 0, 0, 2,
        -0.01, 1.07, 0.01, 0, 2,
        0, 0.02, 1.09, 0, 4,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_classic_neg',
      label: 'Classic Neg',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFFE07A5F), Color(0xFF3D5A5E)],
      matrix: [
        1.14, 0.06, -0.06, 0, 2,
        -0.02, 1.0, 0.08, 0, -2,
        -0.08, 0.14, 0.9, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_astia',
      label: 'Astia',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFFFFC3A0), Color(0xFFFFAFBD)],
      matrix: [
        1.1, 0.03, 0, 0, 8,
        0.02, 1.04, 0.02, 0, 6,
        0.02, 0.04, 1.04, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_eterna',
      label: 'Eterna',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFF6B8E9B), Color(0xFF2C3E50)],
      matrix: [
        0.82, 0.14, 0.06, 0, 10,
        0.06, 0.86, 0.1, 0, 12,
        0.04, 0.12, 0.88, 0, 16,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_acros',
      label: 'Acros',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFFF2F4F8), Color(0xFF151820)],
      matrix: [
        0.38, 0.68, 0.1, 0, -14,
        0.38, 0.68, 0.1, 0, -14,
        0.38, 0.68, 0.1, 0, -14,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'fuji_nostalgic_neg',
      label: 'Nostalgic Neg',
      category: 'fuji',
      badge: 'FUJI',
      swatch: [Color(0xFFF6AE63), Color(0xFF7A4E3A)],
      matrix: [
        1.14, 0.1, -0.02, 0, 10,
        0.04, 0.96, 0.02, 0, 6,
        -0.04, 0.06, 0.82, 0, 2,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'leica_vivid',
      label: 'Leica Vivid',
      category: 'leica',
      badge: 'LEICA',
      swatch: [Color(0xFFE53935), Color(0xFF263238)],
      matrix: [
        1.2, -0.06, -0.02, 0, -6,
        -0.04, 1.16, -0.02, 0, -6,
        -0.02, -0.04, 1.18, 0, -4,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'leica_natural',
      label: 'Leica Natural',
      category: 'leica',
      badge: 'LEICA',
      swatch: [Color(0xFFBCAAA4), Color(0xFF3E2723)],
      matrix: [
        1.05, 0.02, -0.01, 0, 0,
        0.01, 1.02, 0, 0, 0,
        -0.02, 0.03, 0.98, 0, 2,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'leica_mono',
      label: 'Monochrom',
      category: 'leica',
      badge: 'LEICA',
      swatch: [Color(0xFFE0E0E0), Color(0xFF0A0A0D)],
      matrix: [
        0.42, 0.62, 0.14, 0, -22,
        0.42, 0.62, 0.14, 0, -22,
        0.42, 0.62, 0.14, 0, -22,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'leica_brass',
      label: 'Leica Brass',
      category: 'leica',
      badge: 'LEICA',
      swatch: [Color(0xFFD4AF37), Color(0xFF3B2F2F)],
      matrix: [
        1.12, 0.08, -0.04, 0, 6,
        0.04, 1.02, -0.02, 0, 2,
        -0.04, 0.02, 0.82, 0, -6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'ricoh_positive',
      label: 'Positive Film',
      category: 'ricoh',
      badge: 'GR',
      swatch: [Color(0xFF4E8C7F), Color(0xFF1F2D36)],
      matrix: [
        1.18, 0.04, -0.08, 0, -10,
        -0.02, 1.12, 0.02, 0, -6,
        -0.06, 0.08, 1.02, 0, -8,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'ricoh_hibw',
      label: 'Hi-Contrast BW',
      category: 'ricoh',
      badge: 'GR',
      swatch: [Color(0xFFFFFFFF), Color(0xFF000000)],
      matrix: [
        0.46, 0.72, 0.16, 0, -36,
        0.46, 0.72, 0.16, 0, -36,
        0.46, 0.72, 0.16, 0, -36,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'ricoh_retro',
      label: 'GR Retro Green',
      category: 'ricoh',
      badge: 'GR',
      swatch: [Color(0xFF7FA682), Color(0xFF283B2E)],
      matrix: [
        0.92, 0.08, 0.02, 0, 4,
        0.04, 1.08, 0.04, 0, 8,
        0.02, 0.08, 0.88, 0, 2,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'sony_fl',
      label: 'Sony FL Film',
      category: 'sony',
      badge: 'SONY',
      swatch: [Color(0xFF6A8CAF), Color(0xFF364156)],
      matrix: [
        1.06, 0.04, -0.04, 0, 6,
        -0.02, 1.04, 0.04, 0, 4,
        -0.04, 0.06, 1.1, 0, 10,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'sony_in',
      label: 'Sony IN Instant',
      category: 'sony',
      badge: 'SONY',
      swatch: [Color(0xFFC9ADA7), Color(0xFF4A4E69)],
      matrix: [
        0.92, 0.1, 0.04, 0, 14,
        0.04, 0.9, 0.06, 0, 14,
        0.02, 0.08, 0.88, 0, 18,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'sony_nt',
      label: 'Sony NT Soft',
      category: 'sony',
      badge: 'SONY',
      swatch: [Color(0xFF9FB8AD), Color(0xFF47585C)],
      matrix: [
        0.96, 0.05, 0.02, 0, 4,
        0.02, 0.98, 0.02, 0, 4,
        0.02, 0.04, 0.96, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'kodak_gold',
      label: 'Kodak Gold',
      category: 'kodak',
      badge: 'KODAK',
      swatch: [Color(0xFFFFE066), Color(0xFFE68A00)],
      matrix: [
        1.16, 0.08, 0, 0, 8,
        0.04, 1.06, -0.02, 0, 4,
        -0.02, 0.04, 0.8, 0, -8,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'kodak_portra',
      label: 'Portra 400',
      category: 'kodak',
      badge: 'KODAK',
      swatch: [Color(0xFFF5CBA7), Color(0xFFA98467)],
      matrix: [
        1.08, 0.06, 0.02, 0, 10,
        0.02, 1.02, 0.02, 0, 8,
        0, 0.04, 0.92, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'kodak_ektar',
      label: 'Ektar 100',
      category: 'kodak',
      badge: 'KODAK',
      swatch: [Color(0xFFFF6B6B), Color(0xFF2B6CB0)],
      matrix: [
        1.24, -0.06, -0.04, 0, -8,
        -0.04, 1.16, -0.02, 0, -6,
        -0.04, -0.04, 1.22, 0, -4,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'kodak_trix',
      label: 'Tri-X 400',
      category: 'kodak',
      badge: 'KODAK',
      swatch: [Color(0xFFDADDE5), Color(0xFF1F232B)],
      matrix: [
        0.36, 0.62, 0.14, 0, -10,
        0.36, 0.62, 0.14, 0, -10,
        0.36, 0.62, 0.14, 0, -10,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'nikon_rich',
      label: 'Nikon Rich',
      category: 'nikon',
      badge: 'NIKON',
      swatch: [Color(0xFFFFC107), Color(0xFF263238)],
      matrix: [
        1.14, 0.04, -0.02, 0, 4,
        0.02, 1.08, 0, 0, 2,
        -0.04, 0.02, 0.94, 0, -4,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'nikon_bleach',
      label: 'Bleach Bypass',
      category: 'nikon',
      badge: 'NIKON',
      swatch: [Color(0xFF90A4AE), Color(0xFF212121)],
      matrix: [
        0.78, 0.28, 0.1, 0, -16,
        0.22, 0.82, 0.12, 0, -16,
        0.2, 0.26, 0.72, 0, -14,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'hasselblad_hncs',
      label: 'HNCS Natural',
      category: 'nikon',
      badge: 'HASS',
      swatch: [Color(0xFFFF7043), Color(0xFF1E88E5)],
      matrix: [
        1.06, 0.02, -0.01, 0, 3,
        0.01, 1.04, 0.01, 0, 2,
        -0.01, 0.02, 1.05, 0, 3,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'cine_teal',
      label: 'Teal & Orange',
      category: 'nikon',
      badge: 'CINE',
      swatch: [Color(0xFFFF9F43), Color(0xFF00A8B5)],
      matrix: [
        1.18, 0.04, -0.08, 0, 4,
        0.02, 1.0, 0.06, 0, 2,
        -0.1, 0.14, 1.16, 0, 10,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'warm',
      label: 'Film Ấm',
      category: 'mood',
      swatch: [Color(0xFFFFD07B), Color(0xFFE07B39)],
      matrix: [
        1.12, 0.04, 0, 0, 12,
        0.02, 1.04, 0, 0, 6,
        0, 0, 0.88, 0, -6,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'vintage',
      label: 'Cổ Điển',
      category: 'mood',
      swatch: [Color(0xFFE6C99E), Color(0xFF8C6B4E)],
      matrix: [
        0.95, 0.12, 0.05, 0, 18,
        0.06, 0.9, 0.04, 0, 14,
        0.02, 0.08, 0.78, 0, 10,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'cool',
      label: 'Mát Dịu',
      category: 'mood',
      swatch: [Color(0xFF9BE7FF), Color(0xFF396AFC)],
      matrix: [
        0.9, 0, 0.04, 0, -4,
        0, 1.02, 0.06, 0, 4,
        0, 0.06, 1.14, 0, 12,
        0, 0, 0, 1, 0,
      ],
    ),
    CameraFilterPreset(
      id: 'rosy',
      label: 'Hồng Phấn',
      category: 'mood',
      swatch: [Color(0xFFFFB8DA), Color(0xFFB36BFF)],
      matrix: [
        1.12, 0.04, 0.06, 0, 10,
        0, 0.96, 0.04, 0, 4,
        0.04, 0, 1.08, 0, 10,
        0, 0, 0, 1, 0,
      ],
    ),
  ];
}

class ReminderRule {
  const ReminderRule({
    required this.id,
    required this.hour,
    required this.minute,
    required this.message,
    this.enabled = true,
  });

  final String id;
  final int hour;
  final int minute;
  final String message;
  final bool enabled;

  String get formattedTime =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  ReminderRule copyWith({
    int? hour,
    int? minute,
    String? message,
    bool? enabled,
  }) =>
      ReminderRule(
        id: id,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        message: message ?? this.message,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'message': message,
        'enabled': enabled,
      };

  factory ReminderRule.fromJson(Map<String, dynamic> json) => ReminderRule(
        id: json['id'] as String? ?? 'rem_${DateTime.now().millisecondsSinceEpoch}',
        hour: (json['hour'] as num?)?.toInt() ?? 20,
        minute: (json['minute'] as num?)?.toInt() ?? 0,
        message: json['message'] as String? ?? 'Lưu khoảnh khắc hôm nay nhé.',
        enabled: json['enabled'] as bool? ?? true,
      );

  static const List<ReminderRule> defaults = [
    ReminderRule(
      id: 'rem_default_1',
      hour: 20,
      minute: 0,
      message: 'Hôm nay bạn chưa chụp tấm nào.',
    ),
    ReminderRule(
      id: 'rem_default_2',
      hour: 22,
      minute: 30,
      message: 'Sắp hết ngày rồi, chụp nhanh 1 tấm nhé!',
    ),
  ];
}

class PhotoItem {
  const PhotoItem({
    required this.photoId,
    required this.dayKey,
    required this.capturedAtUtc,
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
    this.lensLabel = '1x',
    this.focalLengthMm = 24,
    this.iso = 80,
    this.shutterSpeed = '1/120',
    this.evBias = 0.0,
    this.latitude,
    this.longitude,
    this.locationLabel,
    this.gradientA = 0xFF00A8FF,
    this.gradientB = 0xFF8445FF,
    this.syncState = SyncState.pending,
    this.driveFileId,
    this.isDeleted = false,
    this.isSample = false,
    this.filterId = 'original',
    this.isLivePhoto = false,
    this.liveVideoPath,
    this.isVideo = false,
    this.videoPath,
    this.durationMs = 0,
    this.isMakeup = false,
  });

  final String photoId;
  final String dayKey;
  final DateTime capturedAtUtc;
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
  final String lensLabel;
  final int focalLengthMm;
  final int iso;
  final String shutterSpeed;
  final double evBias;
  final double? latitude;
  final double? longitude;
  final String? locationLabel;
  final int gradientA;
  final int gradientB;
  final SyncState syncState;
  final String? driveFileId;
  final bool isDeleted;
  final bool isSample;
  final String filterId;
  final bool isLivePhoto;
  final String? liveVideoPath;
  final bool isVideo;
  final String? videoPath;
  final int durationMs;
  final bool isMakeup;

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
        lensLabel: lensLabel,
        focalLengthMm: focalLengthMm,
        iso: iso,
        shutterSpeed: shutterSpeed,
        evBias: evBias,
        latitude: latitude,
        longitude: longitude,
        locationLabel: locationLabel,
        gradientA: gradientA,
        gradientB: gradientB,
        syncState: syncState ?? this.syncState,
        driveFileId: driveFileId ?? this.driveFileId,
        isDeleted: isDeleted ?? this.isDeleted,
        isSample: isSample,
        filterId: filterId,
        isLivePhoto: isLivePhoto,
        liveVideoPath: liveVideoPath,
        isVideo: isVideo,
        videoPath: videoPath,
        durationMs: durationMs,
        isMakeup: isMakeup,
      );

  Map<String, dynamic> toJson() => {
        'photoId': photoId,
        'dayKey': dayKey,
        'capturedAtUtc': capturedAtUtc.toIso8601String(),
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
        'lensLabel': lensLabel,
        'focalLengthMm': focalLengthMm,
        'iso': iso,
        'shutterSpeed': shutterSpeed,
        'evBias': evBias,
        'latitude': latitude,
        'longitude': longitude,
        'locationLabel': locationLabel,
        'gradientA': gradientA,
        'gradientB': gradientB,
        'syncState': syncState.id,
        'driveFileId': driveFileId,
        'isDeleted': isDeleted,
        'isSample': isSample,
        'filterId': filterId,
        'isLivePhoto': isLivePhoto,
        'liveVideoPath': liveVideoPath,
        'isVideo': isVideo,
        'videoPath': videoPath,
        'durationMs': durationMs,
        'isMakeup': isMakeup,
      };

  factory PhotoItem.fromJson(Map<String, dynamic> json) => PhotoItem(
        photoId: json['photoId'] as String,
        dayKey: json['dayKey'] as String,
        capturedAtUtc:
            DateTime.tryParse(json['capturedAtUtc'] as String? ?? '') ?? DateTime.now().toUtc(),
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
        lensLabel: json['lensLabel'] as String? ?? '1x',
        focalLengthMm: json['focalLengthMm'] as int? ?? 24,
        iso: json['iso'] as int? ?? 80,
        shutterSpeed: json['shutterSpeed'] as String? ?? '1/120',
        evBias: (json['evBias'] as num?)?.toDouble() ?? 0.0,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        locationLabel: json['locationLabel'] as String?,
        gradientA: json['gradientA'] as int? ?? 0xFF00A8FF,
        gradientB: json['gradientB'] as int? ?? 0xFF8445FF,
        syncState: SyncState.fromId(json['syncState'] as String?),
        driveFileId: json['driveFileId'] as String?,
        isDeleted: json['isDeleted'] as bool? ?? false,
        isSample: json['isSample'] as bool? ?? false,
        filterId: json['filterId'] as String? ?? 'original',
        isLivePhoto: json['isLivePhoto'] as bool? ?? false,
        liveVideoPath: json['liveVideoPath'] as String?,
        isVideo: json['isVideo'] as bool? ?? false,
        videoPath: json['videoPath'] as String?,
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
        isMakeup: json['isMakeup'] as bool? ?? false,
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
        updatedAtUtc:
            DateTime.tryParse(json['updatedAtUtc'] as String? ?? '') ?? DateTime.now().toUtc(),
      );
}

class UserProfile {
  const UserProfile({
    this.displayName = 'Bạn',
    this.handle = 'duvansi',
    this.vibeId = 'ocean',
    this.avatarPath,
    required this.createdAtUtc,
  });

  final String displayName;
  final String handle;
  final String vibeId;
  final String? avatarPath;
  final DateTime createdAtUtc;

  UserProfile copyWith({
    String? displayName,
    String? handle,
    String? vibeId,
    String? avatarPath,
    bool clearAvatar = false,
  }) =>
      UserProfile(
        displayName: displayName ?? this.displayName,
        handle: handle ?? this.handle,
        vibeId: vibeId ?? this.vibeId,
        avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
        createdAtUtc: createdAtUtc,
      );

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'handle': handle,
        'vibeId': vibeId,
        'avatarPath': avatarPath,
        'createdAtUtc': createdAtUtc.toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        displayName: json['displayName'] as String? ?? 'Bạn',
        handle: json['handle'] as String? ?? 'duvansi',
        vibeId: json['vibeId'] as String? ?? 'ocean',
        avatarPath: json['avatarPath'] as String?,
        createdAtUtc:
            DateTime.tryParse(json['createdAtUtc'] as String? ?? '') ?? DateTime.now().toUtc(),
      );
}

class AppSettings {
  const AppSettings({
    this.storageMode = StorageMode.privateVault,
    this.themeModeIndex = 0,
    this.reminders = ReminderRule.defaults,
    this.saveLocation = true,
    this.driveConnected = false,
    this.driveEmail,
    this.wifiOnlySync = true,
    this.defaultQualityHigh = true,
    this.gridEnabled = true,
    this.lastSyncUtc,
    this.permissionsPrompted = false,
    this.livePhotoEnabled = false,
    this.lastFilterId = 'original',
    this.lastFilterCategory = 'all',
    this.lastAspectRatio = '4:3',
    this.lastFlashMode = 'auto',
    this.lastTimerSec = 0,
    this.lastEvBias = 0.0,
    this.lastZoomRatio = 1.0,
    this.lastCameraMode = 'photo',
    this.lastFrontCamera = false,
  });

  final StorageMode storageMode;
  final int themeModeIndex;
  final List<ReminderRule> reminders;
  final bool saveLocation;
  final bool driveConnected;
  final String? driveEmail;
  final bool wifiOnlySync;
  final bool defaultQualityHigh;
  final bool gridEnabled;
  final DateTime? lastSyncUtc;
  final bool permissionsPrompted;
  final bool livePhotoEnabled;
  final String lastFilterId;
  final String lastFilterCategory;
  final String lastAspectRatio;
  final String lastFlashMode;
  final int lastTimerSec;
  final double lastEvBias;
  final double lastZoomRatio;
  final String lastCameraMode;
  final bool lastFrontCamera;

  ThemeMode get themeMode => switch (themeModeIndex) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  AppSettings copyWith({
    StorageMode? storageMode,
    int? themeModeIndex,
    List<ReminderRule>? reminders,
    bool? saveLocation,
    bool? driveConnected,
    String? driveEmail,
    bool? wifiOnlySync,
    bool? defaultQualityHigh,
    bool? gridEnabled,
    DateTime? lastSyncUtc,
    bool? permissionsPrompted,
    bool? livePhotoEnabled,
    String? lastFilterId,
    String? lastFilterCategory,
    String? lastAspectRatio,
    String? lastFlashMode,
    int? lastTimerSec,
    double? lastEvBias,
    double? lastZoomRatio,
    String? lastCameraMode,
    bool? lastFrontCamera,
  }) =>
      AppSettings(
        storageMode: storageMode ?? this.storageMode,
        themeModeIndex: themeModeIndex ?? this.themeModeIndex,
        reminders: reminders ?? this.reminders,
        saveLocation: saveLocation ?? this.saveLocation,
        driveConnected: driveConnected ?? this.driveConnected,
        driveEmail: driveEmail ?? this.driveEmail,
        wifiOnlySync: wifiOnlySync ?? this.wifiOnlySync,
        defaultQualityHigh: defaultQualityHigh ?? this.defaultQualityHigh,
        gridEnabled: gridEnabled ?? this.gridEnabled,
        lastSyncUtc: lastSyncUtc ?? this.lastSyncUtc,
        permissionsPrompted: permissionsPrompted ?? this.permissionsPrompted,
        livePhotoEnabled: livePhotoEnabled ?? this.livePhotoEnabled,
        lastFilterId: lastFilterId ?? this.lastFilterId,
        lastFilterCategory: lastFilterCategory ?? this.lastFilterCategory,
        lastAspectRatio: lastAspectRatio ?? this.lastAspectRatio,
        lastFlashMode: lastFlashMode ?? this.lastFlashMode,
        lastTimerSec: lastTimerSec ?? this.lastTimerSec,
        lastEvBias: lastEvBias ?? this.lastEvBias,
        lastZoomRatio: lastZoomRatio ?? this.lastZoomRatio,
        lastCameraMode: lastCameraMode ?? this.lastCameraMode,
        lastFrontCamera: lastFrontCamera ?? this.lastFrontCamera,
      );

  Map<String, dynamic> toJson() => {
        'storageMode': storageMode.id,
        'themeModeIndex': themeModeIndex,
        'reminders': reminders.map((r) => r.toJson()).toList(),
        'saveLocation': saveLocation,
        'driveConnected': driveConnected,
        'driveEmail': driveEmail,
        'wifiOnlySync': wifiOnlySync,
        'defaultQualityHigh': defaultQualityHigh,
        'gridEnabled': gridEnabled,
        'lastSyncUtc': lastSyncUtc?.toIso8601String(),
        'permissionsPrompted': permissionsPrompted,
        'livePhotoEnabled': livePhotoEnabled,
        'lastFilterId': lastFilterId,
        'lastFilterCategory': lastFilterCategory,
        'lastAspectRatio': lastAspectRatio,
        'lastFlashMode': lastFlashMode,
        'lastTimerSec': lastTimerSec,
        'lastEvBias': lastEvBias,
        'lastZoomRatio': lastZoomRatio,
        'lastCameraMode': lastCameraMode,
        'lastFrontCamera': lastFrontCamera,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final remList = json['reminders'];
    List<ReminderRule> parsedReminders;
    if (remList is List<dynamic> && remList.isNotEmpty) {
      parsedReminders = remList
          .whereType<Map<String, dynamic>>()
          .map(ReminderRule.fromJson)
          .toList();
    } else {
      parsedReminders = ReminderRule.defaults;
    }
    return AppSettings(
      storageMode: StorageMode.fromId(json['storageMode'] as String?),
      themeModeIndex: json['themeModeIndex'] as int? ?? 0,
      reminders: parsedReminders,
      saveLocation: json['saveLocation'] as bool? ?? true,
      driveConnected: json['driveConnected'] as bool? ?? false,
      driveEmail: json['driveEmail'] as String?,
      wifiOnlySync: json['wifiOnlySync'] as bool? ?? true,
      defaultQualityHigh: json['defaultQualityHigh'] as bool? ?? true,
      gridEnabled: json['gridEnabled'] as bool? ?? true,
      lastSyncUtc: DateTime.tryParse(json['lastSyncUtc'] as String? ?? ''),
      permissionsPrompted: json['permissionsPrompted'] as bool? ?? false,
      livePhotoEnabled: json['livePhotoEnabled'] as bool? ?? false,
      lastFilterId: json['lastFilterId'] as String? ?? 'original',
      lastFilterCategory: json['lastFilterCategory'] as String? ?? 'all',
      lastAspectRatio: json['lastAspectRatio'] as String? ?? '4:3',
      lastFlashMode: json['lastFlashMode'] as String? ?? 'auto',
      lastTimerSec: (json['lastTimerSec'] as num?)?.toInt() ?? 0,
      lastEvBias: (json['lastEvBias'] as num?)?.toDouble() ?? 0.0,
      lastZoomRatio: (json['lastZoomRatio'] as num?)?.toDouble() ?? 1.0,
      lastCameraMode: json['lastCameraMode'] as String? ?? 'photo',
      lastFrontCamera: json['lastFrontCamera'] as bool? ?? false,
    );
  }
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

String formatDurationMs(int durationMs) {
  final totalSec = (durationMs / 1000).round().clamp(0, 36000);
  final m = totalSec ~/ 60;
  final s = totalSec % 60;
  return '${m.toString().padLeft(1, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Folds Vietnamese diacritics to lowercase ASCII for forgiving keyword search.
String foldVietnamese(String input) {
  var s = input.toLowerCase();
  const pairs = <String, String>{
    'àáảãạăằắẳẵặâầấẩẫậ': 'a',
    'èéẻẽẹêềếểễệ': 'e',
    'ìíỉĩị': 'i',
    'òóỏõọôồốổỗộơờớởỡợ': 'o',
    'ùúủũụưừứửữự': 'u',
    'ỳýỷỹỵ': 'y',
    'đ': 'd',
  };
  pairs.forEach((chars, replacement) {
    for (var i = 0; i < chars.length; i++) {
      s = s.replaceAll(chars[i], replacement);
    }
  });
  return s.trim();
}
