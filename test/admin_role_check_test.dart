import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:fitassist/features/auth/data/supabase_auth_repository.dart';
import 'package:fitassist/features/auth/domain/auth_repository.dart';

/// The real sign-in code against a pretend server: only the right kind of
/// account gets in, and nobody does when the role check fails.
void main() {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');

  SupabaseAuthRepository repo(
    AppSide side, {
    required int status,
    bool? admin,
    bool mustChange = false,
    Completer<void>? wait,
  }) {
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final server = MockClient((request) async {
      http.Response json(Object? body, [int code = 200]) => http.Response(
        jsonEncode(body),
        code,
        headers: {'content-type': 'application/json'},
        request: request,
      );
      if (request.url.path.endsWith('/token')) {
        return json({
          'access_token':
              '${part({'alg': 'HS256'})}.${part({'sub': 'u1', 'exp': exp})}.eA',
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
        });
      }
      if (request.url.path.endsWith('/user_roles')) {
        // Admins can read every role: only their own row counts.
        expect(request.url.queryParameters['user_id'], 'eq.u1');
        await wait?.future;
        return status == 200
            ? json([
                {
                  'role': admin == true ? 'admin' : 'client',
                  'must_change_password': mustChange,
                },
              ])
            : json({'message': 'down', 'code': 'X'}, status);
      }
      if (request.url.path.endsWith('/user')) {
        // The real server refuses the password already in use.
        final sent = jsonDecode(request.body) as Map<String, dynamic>;
        if (sent['password'] == 'Default1!') {
          return json({
            'code': 422,
            'error_code': 'same_password',
            'msg': 'New password should be different from the old password.',
          }, 422);
        }
      }
      return json({}); // Sign out.
    });
    final client = SupabaseClient(
      'http://localhost',
      'public-key',
      httpClient: server,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(client.dispose);
    return SupabaseAuthRepository(
      client,
      side: side,
      startLimit: const Duration(milliseconds: 100),
    );
  }

  Matcher fails(String message) =>
      throwsA(isA<AuthFailure>().having((e) => e.message, 'message', message));

  test('Web Admin lets an admin in', () async {
    final r = repo(AppSide.webAdmin, status: 200, admin: true);
    await r.signIn('a@test.local', 'x');
    expect(r.isSignedIn, isTrue);
    expect(r.currentUserId, 'u1');
    await r.signOut();
    expect(r.isSignedIn, isFalse);
  });

  test('Web Admin refuses a normal user', () async {
    final r = repo(AppSide.webAdmin, status: 200, admin: false);
    await expectLater(
      r.signIn('a@test.local', 'x'),
      fails(AuthMessages.notAdminOnWeb),
    );
    expect(r.isSignedIn, isFalse);
  });

  test('Web Admin lets nobody in when the role check fails', () async {
    final r = repo(AppSide.webAdmin, status: 400);
    await expectLater(
      r.signIn('a@test.local', 'x'),
      fails(AuthMessages.somethingWrong),
    );
    expect(r.isSignedIn, isFalse);
  });

  test('The phone still lets a normal user in and refuses an admin', () async {
    final user = repo(AppSide.phone, status: 200, admin: false);
    await user.signIn('a@test.local', 'x');
    expect(user.isSignedIn, isTrue);

    final admin = repo(AppSide.phone, status: 200, admin: true);
    await expectLater(
      admin.signIn('a@test.local', 'x'),
      fails(AuthMessages.adminOnPhone),
    );
    expect(admin.isSignedIn, isFalse);
  });

  test('Web Admin: the default password must be replaced first', () async {
    final r = repo(
      AppSide.webAdmin,
      status: 200,
      admin: true,
      mustChange: true,
    );
    await r.signIn('a@test.local', 'x');
    expect(r.isSignedIn, isTrue);
    expect(r.isResettingPassword, isTrue);
    expect(r.isChoosingFirstPassword, isTrue);
    await expectLater(
      r.setNewPassword('Default1!'),
      fails('Your new password must be different from the old one.'),
    );
    expect(r.isResettingPassword, isTrue);
    expect(r.isChoosingFirstPassword, isTrue);
    await r.setNewPassword('Newpass1!');
    expect(r.isResettingPassword, isFalse);
  });

  test('The phone refuses a new admin with the default password too', () async {
    final r = repo(AppSide.phone, status: 200, admin: true, mustChange: true);
    await expectLater(
      r.signIn('a@test.local', 'x'),
      fails(AuthMessages.adminOnPhone),
    );
    expect(r.isSignedIn, isFalse);
  });

  /// A sign-in that is already there when the app opens (or one made in
  /// another tab): put there without going through the repository.
  Future<(SupabaseAuthRepository, SupabaseClient)> saved(
    AppSide side,
    int status,
    bool? admin, [
    Completer<void>? wait,
  ]) async {
    final r = repo(side, status: status, admin: admin, wait: wait);
    final client = r.clientForTest;
    await client.auth.signInWithPassword(email: 'a@test.local', password: 'x');
    return (r, client);
  }

  test('Web Admin: a saved sign-in counts only after the check', () async {
    final (r, _) = await saved(AppSide.webAdmin, 200, true);
    expect(r.isSignedIn, isFalse);
    expect(await r.checkSavedSignIn(), isTrue);
    expect(r.isSignedIn, isTrue);
  });

  test('Web Admin: a saved normal user is signed out', () async {
    final (r, client) = await saved(AppSide.webAdmin, 200, false);
    expect(await r.checkSavedSignIn(), isTrue);
    expect(client.auth.currentSession, isNull);
  });

  test('Web Admin: an unfinished check keeps everyone out', () async {
    final (r, _) = await saved(AppSide.webAdmin, 400, null);
    expect(await r.checkSavedSignIn(), isFalse);
    expect(r.isSignedIn, isFalse);
  });

  test('Phone: without the check the saved sign-in is kept', () async {
    final (r, _) = await saved(AppSide.phone, 400, null);
    await r.checkSavedSignIn();
    expect(r.isSignedIn, isTrue);
  });

  test(
    'Phone: a slow check does not hold the app; the user stays in',
    () async {
      final wait = Completer<void>();
      final (r, _) = await saved(AppSide.phone, 200, false, wait);
      expect(await r.checkSavedSignIn(), isFalse); // gave up waiting
      expect(r.isSignedIn, isTrue);
      wait.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.isSignedIn, isTrue);
    },
  );

  test('Phone: a slow check still signs an admin out afterwards', () async {
    final wait = Completer<void>();
    final (r, _) = await saved(AppSide.phone, 200, true, wait);
    expect(await r.checkSavedSignIn(), isFalse);
    wait.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(r.isSignedIn, isFalse);
  });
}
