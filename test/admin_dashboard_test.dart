import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/admin/dashboard/supabase_admin_dashboard_repository.dart';
import 'package:fitassist/admin/users/admin_users_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

import 'admin_test_helpers.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Finder inCard(String key, String text) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.text(text, findRichText: true),
);

void main() {
  testWidgets('Every total, in its card', (tester) async {
    final b = await loggedIn(tester);
    expect(b.dashboard.calls, 1);
    expect(inCard('total-users', '7'), findsOneWidget);
    expect(inCard('total-users', 'Male 4'), findsOneWidget);
    expect(inCard('total-users', 'Female 3'), findsOneWidget);
    expect(inCard('total-users', '18–25 5'), findsOneWidget);
    expect(inCard('total-users', '26+ 2'), findsOneWidget);
    expect(inCard('total-meals', '1,234'), findsOneWidget);
    expect(inCard('total-exercises', '54'), findsOneWidget);
    expect(inCard('total-exercises', '1 routine'), findsOneWidget);
    expect(inCard('total-foods', '1,542'), findsOneWidget);
    expect(
      find.text('8 dishes', findRichText: true),
      findsNothing,
    ); // switched off
    expect(find.text('AI coach notes: 22'), findsOneWidget);
    // Only when somebody has no answer.
    expect(find.textContaining('No answer', findRichText: true), findsNothing);
    expect(find.textContaining('counts as'), findsNothing);
  });

  testWidgets('People without a sex or birthdate are shown', (tester) async {
    final b = await loggedIn(tester);
    b.dashboard
      ..users = 9
      ..noAnswer = 2;
    await tapKey(tester, 'refresh');
    expect(inCard('total-users', '9'), findsOneWidget);
    expect(inCard('total-users', 'No answer yet 2'), findsNWidgets(2));
  });

  testWidgets('One meal is shown too; Refresh and reopening load again', (
    tester,
  ) async {
    final b = await loggedIn(tester);
    b.dashboard.meals = 1;
    await tapKey(tester, 'refresh');
    expect(inCard('total-meals', '1'), findsOneWidget);
    expect(b.dashboard.calls, 2);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'menu-foods');
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'menu-dashboard');
    expect(b.dashboard.calls, 3);
  });

  testWidgets('Users, Exercises and Foods open their page', (tester) async {
    await loggedIn(tester);
    for (final (card, subtitle) in const [
      ('total-users', 'View, search and manage accounts'),
      ('total-exercises', 'Exercises, their safety filter, and routines'),
      ('total-foods', 'FNRI foods and their allergen tags'),
    ]) {
      await tapKey(tester, card);
      expect(find.text(subtitle), findsOneWidget);
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'menu-dashboard');
    }
    // Private: opens nothing.
    await tapKey(tester, 'total-meals');
    expect(find.text('Meals logged'), findsOneWidget);
  });

  testWidgets('The Users card opens the full list, without old filters', (
    tester,
  ) async {
    final b = await loggedIn(tester);
    await tapKey(tester, 'total-users');
    await press(tester, 'Admins');
    expect(b.users.lastQuery!.role, AccountRole.admin);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'menu-dashboard');
    await tapKey(tester, 'total-users');
    expect(b.users.lastQuery!.role, AccountRole.user);
  });

  testWidgets('A failed refresh shows why, not old numbers', (tester) async {
    final b = await loggedIn(tester);
    b.dashboard.failure = const AuthFailure(AuthMessages.noInternet);
    await tapKey(tester, 'refresh');
    expect(find.text(AuthMessages.noInternet), findsOneWidget);
    expect(find.text('1,234'), findsNothing);
    b.dashboard.failure = null;
    await tapKey(tester, 'refresh');
    expect(find.text('1,234'), findsOneWidget);
  });

  testWidgets('Login ended in another browser: logged out at the next click', (
    tester,
  ) async {
    final b = await loggedIn(tester);
    b.dashboard.failure = const AdminAccessLost(AdminAccessLost.text);
    await tapKey(tester, 'refresh');
    expect(find.text('Sign In'), findsOneWidget);
    expect(b.auth.isSignedIn, isFalse);
  });

  testWidgets('Fits a phone-sized window', (tester) async {
    await loggedIn(tester);
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('total-notes')));
    expect(tester.takeException(), isNull);
  });

  group('Server call', () {
    SupabaseAdminDashboardRepository repo(int status, Object body) {
      final client = SupabaseClient(
        'http://localhost',
        'public-key',
        httpClient: MockClient((request) async {
          expect(request.url.path, endsWith('/rpc/admin_dashboard'));
          return http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.implicit,
        ),
      );
      addTearDown(client.dispose);
      return SupabaseAdminDashboardRepository(client);
    }

    test('Reads every number from its own column', () async {
      const names = [
        'users', 'male', 'female', 'sex_unknown', 'age_18_25', 'age_26_up', //
        'age_unknown', 'meals_logged', 'exercises', 'routines', 'foods',
        'dishes', 'notes',
      ];
      final t = await repo(200, [
        {for (final (i, n) in names.indexed) n: i + 1},
      ]).totals();
      expect(
        [
          t.users, t.male, t.female, t.sexUnknown, t.age18to25, t.age26up, //
          t.ageUnknown, t.mealsLogged, t.exercises, t.routines, t.foods,
          t.dishes, t.notes,
        ],
        [for (var i = 1; i <= names.length; i++) i],
      );
    });

    test('Refused: logged out', () {
      expect(
        repo(403, {'code': '42501', 'message': 'x'}).totals(),
        throwsA(isA<AdminAccessLost>()),
      );
    });
  });
}
