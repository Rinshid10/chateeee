/// Build-time configuration.
///
/// Values come from `--dart-define` (or `--dart-define-from-file=env.json`)
/// and fall back to the project defaults below, so this is the only place in
/// the app that knows the Supabase URL and key.
///
/// Only the publishable (anon) key belongs here. Never put the `service_role`
/// key in the app.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://pyvpayjoswznclsplihr.supabase.co',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_scR7IDA7wNs2ko56TMfzvQ_G3tkGMTq',
  );
}
