import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glow_scaffold.dart';
import 'profile_widgets.dart';
import 'tab_header.dart';

/// Gray shapes in the layout of Home (Allen, 2026-12-24), shown while the app
/// starts ([StartSkeleton]) and while Home loads ([HomeSkeleton]). They never
/// hold any data.

/// One gray shape.
class _Bone extends StatelessWidget {
  const _Bone({this.width, required this.height, this.radius = 7});

  /// Null: as wide as its place.
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    heightFactor: 1,
    child: SizedBox(
      width: width ?? double.infinity,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.glowTrack,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    ),
  );
}

/// Fades its shapes softly in and out; still when the phone's animations
/// are off.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fade
        ..stop()
        ..value = 1;
    } else if (!_fade.isAnimating) {
      _fade.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: FadeTransition(opacity: _fade, child: widget.child),
  );
}

/// The place of "Hey, Juan!" and "Welcome Back".
class GreetingSkeleton extends StatelessWidget {
  const GreetingSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const _Pulse(
    child: Padding(
      // As tall as the real two lines, so the cards do not jump.
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Bone(width: 170, height: 26),
          SizedBox(height: 10),
          _Bone(width: 110, height: 14),
        ],
      ),
    ),
  );
}

class _Cards extends StatelessWidget {
  const _Cards();

  @override
  Widget build(BuildContext context) => const _Pulse(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Fitness Profile
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Bone(width: 130, height: 18),
              SizedBox(height: 16),
              _Bone(width: 70, height: 12),
              SizedBox(height: 11),
              _Bone(width: 60, height: 12),
              SizedBox(height: 11),
              _Bone(width: 140, height: 12),
              SizedBox(height: 11),
              _Bone(width: 170, height: 12),
            ],
          ),
        ),
        SizedBox(height: 14),
        // Today's plan
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Bone(width: 80, height: 12),
              SizedBox(height: 12),
              _Bone(width: 100, height: 24),
              SizedBox(height: 12),
              _Bone(width: 210, height: 12),
              SizedBox(height: 16),
              _Bone(height: 52, radius: 26),
            ],
          ),
        ),
        SizedBox(height: 14),
        // Workout Overview
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Bone(width: 140, height: 16),
              SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _Bone(height: 40)),
                  SizedBox(width: 14),
                  Expanded(child: _Bone(height: 40)),
                  SizedBox(width: 14),
                  Expanded(child: _Bone(height: 40)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The cards of Home while they load. Says so when it takes long.
class HomeSkeleton extends StatefulWidget {
  const HomeSkeleton({super.key});

  static const slowAfter = Duration(seconds: 8);

  @override
  State<HomeSkeleton> createState() => _HomeSkeletonState();
}

class _HomeSkeletonState extends State<HomeSkeleton> {
  late final Timer _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(HomeSkeleton.slowAfter, () => setState(() => _slow = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('home-skeleton'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_slow)
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: Text(
            'Your connection is slow. Still loading…',
            key: Key('home-slow'),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.glowTextMuted, fontSize: 13.5),
          ),
        ),
      Semantics(label: 'Loading', child: const _Cards()),
    ],
  );
}

/// The whole first screen while the app starts. The shapes wait a moment, so
/// a quick start does not flicker.
class StartSkeleton extends StatefulWidget {
  const StartSkeleton({super.key});

  static const showAfter = Duration(milliseconds: 350);

  @override
  State<StartSkeleton> createState() => _StartSkeletonState();
}

class _StartSkeletonState extends State<StartSkeleton> {
  late final Timer _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(StartSkeleton.showAfter, () => setState(() => _show = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: GlowScaffold(
          cardOutlines: true,
          body: !_show
              ? const SizedBox.expand()
              : const SafeArea(
                  bottom: false,
                  child: SingleChildScrollView(
                    key: Key('start-skeleton'),
                    physics: NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: GreetingSkeleton()),
                            _Bone(
                              width: ProfileButton.size,
                              height: ProfileButton.size,
                              radius: ProfileButton.size / 2,
                            ),
                          ],
                        ),
                        SizedBox(height: 20),
                        _Cards(),
                      ],
                    ),
                  ),
                ),
        ),
      ),
      // The place of the tab bar (AppShell).
      ColoredBox(
        color: AppColors.background,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 76,
            child: !_show
                ? null
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        for (var i = 0; i < 5; i++)
                          const Expanded(
                            child: Center(
                              widthFactor: 1,
                              child: SizedBox.square(
                                dimension: 24,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: AppColors.glowTrack,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    ],
  );
}
