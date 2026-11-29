import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A tiny in-memory MS10 server used by unit and widget tests.
class FakeServer {
  FakeServer({
    this.fileBytes = 4096,
    this.failJob = false,
    this.pollsBeforeDone = 1,
    this.resolveStatus = 200,
    this.requireApiKey,
  });

  final int fileBytes;
  bool failJob;
  int pollsBeforeDone;
  final int resolveStatus;
  final String? requireApiKey;

  int polls = 0;
  int createJobCalls = 0;
  int cancelCalls = 0;
  int resolveCalls = 0;
  final List<String> rangeHeaders = <String>[];
  final List<String> paths = <String>[];

  late final http.Client client = MockClient.streaming(_handle);

  Map<String, dynamic> get resolvePayload => <String, dynamic>{
        'url': 'https://www.youtube.com/watch?v=abc',
        'title': 'Test video',
        'uploader': 'Test channel',
        'platform': 'youtube',
        'duration_seconds': 125,
        'thumbnail': 'https://example.com/thumb.jpg',
        'formats': <Map<String, dynamic>>[
          <String, dynamic>{'format_id': '137', 'label': '1080p', 'ext': 'mp4', 'height': 1080, 'has_audio': false, 'needs_merge': true, 'filesize_bytes': 900000},
          <String, dynamic>{'format_id': '22', 'label': '720p', 'ext': 'mp4', 'height': 720, 'has_audio': true, 'filesize_bytes': 400000},
          <String, dynamic>{'format_id': '140', 'label': '128kbps', 'ext': 'm4a', 'kind': 'audio', 'bitrate_kbps': 128},
        ],
      };

  Future<http.StreamedResponse> _handle(http.BaseRequest request, http.ByteStream bodyStream) async {
    final String path = request.url.path;
    paths.add('${request.method} $path');
    final String? key = requireApiKey;
    if (key != null && request.headers['X-Api-Key'] != key) {
      return _json(<String, dynamic>{'detail': 'Unauthorized'}, status: 401);
    }
    if (path.startsWith('/media/')) {
      final List<int> body = List<int>.generate(fileBytes, (int i) => i % 251);
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable(<List<int>>[body]),
        200,
        contentLength: body.length,
      );
    }
    if (path == '/api/health') {
      return _json(<String, dynamic>{'status': 'ok', 'version': '1.0.0', 'ytdlp_version': '2026.10.21'});
    }
    if (path == '/api/resolve') {
      resolveCalls++;
      if (resolveStatus != 200) {
        return _json(<String, dynamic>{'detail': 'Unsupported URL'}, status: resolveStatus);
      }
      return _json(resolvePayload);
    }
    if (path == '/api/jobs' && request.method == 'POST') {
      createJobCalls++;
      polls = 0;
      return _json(<String, dynamic>{'job_id': 'job-1', 'state': 'queued', 'progress': 0.0});
    }
    if (path == '/api/jobs/job-1' && request.method == 'DELETE') {
      cancelCalls++;
      return _json(<String, dynamic>{'canceled': true});
    }
    if (path == '/api/jobs/job-1') {
      polls++;
      if (failJob) {
        return _json(<String, dynamic>{
          'job_id': 'job-1',
          'state': 'failed',
          'progress': 0.0,
          'error': 'This video is unavailable',
        });
      }
      final bool done = polls > pollsBeforeDone;
      return _json(<String, dynamic>{
        'job_id': 'job-1',
        'state': done ? 'completed' : 'running',
        'progress': done ? 1.0 : 0.5,
        'speed_bps': 1024.0,
        'eta_seconds': 3,
        'filename': 'Test video.mp4',
        'size_bytes': fileBytes,
      });
    }
    if (path == '/api/jobs/job-1/file') {
      final String? range = request.headers['Range'];
      rangeHeaders.add(range ?? '');
      int start = 0;
      int status = 200;
      if (range != null && range.startsWith('bytes=')) {
        start = int.tryParse(range.substring(6).split('-').first) ?? 0;
        status = 206;
      }
      final List<int> body = List<int>.generate(fileBytes - start, (int i) => (i + start) % 251);
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable(<List<int>>[body]),
        status,
        contentLength: body.length,
      );
    }
    return _json(<String, dynamic>{'detail': 'Not found'}, status: 404);
  }

  http.StreamedResponse _json(Map<String, dynamic> payload, {int status = 200}) {
    final List<int> bytes = utf8.encode(jsonEncode(payload));
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      headers: <String, String>{'content-type': 'application/json'},
      contentLength: bytes.length,
    );
  }
}
