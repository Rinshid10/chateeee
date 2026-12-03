import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/profile.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../data/profile_repository.dart';

final myProfileProvider = AsyncNotifierProvider<MyProfileController, Profile?>(
  MyProfileController.new,
);

/// The signed-in user's own profile, with save and avatar upload.
class MyProfileController extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return null;
    return ref.watch(profileRepositoryProvider).fetchProfile(userId);
  }

  Future<void> save({required String name, required String about}) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    final updated = await ref
        .read(profileRepositoryProvider)
        .updateProfile(userId: userId, name: name, about: about);
    if (ref.mounted) state = AsyncData(updated);
  }

  Future<void> updateAvatar({
    required Uint8List bytes,
    required String extension,
  }) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    final repository = ref.read(profileRepositoryProvider);
    final url = await repository.uploadAvatar(
      userId: userId,
      bytes: bytes,
      extension: extension,
    );
    final updated = await repository.updateProfile(
      userId: userId,
      avatarUrl: url,
    );
    if (ref.mounted) state = AsyncData(updated);
  }
}
