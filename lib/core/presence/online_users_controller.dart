import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_providers.dart';

/// Ids of users who currently have the app open, via Realtime Presence.
///
/// The signed-in user is tracked on a shared channel while this provider is
/// alive; the channel is removed when the user signs out.
final onlineUsersProvider =
    NotifierProvider<OnlineUsersController, Set<String>>(
      OnlineUsersController.new,
    );

/// Whether a single user is online. Rebuilds only when that answer changes.
final isUserOnlineProvider = Provider.family<bool, String>(
  (ref, userId) =>
      ref.watch(onlineUsersProvider.select((ids) => ids.contains(userId))),
);

class OnlineUsersController extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const {};

    final client = ref.watch(supabaseProvider);
    final channel = client.channel('online-users');

    void sync() {
      final ids = <String>{};
      for (final entry in channel.presenceState()) {
        for (final presence in entry.presences) {
          final id = presence.payload['user_id'];
          if (id is String) ids.add(id);
        }
      }
      if (ref.mounted) state = ids;
    }

    channel
        .onPresenceSync((_) => sync())
        .onPresenceJoin((_) => sync())
        .onPresenceLeave((_) => sync())
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(channel.track({'user_id': userId}));
          }
        });

    ref.onDispose(() => unawaited(client.removeChannel(channel)));
    return const {};
  }
}
