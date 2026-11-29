import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/download_task.dart';

/// Persists the download history as a small JSON file.
class TaskStore {
  TaskStore({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;

  Future<File> _file() async {
    final Directory dir = await _directoryProvider();
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/ms10_tasks.json');
  }

  Future<List<DownloadTask>> load() async {
    try {
      final File file = await _file();
      if (!await file.exists()) return <DownloadTask>[];
      final String raw = await file.readAsString();
      if (raw.trim().isEmpty) return <DownloadTask>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <DownloadTask>[];
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> e) => DownloadTask.fromJson(Map<String, dynamic>.from(e)))
          .where((DownloadTask t) => t.id.isNotEmpty)
          .toList();
    } catch (_) {
      // A corrupt history file must never block the app.
      return <DownloadTask>[];
    }
  }

  Future<void> save(List<DownloadTask> tasks) async {
    try {
      final File file = await _file();
      final String raw = jsonEncode(tasks.map((DownloadTask t) => t.toJson()).toList());
      await file.writeAsString(raw, flush: true);
    } catch (_) {
      // Ignore write failures (for example a full disk); downloads still work.
    }
  }
}
