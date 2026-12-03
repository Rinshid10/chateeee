import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../data/pin_store.dart';

class AppLockState {
  const AppLockState({
    this.ready = false,
    this.hasPin = false,
    this.locked = false,
    this.retryAt,
  });

  /// False while the saved MPIN is still being looked up.
  final bool ready;
  final bool hasPin;
  final bool locked;

  /// Set after too many wrong tries: no more attempts until this time.
  final DateTime? retryAt;

  AppLockState copyWith({
    bool? hasPin,
    bool? locked,
    DateTime? retryAt,
    bool clearRetry = false,
  }) {
    return AppLockState(
      ready: ready,
      hasPin: hasPin ?? this.hasPin,
      locked: locked ?? this.locked,
      retryAt: clearRetry ? null : (retryAt ?? this.retryAt),
    );
  }
}

/// Result of typing an MPIN.
enum PinCheck { correct, wrong, tooManyAttempts }

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(
  AppLockController.new,
);

/// Optional MPIN lock for the signed-in user. The app locks when it starts
/// with a saved session and when it comes back after a while in the
/// background; signing in with a password counts as unlocked.
class AppLockController extends Notifier<AppLockState> {
  static const maxAttempts = 5;
  static const cooldown = Duration(seconds: 30);

  String? _userId;
  String? _stored;
  int _failures = 0;
  bool _wasSignedOut = false;

  @override
  AppLockState build() {
    final userId = ref.watch(currentUserIdProvider);
    _userId = userId;
    _stored = null;
    _failures = 0;

    if (userId == null) {
      _wasSignedOut = true;
      return const AppLockState(ready: true);
    }

    // Someone who has just typed their password is not asked for the MPIN too.
    final justSignedIn = _wasSignedOut;
    _wasSignedOut = false;
    unawaited(_load(userId, lock: !justSignedIn));
    return const AppLockState();
  }

  Future<void> _load(String userId, {required bool lock}) async {
    String? stored;
    try {
      stored = await ref.read(pinStoreProvider).read(userId);
    } catch (_) {
      // Storage unavailable: behave as if no MPIN is set.
    }
    if (!ref.mounted || _userId != userId) return;
    _stored = stored;
    state = AppLockState(
      ready: true,
      hasPin: stored != null,
      locked: stored != null && lock,
    );
  }

  Future<void> setPin(String pin) async {
    final userId = _userId;
    if (userId == null) return;
    final value = hashPin(pin);
    await ref.read(pinStoreProvider).write(userId, value);
    _stored = value;
    _failures = 0;
    state = const AppLockState(ready: true, hasPin: true);
  }

  Future<void> removePin() async {
    final userId = _userId;
    if (userId == null) return;
    await ref.read(pinStoreProvider).delete(userId);
    _stored = null;
    _failures = 0;
    state = const AppLockState(ready: true);
  }

  /// Checks a typed MPIN, counting wrong tries. A correct one unlocks.
  PinCheck check(String pin) {
    final stored = _stored;
    if (stored == null) return PinCheck.wrong;

    final retryAt = state.retryAt;
    if (retryAt != null) {
      if (DateTime.now().isBefore(retryAt)) return PinCheck.tooManyAttempts;
      state = state.copyWith(clearRetry: true);
    }

    if (verifyPin(pin, stored)) {
      _failures = 0;
      state = state.copyWith(locked: false, clearRetry: true);
      return PinCheck.correct;
    }

    _failures++;
    if (_failures >= maxAttempts) {
      _failures = 0;
      state = state.copyWith(retryAt: DateTime.now().add(cooldown));
      return PinCheck.tooManyAttempts;
    }
    return PinCheck.wrong;
  }

  /// Locks the app if an MPIN is set.
  void lock() {
    if (state.ready && state.hasPin && !state.locked) {
      state = state.copyWith(locked: true);
    }
  }

  /// Forgotten MPIN: forget it on this device and sign out, so the account
  /// password is needed to get back in.
  Future<void> forgetAndSignOut() async {
    final userId = _userId;
    if (userId != null) {
      try {
        await ref.read(pinStoreProvider).delete(userId);
      } catch (_) {}
    }
    await ref.read(authRepositoryProvider).signOut();
  }
}
