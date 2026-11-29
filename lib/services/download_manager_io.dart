import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/errors.dart';
import '../core/url_utils.dart';
import '../data/api/extractor_api.dart';
import '../data/models/download_task.dart';
import '../data/models/media_format.dart';
import '../data/models/media_info.dart';
import '../data/store/task_store.dart';

class _PauseSignal implements Exception {
  const _PauseSignal();
}

class _CancelSignal implements Exception {
  const _CancelSignal();
}

/// Owns the download queue: scheduling, server jobs, byte streaming, resume,
/// pause/cancel and persistence of the history.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required ExtractorApi api,
    required TaskStore store,
    Future<Directory> Function()? directoryProvider,
    this.maxConcurrent = 2,
    this.pollInterval = const Duration(milliseconds: 700),
  })  : _api = api,
        _store = store,
        _directoryProvider = directoryProvider ?? _defaultDirectory;

  static Future<Directory> _defaultDirectory() async {
    final Directory base = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${base.path}/MS10');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  final ExtractorApi _api;
  final TaskStore _store;
  final Future<Directory> Function() _directoryProvider;
  final int maxConcurrent;
  final Duration pollInterval;

  final List<DownloadTask> _tasks = <DownloadTask>[];
  final Set<String> _running = <String>{};
  int _active = 0;
  bool _initialized = false;
  bool _disposed = false;
  Timer? _persistTimer;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  List<DownloadTask> get tasks => List<DownloadTask>.unmodifiable(_tasks);
  int get activeCount => _active;
  bool get hasActiveDownloads => _active > 0;
  List<DownloadTask> get recent => _tasks.take(5).toList(growable: false);

  Future<void> init() async {
    if (_initialized) return;
    final List<DownloadTask> loaded = await _store.load();
    for (final DownloadTask task in loaded) {
      if (task.status == TaskStatus.preparing || task.status == TaskStatus.downloading) {
        // The app closed mid-download: keep the bytes, wait for the user.
        task.status = task.receivedBytes > 0 ? TaskStatus.paused : TaskStatus.queued;
      }
      task.speedBytesPerSecond = null;
      task.etaSeconds = null;
      task.prepareProgress = null;
    }
    _tasks
      ..clear()
      ..addAll(loaded);
    _initialized = true;
    _safeNotify(force: true);
    unawaited(_pump());
  }

  DownloadTask enqueue({required MediaInfo info, required MediaFormat format}) {
    final String title = info.title.trim().isEmpty ? info.url : info.title.trim();
    // On-device-resolved formats (YouTube on the phone) carry their own
    // stream address and download exactly like a direct media link.
    final String? streamUrl = format.streamUrl;
    final bool onDevice = streamUrl != null && streamUrl.isNotEmpty;
    final DownloadTask task = DownloadTask(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_tasks.length}',
      url: onDevice ? streamUrl : info.url,
      title: title,
      platform: info.platform,
      formatId: format.formatId,
      formatLabel: format.label,
      ext: format.ext,
      kind: format.kind,
      thumbnail: info.thumbnail,
      isDirect: info.isDirect || onDevice,
    );
    _tasks.insert(0, task);
    _schedulePersist();
    _safeNotify(force: true);
    unawaited(_pump());
    return task;
  }

  Future<void> _pump() async {
    if (_disposed) return;
    while (_active < maxConcurrent) {
      DownloadTask? next;
      for (final DownloadTask task in _tasks) {
        if (task.status == TaskStatus.queued && !_running.contains(task.id)) {
          next = task;
          break;
        }
      }
      if (next == null) return;
      _running.add(next.id);
      _active++;
      unawaited(_run(next));
    }
  }

  Future<void> _run(DownloadTask task) async {
    task.pauseRequested = false;
    task.cancelRequested = false;
    task.error = null;
    task.errorDetail = null;
    task.prepareProgress = null;
    task.status = TaskStatus.preparing;
    _safeNotify(force: true);
    try {
      if (task.isDirect) {
        task.status = TaskStatus.downloading;
        _safeNotify(force: true);
        await _downloadStream(task);
      } else {
        await _prepareOnServer(task);
        task.status = TaskStatus.downloading;
        task.receivedBytes = 0;
        task.prepareProgress = null;
        _safeNotify(force: true);
        await _downloadStream(task, jobFile: true);
      }
      if (task.status != TaskStatus.paused && task.status != TaskStatus.canceled) {
        task.status = TaskStatus.completed;
        final int total = task.totalBytes ?? task.receivedBytes;
        task.totalBytes = total;
        task.receivedBytes = total;
        task.finishedAt = DateTime.now();
      }
    } on _PauseSignal {
      task.status = TaskStatus.paused;
      await _releaseServerJob(task);
    } on _CancelSignal {
      task.status = TaskStatus.canceled;
      await _releaseServerJob(task);
      await _deleteFile(task, clearPath: true);
    } catch (error) {
      task.status = TaskStatus.failed;
      task.error = messageKeyFor(error);
      if (error is ApiException && error.message.isNotEmpty) {
        task.errorDetail = error.message;
      }
      await _releaseServerJob(task);
    } finally {
      task.prepareProgress = null;
      task.speedBytesPerSecond = null;
      task.etaSeconds = null;
      _running.remove(task.id);
      if (_active > 0) _active--;
      _schedulePersist();
      _safeNotify(force: true);
      unawaited(_pump());
    }
  }

  Future<void> _releaseServerJob(DownloadTask task) async {
    final String? jobId = task.serverJobId;
    if (jobId == null) return;
    task.serverJobId = null;
    await _api.cancelJob(jobId);
  }

  Future<void> _prepareOnServer(DownloadTask task) async {
    final JobInfo created = await _api.createJob(
      url: task.url,
      formatId: task.formatId,
      audioOnly: task.kind == FormatKind.audio,
    );
    task.serverJobId = created.id;
    JobInfo job = created;
    final DateTime deadline = DateTime.now().add(const Duration(minutes: 20));
    while (!job.isDone) {
      if (job.isFailed) throw ApiException('job_failed', job.error ?? 'Server job failed');
      if (DateTime.now().isAfter(deadline)) throw ApiException('timeout', 'Server job timed out');
      _checkSignals(task);
      await Future<void>.delayed(pollInterval);
      _checkSignals(task);
      job = await _api.jobStatus(job.id);
      task.prepareProgress = job.progress.clamp(0.0, 1.0);
      task.speedBytesPerSecond = job.speedBps;
      task.etaSeconds = job.etaSeconds;
      if (job.sizeBytes != null && job.sizeBytes! > 0) task.totalBytes = job.sizeBytes;
      _safeNotify();
    }
    if (job.sizeBytes != null && job.sizeBytes! > 0) task.totalBytes = job.sizeBytes;
    task.prepareProgress = 1;
    _checkSignals(task);
  }

  Future<void> _downloadStream(DownloadTask task, {bool jobFile = false}) async {
    final Directory dir = await _directoryProvider();
    final File target = await _resolveTargetFile(task, dir);
    task.filePath = target.path;

    for (int attempt = 0; attempt < 2; attempt++) {
      int start = task.receivedBytes;
      if (start > 0) {
        final bool exists = await target.exists();
        final int length = exists ? await target.length() : 0;
        if (length != start) {
          start = 0;
          task.receivedBytes = 0;
        }
      }
      final http.StreamedResponse response = jobFile
          ? await _api.openJobFile(task.serverJobId!, startByte: start)
          : await _api.openDirect(task.url, startByte: start);

      if (response.statusCode == 416 && attempt == 0) {
        // Stale resume point: throw away the partial file and try once more.
        task.receivedBytes = 0;
        if (await target.exists()) await target.delete();
        continue;
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw ApiException('http_${response.statusCode}', 'HTTP ${response.statusCode}',
            statusCode: response.statusCode);
      }

      final bool resumed = response.statusCode == 206 && start > 0;
      if (!resumed) {
        start = 0;
        task.receivedBytes = 0;
      }
      final int? contentLength = response.contentLength;
      if (contentLength != null && contentLength > 0) {
        task.totalBytes = start + contentLength;
      }
      _safeNotify(force: true);
      await _consume(task, target, response, resumed: resumed);
      return;
    }
    throw ApiException('http_416', 'The server could not resume this download');
  }

  Future<void> _consume(
    DownloadTask task,
    File target,
    http.StreamedResponse response, {
    required bool resumed,
  }) async {
    final IOSink sink = target.openWrite(mode: resumed ? FileMode.append : FileMode.write);
    final Completer<void> completer = Completer<void>();
    late final StreamSubscription<List<int>> subscription;
    DateTime sampleAt = DateTime.now();
    int sampleBytes = task.receivedBytes;

    void finish([Object? error]) {
      if (completer.isCompleted) return;
      if (error != null) {
        completer.completeError(error);
      } else {
        completer.complete();
      }
    }

    subscription = response.stream.listen(
      (List<int> chunk) {
        sink.add(chunk);
        task.receivedBytes += chunk.length;
        final DateTime now = DateTime.now();
        final int elapsed = now.difference(sampleAt).inMilliseconds;
        if (elapsed >= 500) {
          final double speed = (task.receivedBytes - sampleBytes) * 1000 / elapsed;
          task.speedBytesPerSecond = speed;
          final int? total = task.totalBytes;
          task.etaSeconds = (speed > 1024 && total != null && total > task.receivedBytes)
              ? ((total - task.receivedBytes) / speed).round()
              : null;
          sampleAt = now;
          sampleBytes = task.receivedBytes;
          _safeNotify();
        }
        if (task.cancelRequested) {
          unawaited(subscription.cancel());
          finish(const _CancelSignal());
        } else if (task.pauseRequested) {
          unawaited(subscription.cancel());
          finish(const _PauseSignal());
        }
      },
      onError: (Object error, StackTrace stack) => finish(ApiException('network', error.toString())),
      onDone: finish,
      cancelOnError: true,
    );

    try {
      await completer.future;
    } finally {
      await subscription.cancel();
      await sink.flush();
      await sink.close();
    }
  }

  Future<File> _resolveTargetFile(DownloadTask task, Directory dir) async {
    final String? existing = task.filePath;
    if (existing != null && existing.isNotEmpty) {
      final File file = File(existing);
      if (await file.exists()) {
        final int length = await file.length();
        if (task.receivedBytes == 0 || length == task.receivedBytes) return file;
      } else if (task.receivedBytes == 0) {
        return file;
      }
    }
    final String name = safeFileName(task.title, extension: task.ext);
    File candidate = File('${dir.path}/$name');
    int index = 2;
    while (await candidate.exists()) {
      final int length = await candidate.length();
      if (task.receivedBytes > 0 && length == task.receivedBytes) return candidate;
      final int dot = name.lastIndexOf('.');
      final String stem = dot > 0 ? name.substring(0, dot) : name;
      final String ext = dot > 0 ? name.substring(dot) : '';
      candidate = File('${dir.path}/$stem ($index)$ext');
      index++;
      if (index > 500) break;
    }
    return candidate;
  }

  void _checkSignals(DownloadTask task) {
    if (task.cancelRequested) throw const _CancelSignal();
    if (task.pauseRequested) throw const _PauseSignal();
  }

  Future<void> pause(DownloadTask task) async {
    if (task.status == TaskStatus.queued) {
      task.status = TaskStatus.paused;
      _schedulePersist();
      _safeNotify(force: true);
      return;
    }
    if (!task.status.isActive) return;
    task.pauseRequested = true;
    _safeNotify(force: true);
  }

  Future<void> resume(DownloadTask task) async {
    if (task.status != TaskStatus.paused &&
        task.status != TaskStatus.failed &&
        task.status != TaskStatus.canceled) {
      return;
    }
    task.pauseRequested = false;
    task.cancelRequested = false;
    task.error = null;
    task.errorDetail = null;
    task.status = TaskStatus.queued;
    _schedulePersist();
    _safeNotify(force: true);
    unawaited(_pump());
  }

  Future<void> cancel(DownloadTask task) async {
    if (task.status.isActive) {
      task.cancelRequested = true;
      _safeNotify(force: true);
      return;
    }
    task.status = TaskStatus.canceled;
    await _deleteFile(task, clearPath: true);
    _schedulePersist();
    _safeNotify(force: true);
  }

  Future<void> retry(DownloadTask task) async {
    task.receivedBytes = 0;
    task.totalBytes = null;
    await _deleteFile(task, clearPath: true);
    await _releaseServerJob(task);
    await resume(task);
  }

  Future<void> remove(DownloadTask task) async {
    if (task.status.isActive) {
      task.cancelRequested = true;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await _deleteFile(task, clearPath: true);
    await _releaseServerJob(task);
    _tasks.removeWhere((DownloadTask t) => t.id == task.id);
    _schedulePersist();
    _safeNotify(force: true);
  }

  Future<void> clearCompleted() async {
    final List<DownloadTask> finished = _tasks.where((DownloadTask t) => t.status.isFinished).toList();
    for (final DownloadTask task in finished) {
      await _deleteFile(task, clearPath: true);
      _tasks.removeWhere((DownloadTask t) => t.id == task.id);
    }
    _schedulePersist();
    _safeNotify(force: true);
  }

  Future<void> _deleteFile(DownloadTask task, {bool clearPath = false}) async {
    final String? path = task.filePath;
    if (path == null) return;
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Deleting is best effort.
    }
    if (clearPath) task.filePath = null;
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_store.save(_tasks));
    });
  }

  void _safeNotify({bool force = false}) {
    if (_disposed) return;
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastNotify).inMilliseconds < 100) return;
    _lastNotify = now;
    notifyListeners();
  }

  Future<void> flush() async {
    _persistTimer?.cancel();
    await _store.save(_tasks);
  }

  @override
  void dispose() {
    _disposed = true;
    _persistTimer?.cancel();
    super.dispose();
  }
}
