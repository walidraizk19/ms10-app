import 'package:flutter/foundation.dart';

/// Platforms MS10 recognises. `direct` means a plain media file URL.
enum MediaPlatform {
  youtube('YouTube', 'youtube.com', 0xFFEF4444),
  tiktok('TikTok', 'tiktok.com', 0xFF22D3EE),
  instagram('Instagram', 'instagram.com', 0xFFE1306C),
  facebook('Facebook', 'facebook.com', 0xFF1877F2),
  twitter('X', 'x.com', 0xFF9CA3AF),
  snapchat('Snapchat', 'snapchat.com', 0xFFFFE14D),
  vimeo('Vimeo', 'vimeo.com', 0xFF1AB7EA),
  reddit('Reddit', 'reddit.com', 0xFFFF5700),
  pinterest('Pinterest', 'pinterest.com', 0xFFE60023),
  soundcloud('SoundCloud', 'soundcloud.com', 0xFFFF7700),
  twitch('Twitch', 'twitch.tv', 0xFF9146FF),
  dailymotion('Dailymotion', 'dailymotion.com', 0xFF0066DC),
  telegram('Telegram', 't.me', 0xFF2AABEE),
  direct('Direct', 'file', 0xFF34D399),
  unknown('Link', 'link', 0xFF7C5CFF);

  const MediaPlatform(this.label, this.host, this.colorValue);

  final String label;
  final String host;
  final int colorValue;
}

const Set<String> _directExtensions = <String>{
  'mp4', 'm4v', 'mov', 'webm', 'mkv', 'avi', 'flv', '3gp',
  'mp3', 'm4a', 'aac', 'ogg', 'opus', 'wav', 'flac',
};

const Map<MediaPlatform, List<String>> _hostPatterns = <MediaPlatform, List<String>>{
  MediaPlatform.youtube: <String>['youtube.com', 'youtu.be', 'youtube-nocookie.com', 'music.youtube.com'],
  MediaPlatform.tiktok: <String>['tiktok.com', 'vm.tiktok.com', 'vt.tiktok.com'],
  MediaPlatform.instagram: <String>['instagram.com', 'instagr.am'],
  MediaPlatform.facebook: <String>['facebook.com', 'fb.watch', 'fb.com', 'm.facebook.com'],
  MediaPlatform.twitter: <String>['twitter.com', 'x.com', 't.co'],
  MediaPlatform.snapchat: <String>['snapchat.com', 'story.snapchat.com'],
  MediaPlatform.vimeo: <String>['vimeo.com'],
  MediaPlatform.reddit: <String>['reddit.com', 'redd.it', 'v.redd.it'],
  MediaPlatform.pinterest: <String>['pinterest.com', 'pin.it'],
  MediaPlatform.soundcloud: <String>['soundcloud.com', 'snd.sc'],
  MediaPlatform.twitch: <String>['twitch.tv', 'clips.twitch.tv'],
  MediaPlatform.dailymotion: <String>['dailymotion.com', 'dai.ly'],
  MediaPlatform.telegram: <String>['t.me', 'telegram.me'],
};

/// Adds a scheme when the user pasted `www.x.com/...`, and trims stray whitespace.
String normalizeUrl(String raw) {
  String value = raw.trim();
  if (value.isEmpty) return value;
  // Strip wrapping quotes some apps add when copying.
  if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
    value = value.substring(1, value.length - 1).trim();
  }
  if (!value.contains('://')) {
    value = 'https://$value';
  }
  return value;
}

Uri? tryParseUrl(String raw) {
  final String normalized = normalizeUrl(raw);
  if (normalized.isEmpty) return null;
  final Uri? uri = Uri.tryParse(normalized);
  if (uri == null) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (uri.host.isEmpty || !uri.host.contains('.')) return null;
  return uri;
}

bool looksLikeUrl(String raw) => tryParseUrl(raw) != null;

bool isDirectMedia(String raw) {
  final Uri? uri = tryParseUrl(raw);
  if (uri == null) return false;
  if (uri.pathSegments.isEmpty) return false;
  final String last = uri.pathSegments.last;
  final int dot = last.lastIndexOf('.');
  if (dot < 0 || dot == last.length - 1) return false;
  return _directExtensions.contains(last.substring(dot + 1).toLowerCase());
}

MediaPlatform detectPlatform(String raw) {
  final Uri? uri = tryParseUrl(raw);
  if (uri == null) return MediaPlatform.unknown;
  if (isDirectMedia(raw)) return MediaPlatform.direct;
  final String host = uri.host.toLowerCase();
  for (final MapEntry<MediaPlatform, List<String>> entry in _hostPatterns.entries) {
    for (final String pattern in entry.value) {
      if (host == pattern || host.endsWith('.$pattern')) return entry.key;
    }
  }
  return MediaPlatform.unknown;
}

/// Turns a video title into a file name that is safe on Android and iOS.
String safeFileName(String title, {String extension = 'mp4', int maxLength = 80}) {
  String base = title.trim();
  if (base.isEmpty) base = 'ms10-video';
  base = base.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ');
  base = base.replaceAll(RegExp(r'\s+'), ' ').trim();
  base = base.replaceAll(RegExp(r'^[.\s]+'), '');
  if (base.length > maxLength) base = base.substring(0, maxLength).trim();
  if (base.isEmpty) base = 'ms10-video';
  final String ext = extension.replaceAll('.', '').trim().toLowerCase();
  return ext.isEmpty ? base : '$base.$ext';
}

/// A best-effort short label for a URL, used when the server sends no title.
String titleFromUrl(String raw) {
  final Uri? uri = tryParseUrl(raw);
  if (uri == null) return 'MS10';
  if (uri.pathSegments.isNotEmpty) {
    final String last = uri.pathSegments.last;
    if (last.isNotEmpty && last != 'watch') return last;
  }
  return uri.host;
}

@visibleForTesting
Set<String> get directExtensions => _directExtensions;
