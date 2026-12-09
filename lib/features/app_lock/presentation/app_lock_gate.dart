import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../application/app_lock_controller.dart';
import 'pin_pad.dart';

/// Sits above every screen and covers the app with the MPIN screen while it
/// is locked. Locks again after the app has been in the background a while.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  /// Time in the background after which the MPIN is asked for again.
  static const backgroundGrace = Duration(seconds: 30);

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final leftAt = _leftAt;
      _leftAt = null;
      if (leftAt != null &&
          DateTime.now().difference(leftAt) >= AppLockGate.backgroundGrace) {
        ref.read(appLockProvider.notifier).lock();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    final covered = !lock.ready || lock.locked;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Keep the app alive underneath, but out of reach while covered.
        ExcludeFocus(
          excluding: covered,
          child: ExcludeSemantics(
            excluding: covered,
            child: IgnorePointer(ignoring: covered, child: widget.child),
          ),
        ),
        if (!lock.ready)
          ColoredBox(color: context.colors.background)
        else if (lock.locked)
          const _LockScreen(),
      ],
    );
  }
}

class _LockScreen extends ConsumerWidget {
  const _LockScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final controller = ref.read(appLockProvider.notifier);

    return Material(
      color: colors.background,
      child: SafeArea(
        child: PinPad(
          title: 'Enter your MPIN',
          subtitle: 'radiooooyeeee is locked.',
          onCompleted: (pin) => pinCheckMessage(controller.check(pin)),
          footer: TextButton(
            onPressed: controller.forgetAndSignOut,
            child: const Text('Forgot MPIN? Log out'),
          ),
        ),
      ),
    );
  }
}

/// Words shown under the dots for the result of a try; null when correct.
String? pinCheckMessage(PinCheck result) => switch (result) {
  PinCheck.correct => null,
  PinCheck.wrong => "That MPIN isn't right. Try again.",
  PinCheck.tooManyAttempts =>
    'Too many tries. Wait ${AppLockController.cooldown.inSeconds} '
        'seconds and try again.',
};
