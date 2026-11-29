import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/core/formatters.dart';

const String lri = '\u2066';
const String pdi = '\u2069';

String ltr(String v) => '$lri$v$pdi';

void main() {
  test('formatBytes picks sane units', () {
    expect(formatBytes(null), '—');
    expect(formatBytes(0), '—');
    expect(formatBytes(512), ltr('512 B'));
    expect(formatBytes(1024), ltr('1.00 KB'));
    expect(formatBytes(1024 * 1024 * 12), ltr('12.0 MB'));
    expect(formatBytes(1024 * 1024 * 1024 * 3), ltr('3.00 GB'));
  });

  test('formatDuration hides hours below one hour', () {
    expect(formatDuration(const Duration(seconds: 9)), ltr('0:09'));
    expect(formatDuration(const Duration(minutes: 3, seconds: 7)), ltr('3:07'));
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), ltr('1:02:03'));
    expect(formatDuration(null), '—');
  });

  test('formatSpeed and formatEta', () {
    expect(formatSpeed(1024 * 1024 * 2.5), ltr('${ltr('2.50 MB')}/s'));
    expect(formatSpeed(null), '—');
    expect(formatEta(45), ltr('45s'));
    expect(formatEta(125), ltr('2m 5s'));
    expect(formatEta(3700), ltr('1h 1m'));
    expect(formatEta(null), '—');
  });

  test('formatPercent clamps and rounds', () {
    expect(formatPercent(0), ltr('0%'));
    expect(formatPercent(0.456), ltr('46%'));
    expect(formatPercent(1.4), ltr('100%'));
    expect(formatPercent(-1), ltr('0%'));
  });
}
