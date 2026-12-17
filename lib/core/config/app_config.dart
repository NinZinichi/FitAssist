/// App settings that come from env/dev.json when the app is built:
///   flutter run --dart-define-from-file=env/dev.json
/// env/dev.json is git-ignored; env/example.json shows what to fill in.
/// Only the Supabase address and the PUBLIC key belong here.
/// Never the service role key, the secret key, or the Gemini key.
abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublicKey = String.fromEnvironment(
    'SUPABASE_PUBLIC_KEY',
  );

  /// True when both values were given at build time.
  static bool get isComplete =>
      supabaseUrl.isNotEmpty && supabasePublicKey.isNotEmpty;
}
