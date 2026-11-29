import 'package:flutter/foundation.dart';

import '../../core/url_utils.dart';
import 'media_format.dart';

enum TaskStatus { queued, preparing, downloading, paused, completed, failed, canceled }

extension TaskStatusX on TaskStatus {
  bool get isActive => this == TaskStatus.preparing || this == TaskStatus.downloading;
  bool get isFinished => this == TaskStatus.completed || this == TaskStatus.failed || this == TaskStatus.canceled;
  String get key => name;
}

/// A single download, persisted between launches.
class DownloadTask {
  DownloadTask({
    required this.id,
    required this.url,
    required this.title,
    required this.platform,
    required this.formatId,
    required this.formatLabel,
    required this.ext,
    required this.kind,
    this.totalBytes,
    this.receivedBytes = 0,
    this.status = TaskStatus.queued,
    this.error,
    this.filePath,
    this.thumbnail,
    this.serverJobId,
    this.isDirect = false,
    DateTime? createdAt,
    this.finishedAt,
    this.speedBytesPerSecond,
    this.etaSeconds,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String url;
  final String title;
  final MediaPlatform platform;
  final String formatId;
  final String formatLabel;
  final String ext;
  final FormatKind kind;
  final bool isDirect;
  final String? thumbnail;
  final DateTime createdAt;

  int? totalBytes;
  int receivedBytes;
  TaskStatus status;
  String? error;
  String? filePath;
  String? serverJobId;
  DateTime? finishedAt;
  double? speedBytesPerSecond;
  int? etaSeconds;

  /// Server-side preparation progress (0..1) while a job is being prepared.
  double? prepareProgress;

  /// Raw technical detail from the server, shown only in the failure sheet.
  String? errorDetail;

  /// True while the user asked to pause; the running loop stops at the next chunk.
  bool pauseRequested = false;
  bool cancelRequested = false;

  double get progress {
    if (status == TaskStatus.completed) return 1;
    final int? total = totalBytes;
    if (total == null || total <= 0) return 0;
    return (receivedBytes / total).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'url': url,
        'title': title,
        'platform': platform.name,
        'format_id': formatId,
        'format_label': formatLabel,
        'ext': ext,
        'kind': kind.name,
        'is_direct': isDirect,
        'thumbnail': thumbnail,
        'total_bytes': totalBytes,
        'received_bytes': receivedBytes,
        'status': status.name,
        'error': error,
        'file_path': filePath,
        'server_job_id': serverJobId,
        'created_at': createdAt.toIso8601String(),
        'finished_at': finishedAt?.toIso8601String(),
      };

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    return DownloadTask(
      id: (json['id'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      title: (json['title'] ?? 'MS10').toString(),
      platform: _platform(json['platform']?.toString()),
      formatId: (json['format_id'] ?? '').toString(),
      formatLabel: (json['format_label'] ?? '').toString(),
      ext: (json['ext'] ?? 'mp4').toString(),
      kind: json['kind']?.toString() == 'audio' ? FormatKind.audio : FormatKind.video,
      isDirect: json['is_direct'] as bool? ?? false,
      thumbnail: json['thumbnail']?.toString(),
      totalBytes: _int(json['total_bytes']),
      receivedBytes: _int(json['received_bytes']) ?? 0,
      status: _status(json['status']?.toString()),
      error: json['error']?.toString(),
      filePath: json['file_path']?.toString(),
      serverJobId: json['server_job_id']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      finishedAt: DateTime.tryParse(json['finished_at']?.toString() ?? ''),
    );
  }

  static MediaPlatform _platform(String? name) {
    for (final MediaPlatform p in MediaPlatform.values) {
      if (p.name == name) return p;
    }
    return MediaPlatform.unknown;
  }

  static TaskStatus _status(String? name) {
    for (final TaskStatus s in TaskStatus.values) {
      if (s.name == name) return s;
    }
    return TaskStatus.queued;
  }

  static int? _int(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.round();
    return int.tryParse(value.toString());
  }

  @visibleForTesting
  void debugSet({int? receivedBytes, int? totalBytes, TaskStatus? status}) {
    if (receivedBytes != null) this.receivedBytes = receivedBytes;
    if (totalBytes != null) this.totalBytes = totalBytes;
    if (status != null) this.status = status;
  }
}
