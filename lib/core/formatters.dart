/// Small, dependency-free formatting helpers used across the UI.
///
/// Values made of digits and Latin units (e.g. "3.20 MB") are wrapped in
/// Unicode LTR isolates so they keep their left-to-right order when the
/// string lands inside an Arabic (RTL) paragraph.
const String _lri = '\u2066';
const String _pdi = '\u2069';

String _ltr(String value) => '$_lri$value$_pdi';

String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '—';
  const List<String> units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  double value = bytes.toDouble();
  int unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final int digits = unit == 0 || value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  return _ltr('${value.toStringAsFixed(digits)} ${units[unit]}');
}

String formatDuration(Duration? duration) {
  if (duration == null) return '—';
  final int hours = duration.inHours;
  final int minutes = duration.inMinutes.remainder(60);
  final int seconds = duration.inSeconds.remainder(60);
  if (hours > 0) {
    return _ltr('$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}');
  }
  return _ltr('$minutes:${seconds.toString().padLeft(2, '0')}');
}

String formatSpeed(double? bytesPerSecond) {
  if (bytesPerSecond == null || bytesPerSecond <= 0) return '—';
  return _ltr('${formatBytes(bytesPerSecond.round())}/s');
}

String formatEta(int? seconds) {
  if (seconds == null || seconds <= 0 || seconds > 86400) return '—';
  final Duration d = Duration(seconds: seconds);
  if (d.inHours > 0) return _ltr('${d.inHours}h ${d.inMinutes.remainder(60)}m');
  if (d.inMinutes > 0) return _ltr('${d.inMinutes}m ${d.inSeconds.remainder(60)}s');
  return _ltr('${d.inSeconds}s');
}

String formatPercent(double fraction) {
  final double clamped = fraction.isNaN ? 0 : fraction.clamp(0.0, 1.0);
  return _ltr('${(clamped * 100).round()}%');
}

String formatCount(int? value) {
  if (value == null) return '—';
  if (value >= 1000000) return _ltr('${(value / 1000000).toStringAsFixed(1)}M');
  if (value >= 1000) return _ltr('${(value / 1000).toStringAsFixed(1)}K');
  return _ltr('$value');
}
