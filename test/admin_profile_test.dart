import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/admin/profile/supabase_admin_profile_repository.dart';
import 'package:fitassist/admin/shell/admin_calls.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

import 'admin_test_helpers.dart';
import 'fake_auth_repository.dart';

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

Future<void> openMenu(WidgetTester tester, String page) async {
  await tester.tap(find.byTooltip('Menu'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'menu-$page');
}

/// Logged in, on Admin Profile.
Future<Browser> onProfile(WidgetTester tester, {Size? size}) async {
  final b = await loggedIn(tester);
  if (size != null) {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }
  await openMenu(tester, 'profile');
  return b;
}

const newEmail = 'ana@test.local';

void main() {
  group('Name', () {
    testWidgets('No name yet: both parts are needed, then saved tidy', (
      tester,
    ) async {
      final b = await onProfile(tester);
      await type(tester, 'first-name', '  Ana   Marie ');
      await tapKey(tester, 'save-name');
      expect(find.text('Enter your last name'), findsOneWidget);
      expect(b.profile.saves, 0);
      await type(tester, 'last-name', 'Cruz');
      await tapKey(tester, 'save-name');
      expect(b.profile.saved, (first: 'Ana Marie', last: 'Cruz'));
      expect(find.text('Your name was saved.'), findsOneWidget);
      // Nothing left to save, so leaving does not ask.
      await openMenu(tester, 'dashboard');
      expect(find.text('Meals logged'), findsOneWidget);
    });

    testWidgets('Too long is refused; leaving asks "Discard changes?"', (
      tester,
    ) async {
      final b = await onProfile(tester);
      b.profile.saved = (first: 'Ana', last: 'Cruz');
      await type(tester, 'first-name', 'x' * 51);
      await type(tester, 'last-name', 'Cruz');
      await tapKey(tester, 'save-name');
      expect(find.text('Use at most 50 characters'), findsOneWidget);
      expect(b.profile.saves, 0);
      await openMenu(tester, 'dashboard');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Keep Editing');
      expect(find.text('x' * 51), findsOneWidget);
      await openMenu(tester, 'dashboard');
      await press(tester, 'Discard');
      expect(find.text('Meals logged'), findsOneWidget);
    });

    testWidgets('Login ended in another browser: logged out on Save', (
      tester,
    ) async {
      final b = await onProfile(tester);
      await type(tester, 'first-name', 'Ana');
      await type(tester, 'last-name', 'Cruz');
      b.profile.failure = const AdminAccessLost(AdminAccessLost.text);
      await tapKey(tester, 'save-name');
      expect(find.text('Sign In'), findsOneWidget);
      expect(b.auth.isSignedIn, isFalse);
    });
  });

  group('Password', () {
    testWidgets('Wrong current, weak, same, not matching, then changed', (
      tester,
    ) async {
      final b = await onProfile(tester);
      await tapKey(tester, 'change-password');
      await tapKey(tester, 'save-password');
      expect(find.text('Enter your current password'), findsOneWidget);
      await type(tester, 'current-password', 'wrongF1!');
      await type(tester, 'password', 'weak');
      await type(tester, 'confirm-password', 'weak');
      await tapKey(tester, 'save-password');
      expect(b.auth.changedPassword, isNull);
      await type(tester, 'password', 'wrongF1!');
      await tapKey(tester, 'save-password');
      expect(find.textContaining('must be different'), findsOneWidget);
      await type(tester, 'password', 'Newpass1!');
      await type(tester, 'confirm-password', 'Newpass2!');
      await tapKey(tester, 'save-password');
      expect(find.text("Passwords don't match"), findsOneWidget);
      await type(tester, 'confirm-password', 'Newpass1!');
      await tapKey(tester, 'save-password');
      expect(find.text(AuthMessages.wrongCurrentPassword), findsOneWidget);
      expect(b.auth.othersLoggedOut, 0);
      await type(tester, 'current-password', FakeAuthRepository.password);
      await tapKey(tester, 'save-password');
      expect(b.auth.changedPassword, 'Newpass1!');
      expect(b.auth.othersLoggedOut, 1);
      expect(find.byKey(const Key('password')), findsNothing);
      expect(
        find.text('Password changed. Other browsers were logged out.'),
        findsOneWidget,
      );
      expect(b.auth.isSignedIn, isTrue);
    });

    testWidgets('Others could not be logged out: says so, Try Again', (
      tester,
    ) async {
      final b = await onProfile(tester);
      b.auth.logOutFails = true;
      await tapKey(tester, 'change-password');
      await type(tester, 'current-password', FakeAuthRepository.password);
      await type(tester, 'password', 'Newpass1!');
      await type(tester, 'confirm-password', 'Newpass1!');
      await tapKey(tester, 'save-password');
      expect(find.textContaining('could not be logged out'), findsOneWidget);
      b.auth.logOutFails = false;
      await tapKey(tester, 'log-out-others');
      expect(b.auth.othersLoggedOut, 1);
      expect(find.textContaining('could not be logged out'), findsNothing);
    });

    testWidgets('Cancel changes nothing; the 2-minute lock keeps the window', (
      tester,
    ) async {
      final b = await onProfile(tester);
      await tapKey(tester, 'change-password');
      await type(tester, 'password', 'Newpass1!');
      await b.idle(tester, const Duration(minutes: 2));
      expect(find.text('Enter Your PIN'), findsOneWidget);
      expect(find.byKey(const Key('save-password')), findsNothing);
      await digits(tester, '482915');
      expect(find.byKey(const Key('save-password')), findsOneWidget);
      await press(tester, 'Cancel');
      expect(b.auth.changedPassword, isNull);
      expect(b.auth.othersLoggedOut, 0);
    });
  });

  group('Email', () {
    testWidgets('Own and taken emails are refused', (tester) async {
      final b = await onProfile(tester);
      await tapKey(tester, 'change-email');
      await type(tester, 'new-email', FakeAuthRepository.email.toUpperCase());
      await tapKey(tester, 'send-email-code');
      expect(find.text('This is already your email.'), findsOneWidget);
      expect(b.auth.emailChangeCodesSent, 0);
      b.auth.signedInEmail = 'other@test.local';
      await press(tester, 'Cancel');
      await tapKey(tester, 'change-email');
      await type(tester, 'new-email', FakeAuthRepository.email);
      await tapKey(tester, 'send-email-code');
      expect(find.text(AuthMessages.emailTakenForChange), findsOneWidget);
      expect(b.auth.emailChangeCodesSent, 0);
    });

    for (final (name, first, second, asksNext) in const [
      (
        'new address first',
        FakeAuthRepository.goodCode,
        FakeAuthRepository.oldEmailCode,
        FakeAuthRepository.email,
      ),
      (
        'current address first',
        FakeAuthRepository.oldEmailCode,
        FakeAuthRepository.goodCode,
        newEmail,
      ),
    ]) {
      testWidgets('Both codes are needed, $name', (tester) async {
        final b = await onProfile(tester);
        b.auth.secureEmailChange = true;
        await tapKey(tester, 'change-email');
        await type(tester, 'new-email', newEmail);
        await tapKey(tester, 'send-email-code');
        await digits(tester, '000000');
        expect(find.textContaining('wrong or has expired'), findsOneWidget);
        await digits(tester, first);
        expect(
          find.text('One more step: type the code we sent to $asksNext.'),
          findsOneWidget,
        );
        expect(b.auth.currentEmail, FakeAuthRepository.email);
        expect(b.auth.othersLoggedOut, 0);
        await digits(tester, second);
        expect(b.auth.currentEmail, newEmail);
        expect(b.auth.othersLoggedOut, 1);
        // The top bar and the page show the new email.
        expect(find.text(newEmail), findsNWidgets(2));
        expect(find.text(FakeAuthRepository.email), findsNothing);
      });
    }

    testWidgets('Codes can be sent again after a minute', (tester) async {
      final b = await onProfile(tester);
      await tapKey(tester, 'change-email');
      await type(tester, 'new-email', newEmail);
      await tapKey(tester, 'send-email-code');
      expect(find.text('Resend codes in 60 s'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await press(tester, 'Resend codes');
      expect(b.auth.emailChangeCodesSent, 2);
      await press(tester, 'Cancel');
      expect(b.auth.currentEmail, FakeAuthRepository.email);
    });
  });

  group('PIN', () {
    testWidgets('Current PIN, then the new one twice; it works after', (
      tester,
    ) async {
      final b = await onProfile(tester);
      await tapKey(tester, 'change-pin');
      await digits(tester, '111111');
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      await digits(tester, '482915');
      await digits(tester, '135790');
      await digits(tester, '135791');
      expect(find.textContaining("don't match"), findsOneWidget);
      await digits(tester, '135790');
      await digits(tester, '135790');
      expect(find.text('PIN changed.'), findsOneWidget);
      await b.open(tester);
      await digits(tester, '482915');
      expect(find.text('Wrong PIN. Try again.'), findsOneWidget);
      await digits(tester, '135790');
      expect(find.text('Meals logged'), findsOneWidget);
    });

    testWidgets('Cancel after the current PIN keeps the old one', (
      tester,
    ) async {
      final b = await onProfile(tester);
      await tapKey(tester, 'change-pin');
      await digits(tester, '482915');
      await digits(tester, '135790');
      await press(tester, 'Cancel');
      await b.open(tester);
      await digits(tester, '482915');
      expect(find.text('Meals logged'), findsOneWidget);
    });

    testWidgets('5 wrong tries lock the page, with the wait', (tester) async {
      await onProfile(tester);
      await tapKey(tester, 'change-pin');
      for (var i = 0; i < 5; i++) {
        await digits(tester, '111111');
      }
      expect(find.text('Change PIN'), findsNothing);
      expect(find.text('Enter Your PIN'), findsOneWidget);
      expect(find.textContaining('Try again in 0:30'), findsOneWidget);
    });
  });

  testWidgets('No way to delete yourself; fits a phone-sized window', (
    tester,
  ) async {
    await onProfile(tester, size: const Size(320, 568));
    expect(find.textContaining('Delete'), findsNothing);
    for (final key in ['change-email', 'change-password', 'change-pin']) {
      await tapKey(tester, key);
      expect(tester.takeException(), isNull);
      await press(tester, 'Cancel');
    }
  });

  group('Server calls', () {
    late List<http.Request> sent;

    Future<SupabaseAdminProfileRepository> repo({
      required Object isAdmin,
      Object row = const {'id': 'u1', 'first_name': null, 'last_name': null},
    }) async {
      sent = [];
      String part(Object o) =>
          base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
      final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      final client = SupabaseClient(
        'http://localhost',
        'public-key',
        httpClient: MockClient((request) async {
          final path = request.url.path;
          if (!path.endsWith('/token')) sent.add(request);
          final Object body = path.endsWith('/token')
              ? {
                  'access_token':
                      '${part({'alg': 'HS256'})}'
                      '.${part({'sub': 'u1', 'exp': exp})}.eA',
                  'token_type': 'bearer',
                  'expires_in': 3600,
                  'refresh_token': 'r',
                  'user': {
                    'id': 'u1',
                    'aud': 'authenticated',
                    'email': 'a@test.local',
                    'app_metadata': <String, dynamic>{},
                    'user_metadata': <String, dynamic>{},
                    'created_at': '2026-12-21T00:00:00Z',
                  },
                }
              : path.endsWith('/is_admin')
              ? isAdmin
              : row;
          return http.Response(
            jsonEncode(body),
            200,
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
      await client.auth.signInWithPassword(
        email: 'a@test.local',
        password: 'x',
      );
      return SupabaseAdminProfileRepository(client);
    }

    test('An admin without a name; saving changes only the own row', () async {
      final r = await repo(isAdmin: true);
      expect(await r.name(), (first: '', last: ''));
      await r.saveName((first: 'Ana', last: 'Cruz'));
      expect(sent.last.method, 'PATCH');
      expect(sent.last.url.queryParameters['id'], 'eq.u1');
      expect(jsonDecode(sent.last.body), {
        'first_name': 'Ana',
        'last_name': 'Cruz',
      });
    });

    test('A login that was ended saves nothing', () async {
      final r = await repo(isAdmin: false);
      await expectLater(
        r.saveName((first: 'Ana', last: 'Cruz')),
        throwsA(isA<AdminAccessLost>()),
      );
      expect(sent.where((s) => s.method == 'PATCH'), isEmpty);
    });
  });
}
