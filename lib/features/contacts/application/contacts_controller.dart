import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/profile.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../profile/data/profile_repository.dart';

/// Users matching a search query (all other users when the query is empty).
/// The screen debounces typing before changing the query.
final contactsSearchProvider = FutureProvider.autoDispose
    .family<List<Profile>, String>((ref, query) {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref
          .watch(profileRepositoryProvider)
          .searchUsers(currentUserId: userId, query: query);
    });
