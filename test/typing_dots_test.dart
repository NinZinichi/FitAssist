import 'package:fitassist/features/coach/presentation/typing_dots.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  double top(WidgetTester tester, int dot) =>
      tester.getTopLeft(find.byKey(Key('typing-dot-$dot'))).dy;

  Future<void> show(WidgetTester tester, {bool still = false}) =>
      tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: const Center(child: TypingDots()),
          ),
        ),
      );

  testWidgets('The dots bounce one after the other', (tester) async {
    await show(tester);
    final down = top(tester, 2);
    await tester.pump(const Duration(milliseconds: 150));
    expect(top(tester, 0), lessThan(down));
    expect(top(tester, 2), down); // waits for its turn
    await tester.pump(const Duration(milliseconds: 450));
    expect(top(tester, 0), closeTo(down, 0.1));
    expect(top(tester, 2), lessThan(down));
  });

  testWidgets('They stand still when animations are off', (tester) async {
    await show(tester, still: true);
    final down = top(tester, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(top(tester, 0), down);
    await tester.pumpAndSettle(); // nothing left running
  });
}
