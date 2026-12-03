import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Full-width primary button (Figma `button-primary` / `button-with-icon`).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Shows a spinner and blocks taps while work is in progress.
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final Widget child;
    if (isLoading) {
      child = SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: colors.onPrimary,
        ),
      );
    } else {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 22, color: colors.onPrimary),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      );
    }

    return FilledButton(
      // Keep the filled look while loading; just ignore taps.
      onPressed: isLoading ? () {} : onPressed,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        child: KeyedSubtree(key: ValueKey(isLoading), child: child),
      ),
    );
  }
}
