import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';

/// Initialises Supabase. The session is persisted on the device by
/// supabase_flutter, so the user stays signed in between launches.
Future<void> initSupabase() {
  return Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabaseAnonKey,
  );
}

final supabaseProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Emits on every auth change (sign in, sign out, token refresh).
final authStateProvider = StreamProvider<AuthState>(
  (ref) => ref.watch(supabaseProvider).auth.onAuthStateChange,
);

final sessionProvider = Provider<Session?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseProvider).auth.currentSession;
});

/// The signed-in user's id, or null when signed out.
final currentUserIdProvider = Provider<String?>(
  (ref) => ref.watch(sessionProvider)?.user.id,
);

/// The signed-in user's email, or an empty string.
final currentUserEmailProvider = Provider<String>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseProvider).auth.currentUser?.email ?? '';
});
