import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/core/theme/app_colors.dart';
import 'package:fitassist/core/utils/ph_date.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/nutrition/data/supabase_nutrition_repository.dart'
    show MealMessages;
import 'package:fitassist/features/nutrition/domain/nutrition_controller.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_rules.dart';
import 'package:fitassist/features/onboarding/presentation/widgets/choice_widgets.dart';
import 'package:fitassist/features/profile/domain/user_profile.dart';
import 'package:fitassist/features/profile/presentation/widgets/profile_widgets.dart';

import 'app_test_helpers.dart';
import 'fake_auth_repository.dart';
import 'fake_nutrition.dart';
import 'fake_profile.dart';
import 'fake_workout.dart';

/// Wednesday 2026-12-16 in the Philippines; the week is Sun 13 – Sat 19.
final _wed = PhDate.day(2026, 12, 16);
final _tue = PhDate.day(2026, 12, 15);
final _sun = PhDate.day(2026, 12, 13);

String _text(WidgetTester tester, Key key) {
  final w = tester.widget(find.byKey(key));
  if (w is Text) return w.data!;
  return (tester.widget(
    find.descendant(of: find.byKey(key), matching: find.byType(Text)).first,
  ) as Text).data!;
}

String _amount(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(const Key('amount'))).controller!.text;

