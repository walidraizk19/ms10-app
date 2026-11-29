import 'package:url_launcher/url_launcher.dart';

/// Web file actions: no MediaStore and no file system. The browser itself
/// handles saving when a direct link opens in a new tab.
class FileSaver {
  FileSaver({Object? channel});

  static String mimeFor(String extension) {
    switch (extension.toLowerCase()) {
      case 'mp3':
        return 'audio/mpeg';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'ogg':
      case 'opus':
        return 'audio/ogg';
      case 'wav':
        return 'audio/wav';
      case 'webm':
        return 'video/webm';
      case 'mkv':
        return 'video/x-matroska';
      case 'mov':
        return 'video/quicktime';
      default:
        return 'video/mp4';
    }
  }

  /// No public Downloads folder from a browser; the app falls back to share,
  /// which is also unavailable for files, so callers treat null as "handled by browser".
  Future<String?> saveToDownloads({
    required String path,
    required String fileName,
    required String mimeType,
  }) async {
    return null;
  }

  Future<bool> openFile({required String path, required String mimeType}) async {
    if (path.startsWith('http')) {
      return launchUrl(Uri.parse(path), mode: LaunchMode.externalApplication);
    }
    return false;
  }

  Future<void> shareFile({required String path, String? text}) async {
    if (path.startsWith('http')) {
      await launchUrl(Uri.parse(path), mode: LaunchMode.externalApplication);
    }
  }
}
