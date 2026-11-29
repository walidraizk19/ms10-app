import '../core/errors.dart';
import '../core/url_utils.dart';
import '../data/api/extractor_api.dart';
import '../data/models/media_info.dart';
import 'settings_service.dart';
import 'youtube_on_device.dart';

/// Decides between a direct download and a server extraction.
class MediaService {
  MediaService({required ExtractorApi api, required SettingsService settings})
      : _api = api,
        _settings = settings;

  final ExtractorApi _api;
  final SettingsService _settings;

  Future<MediaInfo> resolve(String rawInput) async {
    final String raw = rawInput.trim();
    if (raw.isEmpty) throw const AppFailure('invalidUrl');
    final Uri? uri = tryParseUrl(raw);
    if (uri == null) throw const AppFailure('invalidUrl');
    final String url = uri.toString();

    if (isDirectMedia(url)) return MediaInfo.direct(url);

    // YouTube is resolved on the device itself (phone's own connection).
    // On web this returns null instantly and the server path below is used;
    // on Android/iOS a refusal also falls through to the server.
    if (detectPlatform(url) == MediaPlatform.youtube) {
      final MediaInfo? local = await resolveYouTubeOnDevice(url);
      if (local != null && local.formats.isNotEmpty) return local;
    }

    if (_settings.serverHosts.isEmpty) throw const AppFailure('noServerTitle');

    final MediaInfo info = await _api.resolve(url);
    if (info.formats.isEmpty) throw const AppFailure('noFormats');
    return info;
  }
}
