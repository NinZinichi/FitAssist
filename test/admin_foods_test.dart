import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/admin/foods/admin_foods_repository.dart';
import 'package:fitassist/admin/foods/food_rules.dart';
import 'package:fitassist/admin/foods/supabase_admin_foods_repository.dart';
import 'package:fitassist/admin/shell/admin_calls.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';
import 'package:fitassist/features/nutrition/domain/nutrition_models.dart'
    show FoodAllergens;

import 'admin_test_helpers.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pumpAndSettle();
}

/// Logged in, on the Foods page.
Future<Browser> onFoods(WidgetTester tester, {Size? size}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-foods');
  return b;
}

const small = Size(360, 640);

void main() {
  group('Foods list', () {
    testWidgets('Names, values, allergens and where each comes from', (
      tester,
    ) async {
      await onFoods(tester);
      expect(find.text('3 foods • values per 100 g'), findsOneWidget);
      expect(find.text('Rice, well-milled, boiled'), findsOneWidget);
      expect(find.text('Bigas, maputi, sinaing'), findsOneWidget);
      expect(find.text('Cereals and Products'), findsOneWidget);
      expect(find.text('29.7 g'), findsOneWidget);
      expect(find.text('A020'), findsOneWidget);
      expect(find.text('R097, edited'), findsOneWidget);
      expect(find.text('Added by Ana Cruz'), findsOneWidget);
      expect(find.text('Seafood / Fish, Eggs\nMay: Dairy'), findsOneWidget);

      await tapKey(tester, 'food-3');
      expect(find.text('Added by Ana Cruz'), findsOneWidget);
    });

    testWidgets('Search, filters, Clear, and they stay after a food', (
      tester,
    ) async {
      final b = await onFoods(tester);
      await tester.enterText(find.byKey(const Key('food-search')), 'a020');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('1 food • values per 100 g'), findsOneWidget);
      await tapKey(tester, 'food-1');
      await press(tester, '←  Back');
      expect(find.text('a020'), findsOneWidget);
      expect(find.text('1 food • values per 100 g'), findsOneWidget);
      await tapKey(tester, 'clear-filters');
      expect(find.text('3 foods • values per 100 g'), findsOneWidget);

      await tapKey(tester, 'filter-allergen');
      await tester.tap(find.text('No allergen tags').last);
      await tester.pumpAndSettle();
      expect(b.foods.lastQuery!.allergen, 'none');
      expect(find.text('2 foods • values per 100 g'), findsOneWidget);
      await tapKey(tester, 'filter-source');
      await tester.tap(find.text('FNRI, edited').last);
      await tester.pumpAndSettle();
      expect(b.foods.lastQuery!.source, 'edited');
      expect(
        find.text('No foods match your search or filters.'),
        findsOneWidget,
      );
      await tapKey(tester, 'clear-filters');
      await tapKey(tester, 'filter-group');
      await tester.ensureVisible(find.text('Cereals and Products').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cereals and Products').last);
      await tester.pumpAndSettle();
      expect(b.foods.lastQuery!.group, 'A');
      expect(find.text('Rice, well-milled, boiled'), findsOneWidget);
      expect(find.text('Anchovy fry omelet'), findsNothing);
    });

    testWidgets('Pages of 10, 25 and 50', (tester) async {
      final b = await onFoods(tester);
      for (var i = 0; i < 20; i++) {
        b.foods.details_.add(
          FoodDetails(
            AdminFood(
              id: 1000 + i,
              version: 'v1',
              values: FoodInput(
                name: 'TEST extra $i',
                group: 'T',
                kcal: 1,
                protein: 0,
                carbs: 0,
                fat: 0,
              ),
            ),
          ),
        );
      }
      await tapKey(tester, 'page-size-10');
      expect(find.text('1–10 of 23'), findsOneWidget);
      await tapKey(tester, 'next-page');
      expect(find.text('11–20 of 23'), findsOneWidget);
      await tapKey(tester, 'page-size-25');
      expect(find.text('1–23 of 23'), findsOneWidget);
    });

    testWidgets('A problem shows Try Again; a lost admin is signed out', (
      tester,
    ) async {
      final b = await onFoods(tester);
      b.foods.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'page-size-25');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      b.foods.failure = null;
      await press(tester, 'Try Again');
      expect(find.text('3 foods • values per 100 g'), findsOneWidget);
      b.foods.failure = const AdminAccessLost('Not an admin any more.');
      await tapKey(tester, 'page-size-10');
      expect(b.auth.isSignedIn, isFalse);
    });

    testWidgets('Small window: cards, form and windows still fit', (
      tester,
    ) async {
      await onFoods(tester, size: small);
      expect(
        find.text('129 kcal • Protein 2.1 g • Carbs 29.7 g • Fat 0.2 g'),
        findsOneWidget,
      );
      await tapKey(tester, 'food-2');
      await tapKey(tester, 'tag-peanuts-contains');
      await tapKey(tester, 'delete-food');
      expect(find.text("This food can't be deleted yet"), findsOneWidget);
      await press(tester, 'OK');
      expect(tester.takeException(), isNull);
    });
  });

  group("Food's page", () {
    testWidgets('Shows every FNRI column; missing values stay empty', (
      tester,
    ) async {
      await onFoods(tester);
      await tapKey(tester, 'food-2');
      expect(find.text('FNRI R097, edited'), findsOneWidget);
      String box(String key) =>
          tester.widget<TextField>(find.byKey(Key(key))).controller!.text;
      expect(box('food-kcal'), '150');
      expect(box('food-fiber'), '');
      expect(box('food-sodium'), '');
      expect(box('food-edible'), '');
      expect(find.text('Dulong omelet'), findsWidgets);
    });

    testWidgets('Edit a value and the tags, then save', (tester) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-2');
      // Nothing changed yet: the button is off.
      await tapKey(tester, 'save-food');
      expect(b.foods.actions, 0);

      await type(tester, 'food-kcal', '155.5');
      await type(tester, 'food-sodium', '0');
      await tapKey(tester, 'tag-eggs-off');
      await tapKey(tester, 'tag-dairy-contains');
      await tapKey(tester, 'tag-peanuts-mayContain');
      await tapKey(tester, 'save-food');
      final s = b.foods.saved!;
      expect(s.kcal, 155.5);
      expect(s.sodium, 0);
      expect(s.fiber, isNull);
      expect(s.allergens.contains, ['seafood', 'dairy']);
      expect(s.allergens.mayContain, ['peanuts']);
      expect(find.text('Anchovy fry omelet was saved.'), findsOneWidget);
      expect(find.byKey(const Key('food-search')), findsOneWidget);
    });

    testWidgets('Add Food checks the boxes first', (tester) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'add-food');
      await tapKey(tester, 'save-food');
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Pick a food group'), findsOneWidget);
      expect(find.text('Enter a number'), findsNWidgets(4));
      expect(b.foods.actions, 0);

      await type(tester, 'food-name', ' TEST new food ');
      await tapKey(tester, 'food-group');
      await tester.tap(find.text('Cereals and Products').last);
      await tester.pumpAndSettle();
      await type(tester, 'food-kcal', '901');
      expect(find.text('At most 900'), findsOneWidget);
      await type(tester, 'food-kcal', '400');
      await type(tester, 'food-protein', '50');
      await type(tester, 'food-carbs', '40');
      await type(tester, 'food-fat', '20');
      await tapKey(tester, 'save-food');
      expect(find.textContaining('add up to 110 g'), findsOneWidget);
      expect(b.foods.actions, 0);

      // Fits, but the calories do not match: a warning, still saved.
      await type(tester, 'food-fat', '10');
      expect(find.textContaining('give about 450 kcal'), findsNothing);
      await type(tester, 'food-kcal', '45');
      expect(find.textContaining('give about 450 kcal'), findsOneWidget);
      await tapKey(tester, 'save-food');
      expect(b.foods.saved!.name, 'TEST new food');
      expect(b.foods.saved!.group, 'A');
      expect(b.foods.saved!.altName, isNull);
      expect(find.text('TEST new food was added.'), findsOneWidget);
    });

    testWidgets("A refusal keeps the form and what was typed", (tester) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-kcal', '110');
      b.foods.failure = const AuthFailure('Someone else changed this food.');
      await tapKey(tester, 'save-food');
      expect(find.text('Someone else changed this food.'), findsOneWidget);
      expect(find.text('110'), findsOneWidget);
    });

    testWidgets('Rice: the grams in 1 cup can change, but not be empty', (
      tester,
    ) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-1');
      expect(find.text('160 g = 206 kcal'), findsOneWidget);
      expect(find.byKey(const Key('food-portion-name')), findsNothing);
      await type(tester, 'food-portion', '');
      await tapKey(tester, 'save-food');
      expect(b.foods.actions, 0);
      await type(tester, 'food-portion', '170');
      expect(find.text('170 g = 219 kcal'), findsOneWidget);
      await tapKey(tester, 'save-food');
      expect(b.foods.saved!.portionGrams, 170);
      expect(b.foods.saved!.portionName, '1 cup');
    });

    testWidgets('Usual portion, its name, and hiding a food from users', (
      tester,
    ) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-portion-name', '1 piece');
      expect(find.text('Enter its grams too'), findsOneWidget);
      await type(tester, 'food-portion', '1001');
      expect(find.text('At most 1000'), findsOneWidget);
      await type(tester, 'food-portion', '60');
      expect(find.text('60 g = 60 kcal'), findsOneWidget);
      await tapKey(tester, 'food-shown');
      expect(find.textContaining('Users cannot find it'), findsOneWidget);
      await tapKey(tester, 'save-food');
      final s = b.foods.saved!;
      expect((s.portionGrams, s.portionName), (60, '1 piece'));
      expect(s.showToUsers, isFalse);
      // The list marks it.
      expect(find.textContaining('Hidden from users'), findsOneWidget);
    });

    testWidgets('What users see: names, search words, common, sizes', (
      tester,
    ) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-small-name', 'TEST Daily');
      expect(find.text('Enter the big name too'), findsOneWidget);
      await type(tester, 'food-big-name', 'TEST Araw');
      await type(tester, 'food-words', 'araw, daily');
      await type(tester, 'food-sizes', '1 big, 90');
      expect(find.textContaining('Write it like this'), findsOneWidget);
      await tapKey(tester, 'save-food');
      expect(b.foods.actions, 0);
      await type(tester, 'food-sizes', '1 matchbox = 30; 1 big = 90 g');
      await tapKey(tester, 'food-common');
      await tapKey(tester, 'save-food');
      final s = b.foods.saved!;
      expect((s.everydayName, s.everydayNameEn), ('TEST Araw', 'TEST Daily'));
      expect((s.searchWords, s.common), ('araw, daily', true));
      expect(
        [for (final p in s.morePortions) (p.name, p.grams)],
        [('1 matchbox', 30), ('1 big', 90)],
      );
      // The list: the everyday name, with the food's own name under it.
      expect(find.text('TEST Araw'), findsOneWidget);
      expect(find.text('TEST own food'), findsOneWidget);
      expect(find.textContaining('Common'), findsWidgets);
    });

    testWidgets('Leaving with changes asks first, also from the menu', (
      tester,
    ) async {
      await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-kcal', '110');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      expect(find.text('110'), findsOneWidget);

      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'menu-users');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Discard');
      expect(find.byKey(const Key('user-search')), findsOneWidget);
    });

    testWidgets("Leaving with changes asks on the browser's Back too", (
      tester,
    ) async {
      await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-kcal', '110');

      // What a browser sends to the app when its Back button is pressed.
      Future<void> browserBack() async {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/navigation',
          const JSONMethodCodec().encodeMethodCall(
            const MethodCall('pushRouteInformation', {
              'location': '/foods',
              'state': null,
            }),
          ),
          (_) {},
        );
        await tester.pumpAndSettle();
      }

      await browserBack();
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      expect(find.text('110'), findsOneWidget);

      await browserBack();
      await press(tester, 'Discard');
      expect(find.byKey(const Key('food-search')), findsOneWidget);
    });

    testWidgets('No question when the change was taken back', (tester) async {
      await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-kcal', '110');
      await type(tester, 'food-kcal', '100');
      await press(tester, '←  Back');
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byKey(const Key('food-search')), findsOneWidget);
    });

    testWidgets('Losing the admin role leaves even with changes', (
      tester,
    ) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-3');
      await type(tester, 'food-kcal', '110');
      b.foods.failure = const AdminAccessLost('Not an admin any more.');
      await tapKey(tester, 'save-food');
      expect(b.auth.isSignedIn, isFalse);
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('A food that is gone says so', (tester) async {
      final b = await onFoods(tester);
      b.foods.details_.removeWhere((d) => d.food.id == 3);
      await tapKey(tester, 'food-3');
      expect(find.text('This food no longer exists.'), findsOneWidget);
    });
  });

  group('Delete', () {
    testWidgets('Says what happens; Cancel deletes nothing', (tester) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-1');
      await tapKey(tester, 'delete-food');
      expect(find.textContaining('foods to avoid of 2 users'), findsOneWidget);
      expect(find.textContaining('rice in cups any more'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(b.foods.actions, 0);
      await tapKey(tester, 'delete-food');
      await tapKey(tester, 'confirm-delete-food');
      expect(b.foods.details_, hasLength(2));
      expect(
        find.text('Rice, well-milled, boiled was deleted.'),
        findsOneWidget,
      );
      expect(find.text('2 foods • values per 100 g'), findsOneWidget);
    });

    testWidgets('A food used in a dish names the dish, no delete button', (
      tester,
    ) async {
      final b = await onFoods(tester);
      await tapKey(tester, 'food-2');
      await tapKey(tester, 'delete-food');
      expect(find.textContaining('•  Dulong omelet'), findsOneWidget);
      expect(find.byKey(const Key('confirm-delete-food')), findsNothing);
      expect(b.foods.actions, 0);
    });
  });

  test('Food rules', () {
    expect(FoodRules.text(357), '357');
    expect(FoodRules.text(100), '100');
    expect(FoodRules.text(8.3), '8.3');
    expect(FoodRules.text(0), '0');
    expect(FoodRules.text(null), '');
    expect(FoodRules.amount('', max: 100), isNull);
    expect(FoodRules.amount('1.234', max: 100), isNotNull);
    expect(FoodRules.amount('.', max: 100), isNotNull);
    expect(FoodRules.amount('100', max: 100), isNull);
    expect(FoodRules.total(35, 35, 35), isNull);
    expect(FoodRules.total(35.1, 35, 35), isNotNull);
    expect(FoodRules.warnings(carbs: 1, sugars: 2, fiber: 3), hasLength(2));
    // A001 of the FNRI table.
    expect(
      FoodRules.warnings(
        kcal: 357,
        protein: 8.3,
        carbs: 77.5,
        fat: 1.5,
        fiber: 4.5,
        sugars: 0.6,
      ),
      isEmpty,
    );
  });

  /// The real server calls against a pretend server.
  group('Server calls', () {
    late List<(String, Map<String, dynamic>)> sent;

    SupabaseAdminFoodsRepository repo(int status, Object? body) {
      sent = [];
      final client = SupabaseClient(
        'http://localhost',
        'public-key',
        httpClient: MockClient((r) async {
          sent.add((
            r.url.path.split('/').last,
            jsonDecode(r.body) as Map<String, dynamic>,
          ));
          return http.Response(
            jsonEncode(body),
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
      return SupabaseAdminFoodsRepository(client);
    }

    const input = FoodInput(
      name: 'TEST',
      group: 'T',
      kcal: 10,
      protein: 1,
      carbs: 1,
      fat: 0,
      allergens: FoodAllergens(contains: ['eggs'], mayContain: ['dairy']),
    );

    test('The list sends the filters and reads the answer', () async {
      final r = repo(200, [
        {
          'id': 7,
          'fct_id': 'T012',
          'name': 'Locust',
          'alt_name': 'Balang',
          'food_group': 'T',
          'edible_portion_pct': 81,
          'energy_kcal': 147,
          'protein_g': 13.7,
          'fat_g': 4.3,
          'carbs_g': 13.4,
          'fiber_g': null,
          'sugars_g': null,
          'sodium_mg': null,
          'cup_grams': null,
          'portion_grams': 90,
          'portion_name': '3 matchboxes',
          'show_to_users': false,
          'everyday_name': 'Balang',
          'everyday_name_en': 'Locust',
          'search_words': 'balang, tipaklong',
          'is_common': true,
          'more_portions': [
            {'name': '1 matchbox', 'grams': 30},
          ],
          'fnri_edited': false,
          'updated_at': '2026-12-21T01:02:03.123456+00:00',
          'contains_allergens': ['seafood'],
          'may_contain_allergens': <String>[],
          'total': 31,
        },
      ]);
      final page = await r.list(
        const FoodsQuery(
          search: 'bal',
          group: 'T',
          shown: false,
          common: true,
          pageSize: 25,
          page: 1,
        ),
      );
      expect(page.total, 31);
      final f = page.rows.single;
      expect(f.values.fiber, isNull);
      expect(f.values.protein, 13.7);
      expect(f.source, FoodSource.fnri);
      expect(f.values.portionGrams, 90);
      expect(f.values.portionName, '3 matchboxes');
      expect(f.values.showToUsers, isFalse);
      expect(f.values.everydayName, 'Balang');
      expect(f.values.everydayNameEn, 'Locust');
      expect(f.values.searchWords, 'balang, tipaklong');
      expect(f.values.common, isTrue);
      expect(f.values.morePortions.single.grams, 30);
      expect(f.version, '2026-12-21T01:02:03.123456+00:00');
      final (name, params) = sent.single;
      expect(name, 'admin_list_foods');
      expect(params['p_group'], 'T');
      expect(params['p_offset'], 25);
      expect(params['p_shown'], isFalse);
      expect(params['p_common'], isTrue);
    });

    test('Who added a food; a deleted admin has no name', () async {
      Future<AdminFood> food(String? name) async => (await repo(200, [
        {
          'id': 8,
          'fct_id': null,
          'name': 'Own food',
          'alt_name': null,
          'food_group': 'T',
          'energy_kcal': 100,
          'protein_g': 5,
          'fat_g': 0,
          'carbs_g': 20,
          'fnri_edited': false,
          'added_by_name': name,
          'updated_at': 'V',
          'contains_allergens': <String>[],
          'may_contain_allergens': <String>[],
          'total': 1,
        },
      ]).list(const FoodsQuery())).rows.single;
      expect((await food('Ana Cruz')).addedByText, 'Added by Ana Cruz');
      expect((await food(null)).addedByText, 'Added by a deleted admin');
    });

    test('Saving sends empty values as empty, and the version', () async {
      final r = repo(200, 5);
      await r.save(const AdminFood(id: 5, version: 'V', values: input), input);
      final p = sent.single.$2;
      expect(p['p_id'], 5);
      expect(p['p_updated_at'], 'V');
      expect((p['p_food'] as Map)['fiber_g'], isNull);
      expect((p['p_food'] as Map)['portion_grams'], isNull);
      expect((p['p_food'] as Map)['show_to_users'], isTrue);
      expect(p['p_contains'], ['eggs']);
      expect(p['p_may_contain'], ['dairy']);
      await r.add(input);
      expect(sent.last.$2['p_id'], isNull);
    });

    test('Refusals in plain words', () async {
      Future<String> says(Map<String, String?> body, {bool delete = false}) {
        final r = repo(400, {'message': 'x', ...body});
        return (delete ? r.delete(1) : r.add(input)).then(
          (_) => 'done',
          onError: (Object e) => (e as AuthFailure).message,
        );
      }

      expect(
        await says({'code': 'P0001', 'hint': 'changed'}),
        startsWith('Someone else changed'),
      );
      expect(await says({'code': '23505'}), startsWith('There is already'));
      expect(await says({'code': 'P0001'}), AuthMessages.somethingWrong);
      expect(
        await says({'code': '23503'}, delete: true),
        startsWith('A dish uses this food'),
      );
      expect(
        await says({'code': 'P0002', 'hint': 'gone'}, delete: true),
        'This food no longer exists.',
      );
      await expectLater(
        repo(403, {'code': '42501', 'message': 'x'}).delete(1),
        throwsA(isA<AdminAccessLost>()),
      );
    });
  });
}