/// Opens the size list and picks one by its text, e.g. "Grams".
Future<void> _pickUnit(WidgetTester tester, String label) async {
  await tapKey(tester, const Key('amount-unit'));
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<(FakeNutritionRepository, FakeClock)> _open(
  WidgetTester tester, {
  void Function(FakeNutritionRepository repo)? setUp,
  bool meals = true,
  Set<String> allergies = const {},
}) async {
  final clock = FakeClock(wednesdayMorning());
  final repo = FakeNutritionRepository(
    now: clock.call,
    firstDay: PhDate.day(2026, 12, 1),
  );
  setUp?.call(repo);
  final auth = FakeAuthRepository()..signedIn = true;
  await startApp(
    tester,
    auth: auth,
    workoutClock: clock,
    nutrition: repo,
    profile: FakeProfileRepository(
      auth: auth,
      profile: FakeProfileRepository.juan(allergens: allergies),
    ),
  );
  if (meals) await tapKey(tester, const Key('tab-meals'));
  return (repo, clock);
}

/// Scrolls the Meals tab until [key] is built and on screen (cards far
/// down are not built until scrolled to).
Future<void> _scrollTo(WidgetTester tester, Key key, {bool up = false}) async {
  await tester.scrollUntilVisible(
    find.byKey(key),
    up ? -300 : 300,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('meals-screen')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// A row in the Meals tab's Food Log card (the Recommended card can show
/// the same name).
Finder _logRow(String text) => find.descendant(
  of: find.byKey(const Key('food-log-card')),
  matching: find.text(text),
);

Future<void> _tapLogRow(WidgetTester tester, String text) async {
  await tester.ensureVisible(_logRow(text));
  await tester.pumpAndSettle();
  await tester.tap(_logRow(text));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('food-search')), text);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

void main() {
  group('Meals rules', () {
    test('Formula 6: per 100 g × grams ÷ 100; empty values stay empty', () {
      final n = TestFoods.chicken.per100.scaled(150);
      expect(n.kcal, 390);
      expect(n.proteinG, 37.5);
      expect(n.fatG, 22.5);
      expect(n.carbsG, 9);
      expect(n.fiberG, isNull);
      expect(n.sugarsG, isNull);
      expect(n.sodiumMg, 600);
    });

    test('Formula 8: 1 cup of rice = 160 g = 206 kcal', () {
      final g = NutritionRules.cupsToGrams(1, 160);
      expect(g, 160);
      expect(TestFoods.rice.per100.scaled(g).kcal.round(), 206);
      expect(NutritionRules.cupsToGrams(1.5, 160), 240);
    });

    test('Grams: 1 to 5,000, at most one decimal', () {
      for (final bad in ['', 'abc', '0', '0.5', '5000.1', '12.34', '1.2.3']) {
        expect(NutritionRules.gramsError(bad), isNotNull, reason: bad);
      }
      for (final ok in ['1', '150', '82.5', '5000']) {
        expect(NutritionRules.gramsError(ok), isNull, reason: ok);
      }
      expect(NutritionRules.parseGrams(' 82.5 '), 82.5);
    });

    test('Cups: ¼ steps from ¼ to 20, shown as fractions', () {
      expect(NutritionRules.cupsOk(0.25), isTrue);
      expect(NutritionRules.cupsOk(20), isTrue);
      expect(NutritionRules.cupsOk(0.3), isFalse);
      expect(NutritionRules.cupsOk(0), isFalse);
      expect(NutritionRules.cupsOk(20.25), isFalse);
      expect(NutritionRules.cupsText(0.75), '¾ cup');
      expect(NutritionRules.cupsText(1), '1 cup');
      expect(NutritionRules.cupsText(1.5), '1½ cups');
      expect(NutritionRules.cupsText(2.25), '2¼ cups');
      expect(NutritionRules.amountText(155.04, 1), '1 cup (155 g)');
      expect(NutritionRules.amountText(193.8, 1.25), '1¼ cups (193.8 g)');
      expect(NutritionRules.amountText(1500, null), '1,500 g');
    });

    test('Quantity: size names, numbers and what is refused', () {
      expect(NutritionRules.unitName('1 serving'), 'serving');
      expect(NutritionRules.unitName('½ cup'), '½ cup');
      expect(NutritionRules.numberText(100), '100');
      expect(NutritionRules.numberText(0.25), '0.25');
      expect(NutritionRules.numberText(1.5), '1.5');
      for (final bad in ['', '0', '.', '1.2.3', '0.0']) {
        expect(NutritionRules.cupsError(bad), isNotNull, reason: bad);
        expect(NutritionRules.servingsError(bad), isNotNull, reason: bad);
        expect(NutritionRules.countError(bad, 60), isNotNull, reason: bad);
      }
      // Rice is saved in quarter cups, a dish in half servings.
      expect(NutritionRules.cupsError('1.25'), isNull);
      expect(NutritionRules.cupsError('1.3'), isNotNull);
      expect(NutritionRules.cupsError('20.25'), isNotNull);
      expect(NutritionRules.servingsError('10'), isNull);
      expect(NutritionRules.servingsError('1.25'), isNotNull);
      expect(NutritionRules.servingsError('10.5'), isNotNull);
      // Other sizes: any number, up to 5,000 g in total.
      expect(NutritionRules.countError('1.25', 60), isNull);
      expect(NutritionRules.countError('50', 100), isNull);
      expect(NutritionRules.countError('51', 100), isNotNull);
    });

    test('Dates: no future, nothing before the sign-up day', () {
      final first = PhDate.day(2026, 12, 1);
      expect(NutritionRules.dateOk(_wed, _wed, first), isTrue);
      expect(NutritionRules.dateOk(first, _wed, first), isTrue);
      expect(
        NutritionRules.dateOk(PhDate.day(2026, 12, 17), _wed, first),
        isFalse,
      );
      expect(
        NutritionRules.dateOk(PhDate.day(2026, 11, 30), _wed, first),
        isFalse,
      );
    });

    test('Periods: weeks Sunday to Saturday, months, arrows', () {
      expect(NutritionRules.range(Period.week, _wed), (
        _sun,
        PhDate.day(2026, 12, 19),
      ));
      expect(NutritionRules.range(Period.month, _wed), (
        PhDate.day(2026, 12, 1),
        PhDate.day(2026, 12, 31),
      ));
      expect(NutritionRules.range(Period.day, _wed), (_wed, _wed));
      expect(
        NutritionRules.move(Period.month, _wed, -1),
        PhDate.day(2026, 11, 1),
      );
      expect(
        NutritionRules.move(Period.week, _wed, -1),
        PhDate.day(2026, 12, 9),
      );
      expect(NutritionRules.isLatest(Period.day, _wed, _wed), isTrue);
      expect(NutritionRules.isLatest(Period.day, _tue, _wed), isFalse);
      expect(NutritionRules.isLatest(Period.week, _sun, _wed), isTrue);
    });

    test('Average counts only the days with food logged', () {
      final repo = FakeNutritionRepository();
      final logs = [
        repo.seed(TestFoods.chicken, _sun, grams: 100), // 260
        repo.seed(TestFoods.chicken, _wed, grams: 200), // 520
        repo.seed(TestFoods.banana, _wed, grams: 100), // 90
      ];
      final week = NutritionRules.periodData(Period.week, _wed, logs);
      expect(week.days, hasLength(7));
      expect(week.loggedDays, 2);
      expect(week.averageKcal, (260 + 610) / 2);
      expect(week.days[3].kcal, 610);
      expect(week.days[3].count, 2);
      final empty = NutritionRules.periodData(Period.month, _wed, const []);
      expect(empty.days, hasLength(31));
      expect(empty.averageKcal, 0);
    });

    test(
      'Controller: changes bump the version and reload; failures say so',
      () async {
        final clock = FakeClock(wednesdayMorning());
        final repo = FakeNutritionRepository(now: clock.call);
        final auth = FakeAuthRepository()..signedIn = true;
        final c = NutritionController(repo: repo, auth: auth, now: clock.call);
        await c.refresh();
        expect(c.todayLogs, isEmpty);
        final v = c.version;
        await c.add(
          food: TestFoods.chicken,
          date: _wed,
          meal: Meal.lunch,
          eatenMinute: 8 * 60,
          grams: 150,
        );
        expect(c.version, v + 1);
        expect(c.todayTotal.kcal, 390);
        await expectLater(
          c.add(
            food: TestFoods.chicken,
            date: PhDate.day(2026, 12, 17),
            meal: Meal.lunch,
            eatenMinute: 8 * 60,
            grams: 1,
          ),
          throwsA(isA<AuthFailure>()),
        );
        expect(
          (await c.search('a')).foods,
          isEmpty,
        ); // fewer than 2 letters: no call
        expect(repo.calls.where((x) => x == 'search'), isEmpty);
        repo.offline = true;
        await c.refresh();
        expect(c.error, AuthMessages.noInternet);
      },
    );
  });

  group('Meals tab', () {
    testWidgets(
      'Replaces "Coming soon": calories out of the target, empty log',
      (tester) async {
        await _open(tester);
        expect(find.byKey(const Key('meals-screen')), findsOneWidget);
        // SPEC worked example (fake profile): 2,046 kcal, P 112, C 272, F 57.
        expect(_text(tester, const Key('consumed-kcal')), '0 / 2,046 kcal');
        expect(_text(tester, const Key('consumed-Protein')), '0 / 112 g');
        expect(_text(tester, const Key('consumed-Carbs')), '0 / 272 g');
        expect(_text(tester, const Key('consumed-Fat')), '0 / 57 g');
        expect(find.byKey(const Key('food-log-empty')), findsOneWidget);
        await _scrollTo(tester, const Key('chart-card'));
        expect(find.byKey(const Key('chart-card')), findsOneWidget);
        // Recommended Meals card (step 2.7l) with its button inside.
        expect(find.byKey(const Key('recommended-card')), findsOneWidget);
      },
    );

    testWidgets('Search, enter grams, see the preview, save', (tester) async {
      final (repo, _) = await _open(tester);
      await tapKey(tester, const Key('add-food'));
      expect(find.text('Log Food'), findsOneWidget);
      expect(
        _text(tester, const Key('search-header')),
        contains('Type at least 2 letters'),
      );

      await _search(tester, 'c'); // 1 letter: no search
      expect(repo.calls.where((c) => c == 'search'), isEmpty);
      await _search(tester, 'pritong'); // Filipino name
      expect(find.text('TEST Chicken, fried'), findsOneWidget);
      expect(find.text('260 kcal / 100 g'), findsOneWidget);
      await _search(tester, 'zzz');
      expect(
        _text(tester, const Key('search-header')),
        startsWith('No foods found'),
      );

      await _search(tester, 'chicken');
      await tapText(tester, 'TEST Chicken, fried');
      expect(_text(tester, const Key('log-food-name')), 'TEST Pritong manok');
      expect(find.byKey(const Key('weigh-hint')), findsOneWidget);
      // No size yet: plain "grams", no list to open.
      expect(_text(tester, const Key('amount-unit-text')), 'grams');
      expect(find.byKey(const Key('amount-unit')), findsNothing);
      expect(_text(tester, const Key('kcal-per-unit')), '260 kcal per 100 g');
      expect(_text(tester, const Key('log-date-text')), 'Today, Dec 16');

      // A new log starts at 100 g, so the preview shows the table's values.
      expect(_amount(tester), '100');
      expect(_text(tester, const Key('preview-kcal')), '260 kcal');

      // Bad grams are refused before saving.
      await type(tester, 'amount', '0');
      await tapKey(tester, const Key('save-food-log'));
      expect(find.text('Grams must be 1 to 5,000.'), findsOneWidget);
      expect(repo.calls, isNot(contains('add')));

      await type(tester, 'amount', '150');
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('preview-kcal')), '390 kcal');
      expect(_text(tester, const Key('preview-protein')), '37.5 g');
      // FNRI has no fiber / sugars value for this food: "no data", not 0.
      expect(_text(tester, const Key('preview-fiber')), 'no data');
      expect(_text(tester, const Key('preview-sugars')), 'no data');
      expect(_text(tester, const Key('preview-sodium')), '600.0 mg');

      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs, hasLength(1));
      expect(repo.logs.first.grams, 150);
      expect(repo.logs.first.date, _wed);
      // Back on the Meals tab with the new row and totals.
      expect(find.byKey(const Key('meals-screen')), findsOneWidget);
      expect(find.text('390 kcal'), findsWidgets);
      await tester.drag(
        find.byKey(const Key('meals-screen')),
        const Offset(0, 1500),
      );
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('consumed-kcal')), '390 / 2,046 kcal');
      expect(_text(tester, const Key('consumed-Protein')), '38 / 112 g');
      // Macro bars: protein red, carbs green, fat yellow; filled by
      // eaten ÷ target (38 / 112 for protein).
      LinearProgressIndicator bar(String m) => tester
          .widget<LinearProgressIndicator>(find.byKey(Key('consumed-$m-bar')));
      expect(bar('Protein').color, AppColors.protein);
      expect(bar('Carbs').color, AppColors.carbs);
      expect(bar('Fat').color, AppColors.fat);
      expect(bar('Protein').value, closeTo(38 / 112, 0.001));

      // Home's ring and pills follow.
      await tapKey(tester, const Key('tab-home'));
      expect(_text(tester, const Key('calories-eaten')), '390');
      expect(_text(tester, const Key('macro-Protein')), '38 / 112 g');
    });

    testWidgets('Rice: cups by default (1 cup = 160 g = 206 kcal)', (
      tester,
    ) async {
      final (repo, _) = await _open(tester);
      await tapKey(tester, const Key('add-food'));
      await _search(tester, 'rice');
      expect(find.text('206 kcal / 1 cup (160 g)'), findsOneWidget);
      // The Filipino name is the big one, above the English name.
      expect(
        tester.getTopLeft(find.text('TEST Kanin')).dy,
        lessThan(
          tester.getTopLeft(find.text('TEST Rice, well-milled, boiled')).dy,
        ),
      );
      await tapText(tester, 'TEST Rice, well-milled, boiled');
      expect(_amount(tester), '1');
      expect(_text(tester, const Key('kcal-per-unit')), '206 kcal per cup');
      expect(_text(tester, const Key('preview-kcal')), '206 kcal');
      await tapKey(tester, const Key('amount-plus'));
      expect(_amount(tester), '1.25'); // rice goes by quarters
      expect(_text(tester, const Key('amount-total')), 'Total: 200 g');
      expect(_text(tester, const Key('preview-kcal')), '258 kcal');
      await type(tester, 'amount', '0.5');
      await tapKey(tester, const Key('amount-minus'));
      await tapKey(tester, const Key('amount-minus')); // stops at ¼
      expect(_amount(tester), '0.25');
      // Not a quarter: told how to write it, nothing saved.
      await type(tester, 'amount', '1.3');
      await tapKey(tester, const Key('save-food-log'));
      expect(_text(tester, const Key('amount-error')), contains('quarter'));
      expect(repo.logs, isEmpty);
      await type(tester, 'amount', '1.5');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.cups, 1.5);
      expect(repo.logs.single.grams, 240);
      // The row shows the Filipino name, not the amount.
      expect(find.text('TEST Kanin'), findsOneWidget);
      expect(find.text('1½ cups (240 g)'), findsNothing);
      expect(find.text('310 kcal'), findsWidgets);
    });

    testWidgets('Portions: 2 pieces, another size, then own grams', (
      tester,
    ) async {
      final (repo, _) = await _open(
        tester,
        setUp: (r) => r.foods.add(TestFoods.egg),
      );
      Future<void> openEgg() async {
        await tapKey(tester, const Key('add-food'));
        await _search(tester, 'itlog');
        expect(find.text('90 kcal / 1 piece (60 g)'), findsOneWidget);
        await tapText(tester, 'TEST Itlog, nilaga');
      }

      await openEgg();
      expect(
        _text(tester, const Key('fnri-source')),
        'Source: FNRI TEST1, TEST Egg, chicken, ckd',
      );
      // Starts at 1 piece.
      expect(_amount(tester), '1');
      expect(find.text('Piece (60 g)'), findsOneWidget);
      expect(_text(tester, const Key('kcal-per-unit')), '90 kcal per piece');
      expect(_text(tester, const Key('preview-kcal')), '90 kcal');
      await tapKey(tester, const Key('amount-plus'));
      expect(_amount(tester), '1.5');
      await tapKey(tester, const Key('amount-plus'));
      expect(_text(tester, const Key('amount-total')), 'Total: 120 g');
      expect(_text(tester, const Key('kcal-per-unit')), '90 kcal per piece');
      expect(_text(tester, const Key('preview-kcal')), '180 kcal');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.grams, 120);
      expect(repo.logs.single.cups, isNull);

      await openEgg();
      // Nothing or too much: refused, and the total shows a dash.
      await type(tester, 'amount', '');
      expect(_text(tester, const Key('preview-kcal')), '– kcal');
      await tapKey(tester, const Key('save-food-log'));
      expect(find.byKey(const Key('amount-error')), findsOneWidget);
      await type(tester, 'amount', '100');
      await tapKey(tester, const Key('save-food-log'));
      expect(_text(tester, const Key('amount-error')), contains('5,000'));
      expect(repo.logs, hasLength(1));

      // Another size starts at 1 again, grams at 100.
      await _pickUnit(tester, 'Slice (13.3 g)');
      expect(_amount(tester), '1');
      expect(find.byKey(const Key('amount-error')), findsNothing);
      await type(tester, 'amount', '1.5');
      expect(_text(tester, const Key('preview-kcal')), '30 kcal');
      await _pickUnit(tester, 'Grams');
      expect(_amount(tester), '100');
      expect(find.byKey(const Key('weigh-hint')), findsOneWidget);
      await tapKey(tester, const Key('amount-plus'));
      expect(_amount(tester), '110'); // 10 g at a time
      await type(tester, 'amount', '50');
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('preview-kcal')), '75 kcal');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.last.grams, 50);
    });

    testWidgets('Quantity row fits a small phone', (tester) async {
      await _open(tester, setUp: (r) => r.foods.add(TestFoods.egg));
      await tapKey(tester, const Key('add-food'));
      await _search(tester, 'itlog');
      await tapText(tester, 'TEST Itlog, nilaga');
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _pickUnit(tester, 'Grams');
      expect(_amount(tester), '100');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Dishes in the search: also too big ones and allergies', (
      tester,
    ) async {
      final (repo, _) = await _open(tester);
      await tapKey(tester, const Key('add-food'));
      // 1,500 kcal: more than most days have left, still found.
      await _search(tester, 'handaan');
      expect(_text(tester, const Key('search-header')), '1 meal found');
      expect(find.text('Meal · 1,500 kcal / serving (100 g)'), findsOneWidget);
      await _search(tester, 'test chicken');
      expect(
        _text(tester, const Key('search-header')),
        '1 meal and 1 food found',
      );
      // The allergy tag shows like it does for foods.
      await _search(tester, 'torta');
      expect(
        find.descendant(
          of: find.byKey(const Key('dish-result-2')),
          matching: find.textContaining('Eggs'),
        ),
        findsOneWidget,
      );
      await tapKey(tester, const Key('dish-result-2'));
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.dishId, 2);
      expect(repo.logs.single.servings, 1);
      expect(repo.logs.single.grams, 100);
      expect(find.byKey(const Key('meals-screen')), findsOneWidget);
    });

    testWidgets('Edit a cup log in grams: it becomes a grams log', (
      tester,
    ) async {
      late FoodLog log;
      final (repo, _) = await _open(
        tester,
        setUp: (r) => log = r.seed(TestFoods.rice, _wed, cups: 1),
      );
      await tapKey(tester, Key('food-log-${log.id}'));
      expect(find.text('Edit Food Log'), findsOneWidget);
      expect(_amount(tester), '1');
      await _pickUnit(tester, 'Grams');
      expect(_amount(tester), '100');
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('preview-kcal')), '129 kcal');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.cups, isNull);
      expect(repo.logs.single.grams, 100);
      expect(find.text('TEST Kanin'), findsOneWidget);
      expect(find.text('100 g'), findsNothing);
    });

    testWidgets('Edit grams and date; delete asks first', (tester) async {
      late FoodLog log;
      final (repo, _) = await _open(
        tester,
        setUp: (r) => log = r.seed(TestFoods.banana, _wed, grams: 100),
      );
      await tapKey(tester, Key('food-log-${log.id}'));
      expect(find.text('100'), findsOneWidget); // grams box filled in
      await type(tester, 'amount', '120');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.grams, 120);
      expect(find.text('108 kcal'), findsWidgets);

      // Delete: Cancel keeps it, Delete removes it.
      await tapKey(tester, Key('food-log-${log.id}'));
      await tapKey(tester, const Key('delete-food-log'));
      expect(find.text('Delete this food?'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(repo.logs, hasLength(1));
      await tapKey(tester, const Key('delete-food-log'));
      await tapKey(tester, const Key('confirm'));
      expect(repo.logs, isEmpty);
      expect(find.byKey(const Key('food-log-empty')), findsOneWidget);
    });

    testWidgets('A food deleted later: the log keeps its values and works', (
      tester,
    ) async {
      late FoodLog log;
      final (repo, _) = await _open(
        tester,
        setUp: (r) {
          log = r.seed(TestFoods.chicken, _wed, grams: 100);
          r.removeFood(TestFoods.chicken.id);
        },
      );
      expect(find.text('TEST Pritong manok'), findsOneWidget);
      await tapKey(tester, Key('food-log-${log.id}'));
      expect(find.byKey(const Key('food-removed-note')), findsOneWidget);
      await type(tester, 'amount', '50');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.totals.kcal, 130);
      expect(repo.logs.single.foodId, isNull);
    });

    testWidgets('Empty search box shows recent foods (not deleted ones)', (
      tester,
    ) async {
      await _open(
        tester,
        setUp: (r) {
          r.seed(TestFoods.banana, _tue, grams: 100);
          r.seed(TestFoods.chicken, _tue, grams: 100);
          r.seed(TestFoods.rice, _tue, cups: 1);
          r.removeFood(TestFoods.rice.id);
        },
      );
      await tapKey(tester, const Key('add-food'));
      expect(_text(tester, const Key('search-header')), 'Recent foods');
      expect(find.text('TEST Chicken, fried'), findsOneWidget);
      expect(find.text('TEST Banana, ripe'), findsOneWidget);
      expect(find.text('TEST Rice, well-milled, boiled'), findsNothing);
      // Newest first.
      expect(
        tester.getTopLeft(find.text('TEST Chicken, fried')).dy,
        lessThan(tester.getTopLeft(find.text('TEST Banana, ripe')).dy),
      );
    });

    testWidgets('Saving fails without internet: says so, nothing lost', (
      tester,
    ) async {
      final (repo, _) = await _open(tester);
      await tapKey(tester, const Key('add-food'));
      await _search(tester, 'banana');
      await tapText(tester, 'TEST Banana, ripe');
      await type(tester, 'amount', '100');
      repo.offline = true;
      await tapKey(tester, const Key('save-food-log'));
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      expect(find.text('Log Food'), findsOneWidget); // still on the form
      repo.offline = false;
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs, hasLength(1));
    });
  });

  group('Meal and time eaten', () {
    test('Meal picked by the clock; times shown as "9:23 pm"', () {
      expect(Meal.forMinute(3 * 60 + 59), Meal.dinner);
      expect(Meal.forMinute(4 * 60), Meal.breakfast);
      expect(Meal.forMinute(10 * 60 + 59), Meal.breakfast);
      expect(Meal.forMinute(11 * 60), Meal.lunch);
      expect(Meal.forMinute(15 * 60 + 59), Meal.lunch);
      expect(Meal.forMinute(16 * 60), Meal.snack);
      expect(Meal.forMinute(17 * 60 + 59), Meal.snack);
      expect(Meal.forMinute(18 * 60), Meal.dinner);
      expect(NutritionRules.timeText(21 * 60 + 23), '9:23 pm');
      expect(NutritionRules.timeText(0), '12:00 am');
      expect(NutritionRules.timeText(12 * 60 + 5), '12:05 pm');
      expect(NutritionRules.timeToDb(7 * 60 + 5), '07:05');
      expect(NutritionRules.timeFromDb('21:23:00'), 21 * 60 + 23);
      // 10:00 am in the Philippines = 02:00 world time.
      expect(NutritionRules.minuteOf(wednesdayMorning()), 10 * 60);
    });

    test('No time later than now on today; any time on an earlier day', () {
      final now = wednesdayMorning(); // Wed 10:00 am
      expect(NutritionRules.timeIsLater(_wed, 10 * 60, now), isFalse);
      expect(NutritionRules.timeIsLater(_wed, 10 * 60 + 1, now), isTrue);
      expect(NutritionRules.timeIsLater(_tue, 23 * 60 + 59, now), isFalse);
    });

    testWidgets('Pick a meal on search; the row says "Dinner · 10:00 am"', (
      tester,
    ) async {
      final (repo, _) = await _open(tester); // 10:00 am
      await tapKey(tester, const Key('add-food'));
      bool picked(String code) =>
          tester.widget<PillChoice>(find.byKey(Key('meal-$code'))).selected;
      expect(picked('breakfast'), isTrue); // by the clock
      await tapKey(tester, const Key('meal-dinner'));
      expect(picked('dinner'), isTrue);
      expect(picked('breakfast'), isFalse);

      await _search(tester, 'chicken');
      await tapText(tester, 'TEST Chicken, fried');
      expect(picked('dinner'), isTrue); // carried to the log screen
      expect(_text(tester, const Key('log-time-text')), '10:00 am');
      await tapKey(tester, const Key('save-food-log'));

      final log = repo.logs.single;
      expect(log.meal, Meal.dinner);
      expect(log.eatenMinute, 10 * 60);
      expect(
        _text(tester, Key('food-log-when-${log.id}')),
        'Dinner · 10:00 am',
      );
      expect(find.text('TEST Pritong manok'), findsOneWidget);
    });

    testWidgets('An old log with no meal shows the time; editing adds one', (
      tester,
    ) async {
      late FoodLog log;
      final (repo, _) = await _open(
        tester,
        setUp: (r) => log = r.seed(
          TestFoods.banana,
          _wed,
          grams: 100,
          meal: null,
          minute: 7 * 60 + 15,
        ),
      );
      expect(_text(tester, Key('food-log-when-${log.id}')), '7:15 am');
      await tapKey(tester, Key('food-log-${log.id}'));
      for (final m in Meal.values) {
        expect(
          tester.widget<PillChoice>(find.byKey(Key('meal-${m.code}'))).selected,
          isFalse,
          reason: 'no meal is guessed',
        );
      }
      expect(_text(tester, const Key('log-time-text')), '7:15 am');
      await tapKey(tester, const Key('meal-snack'));
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.meal, Meal.snack);
      expect(repo.logs.single.eatenMinute, 7 * 60 + 15);
      expect(_text(tester, Key('food-log-when-${log.id}')), 'Snack · 7:15 am');
    });

    testWidgets('The card shows the 3 latest by time eaten, latest on top', (
      tester,
    ) async {
      final ids = <int>[];
      await _open(
        tester,
        setUp: (r) {
          for (final minute in [8 * 60, 9 * 60 + 30, 7 * 60, 6 * 60]) {
            ids.add(
              r.seed(TestFoods.banana, _wed, grams: 100, minute: minute).id,
            );
          }
        },
      );
      double top(int id) =>
          tester.getTopLeft(find.byKey(Key('food-log-$id'))).dy;
      // 9:30, 8:00, 7:00 shown; 6:00 is in View Log.
      expect(top(ids[1]), lessThan(top(ids[0])));
      expect(top(ids[0]), lessThan(top(ids[2])));
      expect(find.byKey(Key('food-log-${ids[3]}')), findsNothing);
      expect(
        _text(tester, const Key('food-log-more')),
        '1 more food today. Tap View Log to see all.',
      );
    });

    testWidgets('View Log Day: the latest food is on top', (tester) async {
      final ids = <int>[];
      await _open(
        tester,
        setUp: (r) {
          for (final minute in [8 * 60, 9 * 60 + 30, 7 * 60]) {
            ids.add(
              r.seed(TestFoods.banana, _wed, grams: 100, minute: minute).id,
            );
          }
        },
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('open-view-log')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('meals-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapKey(tester, const Key('open-view-log'));
      await tapText(tester, 'Day');
      double top(int id) =>
          tester.getTopLeft(find.byKey(Key('food-log-$id'))).dy;
      // 9:30, then 8:00, then 7:00.
      expect(top(ids[1]), lessThan(top(ids[0])));
      expect(top(ids[0]), lessThan(top(ids[2])));
    });

    test('Meal filter keeps only that meal and recounts the totals', () {
      final repo = FakeNutritionRepository(now: wednesdayMorning);
      final b = repo.seed(TestFoods.banana, _wed, grams: 100); // lunch, 90
      repo.seed(TestFoods.chicken, _wed, grams: 100, meal: Meal.dinner);
      final old = repo.seed(TestFoods.banana, _wed, grams: 200, meal: null);
      final data = PeriodData(
        period: Period.day,
        from: _wed,
        to: _wed,
        days: NutritionRules.dayTotals(repo.logs, _wed, _wed),
        logs: repo.logs,
      );
      expect(NutritionRules.forMeal(data, null), same(data)); // All
      final lunch = NutritionRules.forMeal(data, Meal.lunch);
      expect(lunch.logs.map((l) => l.id), [b.id]);
      expect(lunch.days.single.kcal, 90);
      expect(NutritionRules.forMeal(data, Meal.snack).logs, isEmpty);
      // A log with no meal is only under All.
      for (final m in Meal.values) {
        expect(NutritionRules.forMeal(data, m).logs, isNot(contains(old)));
      }
    });

    testWidgets('View Log: "Filter Meals" pill shows only that meal', (
      tester,
    ) async {
      late FoodLog lunch, dinner;
      await _open(
        tester,
        setUp: (r) {
          lunch = r.seed(TestFoods.banana, _wed, grams: 100); // 90 kcal
          dinner = r.seed(
            TestFoods.chicken,
            _wed,
            grams: 100,
            meal: Meal.dinner,
            minute: 9 * 60,
          ); // 260 kcal
        },
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('open-view-log')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('meals-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapKey(tester, const Key('open-view-log'));
      expect(_text(tester, const Key('meal-filter-text')), 'Filter Meals: All');
      expect(find.byKey(Key('food-log-${lunch.id}')), findsOneWidget);
      expect(find.byKey(Key('food-log-${dinner.id}')), findsOneWidget);
      expect(_text(tester, const Key('log-day-total')), '350 kcal');

      await tapKey(tester, const Key('meal-filter'));
      await tapKey(tester, const Key('meal-filter-dinner'));
      expect(
        _text(tester, const Key('meal-filter-text')),
        'Filter Meals: Dinner',
      );
      expect(find.byKey(Key('food-log-${lunch.id}')), findsNothing);
      expect(find.byKey(Key('food-log-${dinner.id}')), findsOneWidget);
      expect(_text(tester, const Key('log-day-total')), '260 kcal');

      await tapKey(tester, const Key('meal-filter'));
      await tapKey(tester, const Key('meal-filter-breakfast'));
      expect(
        _text(tester, const Key('log-day-empty')),
        'No breakfast logged in this day.',
      );

      // Week: totals count only the chosen meal.
      await tapKey(tester, const Key('meal-filter'));
      await tapKey(tester, const Key('meal-filter-lunch'));
      await tapText(tester, 'Week');
      expect(
        _text(tester, const Key('log-period-summary')),
        startsWith('Total 90 kcal'),
      );

      await tapKey(tester, const Key('meal-filter'));
      await tapKey(tester, const Key('meal-filter-all'));
      expect(
        _text(tester, const Key('log-period-summary')),
        startsWith('Total 350 kcal'),
      );
    });

    test('The server refuses a later time today', () async {
      final repo = FakeNutritionRepository(now: wednesdayMorning);
      await expectLater(
        repo.addLog(
          foodId: TestFoods.banana.id,
          date: _wed,
          meal: Meal.snack,
          eatenMinute: 11 * 60,
          grams: 100,
        ),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            MealMessages.laterTime,
          ),
        ),
      );
    });
  });

  group('Recommended Meals', () {
    test('Servings text and fitting the calories left', () {
      expect(NutritionRules.servingsText(1), '1 serving');
      expect(NutritionRules.servingsText(1.5), '1½ servings');
      expect(NutritionRules.servingsText(0.5), '½ serving');
      expect(NutritionRules.servingsText(10), '10 servings');
      // TEST soup: 200 g serving × 80 kcal / 100 g = 160 kcal.
      expect(TestDishes.soup.perServing.kcal, 160);
      expect(NutritionRules.fitsCaloriesLeft(TestDishes.soup, 160), isTrue);
      expect(NutritionRules.fitsCaloriesLeft(TestDishes.soup, 159), isFalse);
      // No target worked out: calories are not checked.
      expect(NutritionRules.fitsCaloriesLeft(TestDishes.feast, null), isTrue);
    });

    test('Daily mix: same all day, new each day, different per user', () {
      // The shuffle number: date as a number + the ID's character codes.
      // 'ab' = 97 + 98 = 195; 20261220 + 195 = 20261415.
      expect(
        NutritionRules.dailySeed(PhDate.day(2026, 12, 20), 'ab'),
        20261415,
      );
      expect(
        NutritionRules.dailySeed(PhDate.day(2026, 12, 21), 'ab'),
        20261416,
      );

      final meals = [
        for (var i = 1; i <= 8; i++)
          Dish(
            id: i,
            name: 'TEST Meal $i',
            servingGrams: 100,
            per100: const Nutrients(kcal: 100, proteinG: 1, carbsG: 1, fatG: 1),
          ),
      ];
      List<int> ids(DateTime day, String user, [List<Dish>? list]) => [
        for (final d in NutritionRules.dailyMix(list ?? meals, day, user)) d.id,
      ];
      final day = PhDate.day(2026, 12, 20);
      // Same day and user: the same order every time, whatever the list
      // order it starts from.
      expect(ids(day, 'user-a'), ids(day, 'user-a'));
      expect(ids(day, 'user-a', meals.reversed.toList()), ids(day, 'user-a'));
      // Every meal is still there, once.
      expect(ids(day, 'user-a').toSet(), {1, 2, 3, 4, 5, 6, 7, 8});
      // Another day, or another user: a different order.
      expect(
        ids(PhDate.day(2026, 12, 21), 'user-a'),
        isNot(ids(day, 'user-a')),
      );
      expect(ids(day, 'user-b'), isNot(ids(day, 'user-a')));
    });

    test('Rule 3: the biggest gap picks the top 5, then the daily mix', () {
      const target = DailyTarget(
        calories: 2000,
        proteinG: 100,
        fatG: 50,
        carbsG: 250,
        goal: 'fat_loss',
      );
      DayTotal ate(double p, double c, double f) =>
          DayTotal(date: _wed, proteinG: p, carbsG: c, fatG: f, count: 1);
      // Protein 10%, carbs 60%, fat 40%: protein is furthest behind.
      expect(
        NutritionRules.biggestGap(target, ate(10, 150, 20)),
        Macro.protein,
      );
      // Fat 10% is lowest.
      expect(NutritionRules.biggestGap(target, ate(50, 150, 5)), Macro.fat);
      // A tie (all 20%): protein first, then carbs, then fat.
      expect(NutritionRules.biggestGap(target, ate(20, 50, 10)), Macro.protein);
      expect(NutritionRules.biggestGap(target, ate(50, 50, 10)), Macro.carbs);
      // No gap: nothing eaten, every target reached, or no target.
      expect(NutritionRules.biggestGap(target, ate(0, 0, 0)), isNull);
      expect(NutritionRules.biggestGap(target, ate(100, 260, 50)), isNull);
      expect(NutritionRules.biggestGap(null, ate(10, 10, 10)), isNull);

      // 8 meals with 1 to 8 g of protein per serving (meal 8 has the most).
      final meals = [
        for (var i = 1; i <= 8; i++)
          Dish(
            id: i,
            name: 'TEST Meal $i',
            servingGrams: 100,
            per100: Nutrients(
              kcal: 100,
              proteinG: i.toDouble(),
              carbsG: 1,
              fatG: 1,
            ),
          ),
      ];
      List<int> card(DayTotal eaten) => [
        for (final d in NutritionRules.cardMeals(
          meals,
          target: target,
          eaten: eaten,
          today: _wed,
          userId: 'user-a',
        ))
          d.id,
      ];
      // Protein gap: only the 5 highest in protein (meals 4 to 8), in
      // today's mix.
      final gap = card(ate(10, 150, 20));
      expect(gap.toSet(), {4, 5, 6, 7, 8});
      expect(gap, [
        for (final d in NutritionRules.dailyMix(
          meals.where((m) => m.id >= 4).toList(),
          _wed,
          'user-a',
        ))
          d.id,
      ]);
      // No gap yet (nothing eaten): today's mix of all 8.
      expect(card(ate(0, 0, 0)).toSet(), {1, 2, 3, 4, 5, 6, 7, 8});
    });

    testWidgets('Card: low on protein shows high-protein meals', (
      tester,
    ) async {
      await _open(
        tester,
        setUp: (r) {
          // Custard 300 g: protein 15 / 112 = 13%, carbs 60 / 272 = 22%,
          // fat 18 / 57 = 32%: protein is furthest behind.
          r.foods.add(TestFoods.custard);
          r.seed(TestFoods.custard, _wed, grams: 300);
          // 4 more meals with little protein (1 to 4 g a serving).
          for (var i = 4; i <= 7; i++) {
            r.dishes.add(
              Dish(
                id: i,
                name: 'TEST Low $i',
                servingGrams: 100,
                per100: Nutrients(
                  kcal: 100,
                  proteinG: (i - 3).toDouble(),
                  carbsG: 10,
                  fatG: 2,
                ),
              ),
            );
          }
        },
      );
      // Top 5 in protein: feast 50, soup 12, omelet 12, Low 7 (4 g),
      // Low 6 (3 g). Low 4 and Low 5 are never on the card.
      for (final id in [4, 5]) {
        expect(find.byKey(Key('recommended-dish-$id')), findsNothing);
      }
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('recommended-dish-'),
      );
      expect(rows, findsNWidgets(3));
    });

    testWidgets('Card below the Food Log; button inside opens the list', (
      tester,
    ) async {
      await _open(
        tester,
        // 300 g chicken = 780 kcal eaten; 2,046 − 780 = 1,266 kcal left.
        setUp: (r) => r.seed(TestFoods.chicken, _wed, grams: 300),
      );
      final log = tester.getTopLeft(find.byKey(const Key('food-log-card')));
      final card = tester.getTopLeft(find.byKey(const Key('recommended-card')));
      expect(card.dy, greaterThan(log.dy));
      await _scrollTo(tester, const Key('chart-card'));
      expect(
        tester.getTopLeft(find.byKey(const Key('chart-card'))).dy,
        greaterThan(
          tester.getTopLeft(find.byKey(const Key('recommended-card'))).dy,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('recommended-card')),
          matching: find.byKey(const Key('browse-recommendations')),
        ),
        findsOneWidget,
      );

      await tapKey(tester, const Key('browse-recommendations'));
      expect(find.byKey(const Key('recommended-meals')), findsOneWidget);
      expect(
        _text(tester, const Key('dishes-intro')),
        contains('1,266 kcal you have left today'),
      );
      // Soup (160) and omelet (300) fit; the 1,500 kcal feast does not.
      expect(find.byKey(const Key('dish-1')), findsOneWidget);
      expect(find.byKey(const Key('dish-2')), findsOneWidget);
      expect(find.byKey(const Key('dish-3')), findsNothing);
      expect(
        _text(tester, const Key('dish-1-kcal')),
        '160 kcal · 1 serving (200 g)',
      );
      // The omelet's allergen pill shows.
      expect(find.text('Eggs'), findsOneWidget);
    });

    testWidgets('No meals in the app: "No meals yet." on the card and the '
        'page', (tester) async {
      await _open(tester, setUp: (r) => r.dishes.clear());
      expect(_text(tester, const Key('recommended-empty')), 'No meals yet.');
      await tapKey(tester, const Key('browse-recommendations'));
      expect(
        find.descendant(
          of: find.byKey(const Key('dishes-empty')),
          matching: find.text('No meals yet.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Card shows only 3 meals; "+" there logs one too', (
      tester,
    ) async {
      final (repo, _) = await _open(
        tester,
        setUp: (r) => r.dishes.addAll(const [
          Dish(
            id: 4,
            name: 'TEST Pork stew',
            altName: 'TEST Menudo',
            servingGrams: 100,
            per100: Nutrients(kcal: 200, proteinG: 10, carbsG: 8, fatG: 14),
          ),
          Dish(
            id: 5,
            name: 'TEST Noodles',
            altName: 'TEST Pancit',
            servingGrams: 100,
            per100: Nutrients(kcal: 150, proteinG: 5, carbsG: 25, fatG: 3),
          ),
        ]),
      );
      // 5 meals fit: the card shows 3 of them, today's mix.
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('recommended-dish-'),
      );
      expect(rows, findsNWidgets(3));
      final mix = NutritionRules.dailyMix(
        repo.dishes,
        _wed,
        FakeAuthRepository().userId,
      );
      for (final d in mix.take(3)) {
        expect(find.byKey(Key('recommended-dish-${d.id}')), findsOneWidget);
      }
      expect(
        _text(tester, const Key('recommended-more')),
        '2 more meals. Tap Browse Recommendations to see all.',
      );
      // The page shows all 5.
      await tapKey(tester, const Key('browse-recommendations'));
      for (final id in [1, 2, 3, 4, 5]) {
        await tester.scrollUntilVisible(
          find.byKey(Key('dish-$id')),
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('recommended-meals')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.byKey(Key('dish-$id')), findsOneWidget);
      }
      await tester.drag(
        find.byKey(const Key('recommended-meals')),
        const Offset(0, 3000),
      );
      await tester.pumpAndSettle();
      await tapBack(tester);

      // "+" on a card row opens Log Meal; saving goes back to the Meals tab.
      final first = mix.first.id;
      await tapKey(tester, Key('card-log-dish-$first'));
      expect(find.text('Log Meal'), findsOneWidget);
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.dishId, first);
      expect(find.byKey(const Key('meals-screen')), findsOneWidget);
    });

    testWidgets('My allergies: dishes with them are not shown', (tester) async {
      await _open(
        tester,
        allergies: {'eggs', 'peanuts'},
        setUp: (r) => r.userAllergies = {'eggs', 'peanuts'},
      );
      await tapKey(tester, const Key('browse-recommendations'));
      expect(find.byKey(const Key('dish-1')), findsOneWidget);
      expect(find.byKey(const Key('dish-2')), findsNothing); // eggs
      expect(find.byKey(const Key('dish-3')), findsNothing); // may: peanuts
    });

    testWidgets('Nothing fits: says so', (tester) async {
      await _open(
        tester,
        // 800 g chicken = 2,080 kcal: past the 2,046 target, 0 left.
        setUp: (r) => r.seed(TestFoods.chicken, _wed, grams: 800),
      );
      await tapKey(tester, const Key('browse-recommendations'));
      expect(
        find.text('No meal fits the calories you have left today.'),
        findsOneWidget,
      );
    });

    testWidgets('"+" opens Log Meal; servings, save, edit, delete', (
      tester,
    ) async {
      final (repo, _) = await _open(tester);
      await tapKey(tester, const Key('browse-recommendations'));
      await tapKey(tester, const Key('log-dish-1'));
      expect(find.text('Log Meal'), findsOneWidget);
      expect(_text(tester, const Key('log-food-name')), 'TEST Tinola');
      expect(_text(tester, const Key('per-serving')), '160 kcal / serving');
      expect(_amount(tester), '1');
      // Servings only: no list to open.
      expect(_text(tester, const Key('amount-unit-text')), 'Serving (200 g)');
      expect(_text(tester, const Key('preview-kcal')), '160 kcal');
      // 10:00 am: Breakfast is picked by the clock.
      expect(
        tester
            .widget<PillChoice>(find.byKey(const Key('meal-breakfast')))
            .selected,
        isTrue,
      );

      await tapKey(tester, const Key('amount-minus'));
      expect(_amount(tester), '0.5');
      // Cannot go below ½.
      final minus = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byKey(const Key('amount-minus')),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(minus.opacity, 0.35);
      await type(tester, 'amount', '1.5');
      expect(_text(tester, const Key('preview-kcal')), '240 kcal');

      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs, hasLength(1));
      final saved = repo.logs.first;
      expect(saved.isDish, isTrue);
      expect(saved.servings, 1.5);
      expect(saved.grams, 300); // 1.5 × 200 g
      expect(saved.meal, Meal.breakfast);
      // Back on the Meals tab (the list closes too), counted in the totals.
      expect(find.byKey(const Key('meals-screen')), findsOneWidget);
      expect(_logRow('TEST Tinola'), findsOneWidget);
      await _scrollTo(tester, const Key('consumed-kcal'), up: true);
      expect(_text(tester, const Key('consumed-kcal')), '240 / 2,046 kcal');

      // Edit: servings change; the database works out the grams.
      await _tapLogRow(tester, 'TEST Tinola');
      expect(find.text('Edit Food Log'), findsOneWidget);
      expect(_amount(tester), '1.5');
      await tapKey(tester, const Key('amount-plus'));
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.first.servings, 2);
      expect(repo.logs.first.grams, 400);
      await tester.drag(
        find.byKey(const Key('meals-screen')),
        const Offset(0, 1500),
      );
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('consumed-kcal')), '320 / 2,046 kcal');

      // Delete asks first.
      await _tapLogRow(tester, 'TEST Tinola');
      await tapKey(tester, const Key('delete-food-log'));
      expect(find.text('Delete this meal?'), findsOneWidget);
      expect(find.textContaining('TEST Tinola (2 servings)'), findsOneWidget);
      await tapText(tester, 'Delete');
      expect(repo.logs, isEmpty);
    });

    testWidgets('A dish deleted later: its log keeps its values', (
      tester,
    ) async {
      final (repo, _) = await _open(
        tester,
        setUp: (r) {
          r.seedDish(TestDishes.soup, _wed, minute: 8 * 60);
          r.dishes.clear();
        },
      );
      final l = repo.logs.first;
      repo.logs[0] = FoodLog(
        id: l.id,
        date: l.date,
        foodId: null,
        foodName: l.foodName,
        foodAltName: l.foodAltName,
        grams: l.grams,
        per100: l.per100,
        totals: l.totals,
        meal: l.meal,
        eatenMinute: l.eatenMinute,
        servings: l.servings,
        servingGrams: l.servingGrams,
      );
      await tester.drag(
        find.byKey(const Key('meals-screen')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      await _tapLogRow(tester, 'TEST Tinola');
      expect(find.byKey(const Key('food-removed-note')), findsOneWidget);
      expect(
        _text(tester, const Key('food-removed-note')),
        startsWith('No longer a recommended meal'),
      );
      expect(_text(tester, const Key('per-serving')), '160 kcal / serving');
    });
  });

  group('Food Log card', () {
    testWidgets('Shows only the 3 newest foods; the rest are in View Log', (
      tester,
    ) async {
      final ids = <int>[];
      await _open(
        tester,
        setUp: (r) {
          for (var i = 0; i < 5; i++) {
            ids.add(r.seed(TestFoods.banana, _wed, grams: 100.0 + i).id);
          }
        },
      );
      final card = find.byKey(const Key('food-log-card'));
      Finder row(int id) =>
          find.descendant(of: card, matching: find.byKey(Key('food-log-$id')));
      // Newest first: the last 3 logged.
      for (final id in ids.sublist(2)) {
        expect(row(id), findsOneWidget);
      }
      for (final id in ids.sublist(0, 2)) {
        expect(row(id), findsNothing);
      }
      expect(
        tester.getTopLeft(row(ids[4])).dy,
        lessThan(tester.getTopLeft(row(ids[2])).dy),
      );
      expect(
        _text(tester, const Key('food-log-more')),
        '2 more foods today. Tap View Log to see all.',
      );

      // View Log still lists all 5 (the button is below the cards).
      await tester.scrollUntilVisible(
        find.byKey(const Key('open-view-log')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('meals-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapKey(tester, const Key('open-view-log'));
      for (final id in ids) {
        expect(find.byKey(Key('food-log-$id')), findsOneWidget);
      }
    });

    testWidgets('3 foods or fewer: no "more" line', (tester) async {
      await _open(
        tester,
        setUp: (r) {
          for (var i = 0; i < 3; i++) {
            r.seed(TestFoods.banana, _wed, grams: 100);
          }
        },
      );
      expect(find.byKey(const Key('food-log-more')), findsNothing);
    });
  });

  group('Allergen pills', () {
    Future<FakeNutritionRepository> openWithCustard(
      WidgetTester tester, {
      Set<String> allergies = const {},
      void Function(FakeNutritionRepository r)? setUp,
    }) async {
      final (repo, _) = await _open(
        tester,
        allergies: allergies,
        setUp: (r) {
          r.foods.add(TestFoods.custard);
          setUp?.call(r);
        },
      );
      return repo;
    }

    Finder inside(Key parent, Key child) =>
        find.descendant(of: find.byKey(parent), matching: find.byKey(child));

    testWidgets('Search: "Contains" and "May contain" lines, yellow pills', (
      tester,
    ) async {
      await openWithCustard(tester);
      await tapKey(tester, const Key('add-food'));
      await _search(tester, 'custard');
      const row = Key('food-4');
      expect(inside(row, const Key('allergens-contains')), findsOneWidget);
      expect(inside(row, const Key('allergen-eggs')), findsOneWidget);
      expect(inside(row, const Key('allergen-dairy')), findsOneWidget);
      expect(inside(row, const Key('allergens-may-contain')), findsOneWidget);
      expect(inside(row, const Key('allergen-soy_gluten')), findsOneWidget);
      expect(find.text('Contains'), findsOneWidget);
      expect(find.text('May contain'), findsOneWidget);
      expect(find.text('Soy / Gluten'), findsOneWidget);

      // Yellow outline and yellow text; nothing red without an allergy.
      final box = tester.widget<Container>(
        find.byKey(const Key('allergen-eggs')),
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      expect(border.top.color, AppColors.allergen);
      expect(
        tester.widget<Text>(find.text('Eggs')).style!.color,
        AppColors.allergen,
      );
      expect(find.textContaining('⚠'), findsNothing);
    });

    testWidgets('A food with no tags shows no pills (not "safe")', (
      tester,
    ) async {
      await openWithCustard(tester);
      await tapKey(tester, const Key('add-food'));
      await _search(tester, 'banana');
      expect(find.text('TEST Banana, ripe'), findsOneWidget);
      expect(find.text('Contains'), findsNothing);
      expect(find.text('May contain'), findsNothing);
      expect(find.textContaining('safe'), findsNothing);
    });

    testWidgets('My own allergy: red pill with ⚠, the others stay yellow', (
      tester,
    ) async {
      await openWithCustard(tester, allergies: {'eggs'});
      await tapKey(tester, const Key('add-food'));
      await _search(tester, 'custard');
      expect(find.byKey(const Key('allergen-eggs-mine')), findsOneWidget);
      expect(find.byKey(const Key('allergen-eggs')), findsNothing);
      final mine = tester.widget<Text>(find.text('⚠ Eggs'));
      expect(mine.style!.color, AppColors.error);
      expect(
        tester.widget<Text>(find.text('Dairy')).style!.color,
        AppColors.allergen,
      );

      // The log screen shows the same pills.
      await tapText(tester, 'TEST Custard, baked');
      expect(find.byKey(const Key('log-allergens')), findsOneWidget);
      expect(find.text('⚠ Eggs'), findsOneWidget);
      expect(find.text('Dairy'), findsOneWidget);
    });

    testWidgets('Editing a log looks up the food\'s pills', (tester) async {
      late FoodLog log;
      final repo = await openWithCustard(
        tester,
        allergies: {'dairy'},
        setUp: (r) => log = r.seed(TestFoods.custard, _wed, grams: 100),
      );
      await tapKey(tester, Key('food-log-${log.id}'));
      expect(find.text('Edit Food Log'), findsOneWidget);
      expect(repo.calls, contains('allergens'));
      expect(find.text('⚠ Dairy'), findsOneWidget);
      expect(find.text('Eggs'), findsOneWidget);
    });

    testWidgets('Pills that cannot load: the edit screen still works', (
      tester,
    ) async {
      late FoodLog log;
      final repo = await openWithCustard(
        tester,
        setUp: (r) => log = r.seed(TestFoods.custard, _wed, grams: 100),
      );
      repo.offline = true;
      await tapKey(tester, Key('food-log-${log.id}'));
      expect(find.text('Edit Food Log'), findsOneWidget);
      expect(find.byKey(const Key('log-allergens')), findsNothing);
      repo.offline = false;
      await type(tester, 'amount', '120');
      await tapKey(tester, const Key('save-food-log'));
      expect(repo.logs.single.grams, 120);
    });
  });

  group('Chart card and View Log', () {
    void week(FakeNutritionRepository r) {
      r.seed(TestFoods.chicken, _sun, grams: 100); // 260
      r.seed(TestFoods.chicken, _tue, grams: 200); // 520
      r.seed(TestFoods.banana, _wed, grams: 100); // 90
      r.targets[_wed] = const DailyTarget(
        calories: 2046,
        proteinG: 112,
        fatG: 57,
        carbsG: 272,
        goal: 'fat_loss',
      );
    }

    testWidgets('Week (default) and Month; no Day; no future', (tester) async {
      await _open(tester, setUp: week);
      await _scrollTo(tester, const Key('chart-card'));
      expect(find.byKey(const Key('chart-view-week')), findsOneWidget);
      expect(
        _text(tester, const Key('chart-label')),
        'This week · Dec 13 – 19',
      );
      // (260 + 520 + 90) / 3 logged days = 290.
      expect(_text(tester, const Key('chart-average')), 'Avg 290 kcal');
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chart-next')))
            .onPressed,
        isNull,
      );

      // Week and Month only: no Day on the chart card (Allen, 2026-12-20).
      expect(find.byKey(const Key('chart-day')), findsNothing);

      await tapKey(tester, const Key('chart-month'));
      expect(_text(tester, const Key('chart-label')), 'December 2026');
      expect(find.byKey(const Key('chart-view-month')), findsOneWidget);
      expect(_text(tester, const Key('chart-average')), 'Avg 290 kcal');
      // Sign-up day was Dec 1: no earlier month.
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chart-back')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('View Log: day list with total, week days, open a day', (
      tester,
    ) async {
      await _open(tester, setUp: week);
      // The button is below the cards: scroll the Meals list to it.
      await tester.scrollUntilVisible(
        find.byKey(const Key('open-view-log')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('meals-screen')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapKey(tester, const Key('open-view-log'));
      expect(find.byKey(const Key('log-view-day')), findsOneWidget);
      expect(_text(tester, const Key('log-day-total')), '90 kcal');
      await tapKey(tester, const Key('log-back'));
      expect(_text(tester, const Key('log-day-total')), '520 kcal');
      await tapKey(tester, const Key('log-back'));
      expect(find.byKey(const Key('log-day-empty')), findsOneWidget);
      // An empty day: only a gray line, no card (Allen, 2026-12-20).
      expect(
        _text(tester, const Key('log-day-empty')),
        'No food logged in this day.',
      );
      expect(find.byType(InfoCard), findsNothing);

      await tapKey(tester, const Key('log-week'));
      expect(
        _text(tester, const Key('log-period-summary')),
        'Total 870 kcal · Avg 290 kcal over 3 logged days',
      );
      // Sun 13 … Wed 16 listed (nothing after today).
      expect(find.byKey(const Key('log-date-13')), findsOneWidget);
      expect(find.byKey(const Key('log-date-16')), findsOneWidget);
      expect(find.byKey(const Key('log-date-17')), findsNothing);
      await tapKey(tester, const Key('log-date-13'));
      expect(_text(tester, const Key('log-label')), 'Sun, Dec 13');
      expect(_text(tester, const Key('log-day-total')), '260 kcal');

      await tapKey(tester, const Key('log-month'));
      expect(find.byKey(const Key('log-date-14')), findsNothing); // empty day
      expect(find.byKey(const Key('log-date-15')), findsOneWidget);

      // An empty week (Nov 29 to Dec 5, after sign-up on Dec 1): only a
      // gray line, no day cards (Allen, 2026-12-20).
      await tapKey(tester, const Key('log-week'));
      for (var i = 0; i < 2; i++) {
        await tapKey(tester, const Key('log-back'));
      }
      expect(
        _text(tester, const Key('log-period-summary')),
        'No food logged this week.',
      );
      expect(find.byType(InfoCard), findsNothing);
    });

    testWidgets('Home: Weekly Calories card shows this week', (tester) async {
      await _open(tester, setUp: week, meals: false);
      expect(find.byKey(const Key('weekly-calories')), findsOneWidget);
      expect(_text(tester, const Key('weekly-average')), 'Avg 290 kcal');
      // "+ Log food" on Home opens the search.
      await tapKey(tester, const Key('home-log-food'));
      expect(find.byKey(const Key('food-search')), findsOneWidget);
    });
  });
}
