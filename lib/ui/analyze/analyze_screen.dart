import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/api/extractor_api.dart';
import '../../data/models/media_format.dart';
import '../../data/models/media_info.dart';
import '../../services/web_blob_downloader.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

class AnalyzeScreen extends StatefulWidget {
  const AnalyzeScreen({super.key, required this.info, required this.onStartDownload});

  final MediaInfo info;
  final VoidCallback onStartDownload;

  @override
  State<AnalyzeScreen> createState() => _AnalyzeScreenState();
}

class _AnalyzeScreenState extends State<AnalyzeScreen> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.info.videoFormats.isEmpty ? 1 : 0;
  }

  void _start(MediaFormat format) {
    final AppServices services = AppScope.of(context);
    final AppStrings s = AppStrings.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    if (kIsWeb) {
      messenger.hideCurrentSnackBar();
      if (widget.info.isDirect) {
        _startWebDirect(format);
      } else {
        _startWebJob(format);
      }
      return;
    }
    final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
    services.downloads.enqueue(info: widget.info, format: format);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${s.t('downloading')}: ${format.label}')));
    navigator.pop();
    widget.onStartDownload();
    if (overlay != null) DownloadFlyChip.play(overlay);
  }

  String _fileNameFor(MediaFormat format) {
    final String base = widget.info.title.trim().isEmpty ? 'MS10' : widget.info.title.trim();
    final String safe = base.replaceAll(RegExp(r'[^\w\u0600-\u06FF .-]+'), '_');
    final String ext = format.ext.trim().isEmpty ? 'mp4' : format.ext.trim();
    return '$safe.$ext';
  }

  /// Web flow for server-backed links: the server prepares the file as a
  /// job, then the page itself downloads it with live byte progress and
  /// saves it through the browser. The page never navigates away.
  Future<void> _startWebJob(MediaFormat format) async {
    final AppServices services = AppScope.of(context);
    final AppStrings s = AppStrings.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final JobInfo job;
    try {
      job = await services.api.createJob(
        url: widget.info.url,
        formatId: format.formatId,
        audioOnly: format.kind == FormatKind.audio,
      );
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('${s.t('webServerFailed')} (${error.message})')));
      return;
    }
    if (!mounted) return;
    final String? outcome = await showModalBottomSheet<String>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: const Color(0x00000000),
      builder: (BuildContext context) =>
          _WebDownloadDialog(jobId: job.id, fallbackFileName: _fileNameFor(format)),
    );
    if (!mounted || outcome == null) return;
    messenger.hideCurrentSnackBar();
    if (outcome == _WebDownloadDialog.done) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('webFileReady'))));
    }
  }

  /// Web flow for direct links: try the file straight from its origin first
  /// (works when the host sends CORS headers); if the browser blocks it,
  /// fall back to preparing it through our own server.
  Future<void> _startWebDirect(MediaFormat format) async {
    final AppStrings s = AppStrings.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? outcome = await showModalBottomSheet<String>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: const Color(0x00000000),
      builder: (BuildContext context) => _WebDownloadDialog(
        directUrl: widget.info.url,
        fallbackFileName: _fileNameFor(format),
      ),
    );
    if (!mounted || outcome == null) return;
    messenger.hideCurrentSnackBar();
    if (outcome == _WebDownloadDialog.done) {
      messenger.showSnackBar(SnackBar(content: Text(s.t('webFileReady'))));
    } else if (outcome == _WebDownloadDialog.failed) {
      _startWebJob(format);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final MediaInfo info = widget.info;
    final List<MediaFormat> formats = _tab == 0 ? info.videoFormats : info.audioFormats;
    final MediaFormat? preferred = info.preferred(services.settings.defaultQuality);
    final TextTheme text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        titleSpacing: 0,
        title: Row(
          children: <Widget>[
            PlatformBadge(platform: info.platform),
            const SizedBox(width: 8),
            if (info.isDirect) StatusPill(label: s.t('directLink'), color: AppColors.success),
          ],
        ),
      ),
      body: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: Opacity(opacity: 0.45, child: AuroraBlobs()),
          ),
          ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 150),
        children: <Widget>[
          _thumbnail(context),
          const SizedBox(height: 16),
          Text(
            info.title,
            style: text.titleLarge,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: <Widget>[
              if (info.uploader != null && info.uploader!.isNotEmpty)
                _meta(Icons.person_outline_rounded, info.uploader!),
              if (info.duration != null) _meta(Icons.schedule_rounded, formatDuration(info.duration)),
              _meta(Icons.high_quality_rounded, '${info.formats.length} ${s.t('qualityLabel')}'),
            ],
          ),
          const SizedBox(height: 20),
          if (info.videoFormats.isNotEmpty && info.audioFormats.isNotEmpty)
            SegmentedButton<int>(
              segments: <ButtonSegment<int>>[
                ButtonSegment<int>(
                  value: 0,
                  label: Text(s.t('videoTab')),
                  icon: const Icon(Icons.videocam_rounded, size: 18),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text(s.t('audioTab')),
                  icon: const Icon(Icons.audiotrack_rounded, size: 18),
                ),
              ],
              selected: <int>{_tab},
              showSelectedIcon: false,
              onSelectionChanged: (Set<int> value) => setState(() => _tab = value.first),
            ),
          const SizedBox(height: 14),
          if (formats.isEmpty)
            EmptyState(
              icon: Icons.hourglass_empty_rounded,
              title: s.t('noFormats'),
              message: s.t('analysisFailed'),
            )
          else
            ...formats.asMap().entries.map((MapEntry<int, MediaFormat> entry) => FadeSlideIn(
                  delay: Duration(milliseconds: 60 * (entry.key < 6 ? entry.key : 6)),
                  duration: const Duration(milliseconds: 380),
                  offset: 10,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _FormatTile(
                      format: entry.value,
                      isPreferred:
                          preferred?.formatId == entry.value.formatId && preferred?.ext == entry.value.ext,
                      onTap: () => _start(entry.value),
                    ),
                  ),
                )),
          ],
        ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
          child: GradientButton(
            label: preferred == null
                ? s.t('download')
                : '${s.t('bestQuality')} • ${preferred.label}',
            icon: Icons.download_rounded,
            onPressed: preferred == null ? null : () => _start(preferred),
          ),
        ),
      ),
    );
  }

  Widget _meta(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 15, color: AppColors.textMutedDark),
        const SizedBox(width: 5),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 190),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _thumbnail(BuildContext context) {
    final String? url = widget.info.thumbnail;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: url == null || url.isEmpty
            ? Container(
                decoration: const BoxDecoration(gradient: AppColors.softGradient),
                child: const Center(
                  child: Icon(Icons.play_circle_outline_rounded, size: 48, color: AppColors.primary),
                ),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  decoration: const BoxDecoration(gradient: AppColors.softGradient),
                  child: const Center(
                    child: Icon(Icons.play_circle_outline_rounded, size: 48, color: AppColors.primary),
                  ),
                ),
              ),
      ),
    );
  }
}

