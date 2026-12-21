import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/admin/users/admin_users_repository.dart';
import 'package:fitassist/admin/users/supabase_admin_users_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

import 'admin_test_helpers.dart';
import 'fake_admin_users.dart';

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

/// Logged in, on the Users page.
Future<Browser> onUsers(WidgetTester tester, {Size? size}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-users');
  return b;
}

const small = Size(360, 640);

void main() {
  group('Users list', () {
    testWidgets('Opens on users only, with their answers', (tester) async {
      await onUsers(tester);
      expect(find.text('2 users'), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
      expect(find.text('24 yrs • Female'), findsOneWidget);
      expect(find.text('Fat Loss'), findsOneWidget);
      expect(find.text('Dec 18, 2026'), findsOneWidget);
      // The unfinished sign-up.
      expect(find.text('Email not confirmed'), findsOneWidget);
      expect(find.text('–'), findsNWidgets(3));
      expect(find.text('Juan Admin'), findsNothing);
      expect(find.byKey(const Key('add-admin')), findsNothing);
    });

    testWidgets('Admins: badge, Add Admin, and no user filters', (
      tester,
    ) async {
      await onUsers(tester);
      await tapKey(tester, 'role-admin');
      expect(find.text('2 admins'), findsOneWidget);
      expect(find.text('Admin'), findsNWidgets(2));
      expect(find.text('Goal'), findsNothing);
      expect(find.byKey(const Key('filter-sex')), findsNothing);
      expect(find.byKey(const Key('add-admin')), findsOneWidget);
    });

    testWidgets('Search, a filter, and Clear filters', (tester) async {
      final b = await onUsers(tester);
      await tester.enterText(find.byKey(const Key('user-search')), 'nico');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('1 user'), findsOneWidget);
      expect(find.text('Maria Santos'), findsNothing);
      await tapKey(tester, 'clear-filters');
      expect(find.text('2 users'), findsOneWidget);

      await tapKey(tester, 'filter-age');
      await tester.tap(find.text('18–25').last);
      await tester.pumpAndSettle();
      expect(b.users.lastQuery!.age, '18-25');
      await tapKey(tester, 'filter-goal');
      await tester.tap(find.text('Muscle Gain').last);
      await tester.pumpAndSettle();
      expect(
        find.text('No users match your search or filters.'),
        findsOneWidget,
      );
      // "All" switches one filter off again.
      await tapKey(tester, 'filter-goal');
      await tester.tap(find.text('Goal: All').last);
      await tester.pumpAndSettle();
      expect(b.users.lastQuery!.goal, isNull);
      expect(b.users.lastQuery!.age, '18-25');
      await tapKey(tester, 'clear-filters');
      expect(b.users.lastQuery!.hasFilters, isFalse);
    });

    testWidgets('Pages of 10, 25 and 50', (tester) async {
      final b = await onUsers(tester);
      for (var i = 0; i < 20; i++) {
        b.users.accounts.add(FakeAdminUsers.row('x$i', 'Extra', 'Number$i'));
      }
      await tapKey(tester, 'page-size-10');
      expect(find.text('1–10 of 22'), findsOneWidget);
      await tapKey(tester, 'next-page');
      await tapKey(tester, 'next-page');
      expect(find.text('21–22 of 22'), findsOneWidget);
      await tapKey(tester, 'next-page'); // off
      expect(find.text('21–22 of 22'), findsOneWidget);
      // The last page disappears: back to the first.
      b.users.accounts.removeWhere((a) => a.id.startsWith('x'));
      await tapKey(tester, 'previous-page');
      expect(find.text('1–2 of 2'), findsOneWidget);
      await tapKey(tester, 'page-size-50');
      expect(b.users.lastQuery!.pageSize, 50);
    });

    testWidgets('The filters stay when coming back from a user', (
      tester,
    ) async {
      await onUsers(tester);
      await tester.enterText(find.byKey(const Key('user-search')), 'maria');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tapKey(tester, 'account-u-maria');
      await press(tester, '←  Back');
      expect(find.text('1 user'), findsOneWidget);
      expect(find.text('maria'), findsOneWidget);
    });

    testWidgets('A problem shows Try Again', (tester) async {
      final b = await onUsers(tester);
      b.users.failure = const AuthFailure(AuthMessages.noInternet);
      await tapKey(tester, 'page-size-25');
      expect(find.text(AuthMessages.noInternet), findsOneWidget);
      b.users.failure = null;
      await press(tester, 'Try Again');
      expect(find.text('2 users'), findsOneWidget);
    });

    testWidgets('No longer an admin: signed out at the next click', (
      tester,
    ) async {
      final b = await onUsers(tester);
      b.users.failure = const AdminAccessLost(
        'This account is not an admin any more.',
      );
      await tapKey(tester, 'page-size-25');
      expect(b.auth.isSignedIn, isFalse);
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('Small window: cards, and every window still fits', (
      tester,
    ) async {
      await onUsers(tester, size: small);
      expect(find.text('Joined Dec 18, 2026'), findsOneWidget);
      expect(find.text('Fat Loss • Beginner'), findsOneWidget);
      await tapKey(tester, 'account-u-maria');
      await tapKey(tester, 'delete-user');
      expect(find.text('Delete this user?'), findsOneWidget);
      await press(tester, 'Cancel');
      await press(tester, '←  Back');
      await tapKey(tester, 'role-admin');
      await tapKey(tester, 'add-admin');
      expect(find.text('Add an Admin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group("User's page", () {
    testWidgets('Shows the details, view only, without logs', (tester) async {
      await onUsers(tester);
      await tapKey(tester, 'account-u-maria');
      for (final text in [
        '0917-123-4567',
        'May 1, 2002 (24 yrs)',
        '160 cm',
        '60 kg',
        '23.4 • Overweight',
        '4 days / week',
        'Knee',
        'Sesame',
        'Sesame seeds',
        '1,546 kcal',
        '96 g',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Food log'), findsNothing);
    });

    testWidgets('Missing answers are "–", not "None"', (tester) async {
      await onUsers(tester);
      await tapKey(tester, 'account-u-new');
      expect(find.text('Email not confirmed'), findsOneWidget);
      expect(find.text('None'), findsNothing);
      expect(find.textContaining('None yet today'), findsOneWidget);
    });

    testWidgets('Deleting needs the right email and the password', (
      tester,
    ) async {
      final b = await onUsers(tester);
      await tapKey(tester, 'account-u-maria');
      await tapKey(tester, 'delete-user');
      await type(tester, 'confirm-email', 'mario@test.local');
      await type(tester, 'admin-password', FakeAdminUsers.password);
      await tapKey(tester, 'confirm-delete-user');
      expect(find.text("The email doesn't match this account"), findsOneWidget);
      await type(tester, 'confirm-email', ' Maria@test.local ');
      await type(tester, 'admin-password', '');
      await tapKey(tester, 'confirm-delete-user');
      expect(find.text('Enter your password'), findsOneWidget);
      expect(b.users.actions, 0);

      await type(tester, 'admin-password', 'wrong');
      await tapKey(tester, 'confirm-delete-user');
      expect(find.text('Your password is wrong.'), findsOneWidget);
      expect(b.users.accounts, hasLength(4));

      await type(tester, 'admin-password', FakeAdminUsers.password);
      await tapKey(tester, 'confirm-delete-user');
      expect(find.text('maria@test.local was deleted.'), findsOneWidget);
      expect(find.text('1 user'), findsOneWidget);
    });

    testWidgets('Cancel deletes nothing', (tester) async {
      final b = await onUsers(tester);
      await tapKey(tester, 'account-u-maria');
      await tapKey(tester, 'delete-user');
      await press(tester, 'Cancel');
      expect(b.users.actions, 0);
      expect(find.text('Maria Santos'), findsOneWidget);
    });

    testWidgets('An account that is gone says so', (tester) async {
      final b = await onUsers(tester);
      b.users.accounts.removeWhere((a) => a.id == 'u-maria');
      await tapKey(tester, 'account-u-maria');
      expect(find.text('This account no longer exists.'), findsOneWidget);
    });
  });

  group('Admins', () {
    testWidgets('My own account has no buttons', (tester) async {
      await onUsers(tester);
      await tapKey(tester, 'role-admin');
      await tapKey(tester, 'account-user-juan');
      expect(find.textContaining('This is your account.'), findsOneWidget);
      expect(find.byKey(const Key('delete-user')), findsNothing);
    });

    testWidgets('Another admin is deleted with only my password', (
      tester,
    ) async {
      final b = await onUsers(tester);
      await tapKey(tester, 'role-admin');
      await tapKey(tester, 'account-admin-2');
      expect(find.text('Change to Normal User'), findsNothing);
      await tapKey(tester, 'delete-user');
      expect(find.text('Delete this admin?'), findsOneWidget);
      expect(find.byKey(const Key('confirm-email')), findsNothing);
      await tapKey(tester, 'confirm-delete-user');
      expect(find.text('Enter your password'), findsOneWidget);
      expect(b.users.actions, 0);
      await type(tester, 'admin-password', 'wrong');
      await tapKey(tester, 'confirm-delete-user');
      expect(find.text('Your password is wrong.'), findsOneWidget);
      await type(tester, 'admin-password', FakeAdminUsers.password);
      await tapKey(tester, 'confirm-delete-user');
      expect(find.textContaining('was deleted.'), findsOneWidget);
      expect(b.users.accounts.any((a) => a.id == 'admin-2'), isFalse);
      expect(find.text('1 admin'), findsOneWidget);
    });

    testWidgets('Add Admin checks the form, then says what to tell them', (
      tester,
    ) async {
      final b = await onUsers(tester);
      await tapKey(tester, 'role-admin');
      await tapKey(tester, 'add-admin');
      await press(tester, 'Create Account');
      expect(find.text('Enter their first name'), findsOneWidget);
      expect(find.text('Enter their email'), findsOneWidget);
      expect(b.users.actions, 0);

      await type(tester, 'first-name', 'Ana');
      await type(tester, 'last-name', 'Lopez');
      await type(tester, 'new-email', 'maria@test.local');
      await type(tester, 'admin-password', FakeAdminUsers.password);
      await press(tester, 'Create Account');
      expect(find.textContaining('already has a FitAssist'), findsOneWidget);

      await type(tester, 'new-email', 'ana@test.local');
      await press(tester, 'Create Account');
      expect(find.text('Admin Added'), findsOneWidget);
      expect(
        find.text('Email: ana@test.local\nPassword: starter1!'),
        findsOneWidget,
      );
      await press(tester, 'Done');
      expect(find.text('3 admins'), findsOneWidget);
      expect(find.text('Ana Lopez'), findsOneWidget);
      expect(find.text('New password not set yet'), findsOneWidget);
    });
  });

  /// The real server calls against a pretend server.
  group('Server calls', () {
    late List<(String, Object?)> sent;

    SupabaseAdminUsersRepository repo(int status, Object? body) {
      sent = [];
      final client = SupabaseClient(
        'http://localhost',
        'public-key',
        httpClient: MockClient((r) async {
          sent.add((r.url.path, r.body.isEmpty ? null : jsonDecode(r.body)));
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
      return SupabaseAdminUsersRepository(client);
    }

    test('The list sends the filters and reads the answer', () async {
      final r = repo(200, [
        {
          'id': 'u1',
          'first_name': 'Maria',
          'middle_name': null,
          'last_name': 'Santos',
          'email': 'm@test.local',
          'photo_path': null,
          'sex': null,
          'age': null,
          'goal': null,
          'fitness_level': null,
          'joined_on': '2026-12-18',
          'email_confirmed': false,
          'role': 'client',
          'total': 31,
        },
      ]);
      final page = await r.list(
        const UsersQuery(search: 'mar', age: '26+', pageSize: 25, page: 1),
      );
      expect(page.total, 31);
      expect(page.rows.single.fullName, 'Maria Santos');
      expect(page.rows.single.emailConfirmed, isFalse);
      final params = sent.single.$2! as Map;
      expect(params['p_role'], 'client');
      expect(params['p_age'], '26+');
      expect(params['p_offset'], 25);
    });

    test('The database refusing a non-admin means signed out', () async {
      final r = repo(403, {'code': '42501', 'message': 'Only an admin'});
      await expectLater(
        r.list(const UsersQuery()),
        throwsA(isA<AdminAccessLost>()),
      );
    });

    test("The server function's message is shown as it is", () async {
      final r = repo(403, {
        'error': 'wrong_password',
        'message': 'Your password is wrong.',
      });
      await expectLater(
        r.deleteUser(id: 'u1', email: 'm@test.local', password: 'x'),
        throwsA(
          isA<AuthFailure>()
              .having((e) => e.message, 'message', 'Your password is wrong.')
              .having((e) => e is AdminAccessLost, 'signs out', isFalse),
        ),
      );
      expect((sent.single.$2! as Map)['action'], 'delete_user');
    });

    test('Add Admin gives back the default password', () async {
      final r = repo(200, {'done': true, 'default_password': 'starter1!'});
      final given = await r.addAdmin(
        firstName: 'Ana',
        lastName: 'Lopez',
        email: 'ana@test.local',
        password: 'x',
      );
      expect(given, 'starter1!');
    });

    test('Not an admin any more: signed out', () async {
      final r = repo(403, {'error': 'not_admin', 'message': 'Not an admin.'});
      await expectLater(
        r.deleteUser(id: 'u1', email: '', password: 'x'),
        throwsA(isA<AdminAccessLost>()),
      );
    });
  });
}
