import '../data/api/extractor_api.dart';

/// An error that already knows which localized message to show.
class AppFailure implements Exception {
  const AppFailure(this.messageKey, {this.detail});

  final String messageKey;
  final String? detail;

  @override
  String toString() => 'AppFailure($messageKey${detail == null ? '' : ': $detail'})';
}

/// Maps any thrown object to an [AppStrings] key the UI can render.
String messageKeyFor(Object error) {
  if (error is AppFailure) return error.messageKey;
  if (error is ApiException) {
    if (error.statusCode == 429) return 'serverBusy';
    if (error.statusCode == 422 &&
        error.message.toLowerCase().contains('private or needs a login')) {
      return 'loginRequired';
    }
    if (error.statusCode != null && error.statusCode! >= 500) return 'serverDown';
    switch (error.code) {
      case 'no_server':
        return 'noServerTitle';
      case 'timeout':
        return 'jobTimeout';
      case 'network':
        return 'connectionFailed';
      case 'invalid_url':
        return 'invalidUrl';
      case 'job_failed':
        return 'taskFailed';
      default:
        return 'analysisFailed';
    }
  }
  return 'error';
}
