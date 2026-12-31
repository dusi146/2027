import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import 'photo_file_loader_stub.dart'
    if (dart.library.io) 'photo_file_loader_io.dart';

/// Displays the real local vault photo (when captured on native hardware)
/// or a rich luminous gradient artwork for web/sample previews.
class PhotoArt extends StatelessWidget {
  const PhotoArt({
    super.key,
    required this.photo,
    this.borderRadius = 22,
    this.showLensBadge = false,
    this.useThumb = true,
  });

  final PhotoItem photo;
  final double borderRadius;
  final bool showLensBadge;
  final bool useThumb;

  @override
  Widget build(BuildContext context) {
    final targetPath = useThumb
        ? (photo.thumbPath ?? photo.localPath)
        : (photo.localPath ?? photo.thumbPath);
    final fileWidget = targetPath == null ? null : buildLocalPhotoWidget(targetPath);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (fileWidget != null)
            fileWidget
          else
            _LuminousArtBackdrop(
              a: Color(photo.gradientA),
              b: Color(photo.gradientB),
              seed: photo.photoId.hashCode,
            ),
          if (showLensBadge)
            Positioned(
              left: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.36),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${photo.lensLabel} · ${photo.focalLengthMm}mm',
                  style: const TextStyle(
                    fontFamily: 'BeVietnamPro',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LuminousArtBackdrop extends StatelessWidget {
  const _LuminousArtBackdrop({
    required this.a,
    required this.b,
    required this.seed,
  });

  final Color a;
  final Color b;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final sx = ((seed.abs() % 100) / 100.0) * 0.7 + 0.15;
    final sy = (((seed.abs() ~/ 7) % 100) / 100.0) * 0.6 + 0.15;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [a, Color.lerp(a, b, 0.55)!, b],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(sx * 2 - 1, sy * 2 - 1),
                  radius: 0.85,
                  colors: [
                    Colors.white.withValues(alpha: 0.38),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(1 - sx * 2, 0.85),
                  radius: 0.9,
                  colors: [
                    Colors.black.withValues(alpha: 0.24),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
