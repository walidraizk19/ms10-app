import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/errors.dart';
import '../../core/formatters.dart';
import '../../core/url_utils.dart';
import '../../data/api/extractor_api.dart';
import '../../data/models/download_task.dart';
import '../analyze/analyze_screen.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/onboarding_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenDownloads, required this.onOpenSettings});

  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _busy = false;
  String? _clipboardUrl;
  String? _dismissedClipboard;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onTextChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkClipboard());
    // Wake the free server in the background so analysis does not hit a cold start.
    WidgetsBinding.instance.addPostFrameCallback((_) => _warmUpServer());
    // Native app only: check for a newer release (web has no APK to update).
    if (!kIsWeb) WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdate());
  }

  Future<void> _warmUpServer() async {
    if (!mounted) return;
    try {
      await AppScope.of(context).api.health();
    } catch (_) {
      // Best effort: the retry logic in the API handles a still-sleeping server.
    }
  }

  /// Build number of this binary. Bump together with the +N in pubspec version.
  static const int _kCurrentBuild = 2;

  Future<void> _checkForUpdate() async {
    if (!mounted) return;
    try {
      final AppVersionInfo info = await AppScope.of(context).api.appVersion();
      if (!mounted || info.versionCode <= _kCurrentBuild || info.apkUrl.isEmpty) return;
      await _showUpdateSheet(info);
    } catch (_) {
      // Best effort: a failed check must never block the home screen.
    }
  }

  Future<void> _showUpdateSheet(AppVersionInfo info) async {
    final AppStrings s = AppStrings.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final TextTheme text = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(s.t('updateAvailableTitle'), style: text.headlineSmall),
              if (info.versionName.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(info.versionName, style: text.labelMedium, textDirection: TextDirection.ltr),
              ],
              if (info.notes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text(s.t('updateNotesTitle'), style: text.titleSmall),
                const SizedBox(height: 6),
                for (final String note in info.notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('• '),
                        Expanded(child: Text(note, style: text.bodyMedium)),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              GradientButton(
                label: s.t('updateDownload'),
                icon: Icons.system_update_alt_rounded,
                onPressed: () {
                  launchUrl(Uri.parse(info.apkUrl), mode: LaunchMode.externalApplication);
                  Navigator.of(sheetContext).pop();
                },
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: Text(s.t('updateLater')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClipboard();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _checkClipboard() async {
    try {
      final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
      final String text = (data?.text ?? '').trim();
      if (!mounted) return;
      if (text.isEmpty || !looksLikeUrl(text) || text == _dismissedClipboard) return;
      if (_controller.text.trim() == text) return;
      setState(() => _clipboardUrl = text);
    } catch (_) {
      // Clipboard access can fail on some platforms; it is optional.
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
      final String text = (data?.text ?? '').trim();
      if (text.isEmpty) return;
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(offset: text.length);
      if (mounted) setState(() => _clipboardUrl = null);
    } catch (_) {
      // ignore
    }
  }

  Future<void> _analyze() async {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final String raw = _controller.text.trim();
    if (raw.isEmpty) {
      _snack(s.t('invalidUrl'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    services.api.onWakingChanged = (bool waking) {
      if (!mounted) return;
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      if (waking) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(duration: const Duration(minutes: 3), content: Text(s.t('serverWaking'))));
      } else {
        messenger.hideCurrentSnackBar();
      }
    };
    try {
      final info = await services.media.resolve(raw);
      if (!mounted) return;
      setState(() => _busy = false);
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 380),
          reverseTransitionDuration: const Duration(milliseconds: 280),
          pageBuilder: (_, __, ___) => AnalyzeScreen(info: info, onStartDownload: widget.onOpenDownloads),
          transitionsBuilder: (_, Animation<double> animation, __, Widget child) {
            final CurvedAnimation curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
            return FadeTransition(
              opacity: curve,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(curve),
                child: child,
              ),
            );
          },
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _handleFailure(error);
    } finally {
      services.api.onWakingChanged = null;
    }
  }

  void _handleFailure(Object error) {
    final AppStrings s = AppStrings.of(context);
    final String key = messageKeyFor(error);
    if (key == 'noServerTitle') {
      _showServerSheet(s);
      return;
    }
    _snack(s.t(key));
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showServerSheet(AppStrings s) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(s.t('noServerTitle'), style: Theme.of(sheetContext).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(s.t('noServerMessage'), style: Theme.of(sheetContext).textTheme.bodyMedium),
              const SizedBox(height: 20),
              GradientButton(
                label: s.t('goToSettings'),
                icon: Icons.tune_rounded,
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  widget.onOpenSettings();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    return SafeArea(
      child: AnimatedBuilder(
        animation: services.downloads,
        builder: (BuildContext context, Widget? child) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
            children: <Widget>[
              FadeSlideIn(child: _header(context, s, services)),
              if (kIsWeb) ...<Widget>[
                const SizedBox(height: 14),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 80),
                  child: _webBanner(context, s),
                ),
              ],
              const SizedBox(height: 20),
              FadeSlideIn(
                delay: const Duration(milliseconds: 120),
                child: _hero(context, s),
              ),
              const SizedBox(height: 14),
              FadeSlideIn(
                delay: const Duration(milliseconds: 180),
                child: _featureChips(context, s),
              ),
              if (_clipboardUrl != null) ...<Widget>[
                const SizedBox(height: 14),
                FadeSlideIn(
                  delay: const Duration(milliseconds: 180),
                  child: _clipboardBanner(context, s),
                ),
              ],
              const SizedBox(height: 26),
              FadeSlideIn(
                delay: const Duration(milliseconds: 240),
                child: _recentSection(context, s, services),
              ),
              const SizedBox(height: 26),
              FadeSlideIn(
                delay: const Duration(milliseconds: 320),
                child: _platforms(context, s),
              ),
              const SizedBox(height: 28),
              FadeSlideIn(
                delay: const Duration(milliseconds: 380),
                child: _footer(context, s),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _webBanner(BuildContext context, AppStrings s) {
    final TextTheme text = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(Icons.phone_iphone_rounded, size: 22, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(s.t('webBannerTitle'), style: text.titleSmall),
                const SizedBox(height: 2),
                Text(s.t('webBannerBody'), style: text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, AppStrings s, AppServices services) {
    final bool arabic = s.isArabic;
    return Row(
      children: <Widget>[
        const BrandMark(size: 46),
        const Spacer(),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.chip),
          onTap: () => services.settings.setLanguageCode(arabic ? 'en' : 'ar'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.chip),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Text(
              arabic ? 'EN' : 'ع',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: widget.onOpenSettings,
          icon: const Icon(Icons.tune_rounded),
          tooltip: s.t('settings'),
        ),
      ],
    );
  }

  Widget _hero(BuildContext context, AppStrings s) {
    final TextTheme text = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Stack(
        children: <Widget>[
          const Positioned.fill(child: AuroraBlobs()),
          const PositionedDirectional(
            top: 14,
            end: 18,
            child: Icon(Icons.auto_awesome_rounded, size: 18, color: Colors.white70),
          ),
          const PositionedDirectional(
            bottom: 20,
            start: 26,
            child: Icon(Icons.auto_awesome_rounded, size: 12, color: Colors.white54),
          ),
          GlassCard(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      gradient: AppColors.softGradient,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(s.t('heroTitle'), style: text.headlineMedium),
          const SizedBox(height: 8),
          Text(s.t('heroSubtitle'), style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62))),
          const SizedBox(height: 18),
          TextField(
            controller: _controller,
            focusNode: _focusNode,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _analyze(),
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: s.t('urlHint'),
              prefixIcon: const Icon(Icons.link_rounded, size: 20),
              suffixIcon: IconButton(
                onPressed: _pasteFromClipboard,
                icon: const Icon(Icons.content_paste_rounded, size: 19),
                tooltip: s.t('paste'),
              ),
            ),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: _busy ? s.t('analyzing') : s.t('startDownload'),
            icon: Icons.download_rounded,
            busy: _busy,
            onPressed: _busy ? null : _analyze,
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context, AppStrings s) {
    final TextTheme text = Theme.of(context).textTheme;
    return Center(
      child: Text(
        'MS10 • ${s.t('footerLine')}',
        style: text.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45)),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _clipboardBanner(BuildContext context, AppStrings s) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          const Icon(Icons.content_paste_go_rounded, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(s.t('clipboardFound'), style: Theme.of(context).textTheme.bodySmall)),
          TextButton(
            onPressed: () {
              _controller.text = _clipboardUrl ?? '';
              setState(() => _clipboardUrl = null);
            },
            child: Text(s.t('pasteNow')),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _dismissedClipboard = _clipboardUrl;
              _clipboardUrl = null;
            }),
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: s.t('dismiss'),
          ),
        ],
      ),
    );
  }

  Widget _recentSection(BuildContext context, AppStrings s, AppServices services) {
    final List<DownloadTask> recent = services.downloads.recent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(
          title: s.t('recent'),
          trailing: TextButton(onPressed: widget.onOpenDownloads, child: Text(s.t('viewAll'))),
        ),
        const SizedBox(height: 10),
        if (recent.isEmpty)
          GlassCard(
            child: EmptyState(
              icon: Icons.download_rounded,
              title: s.t('emptyHomeTitle'),
              message: s.t('emptyHomeMessage'),
              action: OutlinedButton.icon(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (BuildContext context) => const OnboardingSheet(),
                  );
                },
                icon: const Icon(Icons.info_outline_rounded, size: 18),
                label: Text(s.t('howToUse')),
              ),
            ),
          )
        else
          ...recent.take(3).map((DownloadTask task) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _RecentTile(task: task, onTap: widget.onOpenDownloads),
              )),
      ],
    );
  }

  Widget _featureChips(BuildContext context, AppStrings s) {
    final TextTheme text = Theme.of(context).textTheme;
    Widget chip(IconData icon, String label) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 15, color: AppColors.primary),
            const SizedBox(width: 6),
            Text(label, style: text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: <Widget>[
        chip(Icons.high_quality_rounded, s.t('chipQuality')),
        chip(Icons.bolt_rounded, s.t('chipFast')),
        chip(Icons.check_circle_outline_rounded, s.t('chipNoSignup')),
      ],
    );
  }

  Widget _platforms(BuildContext context, AppStrings s) {
    // Status reflects what actually works on the live server:
    // TikTok + Facebook re-verified against the live server Nov 29;
    // Instagram verified Nov 28; YouTube is in-testing per Walid's request.
    final List<_PlatformTileData> platforms = <_PlatformTileData>[
      _PlatformTileData(MediaPlatform.tiktok, 'TikTok', s.t('statusWorks'), AppColors.success),
      _PlatformTileData(MediaPlatform.facebook, 'Facebook', s.t('statusWorks'), AppColors.success),
      _PlatformTileData(MediaPlatform.instagram, 'Instagram', s.t('statusWorks'), AppColors.success),
      _PlatformTileData(MediaPlatform.youtube, 'YouTube', s.t('statusUntested'), AppColors.warning),
      _PlatformTileData(MediaPlatform.twitter, 'X', s.t('statusWorks'), AppColors.success),
      _PlatformTileData(MediaPlatform.direct, s.t('directLink'), s.t('statusWorks'), AppColors.success),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(title: s.t('supportedPlatforms')),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: platforms.map((_PlatformTileData p) => _PlatformTile(data: p)).toList(),
        ),
      ],
    );
  }
}

