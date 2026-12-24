import 'package:fitassist/features/workout/presentation/widgets/plan_shine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The moving light on Today's plan (Allen, 2026-12-24).
void main() {
  Future<void> show(
    WidgetTester tester, {
    bool active = true,
    bool still = false,
    bool tabOpen = true,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          disableAnimations: still,
        ),
        child: TickerMode(
          enabled: tabOpen,
          child: Center(
            child: PlanShine(
              active: active,
              radius: 22,
              child: const SizedBox(width: 300, height: 200),
            ),
          ),
        ),
      ),
    ),
  );

  bool moving(WidgetTester tester) => tester.binding.hasScheduledFrame;

  testWidgets('Sweeps, rests without drawing, sweeps again', (tester) async {
    await show(tester);
    await tester.pump();
    expect(moving(tester), isFalse);
    await tester.pump(const Duration(seconds: 1)); // the first sweep starts
    expect(moving(tester), isTrue);
    await tester.pumpAndSettle();
    expect(moving(tester), isFalse); // resting: no frames at all
    await tester.pump(const Duration(seconds: 4));
    expect(moving(tester), isTrue);
    await tester.pumpAndSettle();
  });

  for (final (why, active, still, tabOpen) in [
    ('there is no workout to start', false, false, true),
    ('animations are off', true, true, true),
    ('another tab or page is open', true, false, false),
  ]) {
    testWidgets('Stays still when $why', (tester) async {
      await show(tester, active: active, still: still, tabOpen: tabOpen);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
        expect(moving(tester), isFalse);
      }
    });
  }

  testWidgets('Stops when the app is not in front', (tester) async {
    await show(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
      expect(moving(tester), isFalse);
    }
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(moving(tester), isTrue);
    await tester.pumpAndSettle();
  });
}
