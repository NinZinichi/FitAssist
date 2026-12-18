import 'package:material_ui/material_ui.dart';

/// Colors taken from the HTML mockup (fitassist_mobile_app_updated.html),
/// which uses its "Aurora" theme: black, deep violet, steel blue and mint.
/// The mockup is used for colors and layout only; SPEC.md decides features.
abstract final class AppColors {
  /// Screen and card background (mockup: everything is pure black).
  static const background = Color(0xFF000000);

  /// Cards and panels: black too, set apart by their steel-blue line.
  static const card = Color(0xFF000000);

  /// Midnight indigo (mockup #06001A), e.g. text on the mint accent.
  static const midnight = Color(0xFF06001A);

  /// Deep violet (mockup #2F2464), start of the button fades.
  static const violet = Color(0xFF2F2464);

  /// Steel blue (mockup #5B92B8), middle of the button fades.
  static const steelBlue = Color(0xFF5B92B8);

  /// Mint aqua (mockup #B4E7DA): accent text, icons, chosen items,
  /// the line around a selected card or a field being typed in.
  static const accent = Color(0xFFB4E7DA);

  /// Lines around text inputs (mockup: steel blue at 32%). Cards, chips and
  /// buttons have no outline (decided 2026-12-18).
  static const border = Color(0x525B92B8);

  /// Plain fill for buttons that cannot use a gradient (the middle of
  /// [cardGradient] over black).
  static const buttonFill = Color(0xFF0D0A1E);

  /// Dividers between rows (mockup: steel blue at 25%).
  static const divider = Color(0x405B92B8);

  /// Bottom-nav line (mockup #1F1F1F).
  static const navBorder = Color(0xFF1F1F1F);

  /// Empty part of progress bars (Tailwind neutral-800).
  static const track = Color(0xFF262626);

  /// Main text, white progress bars, chosen bottom-nav item.
  static const text = Color(0xFFFFFFFF);

  /// Secondary text (Tailwind neutral-400).
  static const textMuted = Color(0xFFA3A3A3);

  /// Faint text, e.g. hints (Tailwind neutral-500).
  static const textFaint = Color(0xFF737373);

  /// Errors (mockup red-400 text, #EF4444 lines).
  static const error = Color(0xFFF87171);
  static const errorLine = Color(0xFFEF4444);

  /// Success, e.g. check marks (Tailwind emerald-400).
  static const success = Color(0xFF34D399);

  /// Main buttons (mockup "gold-gradient-btn" in Aurora):
  /// violet -> steel blue -> mint, white text.
  static const buttonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, steelBlue, accent],
    stops: [0, 0.55, 1],
  );

  /// Danger buttons such as Log Out (Allen, 2026-12-18): solid red fill.
  static const dangerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFDC2626), Color(0xFFB91C1C)],
  );

  /// Small filled chips and badges (mockup solid accent fills in Aurora).
  static const fillGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, steelBlue],
  );

  /// Big titles (mockup "text-gold-gradient" in Aurora):
  /// mint -> sky blue -> lavender.
  static const titleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, Color(0xFF7BB4D8), Color(0xFF9B8AE0)],
    stops: [0, 0.52, 1],
  );

  /// Highlighted cards (mockup "card-gradient" in Aurora).
  static const cardGradient = LinearGradient(
    begin: Alignment(-0.34, -0.94),
    end: Alignment(0.34, 0.94),
    colors: [Color(0xB8181234), Color(0xEB0A0718)],
  );

  /// Feature cards (mockup "card-gold-gradient" in Aurora).
  static const featureCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x7A2F2464), Color(0x385B92B8), Color(0xF20A0718)],
    stops: [0, 0.52, 1],
  );
}
