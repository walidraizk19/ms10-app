import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/core/errors.dart';
import 'package:ms10/data/api/extractor_api.dart';

void main() {
  test('422 with private/login detail maps to loginRequired', () {
    final key = messageKeyFor(
      ApiException('http', 'This video is private or needs a login', statusCode: 422),
    );
    expect(key, 'loginRequired');
  });

  test('plain 422 still maps to analysisFailed', () {
    final key = messageKeyFor(
      ApiException('http', 'Could not read this link', statusCode: 422),
    );
    expect(key, 'analysisFailed');
  });

  test('unsupported link maps to analysisFailed', () {
    final key = messageKeyFor(
      ApiException('http', 'This link is not supported', statusCode: 422),
    );
    expect(key, 'analysisFailed');
  });
}
