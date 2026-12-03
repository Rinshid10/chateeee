import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(supabaseProvider)),
);

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  /// Creates an account. Returns `true` when the user is signed in straight
  /// away, or `false` when they must confirm their email first.
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'name': name.trim()},
    );
    return response.session != null;
  }

  Future<void> signIn({required String email, required String password}) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> resendConfirmation(String email) {
    return _client.auth.resend(type: OtpType.signup, email: email.trim());
  }

  Future<void> signOut() => _client.auth.signOut();
}
