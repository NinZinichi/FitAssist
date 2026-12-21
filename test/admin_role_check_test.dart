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
      if (request.url.path.endsWith('/rpc/is_admin')) {
        return status == 200
            ? json(admin)
            : json({'message': 'down', 'code': 'X'}, status);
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
    return SupabaseAuthRepository(client, side: side);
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

  /// A sign-in that is already there when the app opens (or one made in
  /// another tab): put there without going through the repository.
  Future<(SupabaseAuthRepository, SupabaseClient)> saved(
    AppSide side,
    int status,
    bool? admin,
  ) async {
    final r = repo(side, status: status, admin: admin);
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
}
