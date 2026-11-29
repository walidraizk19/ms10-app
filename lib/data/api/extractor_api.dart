import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/media_info.dart';

class ApiException implements Exception {
  ApiException(this.code, this.message, {this.statusCode});

  final String code;
  final String message;
  final int? statusCode;

  @override
  String toString() => 'ApiException($code, $message)';
}

class ServerInfo {
  const ServerInfo({required this.status, this.version, this.ytdlpVersion});

  final String status;
  final String? version;
  final String? ytdlpVersion;

  factory ServerInfo.fromJson(Map<String, dynamic> json) => ServerInfo(
        status: (json['status'] ?? 'unknown').toString(),
        version: json['version']?.toString(),
        ytdlpVersion: json['ytdlp_version']?.toString(),
      );
}

/// Result of probing one server host (settings diagnostics).
class HostDiag {
  const HostDiag({required this.host, required this.ok, this.latencyMs, this.error});

  final String host;
  final bool ok;
  final int? latencyMs;
  final String? error;
}

/// Version manifest served by GET /api/app-version (powers the update prompt).
class AppVersionInfo {
  const AppVersionInfo({
    required this.versionCode,
    required this.versionName,
    required this.notes,
    required this.apkUrl,
  });

  final int versionCode;
  final String versionName;
  final List<String> notes;
  final String apkUrl;

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) => AppVersionInfo(
        versionCode: (json['version_code'] as num?)?.toInt() ?? 0,
        versionName: (json['version_name'] ?? '').toString(),
        notes: ((json['notes_ar'] as List<dynamic>?) ?? const <dynamic>[]).map((e) => e.toString()).toList(),
        apkUrl: (json['apk_url'] ?? '').toString(),
      );
}

enum JobState { queued, running, completed, failed, canceled }

class JobInfo {
  const JobInfo({
    required this.id,
    required this.state,
    this.progress = 0,
    this.speedBps,
    this.etaSeconds,
    this.filename,
    this.sizeBytes,
    this.error,
  });

  final String id;
  final JobState state;
  final double progress;
  final double? speedBps;
  final int? etaSeconds;
  final String? filename;
  final int? sizeBytes;
  final String? error;

  bool get isDone => state == JobState.completed;
  bool get isFailed => state == JobState.failed;

  factory JobInfo.fromJson(Map<String, dynamic> json) {
    final String raw = (json['state'] ?? 'queued').toString();
    return JobInfo(
      id: (json['job_id'] ?? json['id'] ?? '').toString(),
      state: JobState.values.firstWhere(
        (JobState s) => s.name == raw,
        orElse: () => JobState.queued,
      ),
      progress: _double(json['progress']) ?? 0,
      speedBps: _double(json['speed_bps']),
      etaSeconds: _int(json['eta_seconds']),
      filename: json['filename']?.toString(),
      sizeBytes: _int(json['size_bytes']),
      error: json['error']?.toString(),
    );
  }

  static double? _double(Object? v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static int? _int(Object? v) {
    if (v == null) return null;
    if (v is num) return v.round();
    return int.tryParse(v.toString());
  }
}

/// HTTP client for the MS10 extraction server (see `server/`).
///
/// Failover: requests start on the preferred host and, when a host keeps
/// failing transiently (timeout/network/5xx, i.e. it is down or cold),
/// automatically move to the next host in [hostsProvider]. A host that just
/// failed is skipped for [_badHostCooldown] (circuit breaker), and the last
/// working host is remembered via [onActiveHostChanged]. Jobs are pinned to
/// the host that created them, because jobs live in that server's memory.
class ExtractorApi {
  ExtractorApi({
    required this.baseUrlProvider,
    this.hostsProvider,
    this.initialHost,
    this.onActiveHostChanged,
    http.Client? client,
    this.apiKey,
    this.timeout = const Duration(seconds: 25),
  }) : _client = client ?? http.Client();

  /// Read lazily so a changed setting applies without rebuilding the client.
  final String Function() baseUrlProvider;

