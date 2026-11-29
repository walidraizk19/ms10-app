import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_theme.dart';

/// One-shot fade + rise entrance. Stack a few with increasing [delay]
/// for a staggered screen entrance.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 550),
    this.offset = 14,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _slide;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final CurvedAnimation curve =
        CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _opacity = curve;
    _slide = Tween<double>(begin: widget.offset, end: 0).animate(curve);
    _delayTimer = Timer(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.translate(offset: Offset(0, _slide.value), child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Shrinks slightly while pressed. Uses a Listener so it never competes
/// with InkWell/GestureDetector taps inside [child].
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});

  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (_down == value || !mounted) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.965 : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Two slow-drifting gradient blobs that sit behind a card and give the
/// hero a living backdrop. Pure gradients, no blur filters, so it stays
/// cheap on phones and on the web.
class AuroraBlobs extends StatefulWidget {
  const AuroraBlobs({super.key});

  @override
  State<AuroraBlobs> createState() => _AuroraBlobsState();
}

class _AuroraBlobsState extends State<AuroraBlobs> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 7))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final double t = _controller.value;
        final double wave = math.sin(t * math.pi);
        return Stack(
          children: <Widget>[
            Positioned(
              top: -40 + 26 * wave,
              left: -50 + 34 * t,
              child: _blob(170, AppColors.primary.withValues(alpha: 0.34)),
            ),
            Positioned(
              bottom: -46 + 20 * wave,
              right: -56 + 30 * (1 - t),
              child: _blob(190, AppColors.accent.withValues(alpha: 0.30)),
            ),
          ],
        );
      },
    );
  }

  Widget _blob(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: <Color>[color, color.withValues(alpha: 0)]),
      ),
    );
  }
}

/// A dot that breathes while a download is active.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.color = AppColors.primary, this.size = 8});

  final Color color;
  final double size;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final double t = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.45 + 0.55 * t),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: widget.color.withValues(alpha: 0.5 * t),
                blurRadius: 6 + 5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Global keys for shell landmarks that overlays animate toward.
class NavTargets {
  const NavTargets._();

  /// The downloads icon in the bottom navigation bar.
  static final GlobalKey downloads = GlobalKey(debugLabel: 'nav-downloads');
}

/// One-shot "flying chip" that slides down from the top of the screen and
/// bounces into the downloads icon after a download starts.
class DownloadFlyChip {
  const DownloadFlyChip._();

  static void play(OverlayState overlay) {
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (BuildContext context) => _FlyChip(onDone: entry.remove));
    overlay.insert(entry);
  }
}

class _FlyChip extends StatefulWidget {
  const _FlyChip({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_FlyChip> createState() => _FlyChipState();
}

class _FlyChipState extends State<_FlyChip> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
    _controller.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Offset _target(Size screen) {
    final BuildContext? targetContext = NavTargets.downloads.currentContext;
    if (targetContext != null) {
      final RenderBox? box = targetContext.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final Offset topLeft = box.localToGlobal(Offset.zero);
        return topLeft + Offset(box.size.width / 2 - 23, box.size.height / 2 - 23);
      }
    }
    return Offset(screen.width / 2 - 23, screen.height - 90);
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final Offset target = _target(screen);
    final Offset start = Offset(screen.width / 2 - 23, -70);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          final double t = _controller.value;
          final double tx = Curves.easeInOut.transform(t);
          final double ty = Curves.bounceOut.transform(t);
          final Offset pos = Offset(
            start.dx + (target.dx - start.dx) * tx,
            start.dy + (target.dy - start.dy) * ty,
          );
          final double scale = Curves.elasticOut.transform(t.clamp(0.0, 0.8) / 0.8);
          final double opacity = t < 0.12 ? t / 0.12 : (t > 0.85 ? (1 - t) / 0.15 : 1);
          return Stack(
            children: <Widget>[
              Positioned(
                left: pos.dx,
                top: pos.dy,
                child: Opacity(
                  opacity: opacity.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: scale.clamp(0.3, 1.3),
                    child: child,
                  ),
                ),
              ),
            ],
          );
        },
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.55),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Icon(Icons.download_rounded, color: Colors.white, size: 24),
        ),
      ),
    );
  }
}
