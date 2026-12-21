import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_repository.dart';

/// The real sign-in, using Supabase.
class SupabaseAuthRepository extends AuthRepository {
  SupabaseAuthRepository(this._client, {this.blockAdmins = !kIsWeb}) {
    _sub = _client.auth.onAuthStateChange.listen((_) {
      if (!_quiet) notifyListeners();
    });
  }

  /// While true, sign-in changes are not announced yet (see [_quietly]).
  bool _quiet = false;

  /// Runs a sign-in step and announces the result only at the end, so the
  /// screen map does not jump to home before the admin check is done.
  /// Only announces when something really changed (e.g. not after a wrong
  /// code), so screens are not rebuilt for nothing.
  Future<T> _quietly<T>(Future<T> Function() step) async {
    final signedInBefore = isSignedIn;
    final resettingBefore = _resetting;
    _quiet = true;
    try {
      return await step();
    } finally {
      _quiet = false;
      if (isSignedIn != signedInBefore || _resetting != resettingBefore) {
        notifyListeners();
      }
    }
  }

  final SupabaseClient _client;

  /// On the phone, admin accounts are not allowed in (SPEC section 2).
  final bool blockAdmins;

  late final StreamSubscription<AuthState> _sub;
  bool _resetting = false;

  GoTrueClient get _auth => _client.auth;

  @override
  bool get isSignedIn => _auth.currentSession != null;

  @override
  String? get currentUserId => isSignedIn ? _auth.currentUser?.id : null;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  String? get currentFirstName =>
      _auth.currentUser?.userMetadata?['first_name'] as String?;

  @override
  bool get isResettingPassword => _resetting;

  /// When the app opens with a saved sign-in: sign admins out on the phone.
  /// Without internet the check is skipped (the next sign-in checks again).
  Future<void> checkSavedSignIn() async {
    if (!blockAdmins || !isSignedIn) return;
    try {
      if (await _isAdmin()) await _auth.signOut();
    } catch (_) {
      // No internet: keep the saved sign-in.
    }
  }

  @override
  Future<bool> isEmailTaken(String email) => _run(
    () async =>
        (await _client.rpc<dynamic>(
          'email_is_taken',
          params: {'p_email': email.trim()},
        )) ==
        true,
  );

  @override
  Future<void> signUp(SignUpDetails d) => _run(() async {
    final res = await _auth.signUp(
      email: d.email.trim(),
      password: d.password,
      data: {
        'first_name': d.firstName.trim(),
        'middle_name': d.middleName.trim(),
        'last_name': d.lastName.trim(),
        'contact_number': d.contactNumber,
      },
    );
    // Supabase hides whether an email is taken: for a confirmed account
    // it answers with a user that has no sign-in methods.
    if (res.user?.identities?.isEmpty ?? false) {
      throw const AuthFailure(
        'An account with this email already exists. Log in instead.',
      );
    }
  });

  @override
  Future<void> verifySignUpCode(String email, String code) => _quietly(
    () => _run(() async {
      await _auth.verifyOTP(
        email: email.trim(),
        token: code,
        type: OtpType.signup,
      );
      await _blockAdmin();
    }),
  );

  @override
  Future<void> resendSignUpCode(String email) =>
      _run(() => _auth.resend(email: email.trim(), type: OtpType.signup));

  @override
  Future<SignInResult> signIn(String email, String password) async {
    try {
      await _quietly(
        () => _run(() async {
          await _auth.signInWithPassword(
            email: email.trim(),
            password: password,
          );
          await _blockAdmin();
        }),
      );
      return SignInResult.signedIn;
    } on _NotConfirmed {
      await resendSignUpCode(email);
      return SignInResult.needsCode;
    }
  }

  @override
  Future<void> sendResetCode(String email) =>
      _run(() => _auth.resetPasswordForEmail(email.trim()));

  @override
  Future<void> verifyResetCode(String email, String code) => _quietly(
    () => _run(() async {
      // Once the code is right the user is signed in, but must still
      // choose a new password before going anywhere else.
      _resetting = true;
      try {
        await _auth.verifyOTP(
          email: email.trim(),
          token: code,
          type: OtpType.recovery,
        );
        await _blockAdmin();
      } catch (_) {
        _resetting = false;
        rethrow;
      }
    }),
  );

  @override
  Future<void> setNewPassword(String password) => _quietly(
    () => _run(() async {
      await _auth.updateUser(UserAttributes(password: password));
      _resetting = false;
    }),
  );

  @override
  Future<void> cancelReset() async {
    _resetting = false;
    await signOut();
  }

  @override
  Future<void> sendPinCode() => _run(() async {
    final email = currentEmail;
    if (email == null) throw const AuthFailure(AuthMessages.somethingWrong);
    // Sent with Supabase's "Magic Link" email, whose template shows the code.
    await _auth.signInWithOtp(email: email, shouldCreateUser: false);
  });

  @override
  Future<void> verifyPinCode(String code) => _quietly(
    () => _run(() async {
      final email = currentEmail;
      if (email == null) throw const AuthFailure(AuthMessages.somethingWrong);
      await _auth.verifyOTP(email: email, token: code, type: OtpType.email);
    }),
  );