  /// All known hosts, primary first. Defaults to just [baseUrlProvider].
  final List<String> Function()? hostsProvider;

  /// Last host that worked, restored from settings.
  final String? initialHost;

  /// Called when the working host changes, so it can be persisted.
  final void Function(String host)? onActiveHostChanged;

  final String? apiKey;
  final Duration timeout;
  final http.Client _client;

  static const Duration _badHostCooldown = Duration(minutes: 10);

  /// Host override after a failover, and hosts currently in cooldown.
  String? _activeOverride;
  final Map<String, DateTime> _badUntil = <String, DateTime>{};

  /// Host a running job was created on; job calls must return to it.
  String? _jobBase;

  String get baseUrl {
    final String? overrideUrl = _activeOverride;
    if (overrideUrl != null && overrideUrl.trim().isNotEmpty) return overrideUrl.trim();
    final String initial = initialHost?.trim() ?? '';
    if (initial.isNotEmpty && !_isBad(initial)) return initial;
    return baseUrlProvider().trim();
  }

  bool get isConfigured => baseUrl.isNotEmpty;

  Uri _uri(String path, [Map<String, String>? query]) {
    final String base = baseUrl;
    if (base.isEmpty) throw ApiException('no_server', 'No server configured');
    final String trimmed = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    final Uri? parsed = Uri.tryParse('$trimmed$path');
    if (parsed == null) throw ApiException('bad_server', 'Invalid server URL: $base');
    return parsed.replace(queryParameters: query);
  }

  /// The job file URL, exposed for the web in-page downloader.
  Uri jobFileUri(String jobId) => _uri('/api/jobs/$jobId/file');

  /// Headers a same-site request must carry (API key when configured).
  Map<String, String> get requestHeaders => _headers;

  Map<String, String> get _headers => <String, String>{
        'Accept': 'application/json',
        if (apiKey != null && apiKey!.isNotEmpty) 'X-Api-Key': apiKey!,
      };

  /// Called with true when a request is waiting on a cold (sleeping) server,
  /// false when the wait ends, so the UI can show a "waking server" state.
  void Function(bool waking)? onWakingChanged;

  static bool _isTransient(ApiException error) =>
      error.code == 'timeout' ||
      error.code == 'network' ||
      error.statusCode == 429 || // busy: one job at a time on the free tier
      (error.statusCode != null && error.statusCode! >= 500);

  bool _isBad(String host) {
    final DateTime? until = _badUntil[host];
    return until != null && until.isAfter(DateTime.now());
  }

  void _markBad(String host) => _badUntil[host] = DateTime.now().add(_badHostCooldown);

  /// Hosts to try, preferred first, skipping hosts in cooldown unless all are.
  List<String> _candidateHosts() {
    final List<String> all = <String>[];
    final String preferred = baseUrl;
    if (preferred.isNotEmpty) all.add(preferred);
    for (final String h in hostsProvider?.call() ?? const <String>[]) {
      final String t = h.trim();
      if (t.isNotEmpty && !all.contains(t)) all.add(t);
    }
    final List<String> fresh = all.where((String h) => !_isBad(h)).toList();
    return fresh.isNotEmpty ? fresh : all;
  }

  void _adoptHost(String host) {
    final String primary = baseUrlProvider().trim();
    if (host != primary && _activeOverride != host) {
      _activeOverride = host;
      onActiveHostChanged?.call(host);
    } else if (host == primary && _activeOverride != null) {
      _activeOverride = null;
      onActiveHostChanged?.call(host);
    }
  }

