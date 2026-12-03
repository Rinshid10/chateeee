import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../application/app_lock_controller.dart';
import 'app_lock_gate.dart';
import 'pin_pad.dart';

enum MpinFlow { create, change, remove }

/// Opens the set / change / turn-off MPIN steps. Returns true when finished.
Future<bool> showMpinFlow(BuildContext context, MpinFlow flow) async {
  final done = await Navigator.of(
    context,
    rootNavigator: true,
  ).push<bool>(MaterialPageRoute(builder: (_) => MpinSetupScreen(flow: flow)));
  return done ?? false;
}

enum _Step { current, choose, confirm }

class MpinSetupScreen extends ConsumerStatefulWidget {
  const MpinSetupScreen({super.key, required this.flow});

  final MpinFlow flow;

  @override
  ConsumerState<MpinSetupScreen> createState() => _MpinSetupScreenState();
}

class _MpinSetupScreenState extends ConsumerState<MpinSetupScreen> {
  late _Step _step = widget.flow == MpinFlow.create
      ? _Step.choose
      : _Step.current;
  String _chosen = '';

  AppLockController get _controller => ref.read(appLockProvider.notifier);

  Future<String?> _onCompleted(String pin) async {
    switch (_step) {
      case _Step.current:
        final message = pinCheckMessage(_controller.check(pin));
        if (message != null) return message;
        if (widget.flow == MpinFlow.remove) {
          return _finish(_controller.removePin);
        }
        setState(() => _step = _Step.choose);
        return null;
      case _Step.choose:
        setState(() {
          _chosen = pin;
          _step = _Step.confirm;
        });
        return null;
      case _Step.confirm:
        if (pin != _chosen) {
          setState(() => _step = _Step.choose);
          return "Those didn't match. Choose your MPIN again.";
        }
        return _finish(() => _controller.setPin(pin));
    }
  }

  Future<String?> _finish(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      return friendlyError(error, fallback: "Couldn't save that. Try again.");
    }
    if (mounted) Navigator.of(context).pop(true);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (_step) {
      _Step.current => (
        'Enter your current MPIN',
        widget.flow == MpinFlow.remove
            ? 'This turns off the app lock.'
            : 'Then you can choose a new one.',
      ),
      _Step.choose => (
        widget.flow == MpinFlow.change ? 'Choose a new MPIN' : 'Create MPIN',
        'Pick 4 digits you will remember.',
      ),
      _Step.confirm => ('Confirm MPIN', 'Type the same 4 digits again.'),
    };

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: AppBackButton(
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            Expanded(
              child: PinPad(
                title: title,
                subtitle: subtitle,
                onCompleted: _onCompleted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
