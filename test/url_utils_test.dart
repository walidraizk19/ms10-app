import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/core/url_utils.dart';

void main() {
  group('normalizeUrl', () {
    test('adds a scheme when missing', () {
      expect(normalizeUrl('www.youtube.com/watch?v=abc'), 'https://www.youtube.com/watch?v=abc');
    });

    test('keeps an existing scheme and trims whitespace', () {
      expect(normalizeUrl('  https://vimeo.com/123  '), 'https://vimeo.com/123');
    });

    test('strips wrapping quotes', () {
      expect(normalizeUrl('"https://x.com/a/status/1"'), 'https://x.com/a/status/1');
    });
  });

  group('detectPlatform', () {
    final Map<String, MediaPlatform> cases = <String, MediaPlatform>{
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ': MediaPlatform.youtube,
      'https://youtu.be/dQw4w9WgXcQ': MediaPlatform.youtube,
      'https://m.youtube.com/watch?v=abc&t=10': MediaPlatform.youtube,
      'https://www.tiktok.com/@user/video/123': MediaPlatform.tiktok,
      'https://vm.tiktok.com/ZMabcdef/': MediaPlatform.tiktok,
      'https://www.instagram.com/reel/Cabc123/': MediaPlatform.instagram,
      'https://fb.watch/abcDEF/': MediaPlatform.facebook,
      'https://www.facebook.com/watch/?v=123': MediaPlatform.facebook,
      'https://x.com/user/status/123': MediaPlatform.twitter,
      'https://twitter.com/user/status/123': MediaPlatform.twitter,
      'https://story.snapchat.com/p/abc': MediaPlatform.snapchat,
      'https://vimeo.com/76979871': MediaPlatform.vimeo,
      'https://www.reddit.com/r/videos/comments/x/y/': MediaPlatform.reddit,
      'https://soundcloud.com/artist/track': MediaPlatform.soundcloud,
      'https://clips.twitch.tv/abc': MediaPlatform.twitch,
      'https://example.com/files/movie.mp4': MediaPlatform.direct,
      'https://example.com/song.MP3?token=1': MediaPlatform.direct,
      'https://example.com/page': MediaPlatform.unknown,
    };

    cases.forEach((String url, MediaPlatform expected) {
      test('$url -> ${expected.name}', () {
        expect(detectPlatform(url), expected);
      });
    });

    test('rejects text that is not a url', () {
      expect(detectPlatform('hello world'), MediaPlatform.unknown);
      expect(looksLikeUrl('hello world'), isFalse);
      expect(looksLikeUrl('ftp://example.com/a.mp4'), isFalse);
    });
  });

  group('isDirectMedia', () {
    test('accepts common media extensions', () {
      for (final String ext in <String>['mp4', 'webm', 'mkv', 'mov', 'mp3', 'm4a', 'ogg']) {
        expect(isDirectMedia('https://cdn.example.com/a.$ext'), isTrue, reason: ext);
      }
    });

    test('rejects html pages and extension-less urls', () {
      expect(isDirectMedia('https://example.com/watch'), isFalse);
      expect(isDirectMedia('https://example.com/video.mp4.html'), isFalse);
      expect(isDirectMedia('https://example.com/'), isFalse);
    });
  });

  group('safeFileName', () {
    test('removes characters that are illegal on Android or iOS', () {
      expect(safeFileName('a/b:c*d?"e<f>g|h', extension: 'mp4'), 'a b c d e f g h.mp4');
    });

    test('collapses whitespace and trims dots', () {
      expect(safeFileName('  ..hello    world..  ', extension: 'mp3'), 'hello world...mp3');
    });

    test('falls back when the title is empty', () {
      expect(safeFileName('   ', extension: 'mp4'), 'ms10-video.mp4');
    });

    test('truncates very long titles', () {
      final String name = safeFileName('a' * 300, extension: 'mp4');
      expect(name.length, lessThanOrEqualTo(85));
      expect(name.endsWith('.mp4'), isTrue);
    });
  });
}