  /// Tries [attempt] on each candidate host in order. A host that fails
  /// transiently (network/timeout/5xx: down, cold, or unreachable from this
  /// network) is marked bad and skipped IMMEDIATELY - a blocked route must
  /// never hold the user hostage for a long retry budget. Definitive answers
  /// (4xx, bad URL) never trigger failover. When every host fails, one wake
  /// round follows: health-ping each host with a longer timeout (cold free
  /// servers can take up to a minute), then retry on the first that answered.
  Future<T> _withFailover<T>(Future<T> Function(String host) attempt) async {
    final List<String> hosts = _candidateHosts();
    ApiException? lastError;
    for (final String host in hosts) {
      try {
        final T result = await attempt(host);
        _adoptHost(host);
        return result;
      } on ApiException catch (error) {
        if (!_isTransient(error)) rethrow;
        lastError = error;
        _markBad(host);
      }
    }

    // Every host failed transiently: they may be cold. One wake round.
    onWakingChanged?.call(true);
    try {
      String? awake;
      for (final String host in hosts) {
        try {
          await health(host: host, timeout: const Duration(seconds: 45));
          awake = host;
          break;
        } catch (_) {}
      }
      if (awake != null) {
        _badUntil.remove(awake);
        try {
          final T result = await attempt(awake);
          _adoptHost(awake);
          return result;
        } on ApiException catch (error) {
          if (!_isTransient(error)) rethrow;
          lastError = error;
          _markBad(awake);
        }
      }
    } finally {
      onWakingChanged?.call(false);
    }
    throw lastError ?? ApiException('network', 'All servers unreachable');
  }

  /// Builds a URI against an explicit [host] (failover attempts never touch
  /// shared override state, so concurrent requests cannot corrupt each other).
  Uri _uriOn(String host, String path, [Map<String, String>? query]) {
    final String trimmed = host.trim();
    if (trimmed.isEmpty) throw ApiException('no_server', 'No server configured');
    final String base = trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
    final Uri? parsed = Uri.tryParse('$base$path');
    if (parsed == null) throw ApiException('bad_server', 'Invalid server URL: $host');
    return parsed.replace(queryParameters: query);
  }

  Future<ServerInfo> health({String? host, Duration? timeout}) async {
    try {
      final String base = (host ?? baseUrl).trim();
      if (base.isEmpty) throw ApiException('no_server', 'No server configured');
      final String trimmed = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
      final http.Response response = await _client
          .get(Uri.parse('$trimmed/api/health'), headers: _headers)
          .timeout(timeout ?? this.timeout);
      if (response.statusCode != 200) {
        throw ApiException('health_failed', 'HTTP ${response.statusCode}', statusCode: response.statusCode);
      }
      return ServerInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('timeout', 'Server did not answer in time');
    } catch (error) {
      throw ApiException('network', error.toString());
    }
  }

  /// Probes every known host and reports reachability + latency per host,
  /// for the settings diagnostics screen. Never throws per-host.
  Future<List<HostDiag>> diagnose() async {
    final List<HostDiag> results = <HostDiag>[];
    for (final String host in _candidateHosts()) {
      final Stopwatch watch = Stopwatch()..start();
      try {
        await health(host: host, timeout: const Duration(seconds: 20));
        results.add(HostDiag(host: host, ok: true, latencyMs: watch.elapsedMilliseconds));
      } on ApiException catch (error) {
        results.add(HostDiag(
          host: host,
          ok: false,
          latencyMs: watch.elapsedMilliseconds,
          error: '${error.code}: ${error.message}',
        ));
      }
    }
    return results;
  }

  /// Fetches the latest app version manifest. Best effort, short timeout.
  Future<AppVersionInfo> appVersion() => _withFailover((String host) => _appVersionOnce(host));

  Future<AppVersionInfo> _appVersionOnce(String host) async {
    final http.Response response =
        await _client.get(_uriOn(host, '/api/app-version'), headers: _headers).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw ApiException('app_version_failed', 'HTTP ${response.statusCode}', statusCode: response.statusCode);
    }
    return AppVersionInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<MediaInfo> resolve(String url) => _withFailover((String host) => _resolveOnce(url, host));

