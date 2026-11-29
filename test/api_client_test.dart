import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ms10/data/api/extractor_api.dart';
import 'package:ms10/data/models/media_info.dart';

import 'fake_server.dart';

void main() {
  test('health parses the server banner', () async {
    final FakeServer server = FakeServer();
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: server.client);
    final ServerInfo info = await api.health();
    expect(info.status, 'ok');
    expect(info.ytdlpVersion, '2026.10.21');
  });

  test('resolve parses formats', () async {
    final FakeServer server = FakeServer();
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: server.client);
    final MediaInfo info = await api.resolve('https://www.youtube.com/watch?v=abc');
    expect(info.title, 'Test video');
    expect(info.formats.length, 3);
    expect(info.formats.first.label, '1080p');
  });

  test('resolve maps server errors to ApiException', () async {
    final FakeServer server = FakeServer(resolveStatus: 422);
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: server.client);
    await expectLater(
      api.resolve('https://example.com/x'),
      throwsA(isA<ApiException>().having((ApiException e) => e.message, 'message', 'Unsupported URL')),
    );
  });

  test('refuses to call a server that is not configured', () async {
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => '');
    expect(api.isConfigured, isFalse);
    await expectLater(
      api.health(),
      throwsA(isA<ApiException>().having((ApiException e) => e.code, 'code', 'no_server')),
    );
  });

  test('sends the api key header when configured', () async {
    final FakeServer server = FakeServer(requireApiKey: 'secret');
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://ms10.test',
      client: server.client,
      apiKey: 'secret',
    );
    final ServerInfo info = await api.health();
    expect(info.status, 'ok');
  });

  test('job lifecycle: create, poll, cancel', () async {
    final FakeServer server = FakeServer();
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: server.client);
    final JobInfo created = await api.createJob(url: 'https://youtu.be/x', formatId: '22');
    expect(created.id, 'job-1');
    expect(created.state, JobState.queued);
    final JobInfo status = await api.jobStatus('job-1');
    expect(status.state, JobState.running);
    await api.cancelJob('job-1');
    expect(server.cancelCalls, 1);
  });

  test('trailing slash in the base url is handled', () async {
    final FakeServer server = FakeServer();
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test/', client: server.client);
    final ServerInfo info = await api.health();
    expect(info.status, 'ok');
  });

  test('direct download requests a byte range when resuming', () async {
    final List<String> seen = <String>[];
    final http.Client client = MockClient.streaming((http.BaseRequest request, http.ByteStream body) async {
      seen.add(request.headers['Range'] ?? 'none');
      return http.StreamedResponse(Stream<List<int>>.value(utf8.encode('abc')), 206, contentLength: 3);
    });
    final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: client);
    final http.StreamedResponse response = await api.openDirect('https://cdn.example.com/a.mp4', startByte: 10);
    expect(seen.single, 'bytes=10-');
    expect(response.statusCode, 206);
  });

  failoverTests();
}

// --- Failover and circuit breaker (1.2.0) ---

/// Routes requests: any host in [downHosts] fails like a dead server,
/// everything else goes to the working fake server.
http.Client routingClient(FakeServer good, Set<String> downHosts) {
  final FakeServer routed = good;
  return MockClient.streaming((http.BaseRequest request, http.ByteStream body) async {
    if (downHosts.contains(request.url.host)) {
      throw http.ClientException('connection refused');
    }
    // Replay the request against the fake server's handler via its own client.
    final http.StreamedResponse response = await routed.client.send(
      http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..bodyBytes = await body.toBytes(),
    );
    return response;
  });
}

