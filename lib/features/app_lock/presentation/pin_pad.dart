import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/theme/app_theme.dart';
import '../data/pin_store.dart';

/// Title, four dots and a number pad. Calls [onCompleted] with the digits once
/// all of them are typed; return a message to show it as an error, or null.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onCompleted,
    this.footer,
  });

  final String title;
  final String subtitle;
  final FutureOr<String?> Function(String pin) onCompleted;
  final Widget? footer;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  final _focus = FocusNode(debugLabel: 'PinPad');
  String _digits = '';
  String? _error;
  bool _busy = false;

  @override
  void didUpdateWidget(PinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new step (for example "confirm") starts with a clean slate.
    // The error stays: it may explain why the step changed.
    if (oldWidget.title != widget.title) _digits = '';
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add(String digit) async {
    if (_busy || _digits.length >= mpinLength) return;
    setState(() {
      _digits += digit;
      _error = null;
    });
    if (_digits.length < mpinLength) return;

    setState(() => _busy = true);
    // Let the last dot fill in before moving on.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final error = await widget.onCompleted(_digits);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _digits = '';
      _error = error;
    });
  }

  void _backspace() {
    if (_busy || _digits.isEmpty) return;
    setState(() => _digits = _digits.substring(0, _digits.length - 1));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    final character = event.character;
    if (character != null && RegExp(r'^[0-9]$').hasMatch(character)) {
      unawaited(_add(character));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;

    Widget key(String digit) => _PadKey(
      semanticLabel: digit,
      onTap: () => _add(digit),
      child: Text(digit, style: text.headlineSmall),
    );

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Symbols.lock,
                    size: 28,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  widget.title,
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  widget.subtitle,
                  style: text.bodyLarge?.copyWith(color: colors.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                Semantics(
                  label: '${_digits.length} of $mpinLength digits entered',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < mpinLength; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _digits.length
                                ? colors.primary
                                : colors.surfaceContainer,
                            border: Border.all(
                              color: i < _digits.length
                                  ? colors.primary
                                  : colors.outline,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                // Fixed height so the pad does not jump when an error shows.
                SizedBox(
                  height: 36,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      child: Text(
                        _error ?? '',
                        key: ValueKey(_error),
                        style: text.labelLarge?.copyWith(color: colors.error),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                ])
                  Row(children: [for (final d in row) Expanded(child: key(d))]),
                Row(
                  children: [
                    const Expanded(child: SizedBox()),
                    Expanded(child: key('0')),
                    Expanded(
                      child: _PadKey(
                        semanticLabel: 'Delete',
                        onTap: _backspace,
                        child: Icon(
                          Symbols.backspace,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.footer != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  widget.footer!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({
    required this.child,
    required this.onTap,
    required this.semanticLabel,
  });

  final Widget child;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Semantics(
        button: true,
        label: semanticLabel,
        excludeSemantics: true,
        child: Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: colors.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(height: 56, child: Center(child: child)),
          ),
        ),
      ),
    );
  }
}
