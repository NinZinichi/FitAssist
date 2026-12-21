import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/domain/auth_repository.dart';

/// The signed-in account may not use the Web Admin any more (signed out, or
/// another admin deleted it).
class AdminAccessLost extends AuthFailure {
  const AdminAccessLost(super.message);
}

/// Runs a server call and turns every problem into an [AuthFailure] with
/// plain words. [explain] gives the words for a database refusal the page
/// knows about; null = the general message.
Future<T> adminCall<T>(
  Future<T> Function() call, {
  String? Function(PostgrestException e)? explain,
}) async {
  try {
    return await call();
  } on AuthFailure {
    rethrow;
  } on PostgrestException catch (e) {
    if (e.code == '42501') {
      throw const AdminAccessLost('This account is not an admin any more.');
    }
    throw AuthFailure(explain?.call(e) ?? AuthMessages.somethingWrong);
  } catch (e) {
    final text = e.toString().toLowerCase();
    if (text.contains('socket') ||
        text.contains('clientexception') ||
        text.contains('failed host lookup') ||
        text.contains('failed to fetch')) {
      throw const AuthFailure(AuthMessages.noInternet);
    }
    throw const AuthFailure(AuthMessages.somethingWrong);
  }
}
