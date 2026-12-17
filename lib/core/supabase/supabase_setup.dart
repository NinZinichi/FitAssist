import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Connects the app to our Supabase project. Call once, before runApp.
Future<void> initSupabase() {
  return Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublicKey,
  );
}

/// The Supabase client, for any part of the app that needs the database.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Result of the start-up server check (shown only in test builds).
enum ServerCheck {
  /// Server answered "not allowed" to a signed-out visitor: the address
  /// and key are right AND the security rules keep strangers out.
  connectedAndProtected,

  /// Server gave data to a signed-out visitor: a security rule is missing.
  dataNotProtected,

  /// Server refused the key (wrong or old public key).
  badKey,

  /// Could not reach the server (no internet or wrong address).
  unreachable,
}

/// Asks for one food while signed out. A protected database must say no.
Future<ServerCheck> checkServer(SupabaseClient client) async {
  try {
    await client.from('foods').select('id').limit(1);
    return ServerCheck.dataNotProtected;
  } on PostgrestException catch (e) {
    // 42501 = "permission denied": we reached the database and it said no.
    if (e.code == '42501') return ServerCheck.connectedAndProtected;
    if (e.code == '401' || e.code == 'PGRST301') return ServerCheck.badKey;
    return ServerCheck.unreachable;
  } catch (_) {
    return ServerCheck.unreachable;
  }
}
