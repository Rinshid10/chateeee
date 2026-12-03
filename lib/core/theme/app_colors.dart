import 'package:flutter/material.dart';

/// Colour roles taken from the Figma file. Widgets read these through
/// `context.colors`; no widget hard-codes a colour.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceContainer,
    required this.outline,
    required this.textPrimary,
    required this.textSecondary,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.accent,
    required this.online,
    required this.error,
    required this.switchOffTrack,
    required this.switchOffThumb,
    required this.switchOnTrack,
    required this.switchOnThumb,
    required this.shadow,
  });

  /// Screen background.
  final Color background;

  /// Bars, cards, text fields and received message bubbles.
  final Color surface;

  /// Search field, message field, avatar placeholder and date chip.
  final Color surfaceContainer;

  /// Borders and dividers.
  final Color outline;

  final Color textPrimary;

  /// Subtitles, placeholders, timestamps and inactive navigation items.
  final Color textSecondary;

  /// Primary button, sent bubble, unread badge and online dot.
  final Color primary;
  final Color onPrimary;

  /// Active navigation pill and the logo tile.
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// Emphasised text on the background: "Online", unread time, read ticks.
  final Color accent;

  /// The small "online" dot on avatars.
  final Color online;

  final Color error;

  final Color switchOffTrack;

  /// Thumb and border of a switch that is off.
  final Color switchOffThumb;
  final Color switchOnTrack;
  final Color switchOnThumb;

  final Color shadow;

  /// Light palette (Figma "… (Light)" frames).
  static const light = AppColors(
    background: Color(0xFFFAFBF9),
    surface: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFF0F1ED),
    outline: Color(0xFFE1E3DF),
    textPrimary: Color(0xFF1C1F1D),
    textSecondary: Color(0xFF566159),
    primary: Color(0xFF3E9B6E),
    onPrimary: Color(0xFF002112),
    primaryContainer: Color(0xFFE8FFEE),
    onPrimaryContainer: Color(0xFF002112),
    accent: Color(0xFF006C45),
    online: Color(0xFF3E9B6E),
    error: Color(0xFFBA1A1A),
    switchOffTrack: Color(0xFFE8ECE9),
    switchOffThumb: Color(0xFF757875),
    switchOnTrack: Color(0xFF3E9B6E),
    switchOnThumb: Color(0xFF002112),
    shadow: Color(0x1A000000),
  );

  /// Dark palette (Figma "… (Dark)" frames). The design only shows the dark
  /// switch in its "on" state; the "off" colours follow the same pattern as
  /// the light theme.
  static const dark = AppColors(
    background: Color(0xFF101412),
    surface: Color(0xFF1B211E),
    surfaceContainer: Color(0xFF232624),
    outline: Color(0xFF28332C),
    textPrimary: Color(0xFFE8ECE9),
    textSecondary: Color(0xFFA3AEA5),
    primary: Color(0xFF6FCF97),
    onPrimary: Color(0xFF002112),
    primaryContainer: Color(0xFF005233),
    onPrimaryContainer: Color(0xFFBFFFD8),
    accent: Color(0xFF6FCF97),
    online: Color(0xFF3E9B6E),
    error: Color(0xFFFFB4AB),
    switchOffTrack: Color(0xFF232624),
    switchOffThumb: Color(0xFFA3AEA5),
    switchOnTrack: Color(0xFF6FCF97),
    switchOnThumb: Color(0xFF002112),
    shadow: Color(0x1A000000),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceContainer: mix(surfaceContainer, other.surfaceContainer),
      outline: mix(outline, other.outline),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      primary: mix(primary, other.primary),
      onPrimary: mix(onPrimary, other.onPrimary),
      primaryContainer: mix(primaryContainer, other.primaryContainer),
      onPrimaryContainer: mix(onPrimaryContainer, other.onPrimaryContainer),
      accent: mix(accent, other.accent),
      online: mix(online, other.online),
      error: mix(error, other.error),
      switchOffTrack: mix(switchOffTrack, other.switchOffTrack),
      switchOffThumb: mix(switchOffThumb, other.switchOffThumb),
      switchOnTrack: mix(switchOnTrack, other.switchOnTrack),
      switchOnThumb: mix(switchOnThumb, other.switchOnThumb),
      shadow: mix(shadow, other.shadow),
    );
  }
}