  @override
  Future<void> changePassword(String current, String newPassword) => _quietly(
    () => _run(() async {
      final email = currentEmail;
      if (email == null) {
        throw const AuthFailure(AuthMessages.somethingWrong);
      }
      // Signing in again checks the current password (and counts as a
      // fresh sign-in for Supabase's "secure password change").
      try {
        await _auth.signInWithPassword(email: email, password: current);
      } on AuthException catch (e) {
        if (e.code == 'invalid_credentials') {
          throw const AuthFailure(AuthMessages.wrongCurrentPassword);
        }
        rethrow;
      }
      await _auth.updateUser(UserAttributes(password: newPassword));
    }),
  );

  /// The address the account is moving to (between asking and the code).
  String? _pendingEmail;

  @override
  Future<void> startEmailChange(String newEmail) async {
    try {
      await _run(() async {
        await _auth.updateUser(UserAttributes(email: newEmail.trim()));
        _pendingEmail = newEmail.trim().toLowerCase();
      });
    } on AuthFailure catch (e) {
      if (e.message == AuthMessages.emailTaken) {
        throw const AuthFailure(AuthMessages.emailTakenForChange);
      }
      rethrow;
    }
  }

  @override
  Future<bool> verifyEmailChange(String sentTo, String code) => _run(() async {
    await _auth.verifyOTP(
      email: sentTo.trim(),
      token: code,
      type: OtpType.emailChange,
    );
    // Done when no email change is waiting any more (the account's email
    // is the new one); otherwise the other address's code is still needed.
    final user = (await _auth.getUser()).user;
    final waiting = user?.newEmail;
    final done =
        user != null &&
        (waiting == null || waiting.isEmpty) &&
        (_pendingEmail == null || user.email?.toLowerCase() == _pendingEmail);
    if (done) {
      _pendingEmail = null;
      try {
        await _auth.refreshSession();
      } catch (_) {
        // The new email shows after the next refresh anyway.
      }
      notifyListeners();
    }
    return done;
  });

  @override
  Future<void> resendEmailChange(String newEmail) => _run(
    () => _auth.resend(email: newEmail.trim(), type: OtpType.emailChange),
  );

  @override
  Future<void> deleteAccount(String password) => _run(() async {
    try {
      await _client.functions
          .invoke('delete-account', body: {'password': password})
          .timeout(const Duration(seconds: 45));
    } on FunctionException catch (e) {
      // Status 0 = the request never reached the server.
      if (e.status == 0) throw const AuthFailure(AuthMessages.noInternet);
      final details = e.details;
      throw AuthFailure(
        details is Map && details['message'] is String
            ? details['message'] as String
            : AuthMessages.somethingWrong,
      );
    }
  });

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // Offline: Supabase still forgets the sign-in on this phone.
    }
    notifyListeners();
  }

  Future<bool> _isAdmin() async =>
      (await _client.rpc<dynamic>('is_admin')) == true;

  Future<void> _blockAdmin() async {
    if (!blockAdmins) return;
    final bool admin;
    try {
      admin = await _isAdmin();
    } catch (_) {
      // Could not check: do not let an unchecked account in.
      _resetting = false;
      await _auth.signOut();
      rethrow;
    }
    if (admin) {
      _resetting = false;
      await _auth.signOut();
      throw const AuthFailure(AuthMessages.adminOnPhone);
    }
  }

  /// Runs a Supabase call and turns its errors into plain words.
  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AuthFailure {
      rethrow;
    } on AuthRetryableFetchException {
      throw const AuthFailure(AuthMessages.noInternet);
    } on AuthException catch (e) {
      if (e.code == 'email_not_confirmed') throw _NotConfirmed();
      throw AuthFailure(messageFor(e.code, e.message));
    } on PostgrestException {
      throw const AuthFailure(AuthMessages.somethingWrong);
    } catch (e) {
      // e.g. no internet (the phone could not reach the server).
      final text = e.toString().toLowerCase();
      if (text.contains('socket') ||
          text.contains('clientexception') ||
          text.contains('failed host lookup')) {
        throw const AuthFailure(AuthMessages.noInternet);
      }
      throw const AuthFailure(AuthMessages.somethingWrong);
    }
  }

  /// Plain words for Supabase's error codes.
  @visibleForTesting
  static String messageFor(String? code, String serverMessage) {
    switch (code) {
      case 'invalid_credentials':
        return 'Wrong email or password.';
      case 'otp_expired':
        return 'That code is wrong or has expired. '
            'Check the email or tap "Resend code".';
      case 'over_email_send_rate_limit':
        return 'Too many emails. Please wait a minute and try again.';
      case 'over_request_rate_limit':
        return 'Too many tries. Please wait a few minutes and try again.';
      case 'user_already_exists':
      case 'email_exists':
        return 'An account with this email already exists. Log in instead.';
      case 'weak_password':
        return 'That password is too weak. Follow the password rules.';
      case 'same_password':
        return 'Your new password must be different from the old one.';
      case 'email_address_invalid':
        return 'That email address cannot be used. Try another one.';
      case 'signup_disabled':
        return 'Sign up is turned off right now.';
    }
    if (serverMessage.toLowerCase().contains('token has expired')) {
      return 'That code is wrong or has expired. '
          'Check the email or tap "Resend code".';
    }
    return AuthMessages.somethingWrong;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

class _NotConfirmed implements Exception {}
