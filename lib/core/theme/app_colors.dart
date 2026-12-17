import 'package:material_ui/material_ui.dart';

/// Colors taken from the HTML mockup (fitassist_mobile_app.html).
/// The mockup is used for colors and layout only; SPEC.md decides features.
abstract final class AppColors {
  /// Screen background (mockup #0A0A0A).
  static const background = Color(0xFF0A0A0A);

  /// Cards and panels (mockup #111111).
  static const card = Color(0xFF111111);

  /// Slightly lighter cards, e.g. inputs (mockup #141414).
  static const cardAlt = Color(0xFF141414);

  /// Lines around cards (Tailwind neutral-800, the mockup's most used border).
  static const border = Color(0xFF262626);

  /// Lines around inputs (Tailwind neutral-700).
  static const borderStrong = Color(0xFF404040);

  /// Main accent: buttons, highlights, active items (mockup #FACC15).
  static const accent = Color(0xFFFACC15);

  /// Darker accent for pressed buttons (mockup #EAB308).
  static const accentDark = Color(0xFFEAB308);

  /// Text on top of the yellow accent (mockup #111111).
  static const onAccent = Color(0xFF111111);

  /// Main text.
  static const text = Color(0xFFFFFFFF);

  /// Secondary text (Tailwind neutral-400).
  static const textMuted = Color(0xFFA3A3A3);

  /// Faint text, e.g. hints (Tailwind neutral-500).
  static const textFaint = Color(0xFF737373);

  /// Errors (mockup #EF4444).
  static const error = Color(0xFFEF4444);

  /// Success, e.g. check marks (Tailwind emerald-400).
  static const success = Color(0xFF34D399);
}
