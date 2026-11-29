import 'dart:async';
import 'dart:html' as html;

/// Handle for an in-flight browser download; call [cancel] to abort it.
class WebBlobDownload {
  WebBlobDownload._(this._request);

  final html.HttpRequest _request;

  void cancel() => _request.abort();
}

/// Downloads [url] into memory as a Blob with live byte progress, then saves
/// it through the browser's own download flow (an anchor with a download
/// attribute). The page never navigates away.
///
/// The whole file lives in memory until the browser saves it, so callers
/// must enforce a size cap and say so honestly.
WebBlobDownload startWebBlobDownload({
  required String url,
  required String fileName,
  Map<String, String> headers = const <String, String>{},
  required void Function(int receivedBytes, int? totalBytes) onProgress,
  required void Function() onDone,
  required void Function(String message) onError,
}) {
  final html.HttpRequest request = html.HttpRequest();
  final WebBlobDownload handle = WebBlobDownload._(request);
  request
    ..open('GET', url, async: true)
    ..responseType = 'blob';
  headers.forEach(request.setRequestHeader);
  request.onProgress.listen((html.ProgressEvent event) {
    final int received = event.loaded ?? 0;
    final bool computable = event.lengthComputable;
    onProgress(received, computable ? event.total : null);
  });
  request.onLoad.listen((_) {
    final int status = request.status ?? 0;
    final Object? response = request.response;
    if ((status == 200 || status == 206) && response is html.Blob) {
      final String objectUrl = html.Url.createObjectUrlFromBlob(response);
      final html.AnchorElement anchor = html.AnchorElement(href: objectUrl)
        ..download = fileName
        ..style.display = 'none';
      html.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
      Timer(const Duration(seconds: 15), () => html.Url.revokeObjectUrl(objectUrl));
      onDone();
    } else {
      onError('HTTP $status');
    }
  });
  request.onError.listen((_) => onError('network'));
  request.send();
  return handle;
}
