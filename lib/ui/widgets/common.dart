import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../core/app_theme.dart';
import '../../core/url_utils.dart';
import 'motion.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40, this.showWordmark = true});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(size * 0.32),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.4),
                blurRadius: size * 0.5,
                offset: Offset(0, size * 0.15),
              ),
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.3),
                blurRadius: size * 0.55,
              ),
            ],
          ),
          child: Center(
            child: Text(
              '10',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.42,
                height: 1,
              ),
            ),
          ),
        ),
        if (showWordmark) ...<Widget>[
          const SizedBox(width: 10),
          Text(
            'MS10',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontFamily: 'CairoDisplay',
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
          ),
        ],
      ],
    );
  }
}

class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 52,
    this.busy = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !busy;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Pressable(
        child: Container(
        height: height,
        width: expand ? double.infinity : null,
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(AppRadius.field),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22), width: 1),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.38),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: AppColors.accent.withValues(alpha: 0.28),
              blurRadius: 26,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.field),
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: expand ? 20 : 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                children: <Widget>[
                  if (busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  else if (icon != null)
                    Icon(icon, color: Colors.white, size: 20),
                  if (busy || icon != null) const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.gradient,
    this.borderRadius = AppRadius.card,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Gradient? gradient;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final BorderRadius radius = BorderRadius.circular(borderRadius);
    // Frosted glass: blur whatever sits behind the card, keep the fill
    // translucent, and trace a soft light border on top.
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          decoration: BoxDecoration(
            color: gradient == null
                ? (dark
                    ? const Color(0xFF131C31).withValues(alpha: 0.55)
                    : const Color(0xFFFFFFFF).withValues(alpha: 0.62))
                : null,
            gradient: gradient,
            borderRadius: radius,
            border: Border.all(
              color: dark
                  ? const Color(0xFFFFFFFF).withValues(alpha: 0.14)
                  : const Color(0xFFFFFFFF).withValues(alpha: 0.65),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF1A1D29).withValues(alpha: dark ? 0.25 : 0.06),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
      child: Column(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              gradient: AppColors.softGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, size: 28, color: AppColors.primary),
          ),
          const SizedBox(height: 14),
          Text(title, style: text.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
            message,
            style: text.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (action != null) ...<Widget>[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class PlatformBadge extends StatelessWidget {
  const PlatformBadge({super.key, required this.platform, this.compact = false});

  final MediaPlatform platform;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color color = Color(platform.colorValue);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 4 : 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            platform.label,
            style: TextStyle(
              color: color,
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Platform chip with an honest live-support status, based on real tests.
class PlatformStatusChip extends StatelessWidget {
  const PlatformStatusChip({
    super.key,
    required this.platform,
    required this.statusLabel,
    required this.statusColor,
  });

  final MediaPlatform platform;
  final String statusLabel;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final Color color = Color(platform.colorValue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            platform.label,
            style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 6),
          Container(width: 1, height: 10, color: color.withValues(alpha: 0.3)),
          const SizedBox(width: 6),
          Text(
            statusLabel,
            style: TextStyle(color: statusColor, fontSize: 10.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class ThumbBox extends StatelessWidget {
  const ThumbBox({
    super.key,
    this.url,
    required this.fallbackLabel,
    this.size = 56,
    this.radius = 12,
  });

  final String? url;
  final String fallbackLabel;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final Widget fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.softGradient,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: Text(
          fallbackLabel.trim().isEmpty ? 'MS' : fallbackLabel.trim().substring(0, 1).toUpperCase(),
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
    );
    if (url == null || url!.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (BuildContext context, Widget child, ImageChunkEvent? progress) {
          if (progress == null) return child;
          return Container(
            width: size,
            height: size,
            color: AppColors.softGradient.colors.first,
            child: const Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Futuristic progress bar: gradient fill with a glow and a moving light
/// sweep (shimmer). Pass null [value] for the indeterminate sweep.
class GlowProgressBar extends StatefulWidget {
  const GlowProgressBar({super.key, required this.value, this.height = 8});

  final double? value;
  final double height;

  @override
  State<GlowProgressBar> createState() => _GlowProgressBarState();
}

class _GlowProgressBarState extends State<GlowProgressBar> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double? v = widget.value?.clamp(0.0, 1.0).toDouble();
        final double fillWidth = v == null ? width : width * v;
        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.height),
          child: Container(
            height: widget.height,
            width: width,
            color: dark
                ? AppColors.primary.withValues(alpha: 0.14)
                : AppColors.primary.withValues(alpha: 0.10),
            child: AnimatedBuilder(
              animation: _sweep,
              builder: (BuildContext context, Widget? child) {
                return Stack(
                  children: <Widget>[
                    if (v == null)
                      Positioned(
                        left: -width * 0.35 + (width * 1.35) * _sweep.value,
                        child: Container(
                          width: width * 0.35,
                          height: widget.height,
                          decoration: BoxDecoration(
                            gradient: AppColors.heroGradient,
                            borderRadius: BorderRadius.circular(widget.height),
                            boxShadow: <BoxShadow>[
                              BoxShadow(color: AppColors.accent.withValues(alpha: 0.5), blurRadius: 10),
                            ],
                          ),
                        ),
                      )
                    else ...<Widget>[
                      Container(
                        width: fillWidth,
                        height: widget.height,
                        decoration: BoxDecoration(
                          gradient: AppColors.heroGradient,
                          borderRadius: BorderRadius.circular(widget.height),
                          boxShadow: <BoxShadow>[
                            BoxShadow(color: AppColors.accent.withValues(alpha: 0.45), blurRadius: 10),
                          ],
                        ),
                      ),
                      if (fillWidth > 28)
                        Positioned(
                          left: (fillWidth * _sweep.value - 24).clamp(0.0, fillWidth - 24),
                          child: Opacity(
                            opacity: 0.35,
                            child: Container(
                              width: 24,
                              height: widget.height,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: <Color>[
                                    Colors.white.withValues(alpha: 0),
                                    Colors.white.withValues(alpha: 0.8),
                                    Colors.white.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
