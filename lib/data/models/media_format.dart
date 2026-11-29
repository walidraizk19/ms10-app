import 'package:flutter/foundation.dart';

enum FormatKind { video, audio }

/// One selectable quality of a remote media item.
@immutable
class MediaFormat {
  const MediaFormat({
    required this.formatId,
    required this.label,
    required this.ext,
    required this.kind,
    this.height,
    this.fps,
    this.bitrateKbps,
    this.filesizeBytes,
    this.hasAudio = true,
    this.needsMerge = false,
    this.streamUrl,
  });

  final String formatId;
  final String label;
  final String ext;
  final FormatKind kind;
  final int? height;
  final int? fps;
  final int? bitrateKbps;
  final int? filesizeBytes;
  final bool hasAudio;
  final bool needsMerge;

  /// Direct stream address for on-device-resolved formats (e.g. YouTube
  /// resolved on the phone). Null for server-resolved formats.
  final String? streamUrl;

  bool get isAudio => kind == FormatKind.audio;

  String get subtitleParts {
    final List<String> parts = <String>[
      if (filesizeBytes != null) _size,
      if (bitrateKbps != null) '$bitrateKbps kbps',
      if (fps != null && !isAudio) '$fps fps',
      ext.toUpperCase(),
    ];
    // LTR isolate: digits and Latin units keep left-to-right order inside
    // Arabic (RTL) rows.
    return '\u2066${parts.join(' • ')}\u2069';
  }

  String get _size {
    final int? bytes = filesizeBytes;
    if (bytes == null) return '—';
    const List<String> units = <String>['B', 'KB', 'MB', 'GB'];
    double value = bytes.toDouble();
    int unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '\u2066${value.toStringAsFixed(unit == 0 || value >= 100 ? 0 : 1)} ${units[unit]}\u2069';
  }

  factory MediaFormat.fromJson(Map<String, dynamic> json) {
    return MediaFormat(
      formatId: (json['format_id'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      ext: (json['ext'] ?? 'mp4').toString(),
      kind: (json['kind'] ?? 'video').toString() == 'audio' ? FormatKind.audio : FormatKind.video,
      height: _asInt(json['height']),
      fps: _asInt(json['fps']),
      bitrateKbps: _asInt(json['bitrate_kbps']),
      filesizeBytes: _asInt(json['filesize_bytes']),
      hasAudio: json['has_audio'] as bool? ?? true,
      needsMerge: json['needs_merge'] as bool? ?? false,
      streamUrl: json['stream_url']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'format_id': formatId,
        'label': label,
        'ext': ext,
        'kind': kind == FormatKind.audio ? 'audio' : 'video',
        'height': height,
        'fps': fps,
        'bitrate_kbps': bitrateKbps,
        'filesize_bytes': filesizeBytes,
        'has_audio': hasAudio,
        'needs_merge': needsMerge,
        'stream_url': streamUrl,
      };

  static int? _asInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.round();
    return int.tryParse(value.toString());
  }
}

/// Video first (highest resolution first), then audio (highest bitrate first).
List<MediaFormat> sortFormats(List<MediaFormat> formats) {
  final List<MediaFormat> copy = List<MediaFormat>.of(formats);
  copy.sort((MediaFormat a, MediaFormat b) {
    if (a.isAudio != b.isAudio) return a.isAudio ? 1 : -1;
    if (a.isAudio) {
      final int bitrate = (b.bitrateKbps ?? 0).compareTo(a.bitrateKbps ?? 0);
      if (bitrate != 0) return bitrate;
      return (b.filesizeBytes ?? 0).compareTo(a.filesizeBytes ?? 0);
    }
    final int height = (b.height ?? 0).compareTo(a.height ?? 0);
    if (height != 0) return height;
    final int size = (b.filesizeBytes ?? 0).compareTo(a.filesizeBytes ?? 0);
    if (size != 0) return size;
    return a.label.compareTo(b.label);
  });
  return copy;
}
