/// Non-web stub: in-page blob downloads are a browser-only flow.
class WebBlobDownload {
  WebBlobDownload._();

  void cancel() {}
}

WebBlobDownload startWebBlobDownload({
  required String url,
  required String fileName,
  Map<String, String> headers = const <String, String>{},
  required void Function(int receivedBytes, int? totalBytes) onProgress,
  required void Function(String message) onError,
  required void Function() onDone,
}) {
  throw UnsupportedError('startWebBlobDownload is only available on web');
}
