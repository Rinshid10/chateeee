import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_dimens.dart';

export 'app_colors.dart';
export 'app_dimens.dart';

/// Light and dark Material 3 themes built from the Figma tokens.
abstract final class AppTheme {
  /// Widget tests set this so no font is fetched over the network.
  @visibleForTesting
  static bool useSystemFont = false;

  static ThemeData get light => _build(AppColors.light, Brightness.light);
  static ThemeData get dark => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors c, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primaryContainer,
      onPrimaryContainer: c.onPrimaryContainer,
      secondary: c.accent,
      onSecondary: c.surface,
      error: c.error,
      onError: c.surface,
      surface: c.background,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      surfaceContainerLowest: c.surface,
      surfaceContainerLow: c.surface,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.surfaceContainer,
      surfaceContainerHighest: c.surfaceContainer,
      outline: c.outline,
      outlineVariant: c.outline,
      shadow: c.shadow,
    );

    final textTheme = _textTheme(c);
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: c.outline),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      extensions: [c],
      textTheme: textTheme,
      iconTheme: IconThemeData(color: c.textPrimary, size: 24, weight: 600),
      dividerTheme: DividerThemeData(color: c.outline, thickness: 1, space: 1),
      splashFactory: InkSparkle.splashFactory,
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.primary.withValues(alpha: 0.3),
        selectionHandleColor: c.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        hintStyle: textTheme.bodyLarge?.copyWith(color: c.textSecondary),
        errorStyle: textTheme.titleSmall?.copyWith(color: c.error),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 17,
        ),
        constraints: const BoxConstraints(minHeight: AppSizes.textField),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        disabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: c.primary, width: 1.5),
        ),
        errorBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: c.error),
        ),
        focusedErrorBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: c.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.surfaceContainer,
          disabledForegroundColor: c.textSecondary,
          minimumSize: const Size.fromHeight(AppSizes.control),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: textTheme.labelLarge,
          minimumSize: const Size(AppSizes.control, AppSizes.control),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.textPrimary,
        contentTextStyle: textTheme.titleSmall?.copyWith(color: c.background),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyLarge?.copyWith(color: c.textSecondary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
    );
  }

  /// Inter, with the sizes, line heights and tracking used in the design.
  static TextTheme _textTheme(AppColors c) {
    TextStyle style(
      double size,
      double lineHeight,
      FontWeight weight, [
      double spacing = 0,
      Color? color,
    ]) {
      final base = TextStyle(
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        letterSpacing: spacing,
        color: color ?? c.textPrimary,
      );
      return useSystemFont ? base : GoogleFonts.inter(textStyle: base);
    }

    const regular = FontWeight.w400;
    const medium = FontWeight.w500;
    const semiBold = FontWeight.w600;

    return TextTheme(
      // App name, auth headings.
      headlineLarge: style(28, 34, semiBold, -0.4),
      // Profile name.
      headlineSmall: style(24, 30, semiBold, -0.25),
      // Screen titles.
      titleLarge: style(22, 28, semiBold, -0.2),
      // Names in lists and headers.
      titleMedium: style(16, 22, semiBold),
      // Field labels and helper text.
      titleSmall: style(14, 18, medium, 0.1),
      // Messages, previews, body copy.
      bodyLarge: style(16, 24, regular),
      bodyMedium: style(14, 20, regular),
      // Buttons.
      labelLarge: style(16, 20, medium),
      // Timestamps, navigation labels, badges.
      labelSmall: style(12, 16, medium, 0.2),
      labelMedium: style(12, 16, medium, 0.2),
    );
  }
}

extension AppThemeContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
