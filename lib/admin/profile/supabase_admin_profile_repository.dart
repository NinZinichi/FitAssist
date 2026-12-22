import 'package:supabase_flutter/supabase_flutter.dart';

import '../shell/admin_calls.dart';
import 'admin_profile_repository.dart';

/// The real server calls. The database lets everyone change only their own
/// profile row.
class SupabaseAdminProfileRepository implements AdminProfileRepository {
  SupabaseAdminProfileRepository(this._client);

  final SupabaseClient _client;

  /// Runs [call] with the account's id, only for an admin whose login was
  /// not ended in another browser.
  Future<T> _asAdmin<T>(Future<T> Function(String id) call) =>
      adminCall(() async {
        final id = _client.auth.currentUser?.id;
        if (id == null || await _client.rpc<dynamic>('is_admin') != true) {
          throw const AdminAccessLost(AdminAccessLost.text);
        }
        return call(id);
      });

  @override
  Future<AdminName> name() => _asAdmin((id) async {
    final row = await _client
        .from('profiles')
        .select('first_name, last_name')
        .eq('id', id)
        .single();
    return (
      first: row['first_name'] as String? ?? '',
      last: row['last_name'] as String? ?? '',
    );
  });

  @override
  Future<void> saveName(AdminName name) => _asAdmin(
    (id) => _client
        .from('profiles')
        .update({'first_name': name.first, 'last_name': name.last})
        .eq('id', id)
        .select('id')
        .single(), // Fails when nothing was saved.
  );
}
