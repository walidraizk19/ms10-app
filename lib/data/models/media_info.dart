import 'package:flutter/foundation.dart';

import '../../core/url_utils.dart';
import 'media_format.dart';

/// Everything the app knows about a link after resolution.
@immutable
class MediaInfo {
  const MediaInfo({
    required this.url,
    required this.title,
    required this.platform,
    required this.formats,
    this.uploader,
    this.duration,
    this.thumbnail,
    this.description,
    this.isDirect = false,
  });

  final String url;
  final String title;
  final MediaPlatform platform;
  final List<MediaFormat> formats;
  final String? uploader;
  final Duration? duration;
  final String? thumbnail;
  final String? description;
  final bool isDirect;

  List<MediaFormat> get videoFormats => formats.where((MediaFormat f) => !f.isAudio).toList(growable: false);
  List<MediaFormat> get audioFormats => formats.where((MediaFormat f) => f.isAudio).toList(growable: false);

  /// Highest resolution that already carries audio, falling back to the tallest video.
  MediaFormat? get best {
    if (formats.isEmpty) return null;
    final List<MediaFormat> video = sortFormats(videoFormats);
    for (final MediaFormat f in video) {
      if (f.hasAudio) return f;
    }
    if (video.isNotEmpty) return video.first;
    final List<MediaFormat> audio = sortFormats(audioFormats);
    return audio.isEmpty ? formats.first : audio.first;
  }

  /// Picks the format that matches the user's saved quality preference.
  MediaFormat? preferred(String preference) {
    if (formats.isEmpty) return null;
    final int? target = int.tryParse(preference);
    if (preference == 'best' || preference == 'ask' || target == null) return best;
    final List<MediaFormat> video = sortFormats(videoFormats);
    for (final MediaFormat f in video) {
      if ((f.height ?? 0) <= target && f.hasAudio) return f;
    }
    for (final MediaFormat f in video) {
      if ((f.height ?? 0) <= target) return f;
    }
    return best;
  }

  /// A single-format item for a plain media file URL: no server needed.
  factory MediaInfo.direct(String url) {
    final Uri? uri = tryParseUrl(url);
    String ext = 'mp4';
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final String last = uri.pathSegments.last;
      final int dot = last.lastIndexOf('.');
      if (dot > 0 && dot < last.length - 1) ext = last.substring(dot + 1).toLowerCase();
    }
    const Set<String> audioExts = <String>{'mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav', 'flac'};
    final bool audio = audioExts.contains(ext);
    return MediaInfo(
      url: url,
      title: titleFromUrl(url),
      platform: MediaPlatform.direct,
      isDirect: true,
      formats: <MediaFormat>[
        MediaFormat(
          formatId: 'direct',
          label: ext.toUpperCase(),
          ext: ext,
          kind: audio ? FormatKind.audio : FormatKind.video,
          hasAudio: true,
        ),
      ],
    );
  }

  factory MediaInfo.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawFormats = (json['formats'] as List<dynamic>? ?? <dynamic>[]);
    final List<MediaFormat> formats = rawFormats
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> e) => MediaFormat.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final String url = (json['url'] ?? '').toString();
    final int? seconds = json['duration_seconds'] == null ? null : int.tryParse(json['duration_seconds'].toString());
    return MediaInfo(
      url: url,
      title: (json['title'] ?? '').toString().trim().isEmpty ? titleFromUrl(url) : json['title'].toString(),
      platform: _platformFrom(json['platform']?.toString(), url),
      formats: sortFormats(formats),
      uploader: json['uploader']?.toString(),
      duration: seconds == null ? null : Duration(seconds: seconds),
      thumbnail: json['thumbnail']?.toString(),
      description: json['description']?.toString(),
    );
  }

  static MediaPlatform _platformFrom(String? raw, String url) {
    if (raw != null && raw.isNotEmpty) {
      final String key = raw.toLowerCase();
      for (final MediaPlatform p in MediaPlatform.values) {
        if (p.name == key || p.label.toLowerCase() == key) return p;
      }
    }
    return detectPlatform(url);
  }
}
