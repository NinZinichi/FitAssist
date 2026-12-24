import 'package:fitassist/core/widgets/sliding_pill.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart';
import 'package:fitassist/features/nutrition/presentation/widgets/meal_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The white pill of the switches and the tab bar slides (Allen, 2026-12-24).
void main() {
  Future<void> show(WidgetTester tester, {bool noAnimations = false}) async {
    var value = Period.week;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: noAnimations),
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => PeriodToggle(
                value: value,
                options: const [Period.week, Period.month],
                onChanged: (p) => setState(() => value = p),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double pillX(WidgetTester tester) => tester
      .getCenter(
        find.descendant(
          of: find.byType(SlidingPill),
          matching: find.byType(DecoratedBox),
        ),
      )
      .dx;

  testWidgets('The pill passes the middle and ends on the chosen item', (
    tester,
  ) async {
    await show(tester);
    final week = tester.getCenter(find.text('Week')).dx;
    final month = tester.getCenter(find.text('Month')).dx;
    expect(pillX(tester), closeTo(week, 1));

    await tester.tap(find.text('Month'));
    await tester.pump();
    expect(pillX(tester), closeTo(week, 1));
    await tester.pump(const Duration(milliseconds: 175));
    expect(pillX(tester), closeTo((week + month) / 2, 15));
    await tester.pumpAndSettle();
    expect(pillX(tester), closeTo(month, 1));
  });

  testWidgets('No slide when the phone has animations off', (tester) async {
    await show(tester, noAnimations: true);
    await tester.tap(find.text('Month'));
    await tester.pump();
    await tester.pump();
    expect(pillX(tester), closeTo(tester.getCenter(find.text('Month')).dx, 1));
  });
}
