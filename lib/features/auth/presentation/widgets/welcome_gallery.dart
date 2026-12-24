import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';

/// The pictures on the Welcome screen (tweak 7). Design only: tapping does
/// nothing. Moves on every 4 seconds, loops without an end, and can be swiped.
class WelcomeGallery extends StatefulWidget {
  const WelcomeGallery({super.key});

  static const pictures = [
    'assets/images/welcome/poster.jpg',
    'assets/images/welcome/arm.jpg',
    'assets/images/welcome/face.jpg',
  ];

  static const stay = Duration(seconds: 4);

  @override
  State<WelcomeGallery> createState() => _WelcomeGalleryState();
}

class _WelcomeGalleryState extends State<WelcomeGallery>
    with WidgetsBindingObserver {
  /// Height / width of the pictures (A4 paper).
  static const _shape = 1131 / 800;
  static const _gap = 28.0;
  static const _dotsGap = 18.0;
  static const _dotsHeight = 10.0;

  /// Far from page 0, so the user can also swipe back without an end.
  int _page = WelcomeGallery.pictures.length * 1000;
  PageController? _controller;
  Timer? _timer;
  bool _visible = true;
  bool _touching = false;
  bool _appOpen = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final picture in WelcomeGallery.pictures) {
      precacheImage(AssetImage(picture), context);
    }
    // Off while another screen covers this one, and when the phone's
    // "remove animations" setting is on (swiping still works).
    _visible =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _restartTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appOpen = state == AppLifecycleState.resumed;
    _restartTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_visible || _touching || !_appOpen) return;
    _timer = Timer.periodic(WelcomeGallery.stay, (_) {
      final controller = _controller;
      if (controller == null || !controller.hasClients) return;
      controller.nextPage(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  void _touch(bool touching) {
    _touching = touching;
    _restartTimer();
  }

  /// The share of the width one picture takes depends on the screen size.
  PageController _controllerFor(double fraction) {
    final old = _controller;
    if (old != null && (old.viewportFraction - fraction).abs() < 0.001) {
      return old;
    }
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    return _controller = PageController(
      initialPage: _page,
      viewportFraction: fraction,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          // As big as fits, so the buttons below always have room.
          final width = math.min(
            box.maxWidth * 0.66,
            (box.maxHeight - _dotsGap - _dotsHeight) / _shape,
          );
          // A phone held sideways has no room: no pictures and no dots.
          if (width < 60) return const SizedBox.shrink();
          final controller = _controllerFor((width + _gap) / box.maxWidth);
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: width * _shape,
                child: Listener(
                  onPointerDown: (_) => _touch(true),
                  onPointerUp: (_) => _touch(false),
                  onPointerCancel: (_) => _touch(false),
                  child: PageView.builder(
                    key: ValueKey(controller),
                    controller: controller,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (context, index) =>
                        _picture(controller, index, width),
                  ),
                ),
              ),
              const SizedBox(height: _dotsGap),
              _dots(),
            ],
          );
        },
      ),
    );
  }

  Widget _picture(PageController controller, int index, double width) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final page = controller.hasClients && controller.position.haveDimensions
            ? controller.page!
            : _page.toDouble();
        final away = (page - index).abs().clamp(0.0, 1.0);
        return Transform.scale(scale: 1 - 0.1 * away, child: child);
      },
      child: Center(
        child: Image.asset(
          WelcomeGallery.pictures[index % WelcomeGallery.pictures.length],
          width: width,
          height: width * _shape,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }

  Widget _dots() {
    final shown = _page % WelcomeGallery.pictures.length;
    return SizedBox(
      height: _dotsHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < WelcomeGallery.pictures.length; i++)
            SizedBox(
              width: 16,
              child: Center(
                child: AnimatedContainer(
                  key: Key('welcome-dot-$i'),
                  duration: const Duration(milliseconds: 250),
                  width: i == shown ? 10 : 6,
                  height: i == shown ? 10 : 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == shown
                        ? AppColors.text
                        : AppColors.glowTextFaint,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
