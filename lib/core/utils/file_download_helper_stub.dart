import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Saves [bytes] as [fileName] to an accessible user-visible storage location:
/// - Android: `/storage/emulated/0/Download/Assetpulse-pro/<fileName>` (Internal Storage)
/// - iOS: App Documents directory (visible in the Files app)
/// - macOS / Windows / Linux: User `Downloads` directory
/// Returns the full saved path on success, or null on failure.
Future<String?> downloadFile(List<int> bytes, String fileName) async {
  try {
    Directory? dir;

    if (Platform.isAndroid) {
      final publicDir = Directory('/storage/emulated/0/Download/Assetpulse-pro');
      try {
        if (!await publicDir.exists()) {
          await publicDir.create(recursive: true);
        }
        dir = publicDir;
      } catch (e) {
        debugPrint('Public Download/Assetpulse-pro unavailable, falling back: $e');
        try {
          dir = await getDownloadsDirectory();
        } catch (_) {}
        dir ??= await getExternalStorageDirectory();
        dir ??= await getApplicationDocumentsDirectory();
      }
    } else if (Platform.isIOS) {
      dir = await getApplicationDocumentsDirectory();
    } else {
      // Desktop: macOS / Windows / Linux
      try {
        dir = await getDownloadsDirectory();
      } catch (_) {}
      dir ??= await getApplicationDocumentsDirectory();
    }

    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path = '${dir.path}${Platform.pathSeparator}$safeName';
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    debugPrint('File saved to: $path');
    return path;
  } catch (e) {
    debugPrint('Error saving file: $e');
    return null;
  }
}
