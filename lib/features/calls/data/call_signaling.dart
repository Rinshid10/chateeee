import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';

/// Kinds of message two apps exchange to set up and end a call.
enum CallSignalType { invite, accept, offer, answer, ice, end }

/// One call set-up message.
@immutable
class CallSignal {
  const CallSignal({
    required this.type,
    required this.callId,
    required this.from,
    this.data = const {},
  });

  /// Reads a Realtime broadcast. The Supabase client sends our fields next
  /// to its own `type` and `event`; other clients nest them under `payload`.
  static CallSignal? fromBroadcast(Map<String, dynamic> message) {
    final inner = message['payload'];
    return fromPayload(
      inner is Map ? Map<String, dynamic>.from(inner) : message,
    );
  }

  static CallSignal? fromPayload(Map<String, dynamic> payload) {
    final type = CallSignalType.values
        .where((t) => t.name == payload[_kind])
        .firstOrNull;
    final callId = payload['call_id'];
    final from = payload['from'];
    if (type == null || callId is! String || from is! String) return null;
    final data = payload['data'];
    return CallSignal(
      type: type,
      callId: callId,
      from: from,
      data: data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }

  // Not `type`: the Supabase client overwrites that key when sending.
  static const _kind = 'signal';

  final CallSignalType type;
  final String callId;

  /// User id of the sender.
  final String from;
  final Map<String, dynamic> data;

  Map<String, dynamic> toPayload() => {
    _kind: type.name,
    'call_id': callId,
    'from': from,
    'data': data,
  };
}

/// Carries call set-up messages between two people.
///
/// Everyone listens on their own "inbox". To call someone you join their
/// inbox, and the whole call is negotiated there.
abstract class CallSignaling {
  /// Starts listening for calls to [userId].
  void listenInbox(String userId, void Function(CallSignal signal) onSignal);

  Future<void> stopInbox();

  /// Joins [peerId]'s inbox; completes once messages can be sent.
  Future<void> joinPeer(
    String peerId,
    void Function(CallSignal signal) onSignal,
  );

  Future<void> leavePeer();

  /// Sends on our own inbox ([onInbox], when we were called) or on the inbox
  /// of the person we are calling.
  Future<void> send(CallSignal signal, {required bool onInbox});
}

final callSignalingProvider = Provider<CallSignaling>(
  (ref) => SupabaseCallSignaling(ref.watch(supabaseProvider)),
);

/// Call set-up over Supabase Realtime broadcast. Nothing is stored.
class SupabaseCallSignaling implements CallSignaling {
  SupabaseCallSignaling(this._client);

  final SupabaseClient _client;
  RealtimeChannel? _inbox;
  RealtimeChannel? _peer;

  static const _event = 'call';

  RealtimeChannel _channel(
    String userId,
    void Function(CallSignal signal) onSignal,
  ) {
    return _client
        .channel('calls:$userId')
        .onBroadcast(
          event: _event,
          callback: (payload) {
            final signal = CallSignal.fromBroadcast(payload);
            if (signal != null) onSignal(signal);
          },
        );
  }

  @override
  void listenInbox(String userId, void Function(CallSignal signal) onSignal) {
    unawaited(stopInbox());
    _inbox = _channel(userId, onSignal)..subscribe();
  }

  @override
  Future<void> stopInbox() async {
    final channel = _inbox;
    _inbox = null;
    if (channel != null) await _client.removeChannel(channel);
  }

  @override
  Future<void> joinPeer(
    String peerId,
    void Function(CallSignal signal) onSignal,
  ) async {
    await leavePeer();
    final joined = Completer<void>();
    final channel = _channel(peerId, onSignal);
    _peer = channel;
    channel.subscribe((status, error) {
      if (joined.isCompleted) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        joined.complete();
      } else if (status != RealtimeSubscribeStatus.closed || error != null) {
        joined.completeError(error ?? StateError('Could not join the call.'));
      }
    });
    await joined.future.timeout(const Duration(seconds: 10));
  }

  @override
  Future<void> leavePeer() async {
    final channel = _peer;
    _peer = null;
    if (channel != null) await _client.removeChannel(channel);
  }

  @override
  Future<void> send(CallSignal signal, {required bool onInbox}) async {
    final channel = onInbox ? _inbox : _peer;
    if (channel == null) return;
    await channel.sendBroadcastMessage(
      event: _event,
      payload: signal.toPayload(),
    );
  }
}
