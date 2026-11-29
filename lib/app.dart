import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'core/app_strings.dart';
import 'core/app_theme.dart';
import 'data/api/extractor_api.dart';
import 'data/store/task_store.dart';
import 'services/download_manager.dart';
import 'services/file_saver.dart';
import 'services/media_service.dart';
import 'services/settings_service.dart';
import 'ui/intro/intro_screen.dart';
import 'ui/shell.dart';

/// Everything the widget tree needs, created once at startup and injectable in tests.
class AppServices {
  AppServices({
    required this.settings,
    required this.api,
    required this.media,
    required this.downloads,
    required this.files,
  });

  final SettingsService settings;
  final ExtractorApi api;
  final MediaService media;
  final DownloadManager downloads;
  final FileSaver files;

  static Future<AppServices> bootstrap({ExtractorApi? apiOverride}) async {
    final SettingsService settings = await SettingsService.load();
    final ExtractorApi api = apiOverride ??
        ExtractorApi(
          baseUrlProvider: () => settings.serverUrl,
          hostsProvider: () => settings.serverHosts,
          initialHost: settings.activeHost,
          onActiveHostChanged: (String host) => settings.setActiveHost(host),
        );
    final DownloadManager downloads = DownloadManager(api: api, store: TaskStore());
    try {
      await downloads.init();
    } catch (_) {
      // A broken storage directory must not stop the app from opening.
    }
    return AppServices(
      settings: settings,
      api: api,
      media: MediaService(api: api, settings: settings),
      downloads: downloads,
      files: FileSaver(),
    );
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final AppScope? scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}

class Ms10App extends StatefulWidget {
  const Ms10App({super.key, required this.services});

  final AppServices services;

  @override
  State<Ms10App> createState() => _Ms10AppState();
}

class _Ms10AppState extends State<Ms10App> {
  @override
  void initState() {
    super.initState();
    widget.services.settings.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    widget.services.settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final SettingsService settings = widget.services.settings;
    return AppScope(
      services: widget.services,
      child: MaterialApp(
        // Web shows the site's public name in the browser tab; the app keeps MS10.
        title: kIsWeb ? 'MS10 Download' : 'MS10',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: settings.themeMode,
        locale: Locale(settings.languageCode),
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: <LocalizationsDelegate<Object>>[
          AppStringsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: settings.introSeen
            ? const AppShell()
            : IntroScreen(onDone: settings.markIntroSeen),
      ),
    );
  }
}
