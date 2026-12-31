import 'dart:io';
import 'package:material_ui/material_ui.dart';

Widget? buildLocalPhotoWidget(String path, {BoxFit fit = BoxFit.cover}) {
  final file = File(path);
  if (!file.existsSync()) return null;
  return Image.file(
    file,
    fit: fit,
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}
