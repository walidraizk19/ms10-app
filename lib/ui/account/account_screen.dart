import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import '../widgets/common.dart';

/// Simple account/app page: identity, server status, share, language, about.
/// The app has no sign-up, so this is informational, not a login screen.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool? _serverUp;

  @override
  void initState() {
    super.initState();
    _ping();
  }

  Future<void> _ping() async {
    bool ok = false;
    try {
      await AppScope.of(context).api.health();
      ok = true;
    } catch (_) {
      ok = false;
    }
    if (mounted) setState(() => _serverUp = ok);
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    final bool arabic = s.isArabic;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: <Widget>[
          const SizedBox(height: 12),
          const Center(child: BrandMark(size: 64)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              '${s.t('versionLabel')} 1.1.0',
              style: text.labelMedium,
              textDirection: TextDirection.ltr,
            ),
          ),
          const SizedBox(height: 22),
          GlassCard(
            child: Column(
              children: <Widget>[
                _row(
                  icon: Icons.dns_rounded,
                  label: _serverUp == null
                      ? '…'
                      : s.t(_serverUp! ? 'serverOnline' : 'serverOffline'),
                  trailing: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _serverUp == null
                          ? AppColors.warning
                          : (_serverUp! ? AppColors.success : AppColors.danger),
                    ),
                  ),
                ),
                const Divider(height: 22),
                _row(
                  icon: Icons.language_rounded,
                  label: arabic ? 'English' : 'العربية',
                  onTap: () => AppScope.of(context).settings.setLanguageCode(arabic ? 'en' : 'ar'),
                  trailing: const Icon(Icons.swap_horiz_rounded, color: AppColors.primary),
                ),
                const Divider(height: 22),
                _row(
                  icon: Icons.ios_share_rounded,
                  label: s.t('shareApp'),
                  onTap: () => Share.share('https://ms10download.netlify.app'),
                  trailing: const Icon(Icons.open_in_new_rounded, color: AppColors.primary, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassCard(
            child: Text(s.t('aboutBody'), style: text.bodyMedium),
          ),
        ],
      ),
    );
  }

  Widget _row({required IconData icon, required String label, Widget? trailing, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }
}
