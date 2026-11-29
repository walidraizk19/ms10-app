import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/core/url_utils.dart';
import 'package:ms10/data/api/extractor_api.dart';
import 'package:ms10/data/models/download_task.dart';
import 'package:ms10/data/models/media_format.dart';
import 'package:ms10/data/models/media_info.dart';
import 'package:ms10/data/store/task_store.dart';
import 'package:ms10/services/download_manager.dart';

import 'fake_server.dart';

Future<void> waitUntil(bool Function() predicate, {Duration timeout = const Duration(seconds: 10)}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting for condition');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late Directory dir;
  late FakeServer server;
  late ExtractorApi api;
  late DownloadManager manager;

  DownloadManager buildManager() {
    return DownloadManager(
      api: api,
      store: TaskStore(directoryProvider: () async => dir),
      directoryProvider: () async => dir,
      pollInterval: const Duration(milliseconds: 10),
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ms10_dl_test');
    server = FakeServer(fileBytes: 4096, pollsBeforeDone: 1);
    api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: server.client);
    manager = buildManager();
    await manager.init();
  });

  tearDown(() async {
    manager.dispose();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('direct link downloads the whole file', () async {
    final MediaInfo info = MediaInfo.direct('https://ms10.test/media/file.mp4');
    manager.enqueue(info: info, format: info.formats.single);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.completed);
    final DownloadTask task = manager.tasks.single;
    expect(task.filePath, isNotNull);
    final File file = File(task.filePath!);
    expect(await file.exists(), isTrue);
    expect(await file.length(), 4096);
    expect(task.progress, 1.0);
  });

  test('server job: resolve, prepare, download, complete', () async {
    final MediaInfo info = await api.resolve('https://www.youtube.com/watch?v=abc');
    final MediaFormat format = info.formats.firstWhere((MediaFormat f) => f.formatId == '22');
    manager.enqueue(info: info, format: format);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.completed);
    final DownloadTask task = manager.tasks.single;
    expect(server.createJobCalls, 1);
    expect(task.totalBytes, 4096);
    expect(await File(task.filePath!).length(), 4096);
    expect(task.serverJobId, isNotNull);
  });

  test('a failed server job marks the task failed with a message key', () async {
    server.failJob = true;
    final MediaInfo info = await api.resolve('https://www.youtube.com/watch?v=abc');
    manager.enqueue(info: info, format: info.formats.first);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.failed);
    expect(manager.tasks.single.error, 'taskFailed');
    expect(manager.tasks.single.errorDetail, contains('unavailable'));
  });

  test('pausing while the server prepares, then resuming, still completes', () async {
    server.pollsBeforeDone = 100000;
    final MediaInfo info = await api.resolve('https://www.youtube.com/watch?v=abc');
    manager.enqueue(info: info, format: info.formats.first);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.preparing);
    await manager.pause(manager.tasks.single);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.paused);
    expect(server.cancelCalls, greaterThanOrEqualTo(1));

    server.pollsBeforeDone = 0;
    await manager.resume(manager.tasks.single);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.completed);
    expect(await File(manager.tasks.single.filePath!).length(), 4096);
  });

  test('cancelling an active task leaves no partial file', () async {
    server.pollsBeforeDone = 100000;
    final MediaInfo info = await api.resolve('https://www.youtube.com/watch?v=abc');
    manager.enqueue(info: info, format: info.formats.first);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.preparing);
    await manager.cancel(manager.tasks.single);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.canceled);
    final String? path = manager.tasks.single.filePath;
    if (path != null) expect(await File(path).exists(), isFalse);
  });

  test('history survives a restart', () async {
    final MediaInfo info = MediaInfo.direct('https://ms10.test/media/file.mp4');
    manager.enqueue(info: info, format: info.formats.single);
    await waitUntil(() => manager.tasks.single.status == TaskStatus.completed);
    await manager.flush();

    final DownloadManager second = buildManager();
    await second.init();
    expect(second.tasks.length, 1);
    expect(second.tasks.single.status, TaskStatus.completed);
    expect(second.tasks.single.title, isNotEmpty);
    second.dispose();
  });

  test('an interrupted download is restored as paused, never as running', () async {
    final TaskStore store = TaskStore(directoryProvider: () async => dir);
    final DownloadTask stale = DownloadTask(
      id: 'stale',
      url: 'https://x/y.mp4',
      title: 'Stale',
      platform: MediaPlatform.unknown,
      formatId: 'direct',
      formatLabel: 'MP4',
      ext: 'mp4',
      kind: FormatKind.video,
      status: TaskStatus.downloading,
      receivedBytes: 100,
      totalBytes: 1000,
    );
    await store.save(<DownloadTask>[stale]);
    final DownloadManager third = buildManager();
    await third.init();
    expect(third.tasks.single.status, TaskStatus.paused);
    expect(third.tasks.single.progress, 0.1);
    third.dispose();
  });
}
