import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/core/features.dart';
import 'package:fitassist/admin/dishes/admin_dishes_repository.dart';
import 'package:fitassist/admin/dishes/supabase_admin_dishes_repository.dart';
import 'package:fitassist/admin/shell/admin_calls.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

import 'admin_test_helpers.dart';
import 'fake_admin_dishes.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// Types, then waits until searches and numbers have come.
Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pumpAndSettle();
}

String shown(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// Logged in, on the Dishes page.
Future<Browser> onDishes(WidgetTester tester, {Size? size}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-dishes');
  return b;
}

/// Logged in, on the page of food [id].
Future<Browser> onFood(WidgetTester tester, int id, {Size? size}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-foods');
  await tapKey(tester, 'food-$id');
  return b;
}

/// Searches "rice", clicks it and types its grams in line [index].
Future<void> addRice(WidgetTester tester, int index, String grams) async {
  await type(tester, 'ingredient-search', 'rice');
  await tapKey(tester, 'pick-1');
  await type(tester, 'grams-$index', grams);
}

void main() {
  // Dishes are switched off for users of the app; the pages are still checked.
  setUp(() => Features.dishes = true);
  tearDown(() => Features.dishes = false);

  group('Dishes list', () {
    testWidgets('Values for one serving, allergens and who added each', (
      tester,
    ) async {
      await onDishes(tester);
      expect(find.text('3 dishes • values for one serving'), findsOneWidget);
      expect(find.text('Arroz caldo'), findsOneWidget);
      expect(find.text('170 g'), findsOneWidget);
      expect(find.text('194.8'), findsOneWidget);
      expect(find.text('Dairy\nMay: Peanuts'), findsOneWidget);
      expect(find.text('Added by admin'), findsOneWidget);
      expect(find.text('Added by Ana Cruz'), findsOneWidget);
      expect(find.text('Added by a deleted admin'), findsOneWidget);
    });

    testWidgets('Search, the allergen filter, Clear, kept after a dish', (
      tester,
    ) async {
      final b = await onDishes(tester);
      await type(tester, 'dish-search', 'arroz');
      expect(find.text('1 dish • values for one serving'), findsOneWidget);
      await tapKey(tester, 'dish-1');
      await press(tester, '←  Back');
      expect(find.text('arroz'), findsOneWidget);
      expect(find.text('1 dish • values for one serving'), findsOneWidget);
      await tapKey(tester, 'clear-filters');

      await tapKey(tester, 'filter-allergen');
      await tester.tap(find.text('No allergens').last);
      await tester.pumpAndSettle();
      expect(b.dishes.lastQuery!.allergen, 'none');
      expect(find.text('2 dishes • values for one serving'), findsOneWidget);
      await tapKey(tester, 'filter-allergen');
      await tester.tap(find.text('Peanuts').last);
      await tester.pumpAndSettle();
      expect(find.text('TEST steak'), findsOneWidget);
      await type(tester, 'dish-search', 'arroz');
      expect(
        find.text('No dishes match your search or filter.'),
        findsOneWidget,
      );
    });

    testWidgets('Pages; a problem shows Try Again; a lost admin leaves', (
      tester,
    ) async {
      final b = await onDishes(tester);
      for (var i = 0; i < 12; i++) {
        await b.dishes.add(
          DishInput(name: 'TEST $i', lines: b.dishes.details_.first.lines),
        );
      }
      b.dishes.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'page-size-10');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      b.dishes.failure = null;
      await press(tester, 'Try Again');
      expect(find.text('1–10 of 15'), findsOneWidget);
      await tapKey(tester, 'next-page');
      expect(find.text('11–15 of 15'), findsOneWidget);
      b.dishes.failure = const AdminAccessLost('Not an admin any more.');
      await tapKey(tester, 'previous-page');
      expect(b.auth.isSignedIn, isFalse);
    });
  });

  group("Dish's page", () {
    testWidgets('Add: numbers while typing, the same food twice, order kept', (
      tester,
    ) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'add-dish');
      await type(tester, 'dish-name', ' TEST new dish ');
      await addRice(tester, 0, '100');
      expect(shown(tester, 'serving-calories'), '129 kcal');
      expect(shown(tester, 'serving-allergens'), 'None known');
      // The search box is empty again, ready for the next one.
      expect(find.byKey(const Key('pick-1')), findsNothing);

      await type(tester, 'ingredient-search', 'omelet');
      await tapKey(tester, 'pick-2');
      expect(
        find.text('1 ingredient without grams is not counted yet.'),
        findsOneWidget,
      );
      expect(shown(tester, 'serving-total'), '100 g');
      await type(tester, 'grams-1', '50');
      expect(find.byKey(const Key('serving-allergens')), findsNothing);
      expect(shown(tester, 'serving-calories'), '204 kcal');
      await addRice(tester, 2, '20.5');
      expect(shown(tester, 'serving-total'), '170.5 g');

      await tapKey(tester, 'save-dish');
      final s = b.dishes.saved!;
      expect(s.name, 'TEST new dish');
      expect(s.altName, isNull);
      expect([for (final l in s.lines) l.ingredient.foodId], [1, 2, 1]);
      expect([for (final l in s.lines) l.grams], [100, 50, 20.5]);
      expect(find.text('TEST new dish was added.'), findsOneWidget);
      expect(find.byKey(const Key('dish-search')), findsOneWidget);
    });

    testWidgets('Add to Dishes on a food: 100 g filled in, then recommended', (
      tester,
    ) async {
      final b = await onFood(tester, 2);
      await tapKey(tester, 'add-to-dishes');
      expect(find.text('Anchovy fry omelet'), findsNWidgets(2));
      expect(shown(tester, 'serving-total'), '100 g');
      expect(shown(tester, 'serving-calories'), '150 kcal');
      expect(find.textContaining('not a real serving size'), findsOneWidget);
      // Nothing typed: Back goes to the food without asking.
      await press(tester, '←  Back');
      expect(find.byKey(const Key('delete-food')), findsOneWidget);

      await tapKey(tester, 'add-to-dishes');
      await type(tester, 'grams-0', '40');
      expect(shown(tester, 'serving-calories'), '60 kcal');
      expect(find.textContaining('not a real serving size'), findsNothing);
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      await tapKey(tester, 'save-dish');
      final s = b.dishes.saved!;
      expect(s.name, 'Anchovy fry omelet');
      expect(s.altName, 'Dulong omelet');
      expect(s.lines.single.ingredient.foodId, 2);
      expect(s.lines.single.grams, 40);
      // On the list of dishes.
      expect(find.byKey(const Key('dish-search')), findsOneWidget);
      expect(find.text('Anchovy fry omelet was added.'), findsOneWidget);
    });

    testWidgets('Add to Dishes: saved as it is; unsaved food changes ask', (
      tester,
    ) async {
      final b = await onFood(tester, 1);
      await type(tester, 'food-name', 'Rice changed');
      await tapKey(tester, 'add-to-dishes');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Discard');
      await tapKey(tester, 'save-dish');
      expect(b.dishes.saved!.name, 'Rice, well-milled, boiled');
      // Its usual portion.
      expect(b.dishes.saved!.lines.single.grams, 160);
      expect(b.foods.saved, isNull);
    });

    testWidgets('Add to Dishes: a problem loading the food; a deleted food', (
      tester,
    ) async {
      final b = await onFood(tester, 3);
      b.foods.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'add-to-dishes');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      b.foods.failure = null;
      final gone = b.foods.details_.removeLast();
      await press(tester, 'Try Again');
      expect(find.text('This food no longer exists.'), findsOneWidget);
      b.foods.details_.add(gone);
      await press(tester, 'Try Again');
      expect(shown(tester, 'serving-calories'), '100 kcal');
    });

    testWidgets('Add Food has no Add to Dishes button; small window fits', (
      tester,
    ) async {
      await onFood(tester, 1, size: const Size(390, 800));
      expect(find.byKey(const Key('add-to-dishes')), findsOneWidget);
      await press(tester, '←  Back');
      await tapKey(tester, 'add-food');
      expect(find.byKey(const Key('add-to-dishes')), findsNothing);
    });

    testWidgets('Picking a food fills in its usual portion', (tester) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'add-dish');
      await type(tester, 'dish-name', 'TEST plate');
      await type(tester, 'ingredient-search', 'rice');
      await tapKey(tester, 'pick-1');
      expect(shown(tester, 'serving-total'), '160 g');
      expect(shown(tester, 'serving-calories'), '206.4 kcal');
      // A food without one starts empty.
      await type(tester, 'ingredient-search', 'omelet');
      await tapKey(tester, 'pick-2');
      expect(
        find.text('1 ingredient without grams is not counted yet.'),
        findsOneWidget,
      );
      await type(tester, 'grams-1', '50');
      await tapKey(tester, 'save-dish');
      expect([for (final l in b.dishes.saved!.lines) l.grams], [160, 50]);
    });

    testWidgets('After picking a food the cursor is in its grams box', (
      tester,
    ) async {
      await onDishes(tester);
      await tapKey(tester, 'add-dish');
      await type(tester, 'ingredient-search', 'rice');
      await tapKey(tester, 'pick-1');
      final box = tester.widget<TextField>(find.byKey(const Key('grams-0')));
      expect(box.focusNode!.hasFocus, isTrue);
    });

    testWidgets('Saving needs a name, an ingredient and its grams', (
      tester,
    ) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'add-dish');
      await tapKey(tester, 'save-dish');
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Add at least one ingredient.'), findsOneWidget);
      await type(tester, 'dish-name', 'TEST');
      await addRice(tester, 0, '');
      await tapKey(tester, 'save-dish');
      expect(find.text('Enter a number'), findsOneWidget);
      await type(tester, 'grams-0', '0');
      expect(find.text('Must be above 0'), findsOneWidget);
      await type(tester, 'grams-0', '5001');
      expect(find.text('At most 5000'), findsOneWidget);
      await tapKey(tester, 'save-dish');
      expect(b.dishes.actions, 0);
    });

    testWidgets('A lot for one serving: a warning, still saved', (
      tester,
    ) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'add-dish');
      await type(tester, 'dish-name', 'TEST');
      await addRice(tester, 0, '1000');
      expect(find.textContaining('a lot for one serving'), findsNothing);
      await type(tester, 'grams-0', '1001');
      expect(find.textContaining('a lot for one serving'), findsOneWidget);
      await tapKey(tester, 'save-dish');
      expect(b.dishes.actions, 1);
    });

    testWidgets('My own ingredient: checked, for this dish, can be edited', (
      tester,
    ) async {
      final b = await onDishes(tester);
      final foods = b.foods.details_.length;
      await tapKey(tester, 'add-dish');
      await type(tester, 'dish-name', 'TEST');
      await type(tester, 'ingredient-search', 'tapa');
      expect(find.text('No food found for "tapa".'), findsOneWidget);
      await tapKey(tester, 'own-ingredient');
      // The name is what was searched.
      expect(find.widgetWithText(TextField, 'tapa'), findsWidgets);
      await tapKey(tester, 'own-done');
      expect(find.text('Enter a number'), findsNWidgets(4));

      await type(tester, 'own-kcal', '80');
      await type(tester, 'own-protein', '50');
      await type(tester, 'own-carbs', '40');
      await type(tester, 'own-fat', '20');
      await tapKey(tester, 'own-done');
      expect(find.textContaining('add up to 110 g'), findsOneWidget);
      await type(tester, 'own-protein', '2');
      await type(tester, 'own-carbs', '9');
      expect(find.textContaining('Check for a typing mistake'), findsOneWidget);
      await type(tester, 'own-fat', '4');
      expect(find.textContaining('Check for a typing mistake'), findsNothing);
      await tapKey(tester, 'tag-dairy-contains');
      await tapKey(tester, 'own-done');
      expect(find.text('80 kcal / 100 g • Typed in'), findsOneWidget);
      await type(tester, 'grams-0', '50');
      expect(shown(tester, 'serving-calories'), '40 kcal');

      await tapKey(tester, 'edit-line-0');
      await type(tester, 'own-kcal', '100');
      await tapKey(tester, 'own-done');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(shown(tester, 'serving-calories'), '50 kcal');
      expect(shown(tester, 'serving-total'), '50 g');

      await tapKey(tester, 'save-dish');
      final i = b.dishes.saved!.lines.single.ingredient;
      expect(i.isOwn, isTrue);
      expect(i.name, 'tapa');
      expect(i.kcal, 100);
      expect(i.fiber, isNull);
      expect(i.allergens.contains, ['dairy']);
      expect(b.foods.details_, hasLength(foods));
      expect(b.foods.actions, 0);
    });

    testWidgets('Cancel in the ingredient window changes nothing', (
      tester,
    ) async {
      await onDishes(tester);
      await tapKey(tester, 'dish-2');
      await tapKey(tester, 'edit-line-1');
      await type(tester, 'own-kcal', '5');
      await press(tester, 'Cancel');
      expect(find.text('80 kcal / 100 g • Typed in'), findsOneWidget);
      // Only typed-in ingredients can be edited here.
      expect(find.byKey(const Key('edit-line-0')), findsNothing);
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsNothing);
    });

    testWidgets('Edit: opens as saved, remove a line, save', (tester) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'dish-2');
      expect(shown(tester, 'serving-calories'), '194.8 kcal');
      expect(b.dishes.previews, 0);
      // Nothing changed yet: the button is off.
      await tapKey(tester, 'save-dish');
      expect(b.dishes.actions, 0);
      await tapKey(tester, 'remove-line-0');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(shown(tester, 'serving-total'), '70 g');
      await type(tester, 'dish-alt-name', 'TESTing ulam');
      await tapKey(tester, 'save-dish');
      final s = b.dishes.saved!;
      expect(s.altName, 'TESTing ulam');
      expect(s.lines, hasLength(2));
      expect(s.lines.first.ingredient.sodium, 0);
      expect(s.lines.first.ingredient.allergens.mayContain, ['peanuts']);
      expect(find.text('TEST steak was saved.'), findsOneWidget);
    });

    testWidgets('Numbers that did not come: Try Again; typing is kept', (
      tester,
    ) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'dish-2');
      b.dishes.failure = const AuthFailure(AuthMessages.noInternet);
      await type(tester, 'grams-0', '90');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      expect(find.byKey(const Key('serving-total')), findsNothing);
      b.dishes.failure = null;
      await press(tester, 'Try Again');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(shown(tester, 'serving-total'), '160 g');

      b.dishes.failure = const AuthFailure('Someone else changed this dish.');
      await tapKey(tester, 'save-dish');
      expect(find.text('Someone else changed this dish.'), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
    });

    testWidgets('Leaving with changes asks first; not when taken back', (
      tester,
    ) async {
      await onDishes(tester);
      await tapKey(tester, 'dish-2');
      await type(tester, 'grams-0', '90');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'menu-foods');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      await type(tester, 'grams-0', '100');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byKey(const Key('dish-search')), findsOneWidget);
    });

    testWidgets('A dish that is gone says so', (tester) async {
      final b = await onDishes(tester);
      b.dishes.details_.removeWhere((d) => d.dish.id == 3);
      await tapKey(tester, 'dish-3');
      expect(find.text('This dish no longer exists.'), findsOneWidget);
    });

    testWidgets('Delete says what happens; Cancel deletes nothing', (
      tester,
    ) async {
      final b = await onDishes(tester);
      await tapKey(tester, 'dish-1');
      await tapKey(tester, 'delete-dish');
      expect(find.textContaining('already logged stays'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(b.dishes.actions, 0);
      await tapKey(tester, 'delete-dish');
      await tapKey(tester, 'confirm-delete-dish');
      expect(find.text('Rice gruel was deleted.'), findsOneWidget);
      expect(find.text('2 dishes • values for one serving'), findsOneWidget);
    });

    testWidgets('Small window: cards, form and windows still fit', (
      tester,
    ) async {
      await onDishes(tester, size: const Size(360, 640));
      expect(find.textContaining('170 g • 194.8 kcal'), findsOneWidget);
      await tapKey(tester, 'dish-2');
      await type(tester, 'grams-1', '5001');
      await type(tester, 'ingredient-search', 'rice');
      await tapKey(tester, 'edit-line-1');
      await press(tester, 'Cancel');
      await tapKey(tester, 'delete-dish');
      await press(tester, 'Cancel');
      expect(tester.takeException(), isNull);
    });
  });

  /// The real server calls against a pretend server.
  group('Server calls', () {
    late List<(String, Map<String, dynamic>)> sent;

    SupabaseAdminDishesRepository repo(
      int status,
      Object? Function(String name) body,
    ) {
      sent = [];
      final client = SupabaseClient(
        'http://localhost',
        'public-key',
        httpClient: MockClient((r) async {
          final name = r.url.path.split('/').last;
          sent.add((name, jsonDecode(r.body) as Map<String, dynamic>));
          return http.Response(
            jsonEncode(body(name)),
            status,
            headers: {'content-type': 'application/json'},
            request: r,
          );
        }),
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
      );
      addTearDown(client.dispose);
      return SupabaseAdminDishesRepository(client);
    }

    const values = {
      'energy_kcal': 80,
      'protein_g': 2,
      'fat_g': 4.5,
      'carbs_g': 9,
      'contains_allergens': ['dairy'],
      'may_contain_allergens': <String>[],
    };

    test('List and page read the answers', () async {
      final r = repo(
        200,
        (name) => name == 'admin_dish_lines'
            ? [
                {
                  ...values,
                  'food_id': null,
                  'name': 'Sauce',
                  'alt_name': null,
                  'grams': 50,
                  'fiber_g': null,
                  'sugars_g': null,
                  'sodium_mg': 0,
                },
              ]
            : [
                {
                  ...values,
                  'id': 9,
                  'name': 'Steak',
                  'alt_name': null,
                  'serving_grams': 50,
                  'added_by_name': 'admin',
                  'updated_at': 'V',
                  'total': 31,
                },
              ],
      );
      final page = await r.list(
        const DishesQuery(search: 'st', allergen: 'dairy', page: 2),
      );
      expect(page.total, 31);
      expect(sent.single.$2['p_offset'], 20);
      expect(sent.single.$2['p_allergen'], 'dairy');
      final d = (await r.details(9))!;
      expect(d.dish.serving!.fat, 4.5);
      expect(d.lines.single.ingredient.isOwn, isTrue);
      expect(d.lines.single.ingredient.fiber, isNull);
      expect(d.lines.single.ingredient.sodium, 0);
    });

    test('A listed food sends its id only; a typed-in one all of it', () async {
      final r = repo(200, (_) => 5);
      const old = AdminDish(id: 5, name: 'x', version: 'V');
      await r.save(
        old,
        const DishInput(
          name: 'x',
          lines: [
            DishLine(FakeAdminDishes.rice, 100),
            DishLine(FakeAdminDishes.sauce, 50),
          ],
        ),
      );
      final (name, p) = sent.single;
      expect(name, 'admin_save_dish');
      expect(p['p_id'], 5);
      expect(p['p_updated_at'], 'V');
      final lines = p['p_lines'] as List;
      expect(lines.first, {'grams': 100, 'food_id': 1});
      expect((lines.last as Map).containsKey('food_id'), isFalse);
      expect((lines.last as Map)['own_name'], 'TEST sauce');
      expect((lines.last as Map)['own_fiber_g'], isNull);
      expect((lines.last as Map)['own_sodium_mg'], 0);
      expect((lines.last as Map)['own_contains'], ['dairy']);
    });

    test('Refusals in plain words', () async {
      Future<String> refusal(String code, String? hint) async {
        final r = repo(
          400,
          (_) => {'code': code, 'hint': hint, 'message': 'x'},
        );
        try {
          await r.add(const DishInput(name: 'x', lines: []));
        } on AuthFailure catch (e) {
          return e.message;
        }
        return 'no refusal';
      }

      expect(await refusal('P0001', 'changed'), contains('Someone else'));
      expect(await refusal('P0002', 'gone'), 'This dish no longer exists.');
      expect(await refusal('P0001', 'ingredients'), contains('1 to 50'));
      expect(await refusal('23503', null), contains('deleted from the food'));
      expect(await refusal('23505', null), contains('English name'));
      expect(await refusal('42501', null), contains('not an admin'));
      expect(await refusal('XX000', null), AuthMessages.somethingWrong);
    });
  });
}
