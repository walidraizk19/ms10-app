import 'dart:io';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/errors.dart';

/// Bridges to the small native helper that publishes finished files
/// (Android: MediaStore into the public Downloads/MS10 folder).
class FileSaver {
  FileSaver({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('ms10/saver');

  final MethodChannel _channel;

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

  /// Returns the public URI/path when the platform saved a copy, or null when
  /// this platform has no helper (iOS), in which case callers fall back to sharing.
  Future<String?> saveToDownloads({
    required String path,
    required String fileName,
    required String mimeType,
  }) async {
    try {
      return await _channel.invokeMethod<String>('saveToDownloads', <String, String>{
        'path': path,
        'name': fileName,
        'mime': mimeType,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      throw AppFailure('saveFailed', detail: error.message);
    }
  }

  Future<bool> openFile({required String path, required String mimeType}) async {
    if (!File(path).existsSync()) throw const AppFailure('openFailed', detail: 'file missing');
    try {
      final bool? opened = await _channel.invokeMethod<bool>('openFile', <String, String>{
        'path': path,
        'mime': mimeType,
      });
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      throw AppFailure('openFailed', detail: error.message);
    }
  }

  Future<void> shareFile({required String path, String? text}) async {
    if (!File(path).existsSync()) throw const AppFailure('openFailed', detail: 'file missing');
    await Share.shareXFiles(<XFile>[XFile(path)], text: text);
  }
}
