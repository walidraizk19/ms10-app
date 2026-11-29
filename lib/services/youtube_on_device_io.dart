import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../core/url_utils.dart';
import '../data/models/media_format.dart';
import '../data/models/media_info.dart';

/// Resolves a YouTube link on the device itself, over the phone's own
/// network connection, so no server round-trip is involved.
///
/// Only directly playable streams are offered: muxed MP4s (video+audio)
/// and audio tracks. Video-only tracks would need an ffmpeg merge, which
/// the on-device flow does not do.
///
/// Returns null when YouTube refuses the request (for example a bot check
/// on a less popular video); the caller then falls back to the server.
Future<MediaInfo?> resolveYouTubeOnDevice(String url) async {
  final yt.YoutubeExplode client = yt.YoutubeExplode();
  try {
    final yt.Video video = await client.videos.get(url);
    final yt.StreamManifest manifest =
        await client.videos.streamsClient.getManifest(video.id.value);
    final List<MediaFormat> formats = <MediaFormat>[];
    final Set<String> seen = <String>{};
    for (final yt.MuxedStreamInfo s in manifest.muxed) {
      final int height = s.videoResolution.height;
      final String label = '${height}p';
      if (!seen.add('video-$label')) continue;
      formats.add(MediaFormat(
        formatId: 'yt-muxed-${s.tag}',
        label: label,
        ext: s.container.name,
        kind: FormatKind.video,
        height: height,
        bitrateKbps: s.bitrate.kiloBitsPerSecond.round(),
        filesizeBytes: s.size.totalBytes > 0 ? s.size.totalBytes : null,
        hasAudio: true,
        streamUrl: s.url.toString(),
      ));
    }
    for (final yt.AudioOnlyStreamInfo s in manifest.audioOnly) {
      final int kbps = s.bitrate.kiloBitsPerSecond.round();
      final String label = '$kbps kbps';
      if (!seen.add('audio-$label-${s.container.name}')) continue;
      formats.add(MediaFormat(
        formatId: 'yt-audio-${s.tag}',
        label: label,
        ext: s.container.name,
        kind: FormatKind.audio,
        bitrateKbps: kbps,
        filesizeBytes: s.size.totalBytes > 0 ? s.size.totalBytes : null,
        hasAudio: true,
        streamUrl: s.url.toString(),
      ));
    }
    if (formats.isEmpty) return null;
    return MediaInfo(
      url: video.url,
      title: video.title,
      platform: MediaPlatform.youtube,
      formats: sortFormats(formats),
      uploader: video.author,
      duration: video.duration,
      thumbnail: video.thumbnails.highResUrl,
    );
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}
