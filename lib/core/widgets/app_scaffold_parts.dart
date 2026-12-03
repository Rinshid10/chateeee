import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme/app_theme.dart';

/// Keeps content centred and no wider than the design's 448px on big screens.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.shrinkWrap = false});

  final Widget child;

  /// Take only the child's height (for bars) instead of filling the space.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: shrinkWrap ? 1 : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
        child: child,
      ),
    );
  }
}

/// 48px round back button with the design's arrow.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Back',
      onPressed: onPressed,
      constraints: const BoxConstraints.tightFor(
        width: AppSizes.control,
        height: AppSizes.control,
      ),
      icon: Icon(Symbols.arrow_back, color: context.colors.textPrimary),
    );
  }
}

/// White rounded card with a hairline border (Profile and Settings).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      side: BorderSide(color: colors.outline),
    );

    return Material(
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(17),
          child: child,
        ),
      ),
    );
  }
}

/// The design's 48×28 switch.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onChanged != null;
    const duration = Duration(milliseconds: 180);

    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          // 48px tall touch target around the 28px track.
          child: SizedBox(
            width: 48,
            height: AppSizes.control,
            child: Center(
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.easeOut,
                width: 48,
                height: 28,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: value ? colors.switchOnTrack : colors.switchOffTrack,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  border: Border.all(
                    color: value ? colors.switchOnTrack : colors.switchOffThumb,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                ),
                child: AnimatedAlign(
                  duration: duration,
                  curve: Curves.easeOut,
                  alignment: value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: duration,
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: value
                          ? colors.switchOnThumb
                          : colors.switchOffThumb,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
