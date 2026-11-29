import 'package:flutter_test/flutter_test.dart';
import 'package:ms10/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no stored value falls back to the built-in server', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SettingsService settings = await SettingsService.load();
    expect(settings.serverUrl, isNotEmpty);
    expect(settings.serverHosts, contains(SettingsService.builtInServerUrl));
    expect(settings.serverHosts, contains('https://ms10-server-2.onrender.com'));
  });

  test('a blank stored server_url (older installs) falls back too', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'server_url': '   '});
    final SettingsService settings = await SettingsService.load();
    expect(settings.serverUrl, isNotEmpty);
    expect(settings.serverUrl, isNot('   '));
  });

  test('a stored custom server wins, with the backup still listed', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'server_url': 'https://custom.example.com'});
    final SettingsService settings = await SettingsService.load();
    expect(settings.serverUrl, 'https://custom.example.com');
    expect(settings.serverHosts.first, 'https://custom.example.com');
    expect(settings.serverHosts, contains('https://ms10-server-2.onrender.com'));
  });

  test('host list never contains duplicates or empties', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SettingsService settings = await SettingsService.load();
    final List<String> hosts = settings.serverHosts;
    expect(hosts.toSet().length, hosts.length);
    expect(hosts.any((String h) => h.trim().isEmpty), isFalse);
  });
}