  Future<MediaInfo> _resolveOnce(String url, String host) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            _uriOn(host, '/api/resolve'),
            headers: <String, String>{..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode(<String, String>{'url': url}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw ApiException('timeout', 'Resolve timed out');
    } catch (error) {
      throw ApiException('network', error.toString());
    }
    if (response.statusCode != 200) throw _errorFrom(response);
    return MediaInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<JobInfo> createJob({required String url, required String formatId, bool audioOnly = false}) async {
    String? usedHost;
    final JobInfo job = await _withFailover((String host) async {
      final JobInfo created = await _createJobOnce(url: url, formatId: formatId, audioOnly: audioOnly, host: host);
      usedHost = host;
      return created;
    });
    // Pin follow-up job calls to the host that owns this job.
    _jobBase = usedHost ?? baseUrl;
    return job;
  }

  Future<JobInfo> _createJobOnce({required String url, required String formatId, bool audioOnly = false, required String host}) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            _uriOn(host, '/api/jobs'),
            headers: <String, String>{..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode(<String, Object>{'url': url, 'format_id': formatId, 'audio_only': audioOnly}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw ApiException('timeout', 'Create job timed out');
    } catch (error) {
      throw ApiException('network', error.toString());
    }
    if (response.statusCode != 200 && response.statusCode != 201) throw _errorFrom(response);
    return JobInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<JobInfo> jobStatus(String jobId) async {
    final http.Response response;
    try {
      response = await _client.get(_jobUri('/api/jobs/$jobId'), headers: _headers).timeout(timeout);
    } on TimeoutException {
      throw ApiException('timeout', 'Job status timed out');
    } catch (error) {
      throw ApiException('network', error.toString());
    }
    if (response.statusCode != 200) throw _errorFrom(response);
    return JobInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> cancelJob(String jobId) async {
    try {
      await _client.delete(_jobUri('/api/jobs/$jobId'), headers: _headers).timeout(timeout);
    } catch (_) {
      // Cancelling is best effort; the server also expires idle jobs.
    }
  }

  /// URI inside the server that owns the job (failover-safe).
  Uri _jobUri(String path) {
    final String base = (_jobBase ?? baseUrl).trim();
    if (base.isEmpty) throw ApiException('no_server', 'No server configured');
    final String trimmed = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    return Uri.parse('$trimmed$path');
  }

  /// Opens the finished file as a byte stream. [startByte] asks for a resume.
  Future<http.StreamedResponse> openJobFile(String jobId, {int startByte = 0}) async {
    final http.Request request = http.Request('GET', _jobUri('/api/jobs/$jobId/file'));
    request.headers.addAll(_headers);
    if (startByte > 0) request.headers['Range'] = 'bytes=$startByte-';
    try {
      return await _client.send(request).timeout(timeout);
    } on TimeoutException {
      throw ApiException('timeout', 'Download timed out');
    } catch (error) {
      throw ApiException('network', error.toString());
    }
  }

  /// Streams a direct media URL, optionally resuming from [startByte].
  Future<http.StreamedResponse> openDirect(String url, {int startByte = 0}) async {
    final http.Request request = http.Request('GET', Uri.parse(url));
    request.headers.addAll(<String, String>{
      'User-Agent': 'MS10/1.0 (Flutter; Android/iOS)',
      if (startByte > 0) 'Range': 'bytes=$startByte-',
    });
    try {
      return await _client.send(request).timeout(timeout);
    } on TimeoutException {
      throw ApiException('timeout', 'Download timed out');
    } catch (error) {
      throw ApiException('network', error.toString());
    }
  }

  ApiException _errorFrom(http.Response response) {
    String message = 'HTTP ${response.statusCode}';
    String code = 'http_${response.statusCode}';
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        message = (decoded['detail'] ?? decoded['message'] ?? message).toString();
        code = (decoded['code'] ?? code).toString();
      }
    } catch (_) {
      if (response.body.isNotEmpty) message = response.body;
    }
    return ApiException(code, message, statusCode: response.statusCode);
  }

  void dispose() => _client.close();
}