class _PlatformTileData {
  const _PlatformTileData(this.platform, this.name, this.statusLabel, this.statusColor);

  final MediaPlatform platform;
  final String name;
  final String statusLabel;
  final Color statusColor;
}

class _PlatformTile extends StatelessWidget {
  const _PlatformTile({required this.data});

  final _PlatformTileData data;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 72,
          height: 72,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Theme.of(context).dividerColor),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: _PlatformLogo(platform: data.platform),
        ),
        const SizedBox(height: 6),
        Text(data.name, style: text.labelSmall?.copyWith(fontWeight: FontWeight.w700), textDirection: TextDirection.ltr),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: data.statusColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            Text(data.statusLabel, style: text.labelSmall?.copyWith(color: data.statusColor, fontSize: 10)),
          ],
        ),
      ],
    );
  }
}

/// Brand-ish logo tiles drawn with plain widgets (no image assets).
class _PlatformLogo extends StatelessWidget {
  const _PlatformLogo({required this.platform});

  final MediaPlatform platform;

  @override
  Widget build(BuildContext context) {
    switch (platform) {
      case MediaPlatform.tiktok:
        return _tile(const Color(0xFF010101), const Icon(Icons.music_note_rounded, color: Colors.white, size: 24));
      case MediaPlatform.youtube:
        return _tile(const Color(0xFFFF0000), const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28));
      case MediaPlatform.instagram:
        return Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFF7C3AED), Color(0xFFEC4899), Color(0xFFF59E0B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Center(child: Icon(Icons.photo_camera_outlined, color: Colors.white, size: 24)),
        );
      case MediaPlatform.facebook:
        return _tile(
          const Color(0xFF1877F2),
          const Text('f', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, height: 1)),
        );
      case MediaPlatform.twitter:
        return _tile(
          const Color(0xFF0F1419),
          const Text('X', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1)),
        );
      case MediaPlatform.direct:
        return Container(
          decoration: BoxDecoration(
            gradient: AppColors.softGradient,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Center(child: Icon(Icons.link_rounded, color: AppColors.primary, size: 24)),
        );
      default:
        return _tile(AppColors.surfaceDarkAlt, const Icon(Icons.public_rounded, color: Colors.white, size: 22));
    }
  }

  Widget _tile(Color color, Widget child) {
    return Container(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      child: Center(child: child),
    );
  }

}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.task, required this.onTap});

  final DownloadTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final Color color = switch (task.status) {
      TaskStatus.completed => AppColors.success,
      TaskStatus.failed => AppColors.danger,
      TaskStatus.canceled => AppColors.danger,
      TaskStatus.paused => AppColors.warning,
      TaskStatus.queued => AppColors.textMutedDark,
      TaskStatus.preparing => AppColors.accent,
      TaskStatus.downloading => AppColors.primary,
    };
    final String label = switch (task.status) {
      TaskStatus.completed => s.t('completed'),
      TaskStatus.failed => s.t('failed'),
      TaskStatus.canceled => s.t('canceled'),
      TaskStatus.paused => s.t('paused'),
      TaskStatus.queued => s.t('queued'),
      TaskStatus.preparing => s.t('preparing'),
      TaskStatus.downloading => s.t('downloading'),
    };
    return GlassCard(
      padding: const EdgeInsets.all(12),
      borderRadius: 20,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          ThumbBox(url: task.thumbnail, fallbackLabel: task.platform.label, size: 44, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  task.status == TaskStatus.downloading
                      ? '${formatPercent(task.progress)} • ${formatSpeed(task.speedBytesPerSecond)}'
                      : '${task.formatLabel} • ${formatBytes(task.totalBytes)}',
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(label: label, color: color),
        ],
      ),
    );
  }
}