class _FormatTile extends StatelessWidget {
  const _FormatTile({required this.format, required this.isPreferred, required this.onTap});

  final MediaFormat format;
  final bool isPreferred;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderRadius: 18,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 64,
            height: 46,
            decoration: BoxDecoration(
              gradient: isPreferred ? AppColors.heroGradient : AppColors.softGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                format.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: isPreferred ? Colors.white : AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  format.isAudio ? s.t('audioOnly') : s.t('withAudio'),
                  style: text.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  format.subtitleParts,
                  style: text.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Pressable(
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.download_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Polls a server job and reports the final JobInfo back via Navigator.pop
/// (pops with null when the user cancels). Used only by the web flow: the
/// browser cannot stream to disk, so the server prepares the whole file and
/// the browser then downloads it from the job's file URL.
/// In-page web download: polls the server job (when there is one), then
/// downloads the finished file inside the page with live byte progress and
/// saves it through the browser's own download flow. Never navigates away.
class _WebDownloadDialog extends StatefulWidget {
  const _WebDownloadDialog({this.jobId, this.directUrl, required this.fallbackFileName});

  static const String done = 'done';
  static const String failed = 'failed';

  /// Whole-file memory cap: the browser holds the blob in RAM before saving,
  /// and iOS Safari tabs die on large allocations. 350 MB is the honest line.
  static const int maxBlobBytes = 350 * 1024 * 1024;

  final String? jobId;
  final String? directUrl;
  final String fallbackFileName;

  @override
  State<_WebDownloadDialog> createState() => _WebDownloadDialogState();
}

class _WebDownloadDialogState extends State<_WebDownloadDialog> {
  JobInfo? _job;
  String? _error;
  bool _started = false;
  bool _downloading = false;
  int _received = 0;
  int? _total;
  WebBlobDownload? _transfer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.directUrl != null) {
      _startBlob(widget.directUrl!, widget.fallbackFileName, const <String, String>{});
    } else {
      _poll();
    }
  }

  Future<void> _poll() async {
    final ExtractorApi api = AppScope.of(context).api;
    while (mounted && !_downloading) {
      try {
        final JobInfo job = await api.jobStatus(widget.jobId!);
        if (!mounted) return;
        setState(() {
          _job = job;
          _error = null;
        });
        if (job.isDone) {
          final int? size = job.sizeBytes;
          if (size != null && size > _WebDownloadDialog.maxBlobBytes) {
            setState(() => _error = AppStrings.of(context).t('webFileTooLarge'));
            return;
          }
          _startBlob(
            api.jobFileUri(job.id).toString(),
            (job.filename ?? '').trim().isEmpty ? widget.fallbackFileName : job.filename!.trim(),
            api.requestHeaders,
          );
          return;
        }
        if (job.isFailed) {
          setState(() => _error = (job.error ?? '').trim().isEmpty
              ? AppStrings.of(context).t('webServerFailed')
              : job.error!.trim());
          return;
        }
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() => _error = error.message);
      }
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
  }

  void _startBlob(String url, String fileName, Map<String, String> headers) {
    setState(() => _downloading = true);
    _transfer = startWebBlobDownload(
      url: url,
      fileName: fileName,
      headers: headers,
      onProgress: (int received, int? total) {
        if (!mounted) return;
        if (received > _WebDownloadDialog.maxBlobBytes ||
            (total != null && total > _WebDownloadDialog.maxBlobBytes)) {
          _transfer?.cancel();
          setState(() => _error = AppStrings.of(context).t('webFileTooLarge'));
          return;
        }
        setState(() {
          _received = received;
          _total = total;
        });
      },
      onDone: () {
        if (mounted) Navigator.of(context).pop(_WebDownloadDialog.done);
      },
      onError: (String message) {
        if (!mounted) return;
        if (widget.directUrl != null) {
          // Direct origin refused (usually CORS): the caller falls back to
          // preparing the file through our own server.
          Navigator.of(context).pop(_WebDownloadDialog.failed);
        } else {
          setState(() => _error = AppStrings.of(context).t('webDownloadFailed'));
        }
      },
    );
  }

  Future<void> _cancel() async {
    if (_downloading) {
      _transfer?.cancel();
    } else if (widget.jobId != null) {
      await AppScope.of(context).api.cancelJob(widget.jobId!);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final double jobProgress = (_job?.progress ?? 0).clamp(0.0, 1.0).toDouble();
    final double? byteProgress =
        (_total != null && _total! > 0) ? (_received / _total!).clamp(0.0, 1.0).toDouble() : null;
    final double? shown = _downloading ? byteProgress : (jobProgress <= 0 ? null : jobProgress);
    final String title = _downloading ? s.t('webDownloadingFile') : s.t('webPreparingFile');
    final String percent =
        shown == null ? '' : '\u2066${(shown * 100).toStringAsFixed(0)}%\u2069';
    const BorderRadius radius = BorderRadius.vertical(top: Radius.circular(28));
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xFFFFFFFF).withValues(alpha: 0.10)
                : const Color(0xFFFFFFFF).withValues(alpha: 0.80),
            borderRadius: radius,
            border: Border(
              top: BorderSide(
                color: const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.18 : 0.75),
              ),
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            22,
            12,
            22,
            22 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1D29).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: shown ?? 0),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOut,
                builder: (BuildContext context, double value, _) => GlowProgressBar(
                  value: shown == null || shown <= 0 ? null : value,
                ),
              ),
              const SizedBox(height: 12),
              if (_downloading)
                Text(
                  _total == null
                      ? formatBytes(_received)
                      : '\u2066${formatBytes(_received)} / ${formatBytes(_total)} • $percent\u2069',
                  textAlign: TextAlign.center,
                )
              else
                Text(percent.isEmpty ? '…' : percent, textAlign: TextAlign.center),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(_error!,
                    style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(onPressed: _cancel, child: Text(s.t('cancel'))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
