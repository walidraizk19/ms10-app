import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences, backed by SharedPreferences.
class SettingsService extends ChangeNotifier {
  SettingsService(this._prefs);

  /// Built-in primary server; the dart-define overrides it at build time.
  /// Never empty in a shipped build, so the app always has a working server.
  ///
  /// The primary is the Netlify proxy: netlify.app is reachable from networks
  /// (Egyptian ISPs) where onrender.com is filtered, and it forwards to the
  /// same Render server. The raw Render hosts stay as automatic fallbacks.
  static const String builtInServerUrl = 'https://ms10download.netlify.app';

  static const String defaultServerUrl =
      String.fromEnvironment('MS10_SERVER_URL', defaultValue: builtInServerUrl);

  final SharedPreferences _prefs;

  static Future<SettingsService> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return SettingsService(prefs);
  }

  String get serverUrl {
    // A blank stored value (older versions could save one) must not disable
    // the app: fall back to the built-in default instead.
    final String? stored = _prefs.getString('server_url');
    if (stored == null || stored.trim().isEmpty) {
      return defaultServerUrl.trim().isEmpty ? builtInServerUrl : defaultServerUrl;
    }
    return stored;
  }

  Future<void> setServerUrl(String value) async {
    await _prefs.setString('server_url', value.trim());
    notifyListeners();
  }

  /// Our own backup servers, tried automatically when the primary is down,
  /// in order. These are the raw Render hosts behind the Netlify proxy.
  static const List<String> fallbackHosts = <String>[
    'https://ms10-server.onrender.com',
    'https://ms10-server-2.onrender.com',
  ];

  /// Every known server host, preferred first, no duplicates. A user-saved
  /// custom server is honored first; otherwise the built-in proxy leads and
  /// the raw hosts follow.
  List<String> get serverHosts {
    final List<String> hosts = <String>[];
    void add(String host) {
      final String h = host.trim();
      if (h.isNotEmpty && !hosts.contains(h)) hosts.add(h);
    }

    add(serverUrl);
    add(builtInServerUrl);
    for (final String host in fallbackHosts) {
      add(host);
    }
    return hosts;
  }

  /// Last host that answered successfully; empty means the primary.
  String get activeHost => _prefs.getString('active_host') ?? '';

  Future<void> setActiveHost(String value) async {
    await _prefs.setString('active_host', value.trim());
  }

  String get languageCode => _prefs.getString('language') ?? 'ar';

  Future<void> setLanguageCode(String code) async {
    await _prefs.setString('language', code == 'en' ? 'en' : 'ar');
    notifyListeners();
  }

  ThemeMode get themeMode {
    switch (_prefs.getString('theme_mode') ?? 'system') {
      case 'dark':
        return ThemeMode.dark;
      case 'light':
        return ThemeMode.light;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString('theme_mode', mode.name);
    notifyListeners();
  }

  /// 'best', '1080', '720', '480' or 'ask'.
  String get defaultQuality => _prefs.getString('default_quality') ?? 'best';

  Future<void> setDefaultQuality(String value) async {
    await _prefs.setString('default_quality', value);
    notifyListeners();
  }

  bool get onboardingSeen => _prefs.getBool('onboarding_seen') ?? false;

  Future<void> markOnboardingSeen() async {
    await _prefs.setBool('onboarding_seen', true);
    notifyListeners();
  }

  bool get introSeen => _prefs.getBool('intro_seen') ?? false;

  Future<void> markIntroSeen() async {
    await _prefs.setBool('intro_seen', true);
    notifyListeners();
  }

  bool get wifiOnly => _prefs.getBool('wifi_only') ?? false;

  Future<void> setWifiOnly(bool value) async {
    await _prefs.setBool('wifi_only', value);
    notifyListeners();
  }
}
