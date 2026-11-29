import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/core/app_strings.dart';

void main() {
  test('Arabic and English define exactly the same keys', () {
    final Set<String> ar = AppStrings.ar.keys;
    final Set<String> en = AppStrings.en.keys;
    expect(ar.difference(en), isEmpty, reason: 'keys missing from English');
    expect(en.difference(ar), isEmpty, reason: 'keys missing from Arabic');
  });

  test('no string is empty', () {
    for (final String key in AppStrings.ar.keys) {
      expect(AppStrings.ar.t(key).trim(), isNotEmpty, reason: 'empty Arabic string: $key');
      expect(AppStrings.en.t(key).trim(), isNotEmpty, reason: 'empty English string: $key');
    }
  });

  test('unknown keys fall back to the key itself', () {
    expect(AppStrings.ar.t('does_not_exist'), 'does_not_exist');
  });
}
