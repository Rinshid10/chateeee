import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/profile.dart';
import '../../../core/supabase/supabase_providers.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(supabaseProvider)),
);

class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  static const _avatarBucket = 'avatars';

  Future<Profile> fetchProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .single();
    return Profile.fromJson(row);
  }

  Future<Profile> updateProfile({
    required String userId,
    String? name,
    String? about,
    String? avatarUrl,
  }) async {
    final row = await _client
        .from('profiles')
        .update({
          'name': ?name?.trim(),
          'about': ?about?.trim(),
          'avatar_url': ?avatarUrl,
        })
        .eq('id', userId)
        .select()
        .single();
    return Profile.fromJson(row);
  }

  /// Uploads an avatar image to `avatars/<user id>/…` and returns its public
  /// URL. A new file name is used each time so cached images refresh.
  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    required String extension,
  }) async {
    final ext = extension.toLowerCase().replaceAll('.', '');
    final safeExt = const {'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(ext)
        ? ext
        : 'jpg';
    final path =
        '$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

    await _client.storage
        .from(_avatarBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: 'image/${safeExt == 'jpg' ? 'jpeg' : safeExt}',
            upsert: true,
          ),
        );
    return _client.storage.from(_avatarBucket).getPublicUrl(path);
  }

  /// Other users whose name matches [query]; all other users when empty.
  Future<List<Profile>> searchUsers({
    required String currentUserId,
    required String query,
  }) async {
    var request = _client.from('profiles').select().neq('id', currentUserId);

    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final escaped = trimmed
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      request = request.ilike('name', '%$escaped%');
    }

    final rows = await request.order('name').limit(50);
    return rows.map(Profile.fromJson).toList();
  }

  Future<void> touchLastSeen() => _client.rpc('touch_last_seen');
}
