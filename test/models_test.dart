import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/core/url_utils.dart';
import 'package:ms10/data/models/download_task.dart';
import 'package:ms10/data/models/media_format.dart';
import 'package:ms10/data/models/media_info.dart';

void main() {
  MediaFormat format(String id, int? height, {bool hasAudio = true, int? size, FormatKind kind = FormatKind.video}) {
    return MediaFormat(
      formatId: id,
      label: height == null ? 'MP3' : '${height}p',
      ext: kind == FormatKind.audio ? 'm4a' : 'mp4',
      kind: kind,
      height: height,
      filesizeBytes: size,
      hasAudio: hasAudio,
    );
  }

  group('sortFormats', () {
    test('video before audio, highest resolution first', () {
      final List<MediaFormat> sorted = sortFormats(<MediaFormat>[
        format('a', 360),
        format('b', 1080),
        format('c', null, kind: FormatKind.audio),
        format('d', 720),
      ]);
      expect(sorted.map((MediaFormat f) => f.formatId).toList(), <String>['b', 'd', 'a', 'c']);
    });
  });

  group('MediaInfo', () {
    final MediaInfo info = MediaInfo(
      url: 'https://youtu.be/x',
      title: 'Test',
      platform: MediaPlatform.youtube,
      formats: sortFormats(<MediaFormat>[
        format('1080v', 1080, hasAudio: false),
        format('720', 720),
        format('audio', null, kind: FormatKind.audio),
      ]),
    );

    test('best prefers the highest resolution that already has audio', () {
      expect(info.best?.formatId, '720');
    });

    test('preferred honours a resolution ceiling', () {
      expect(info.preferred('1080')?.formatId, '720');
      expect(info.preferred('best')?.formatId, '720');
      expect(info.preferred('ask')?.formatId, '720');
      expect(info.preferred('240')?.formatId, '720');
    });

    test('splits video and audio formats', () {
      expect(info.videoFormats.length, 2);
      expect(info.audioFormats.length, 1);
    });

    test('parses the server payload', () {
      final MediaInfo parsed = MediaInfo.fromJson(<String, dynamic>{
        'url': 'https://www.tiktok.com/@a/video/1',
        'title': 'Clip',
        'platform': 'tiktok',
        'duration_seconds': 42,
        'thumbnail': 'https://img/x.jpg',
        'formats': <Map<String, dynamic>>[
          <String, dynamic>{'format_id': 'h264', 'label': '720p', 'ext': 'mp4', 'height': 720, 'filesize_bytes': 2048},
          <String, dynamic>{'format_id': 'm4a', 'label': '128kbps', 'ext': 'm4a', 'kind': 'audio', 'bitrate_kbps': 128},
        ],
      });
      expect(parsed.platform, MediaPlatform.tiktok);
      expect(parsed.duration, const Duration(seconds: 42));
      expect(parsed.formats.first.formatId, 'h264');
      expect(parsed.formats.last.kind, FormatKind.audio);
    });

    test('direct links become a single-format item', () {
      final MediaInfo direct = MediaInfo.direct('https://cdn.example.com/a/b/song.mp3');
      expect(direct.isDirect, isTrue);
      expect(direct.platform, MediaPlatform.direct);
      expect(direct.formats.single.kind, FormatKind.audio);
      expect(direct.title, 'song.mp3');
    });
  });

  group('DownloadTask', () {
    test('round-trips through JSON', () {
      final DownloadTask task = DownloadTask(
        id: 't1',
        url: 'https://x/y',
        title: 'Title',
        platform: MediaPlatform.instagram,
        formatId: '720',
        formatLabel: '720p',
        ext: 'mp4',
        kind: FormatKind.video,
        totalBytes: 1000,
        receivedBytes: 250,
        status: TaskStatus.paused,
      );
      final DownloadTask copy = DownloadTask.fromJson(task.toJson());
      expect(copy.id, 't1');
      expect(copy.platform, MediaPlatform.instagram);
      expect(copy.status, TaskStatus.paused);
      expect(copy.progress, 0.25);
    });

    test('progress is safe when the size is unknown', () {
      final DownloadTask task = DownloadTask(
        id: 't2',
        url: 'https://x/y',
        title: 'T',
        platform: MediaPlatform.unknown,
        formatId: 'd',
        formatLabel: 'MP4',
        ext: 'mp4',
        kind: FormatKind.video,
      );
      expect(task.progress, 0);
      task.debugSet(receivedBytes: 10, totalBytes: 40);
      expect(task.progress, 0.25);
      task.debugSet(status: TaskStatus.completed);
      expect(task.progress, 1);
    });
  });
}
