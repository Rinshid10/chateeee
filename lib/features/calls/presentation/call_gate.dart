import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_avatar.dart';
import '../application/call_controller.dart';
import '../data/call_media.dart';

/// Sits above every screen, listens for incoming calls and covers the app
/// with the call screen while a call is ringing or in progress.
class CallGate extends ConsumerWidget {
  const CallGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inCall = ref.watch(
      callProvider.select((call) => call.phase != CallPhase.idle),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: inCall,
          child: ExcludeSemantics(
            excluding: inCall,
            child: IgnorePointer(ignoring: inCall, child: child),
          ),
        ),
        if (inCall) const CallScreen(),
      ],
    );
  }
}

class CallScreen extends ConsumerWidget {
  const CallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final text = context.text;
    final call = ref.watch(callProvider);
    final controller = ref.read(callProvider.notifier);
    final peer = call.peer;
    final name = peer?.displayName ?? '';

    final Widget status = switch (call.phase) {
      CallPhase.outgoing => const Text('Ringing…'),
      CallPhase.incoming => Text(
        call.video ? 'Incoming video call' : 'Incoming voice call',
      ),
      CallPhase.connecting => const Text('Connecting…'),
      CallPhase.active => _CallClock(since: call.connectedAt ?? DateTime.now()),
      _ => Text(call.message ?? 'Call ended'),
    };

    final List<Widget> actions = switch (call.phase) {
      CallPhase.incoming => [
        _CallButton(
          label: 'Decline',
          icon: Icons.call_end,
          background: colors.error,
          foreground: colors.surface,
          onTap: controller.hangUp,
        ),
        _CallButton(
          label: 'Answer',
          icon: call.video ? Icons.videocam : Icons.call,
          background: colors.primary,
          foreground: colors.onPrimary,
          onTap: controller.accept,
        ),
      ],
      CallPhase.ended => const [],
      _ => [
        _CallButton(
          label: call.muted ? 'Unmute' : 'Mute',
          icon: call.muted ? Icons.mic_off : Icons.mic_none,
          background: call.muted ? colors.primary : colors.surface,
          foreground: call.muted ? colors.onPrimary : colors.textPrimary,
          outlined: !call.muted,
          onTap: controller.toggleMute,
        ),
        _CallButton(
          label: 'End call',
          icon: Icons.call_end,
          background: colors.error,
          foreground: colors.surface,
          onTap: controller.hangUp,
        ),
        if (call.video)
          _CallButton(
            label: call.cameraOn ? 'Camera off' : 'Camera on',
            icon: call.cameraOn ? Icons.videocam_outlined : Icons.videocam_off,
            background: call.cameraOn ? colors.surface : colors.primary,
            foreground: call.cameraOn ? colors.textPrimary : colors.onPrimary,
            outlined: call.cameraOn,
            onTap: controller.toggleCamera,
          ),
        // A browser has one camera and picks the output device itself.
        if (call.video && !kIsWeb)
          _CallButton(
            label: 'Flip',
            icon: Icons.cameraswitch_outlined,
            background: colors.surface,
            foreground: colors.textPrimary,
            outlined: true,
            onTap: controller.switchCamera,
          ),
        if (!call.video && !kIsWeb)
          _CallButton(
            label: call.speaker ? 'Speaker off' : 'Speaker',
            icon: call.speaker ? Icons.volume_up : Icons.volume_up_outlined,
            background: call.speaker ? colors.primary : colors.surface,
            foreground: call.speaker ? colors.onPrimary : colors.textPrimary,
            outlined: !call.speaker,
            onTap: controller.toggleSpeaker,
          ),
      ],
    };

    // Ringing in and the closing notice look the same for both kinds of call.
    if (call.video &&
        call.phase != CallPhase.incoming &&
        call.phase != CallPhase.ended) {
      final media = ref.watch(callMediaProvider);
      final active = call.phase == CallPhase.active;
      final Widget cameraOff = Center(
        child: Icon(Icons.videocam_off, color: colors.textSecondary),
      );

      return Material(
        color: colors.background,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                Text(
                  name,
                  style: text.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Semantics(
                  liveRegion: true,
                  child: DefaultTextStyle.merge(
                    style: text.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                    child: status,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: ColoredBox(
                      color: colors.surfaceContainer,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Until the other person is there, show ourselves.
                          if (active)
                            media.remoteView()
                          else if (!call.mediaReady)
                            const SizedBox.shrink()
                          else if (call.cameraOn)
                            media.localView()
                          else
                            cameraOff,
                          if (active)
                            Positioned(
                              top: AppSpacing.sm,
                              right: AppSpacing.sm,
                              width: 96,
                              height: 128,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                                child: ColoredBox(
                                  color: colors.surface,
                                  child: call.cameraOn
                                      ? media.localView()
                                      : cameraOff,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  height: 92,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Four buttons share a narrow phone evenly.
                      for (final action in actions) Expanded(child: action),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: colors.background,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppAvatar(
                    name: name,
                    imageUrl: peer?.avatarUrl,
                    size: AppSizes.avatarLg,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    name,
                    style: text.titleLarge,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Semantics(
                    liveRegion: true,
                    child: DefaultTextStyle.merge(
                      style: text.bodyLarge?.copyWith(
                        color: colors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                      child: status,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg * 2),
                  // Kept at a fixed height so nothing jumps when the
                  // buttons go away at the end of the call.
                  SizedBox(
                    height: 92,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: actions,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round button with a caption underneath.
class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.outlined = false,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: background,
            shape: CircleBorder(
              side: outlined
                  ? BorderSide(color: colors.outline)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 64,
                child: Icon(icon, color: foreground, size: 28),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.text.labelSmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// How long the call has been connected, ticking every second.
class _CallClock extends StatefulWidget {
  const _CallClock({required this.since});

  final DateTime since;

  @override
  State<_CallClock> createState() => _CallClockState();
}

class _CallClockState extends State<_CallClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(formatClock(DateTime.now().difference(widget.since)));
  }
}
