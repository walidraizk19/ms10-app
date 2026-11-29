import 'package:material_ui/material_ui.dart';

import '../../core/app_strings.dart';
import '../../core/app_theme.dart';
import 'common.dart';

class OnboardingSheet extends StatelessWidget {
  const OnboardingSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final TextTheme text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      child: Container(
        margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 26),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0x14FFFFFF)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const BrandMark(showWordmark: false, size: 46),
              const SizedBox(width: 14),
              Expanded(child: Text(s.t('onboardTitle'), style: text.headlineSmall)),
            ],
          ),
          const SizedBox(height: 22),
          _Step(
            icon: Icons.link_rounded,
            title: s.t('onboard1Title'),
            body: s.t('onboard1Body'),
          ),
          _Step(
            icon: Icons.high_quality_rounded,
            title: s.t('onboard2Title'),
            body: s.t('onboard2Body'),
          ),
          _Step(
            icon: Icons.download_done_rounded,
            title: s.t('onboard3Title'),
            body: s.t('onboard3Body'),
          ),
          const SizedBox(height: 18),
          GradientButton(
            label: s.t('start'),
            icon: Icons.arrow_forward_rounded,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: AppColors.softGradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: text.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
