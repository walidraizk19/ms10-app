import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../data/api/extractor_api.dart';
import '../../data/models/download_task.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  TextEditingController? _serverController;
  Timer? _saveTimer;
  bool _testing = false;
  bool? _reachable;
  String? _serverVersion;
  bool _diagnosing = false;
  List<HostDiag>? _diags;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Inherited widgets are not available in initState, so the field is built here.
    _serverController ??= TextEditingController(text: AppScope.of(context).settings.serverUrl);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _serverController?.dispose();
    super.dispose();
  }

  void _onServerChanged(String value) {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      AppScope.of(context).settings.setServerUrl(value);
    });
  }

  Future<void> _testConnection() async {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    setState(() {
      _testing = true;
      _reachable = null;
    });
    await services.settings.setServerUrl(_serverController?.text ?? '');
    try {
      final ServerInfo info = await services.api.health();
      if (!mounted) return;
      setState(() {
        _reachable = true;
        _serverVersion = info.ytdlpVersion ?? info.version;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reachable = false;
        _serverVersion = null;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.t('connectionFailed'))));
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _diagnoseAll() async {
    final AppServices services = AppScope.of(context);
    setState(() {
      _diagnosing = true;
      _diags = null;
    });
    try {
      final List<HostDiag> results = await services.api.diagnose();
      if (!mounted) return;
      setState(() => _diags = results);
    } finally {
      if (mounted) setState(() => _diagnosing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final AppServices services = AppScope.of(context);
    final List<DownloadTask> tasks = services.downloads.tasks;
    final int completedBytes = tasks
        .where((DownloadTask t) => t.status == TaskStatus.completed)
        .fold<int>(0, (int sum, DownloadTask t) => sum + (t.totalBytes ?? 0));
    final int completedCount = tasks.where((DownloadTask t) => t.status == TaskStatus.completed).length;

    return SafeArea(
      child: AnimatedBuilder(
        animation: services.downloads,
        builder: (BuildContext context, Widget? child) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: <Widget>[
              Text(s.t('settings'), style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 18),
              _Section(
                title: s.t('connection'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    TextField(
                      controller: _serverController,
                      keyboardType: TextInputType.url,
                      textDirection: TextDirection.ltr,
                      onChanged: _onServerChanged,
                      decoration: InputDecoration(
                        hintText: s.t('serverUrlHint'),
                        prefixIcon: const Icon(Icons.dns_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _testing ? null : _testConnection,
                            icon: _testing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.wifi_tethering_rounded, size: 18),
                            label: Text(s.t('testConnection')),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppRadius.field),
                              ),
                            ),
                          ),
                        ),
                        if (_reachable != null) ...<Widget>[
                          const SizedBox(width: 10),
                          StatusPill(
                            label: _reachable!
                                ? (_serverVersion == null ? s.t('connected') : '${s.t('connected')} • yt-dlp $_serverVersion')
                                : s.t('connectionFailed'),
                            color: _reachable! ? AppColors.success : AppColors.danger,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _diagnosing ? null : _diagnoseAll,
                        icon: _diagnosing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.troubleshoot_rounded, size: 16),
                        label: Text(s.t('diagnoseAll')),
                      ),
                    ),
                    if (_diags != null) ...<Widget>[
                      const SizedBox(height: 4),
                      for (final HostDiag d in _diags!)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                d.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                                size: 16,
                                color: d.ok ? AppColors.success : AppColors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  Uri.tryParse(d.host)?.host ?? d.host,
                                  style: Theme.of(context).textTheme.bodySmall,
                                  textDirection: TextDirection.ltr,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  d.ok
                                      ? '${d.latencyMs ?? 0} ${s.t('ms')}'
                                      : (d.error ?? s.t('connectionFailed')),
                                  style: Theme.of(context).textTheme.bodySmall,
                                  textDirection: TextDirection.ltr,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: 8),
                    Text(s.t('howItWorksBody'), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: s.t('downloadSettings'),
                child: Column(
                  children: <Widget>[
                    _row(
                      icon: Icons.high_quality_rounded,
                      label: s.t('defaultQuality'),
                      trailing: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: services.settings.defaultQuality,
                          borderRadius: BorderRadius.circular(16),
                          items: <DropdownMenuItem<String>>[
                            DropdownMenuItem<String>(value: 'best', child: Text(s.t('bestQuality'))),
                            const DropdownMenuItem<String>(value: '1080', child: Text('1080p')),
                            const DropdownMenuItem<String>(value: '720', child: Text('720p')),
                            const DropdownMenuItem<String>(value: '480', child: Text('480p')),
                            DropdownMenuItem<String>(value: 'ask', child: Text(s.t('askEachTime'))),
                          ],
                          onChanged: (String? value) {
                            if (value != null) services.settings.setDefaultQuality(value);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: s.t('theme'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SegmentedButton<ThemeMode>(
                      segments: <ButtonSegment<ThemeMode>>[
                        ButtonSegment<ThemeMode>(value: ThemeMode.system, label: Text(s.t('themeSystem'))),
                        ButtonSegment<ThemeMode>(value: ThemeMode.dark, label: Text(s.t('themeDark'))),
                        ButtonSegment<ThemeMode>(value: ThemeMode.light, label: Text(s.t('themeLight'))),
                      ],
                      selected: <ThemeMode>{services.settings.themeMode},
                      showSelectedIcon: false,
                      onSelectionChanged: (Set<ThemeMode> value) =>
                          services.settings.setThemeMode(value.first),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        Icon(Icons.translate_rounded, size: 18, color: AppColors.textMutedDark),
                        const SizedBox(width: 8),
                        Text(s.t('language'), style: Theme.of(context).textTheme.titleSmall),
                        const Spacer(),
                        SegmentedButton<String>(
                          segments: const <ButtonSegment<String>>[
                            ButtonSegment<String>(value: 'ar', label: Text('العربية')),
                            ButtonSegment<String>(value: 'en', label: Text('English')),
                          ],
                          selected: <String>{services.settings.languageCode},
                          showSelectedIcon: false,
                          onSelectionChanged: (Set<String> value) =>
                              services.settings.setLanguageCode(value.first),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: s.t('storage'),
                child: Column(
                  children: <Widget>[
                    _row(
                      icon: Icons.sd_storage_rounded,
                      label: '$completedCount ${s.t('filesCount')}',
                      trailing: Text(formatBytes(completedBytes), style: Theme.of(context).textTheme.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: services.downloads.clearCompleted,
                        icon: const Icon(Icons.cleaning_services_rounded, size: 18),
                        label: Text(s.t('clearCompleted')),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.field),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Section(
                title: s.t('about'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _row(
                      icon: Icons.info_outline_rounded,
                      label: s.t('version'),
                      trailing: Text('1.0.0 (1)', style: Theme.of(context).textTheme.bodySmall),
                    ),
                    const SizedBox(height: 10),
                    Text(s.t('aboutBody'), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 10),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(s.t('howItWorks'), style: Theme.of(context).textTheme.titleSmall),
                      children: <Widget>[
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(s.t('howItWorksBody'), style: Theme.of(context).textTheme.bodySmall),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(s.t('privacy'), style: Theme.of(context).textTheme.titleSmall),
                      children: <Widget>[
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(s.t('privacyBody'), style: Theme.of(context).textTheme.bodySmall),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        const BrandMark(size: 34, showWordmark: false),
                        const SizedBox(width: 10),
                        Text('MS10', style: Theme.of(context).textTheme.titleMedium),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row({required IconData icon, required String label, required Widget trailing}) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: AppColors.textMutedDark),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
        trailing,
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 4, right: 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
          ),
        ),
        GlassCard(padding: const EdgeInsets.all(16), child: child),
      ],
    );
  }
}
