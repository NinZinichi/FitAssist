import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Connects the app to our Supabase project. Call once, before runApp.
/// Supabase keeps the sign-in on the phone, so users stay signed in.
Future<void> initSupabase() {
  return Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublicKey,
  );
}
