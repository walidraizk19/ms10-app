import 'package:flutter/foundation.dart';

import '../core/errors.dart';
import '../data/api/extractor_api.dart';
import '../data/models/download_task.dart';
import '../data/models/media_info.dart';
// ignore: unused_import
import '../data/models/media_format.dart';
import '../data/store/task_store.dart';

/// Web download manager: browsers cannot stream to disk, so this keeps the
/// history list working and refuses real transfers with a clear, localizable
/// failure the UI can explain.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required ExtractorApi api,
    required TaskStore store,
    Object? directoryProvider,
    int maxConcurrent = 2,
    Duration pollInterval = const Duration(milliseconds: 700),
  }) : _store = store;

  final TaskStore _store;

  final List<DownloadTask> _tasks = <DownloadTask>[];
  bool _initialized = false;

  List<DownloadTask> get tasks => List<DownloadTask>.unmodifiable(_tasks);
  int get activeCount => 0;
  bool get hasActiveDownloads => false;
  List<DownloadTask> get recent => _tasks.take(5).toList(growable: false);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _tasks
      ..clear()
      ..addAll(await _store.load());
    notifyListeners();
  }

  /// Never reached for supported flows: the analyze screen handles web
  /// downloads itself. Throws a clear failure if anything else calls it.
  DownloadTask enqueue({required MediaInfo info, required MediaFormat format}) {
    throw const AppFailure('webNeedsApp');
  }

  Future<void> pause(DownloadTask task) async {}
  Future<void> resume(DownloadTask task) async {}
  Future<void> cancel(DownloadTask task) async {}
  Future<void> retry(DownloadTask task) async {
    throw const AppFailure('webNeedsApp');
  }

  Future<void> remove(DownloadTask task) async {
    _tasks.removeWhere((DownloadTask t) => t.id == task.id);
    await _store.save(_tasks);
    notifyListeners();
  }

  Future<void> clearCompleted() async {
    _tasks.removeWhere((DownloadTask t) => t.status.isFinished);
    await _store.save(_tasks);
    notifyListeners();
  }

  Future<void> flush() async => _store.save(_tasks);
}