void failoverTests() {
  test('fails over to the backup host when the primary is down', () async {
    final FakeServer backup = FakeServer();
    final http.Client client = routingClient(backup, <String>{'primary.test'});
    final List<String> adopted = <String>[];
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://primary.test',
      hostsProvider: () => <String>['https://primary.test', 'https://backup.test'],
      onActiveHostChanged: adopted.add,
      client: client,
    );
    final MediaInfo info = await api.resolve('https://www.youtube.com/watch?v=abc');
    expect(info.title, 'Test video');
    expect(adopted, contains('https://backup.test'));
    expect(api.baseUrl, 'https://backup.test');
  });

  test('circuit breaker skips the bad host on the next call', () async {
    final FakeServer backup = FakeServer();
    final http.Client client = routingClient(backup, <String>{'primary.test'});
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://primary.test',
      hostsProvider: () => <String>['https://primary.test', 'https://backup.test'],
      client: client,
    );
    await api.resolve('https://www.youtube.com/watch?v=abc');
    final int callsAfterFirst = backup.resolveCalls;
    await api.resolve('https://www.youtube.com/watch?v=abc');
    // Second resolve must go straight to the backup: exactly one more call.
    expect(backup.resolveCalls - callsAfterFirst, 1);
  });

  test('a definitive 422 never triggers failover', () async {
    final FakeServer backup = FakeServer();
    final FakeServer picky = FakeServer(resolveStatus: 422);
    final http.Client client = MockClient.streaming((http.BaseRequest request, http.ByteStream body) async {
      final FakeServer target = request.url.host == 'primary.test' ? picky : backup;
      return target.client.send(
        http.Request(request.method, request.url)
          ..headers.addAll(request.headers)
          ..bodyBytes = await body.toBytes(),
      );
    });
    final List<String> adopted = <String>[];
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://primary.test',
      hostsProvider: () => <String>['https://primary.test', 'https://backup.test'],
      onActiveHostChanged: adopted.add,
      client: client,
    );
    await expectLater(
      () => api.resolve('https://bad.example/clip'),
      throwsA(isA<ApiException>().having((ApiException e) => e.statusCode, 'statusCode', 422)),
    );
    expect(adopted, isEmpty);
    expect(backup.resolveCalls, 0);
  });

  test('all hosts down: one wake round, then a network error naming the failure', () async {
    final FakeServer backup = FakeServer();
    final http.Client client = routingClient(backup, <String>{'primary.test', 'backup.test'});
    final List<bool> waking = <bool>[];
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://primary.test',
      hostsProvider: () => <String>['https://primary.test', 'https://backup.test'],
      client: client,
    )..onWakingChanged = waking.add;
    await expectLater(
      () => api.resolve('https://www.youtube.com/watch?v=abc'),
      throwsA(isA<ApiException>().having((ApiException e) => e.code, 'code', 'network')),
    );
    // The UI saw the waking state turn on and back off exactly once.
    expect(waking, <bool>[true, false]);
  });

  test('diagnose reports every host with ok flag and latency', () async {
    final FakeServer backup = FakeServer();
    final http.Client client = routingClient(backup, <String>{'primary.test'});
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://backup.test',
      hostsProvider: () => <String>['https://primary.test', 'https://backup.test'],
      client: client,
    );
    final List<HostDiag> results = await api.diagnose();
    expect(results, hasLength(2));
    final HostDiag down = results.firstWhere((HostDiag d) => d.host == 'https://primary.test');
    final HostDiag up = results.firstWhere((HostDiag d) => d.host == 'https://backup.test');
    expect(down.ok, isFalse);
    expect(down.error, isNotNull);
    expect(up.ok, isTrue);
    expect(up.latencyMs, isNotNull);
  });

  test('job status stays pinned to the host that created the job', () async {
    final FakeServer backup = FakeServer();
    final http.Client client = routingClient(backup, <String>{'primary.test'});
    final ExtractorApi api = ExtractorApi(
      baseUrlProvider: () => 'https://primary.test',
      hostsProvider: () => <String>['https://primary.test', 'https://backup.test'],
      client: client,
    );
    final JobInfo job = await api.createJob(url: 'https://www.youtube.com/watch?v=abc', formatId: '22');
    final JobInfo status = await api.jobStatus(job.id);
    expect(status.id, job.id);
    // Every call, including status polling, went to the backup host only.
    expect(backup.paths.where((String p) => p.contains(job.id)), isNotEmpty);
  });
}
