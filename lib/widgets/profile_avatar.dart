import 'package:material_ui/material_ui.dart';
import '../widgets/photo_file_loader_stub.dart'
    if (dart.library.io) '../widgets/photo_file_loader_io.dart';

/// Displays the user's chosen avatar photo from private vault, or falls back to the app icon.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.avatarPath,
    this.size = 40,
    this.borderRadius = 14,
  });

  final String? avatarPath;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final custom = avatarPath == null || avatarPath!.isEmpty
        ? null
        : buildLocalPhotoWidget(avatarPath!, fit: BoxFit.cover);

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: custom ??
            Image.asset(
              'assets/images/duvansi_logo.png',
              fit: BoxFit.cover,
            ),
      ),
    );
  }
}
