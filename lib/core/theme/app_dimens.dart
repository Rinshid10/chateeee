/// Spacing, radius and size values used across the Figma file.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

abstract final class AppRadius {
  /// Buttons, fields, cards and message bubbles.
  static const double md = 16;

  /// The logo tile.
  static const double lg = 24;

  /// Pills and circles.
  static const double full = 9999;
}

abstract final class AppSizes {
  /// Minimum touch target and control height.
  static const double control = 48;
  static const double textField = 56;

  /// Content never grows wider than this on large screens.
  static const double maxContentWidth = 448;

  /// Widest a message bubble gets.
  static const double maxBubbleWidth = 312;

  static const double avatarSm = 36;
  static const double avatarHeader = 40;
  static const double avatarMd = 48;
  static const double avatarLg = 96;
}
