import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/app_theme.dart';

/// Full-screen intro video shown on first open.
///
/// Plays the 10s MS10 intro, offers skip, and when the video ends shows a
/// real tappable enter button over the frozen last frame. The button text
/// matches the baked end card: site copy on web, app copy elsewhere.
/// If autoplay is blocked (iOS Low Power Mode) or the video fails to load,
/// falls back to the static end card with the same enter button.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const String _asset =
      kIsWeb ? 'assets/intro/intro_site.mp4' : 'assets/intro/intro_app.mp4';
  static const String _posterAsset =
      kIsWeb ? 'assets/intro/endcard_site.png' : 'assets/intro/endcard_app.png';

  /// Widget tests run on the VM where video_player has no implementation.
  /// Platform.environment throws on web, so guard with kIsWeb first.
  static bool get _isTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  VideoPlayerController? _controller;
  bool _ended = false;
  bool _poster = false;

  bool get _isArabic =>
      (Localizations.maybeLocaleOf(context) ?? const Locale('ar')).languageCode == 'ar';

  String get _enterText =>
      _isArabic ? (kIsWeb ? 'اضغط للدخول للموقع' : 'اضغط للدخول للتطبيق') : 'Tap to enter';

  @override
  void initState() {
    super.initState();
    if (_isTest) return;
    final VideoPlayerController controller = VideoPlayerController.asset(_asset);
    _controller = controller;
    controller.addListener(_onTick);
    _start(controller);
  }

  Future<void> _start(VideoPlayerController controller) async {
    try {
      await controller.initialize();
    } catch (_) {
      _showPoster();
      return;
    }
    if (!mounted) return;
    setState(() {});
    // Browsers block autoplay with sound for first-time visitors, and an
    // unmuted play() attempt can hang the plugin instead of rejecting, so
    // web always starts muted (no on-screen sound control by design).
    // The app plays with sound. Any failure falls back to the static end
    // card instead of skipping the intro.
    try {
      await controller.setVolume(kIsWeb ? 0 : 1);
      await controller.play();
    } catch (_) {
      _showPoster();
      return;
    }
    // Watchdog: on some devices the play() future resolves but the video
    // never advances (blocked autoplay that neither plays nor rejects).
    // If nothing is playing after a few seconds, show the static end card
    // instead of sitting on a black screen.
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (!mounted || _ended) return;
      final VideoPlayerValue v = controller.value;
      if (!v.isPlaying || v.position < const Duration(milliseconds: 300)) {
        _showPoster();
      }
    });
  }

  /// Autoplay blocked or video broken: show the static end card with the
  /// real enter button instead of skipping the intro entirely.
  void _showPoster() {
    if (!mounted) return;
    setState(() {
      _poster = true;
      _ended = true;
    });
  }

  void _onTick() {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final Duration position = controller.value.position;
    final Duration duration = controller.value.duration;
    if (duration > Duration.zero && position >= duration - const Duration(milliseconds: 250)) {
      if (!_ended && mounted) {
        setState(() => _ended = true);
        controller.pause();
      }
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    final bool ready = controller != null && controller.value.isInitialized && !_poster;
    final bool showFrame = ready || _poster || _isTest;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (showFrame)
            Center(
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints frame) {
                    // Real enter button over the frozen end card. Positioned in
                    // video-frame pixels so it covers the baked button's exact
                    // footprint (center y1450/1920, ~618x162 of 1080x1920) at
                    // any screen size.
                    const double btnWF = 0.62;
                    const double btnHF = 0.098;
                    const double centerYF = 1450 / 1920;
                    return Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        if (_poster)
                          Positioned.fill(
                            child: Image.asset(_posterAsset, fit: BoxFit.cover),
                          )
                        else if (ready)
                          VideoPlayer(controller),
                        if (_ended || _isTest)
                          Positioned(
                            left: frame.maxWidth * (1 - btnWF) / 2,
                            top: frame.maxHeight * (centerYF - btnHF / 2),
                            width: frame.maxWidth * btnWF,
                            height: frame.maxHeight * btnHF,
                            child: _EnterButton(text: _enterText, onPressed: widget.onDone),
                          ),
                      ],
                    );
                  },
                ),
              ),
            )
          else
            const Center(child: SizedBox.shrink()),
          // Skip
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: TextButton(
                  onPressed: widget.onDone,
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: Text(_isArabic ? 'تخطي' : 'Skip'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EnterButton extends StatelessWidget {
  const _EnterButton({required this.text, required this.onPressed});

  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(1000),
        gradient: const LinearGradient(colors: <Color>[AppColors.primary, AppColors.accent]),
        boxShadow: <BoxShadow>[
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.45), blurRadius: 24, spreadRadius: 1),
        ],
      ),
      padding: const EdgeInsets.all(2),
      child: Material(
        color: const Color(0xCC0D1421),
        borderRadius: BorderRadius.circular(1000),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(1000),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  text,
                  style: const TextStyle(
                    fontFamily: 'CairoDisplay',
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
