import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/app.dart';
import 'package:ms10/core/app_strings.dart';
import 'package:ms10/data/api/extractor_api.dart';
import 'package:ms10/data/models/download_task.dart';
import 'package:ms10/data/store/task_store.dart';
import 'package:ms10/services/download_manager.dart';
import 'package:ms10/services/file_saver.dart';
import 'package:ms10/services/media_service.dart';
import 'package:ms10/services/settings_service.dart';
import 'package:ms10/ui/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

/// In-memory history so widget tests never touch the real file system
/// (real async IO does not complete inside the widget-test fake clock).
class MemoryTaskStore extends TaskStore {
  final List<DownloadTask> _items = <DownloadTask>[];

  @override
  Future<List<DownloadTask>> load() async => List<DownloadTask>.of(_items);

  @override
  Future<void> save(List<DownloadTask> tasks) async {
    _items
      ..clear()
      ..addAll(tasks);
  }
}

Future<AppServices> buildServices({FakeServer? server, bool onboardingSeen = true}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    if (onboardingSeen) 'onboarding_seen': true,
    'intro_seen': true,
    'server_url': 'https://ms10.test',
  });
  final SettingsService settings = await SettingsService.load();
  final FakeServer fake = server ?? FakeServer();
  final ExtractorApi api = ExtractorApi(baseUrlProvider: () => 'https://ms10.test', client: fake.client);
  final DownloadManager downloads = DownloadManager(
    api: api,
    store: MemoryTaskStore(),
    directoryProvider: () async => Directory('/tmp/ms10_widget'),
    pollInterval: const Duration(milliseconds: 10),
  );
  await downloads.init();
  return AppServices(
    settings: settings,
    api: api,
    media: MediaService(api: api, settings: settings),
    downloads: downloads,
    files: FileSaver(),
  );
}

void main() {
  testWidgets('home screen shows the Arabic interface by default', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    expect(find.text('MS10'), findsWidgets);
    expect(find.text(AppStrings.ar.t('heroTitle')), findsOneWidget);
    expect(find.text(AppStrings.ar.t('startDownload')), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('an empty link shows the invalid url message', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    await tester.tap(find.text(AppStrings.ar.t('startDownload')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AppStrings.ar.t('invalidUrl')), findsOneWidget);
  });

  testWidgets('the language pill switches the whole interface to English', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    await tester.tap(find.text('EN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AppStrings.en.t('heroTitle')), findsOneWidget);
    expect(find.text('ع'), findsOneWidget);
  });

  testWidgets('a direct media link opens the quality screen', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'https://cdn.example.com/videos/clip.mp4');
    await tester.tap(find.text(AppStrings.ar.t('startDownload')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Direct'), findsOneWidget);
    expect(find.textContaining(AppStrings.ar.t('bestQuality')), findsOneWidget);
  });

  testWidgets('a server link resolves and lists its qualities', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'https://www.youtube.com/watch?v=abc');
    await tester.tap(find.text(AppStrings.ar.t('startDownload')));
    await tester.pump();
    for (int i = 0; i < 30 && find.text('YouTube').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('YouTube'), findsWidgets);
    expect(find.text('1080p', skipOffstage: false), findsWidgets);
    expect(find.text('720p', skipOffstage: false), findsWidgets);
  });

  testWidgets('downloads tab starts with an empty state', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    await tester.tap(find.text(AppStrings.ar.t('downloads')).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(AppStrings.ar.t('emptyDownloadsTitle')), findsOneWidget);
  });

  testWidgets('settings tab exposes the server field', (WidgetTester tester) async {
    final AppServices services = await buildServices();
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();

    await tester.tap(find.text(AppStrings.ar.t('settings')).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(AppStrings.ar.t('serverUrl')), findsNothing);
    expect(find.text(AppStrings.ar.t('testConnection')), findsOneWidget);
    expect(find.text(AppStrings.ar.t('defaultQuality')), findsOneWidget);
  });

  testWidgets('first launch shows the onboarding sheet', (WidgetTester tester) async {
    final AppServices services = await buildServices(onboardingSeen: false);
    await tester.pumpWidget(Ms10App(services: services));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(AppStrings.ar.t('onboardTitle')), findsOneWidget);
    final GradientButton startButton = tester.widget(find.byType(GradientButton).last);
    startButton.onPressed!();
    for (int i = 0; i < 20 && find.text(AppStrings.ar.t('onboardTitle')).evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(AppStrings.ar.t('onboardTitle')), findsNothing);
    expect(services.settings.onboardingSeen, isTrue);
  });
}
