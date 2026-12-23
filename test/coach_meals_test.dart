import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/features/coach/data/coach_providers.dart';
import 'package:fitassist/features/coach/domain/coach_controller.dart';
import 'package:fitassist/features/coach/domain/coach_meal.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_coach.dart';
import 'fake_nutrition.dart';
import 'fake_workout.dart';

/// T10: meals from the AI coach. Pretend coach and food list, TEST foods only.
/// The server's own checks are in supabase/functions/tests/meals_test.ts.
///
/// 1 cup TEST Kanin (160 g) = 206.4 kcal; 1.5 pieces of TEST Itlog (90 g) = 135.
Map<String, Object?> _json() => {
  'name': 'TEST Itlog at kanin',
  'items': [
    {
      'food_id': 1, 'name': 'TEST Rice', 'alt_name': 'TEST Kanin', //
      'count': 1, 'portion_name': '1 cup', 'grams': 160, 'cups': 1,
      'kcal': 206.4,
    },
    {
      'food_id': 5, 'name': 'TEST Boiled egg', 'alt_name': null, //
      'count': 1.5, 'portion_name': '1 piece', 'grams': 90, 'cups': null,
      'kcal': 135,
    },
  ],
  'kcal': 341.4, 'protein_g': 14, 'carbs_g': 45.7, 'fat_g': 9.8, //
};

void main() {
  test('Meals are read from the answer; broken ones are left out', () {
    final meals = CoachMeal.listFrom([
      _json(),
      {'name': 'TEST broken'},
      'x',
    ]);
    expect(meals.single.name, 'TEST Itlog at kanin');
    expect(meals.single.items.first.cups, 1);
    expect(meals.single.items.last.cups, isNull);
    expect(CoachMeal.listFrom(null), isEmpty);
  });

  Future<(FakeCoachRepository, FakeNutritionRepository)> open(
    WidgetTester tester,
  ) async {
    // Wednesday, 10:00 am in the Philippines.
    final clock = FakeClock(DateTime.utc(2026, 12, 16, 2));
    final auth = FakeAuthRepository()..signedIn = true;
    final coach = FakeCoachRepository()..meals = CoachMeal.listFrom([_json()]);
    final nutrition = FakeNutritionRepository(
      foods: [...TestFoods.all, TestFoods.egg],
      now: clock.call,
    );
    // 100 g banana already eaten today: 90 kcal, protein 1, carbs 23, fat 0.3.
    nutrition.seed(TestFoods.banana, DateTime.utc(2026, 12, 16), grams: 100);
    await startApp(
      tester,
      auth: auth,
      nutrition: nutrition,
      workoutClock: clock,
      extraOverrides: [
        coachControllerProvider.overrideWithValue(
          CoachController(repo: coach, auth: auth, now: clock.call),
        ),
      ],
    );
    await tapKey(tester, const Key('tab-coach'));
    await tester.enterText(
      find.byKey(const Key('coach-input')),
      'Ano pwede kong kainin?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('coach-send')));
    await tester.pumpAndSettle();
    return (coach, nutrition);
  }

  testWidgets('Card: foods, amounts, total and today after the meal', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('TEST Itlog at kanin'), findsOneWidget);
    expect(find.text('TEST Kanin'), findsOneWidget);
    expect(find.text('1 cup (160 g)'), findsOneWidget);
    expect(find.text('1.5 × 1 piece (90 g)'), findsOneWidget);
    expect(find.text('341 kcal'), findsOneWidget);
    expect(find.text('Protein 14 g · Carbs 46 g · Fat 10 g'), findsOneWidget);
    // The target is the SPEC example: 2,046 kcal, P 112, C 272, F 57.
    expect(
      find.text(
        'After this meal: 431 / 2,046 kcal · Protein 15 / 112 g · '
        'Carbs 69 / 272 g · Fat 10 / 57 g',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Log This Meal: every food is logged, rice in cups', (
    tester,
  ) async {
    final (_, nutrition) = await open(tester);
    await tapKey(tester, const Key('coach-log-meal'));
    expect(find.byKey(const Key('log-meal-sheet')), findsOneWidget);
    await tapKey(tester, const Key('meal-dinner'));
    await tapKey(tester, const Key('log-meal-save'));

    final added = nutrition.logs.skip(1).toList();
    expect(added.map((l) => l.foodId), [1, 5]);
    expect(added.first.cups, 1);
    expect(added.last.grams, 90);
    expect(added.every((l) => l.meal == Meal.dinner), isTrue);
    // The log adds up to the card's number.
    expect(
      added.fold<double>(0, (s, l) => s + l.totals.kcal),
      closeTo(341.4, 0.001),
    );
    expect(find.byKey(const Key('log-meal-sheet')), findsNothing);
    expect(find.text('Logged ✓'), findsOneWidget);
    expect(find.byKey(const Key('coach-log-meal')), findsNothing);
    expect(find.byKey(const Key('coach-meal-after')), findsNothing);
  });

  testWidgets('One food is gone: nothing is logged, and it says why', (
    tester,
  ) async {
    final (_, nutrition) = await open(tester);
    nutrition.removeFood(5);
    await tapKey(tester, const Key('coach-log-meal'));
    await tapKey(tester, const Key('log-meal-save'));
    expect(nutrition.logs, hasLength(1));
    expect(find.byKey(const Key('log-meal-error')), findsOneWidget);
    expect(find.text('Logged ✓'), findsNothing);
  });

  testWidgets('A saved chat opens with its meal cards', (tester) async {
    final (coach, _) = await open(tester);
    await tapKey(tester, const Key('coach-menu'));
    await tapKey(tester, const Key('coach-new-chat'));
    expect(find.text('TEST Itlog at kanin'), findsNothing);
    await tapKey(tester, const Key('coach-menu'));
    await tapKey(tester, Key('coach-chat-${coach.saved.first.id}'));
    expect(find.text('TEST Itlog at kanin'), findsOneWidget);
    expect(find.byKey(const Key('coach-log-meal')), findsOneWidget);
  });
}
