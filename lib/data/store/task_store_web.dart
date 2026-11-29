import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_task.dart';

/// Web history: browsers have no file system, so the JSON history lives in
/// shared_preferences (localStorage) instead of a file.
class TaskStore {
  TaskStore({Object? directoryProvider});

  static const String _key = 'ms10_tasks_history';

  Future<List<DownloadTask>> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String raw = prefs.getString(_key) ?? '';
      if (raw.trim().isEmpty) return <DownloadTask>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <DownloadTask>[];
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> e) => DownloadTask.fromJson(Map<String, dynamic>.from(e)))
          .where((DownloadTask t) => t.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <DownloadTask>[];
    }
  }

  Future<void> save(List<DownloadTask> tasks) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String raw = jsonEncode(tasks.map((DownloadTask t) => t.toJson()).toList());
      await prefs.setString(_key, raw);
    } catch (_) {
      // History is best-effort on the web too.
    }
  }
}
