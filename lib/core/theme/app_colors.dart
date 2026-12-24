import 'package:material_ui/material_ui.dart';

/// Colors taken from the HTML mockup (fitassist_mobile_app_updated.html),
/// which uses its "Aurora" theme: black, deep violet, steel blue and mint.
/// The mockup is used for colors and layout only; SPEC.md decides features.
abstract final class AppColors {
  /// Screen background: pure black, like the mockup (Allen, 2026-12-19:
  /// back to black after trying #171613 and #0F1113).
  static const background = Color(0xFF000000);

  /// Plain card / sheet surface: the same as the background.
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

  /// Plain fill for round buttons (− / +, timer controls): the old dark
  /// purple, darker than the #1C1A26 cards so they still show up on them.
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

  /// Allergen pills (Allen, 2026-12-19): yellow outline and yellow text;
  /// the one exception to "no outlines on chips".
  static const allergen = Color(0xFFFACC15);

  /// Calorie bar on Meals and ring on Home (Allen, 2026-12-24).
  static const calories = Color(0xFF8705CD);

  /// Macro progress bars on the Meals tab (Allen, 2026-12-20).
  static const protein = Color(0xFFEF4444); // red
  static const carbs = Color(0xFF22C55E); // green
  static const fat = Color(0xFFFACC15); // yellow

  /// Success, e.g. check marks (Tailwind emerald-400).
  static const success = Color(0xFF34D399);

  /// Main buttons (GradientButton): solid indigo #2D2FA4, white text
  /// (Allen, 2026-12-19; was the mockup's violet -> steel blue -> mint fade).
  /// Kept as a "gradient" of one color so every place that uses it stays the same.
  static const buttonGradient = LinearGradient(
    colors: [Color(0xFF2D2FA4), Color(0xFF2D2FA4)],
  );

  /// Badges, the avatar ring and chosen option rows: a white outline with
  /// white text and no fill (Allen, 2026-12-19; was the violet -> steel blue
  /// fill). An outline here is on purpose.
  static const pillOutline = BorderSide(color: text, width: 1.5);

  /// Big titles (mockup "text-gold-gradient" in Aurora):
  /// mint -> sky blue -> lavender.
  static const titleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, Color(0xFF7BB4D8), Color(0xFF9B8AE0)],
    stops: [0, 0.52, 1],
  );

  /// The moving light on Today's plan (Allen, 2026-12-24).
  static const planGlare = Color(0x33FFFFFF);
  static const planEdge = Color(0xFF5B8CFF);

  /// Cards, panels, unselected choices, secondary buttons, the Back pill
  /// and PIN keys: solid dark violet-gray #1C1A26 (Allen, 2026-12-19; was the
  /// mockup's see-through purple fade). Kept as a "gradient" of one color so
  /// every place that uses it stays the same.
  static const cardGradient = LinearGradient(
    colors: [Color(0xFF1C1A26), Color(0xFF1C1A26)],
  );

  /// Glow behind the phone screens (GlowBackground): Allen's dark blue #000047
  /// (2026-12-24; first a dimmed #6396B0), strongest in the top left corner,
  /// fading into black.
  static const glowGradient = RadialGradient(
    center: Alignment(-0.8, -1.1),
    radius: 1.5,
    colors: [
      Color(0xFF000047),
      Color(0xFF000034),
      Color(0xFF000013),
      background,
    ],
    stops: [0, 0.4, 0.75, 1],
  );

  /// One-color version of the cards below, e.g. the coach's chat bubbles.
  static const glassCard = Color(0x1FFFFFFF);

  /// Cards on the glow: see-through white, a little lighter at the top.
  static const glassCardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x24FFFFFF), Color(0x1AFFFFFF)],
  );

  /// Menus, slide-up panels and questions on top of a phone screen (Popup).
  /// Solid, so the page behind does not show through (Allen, 2026-12-24).
  static const popup = Color(0xFF23233F);
  static const popupOutline = BorderSide(color: Color(0x2EFFFFFF));

  /// Info pills and small buttons on the phone's cards: lighter than the card,
  /// with a thin line around them (Allen, 2026-12-24; before, almost black).
  static const pillFill = Color(0x2EFFFFFF);
  static const pillLine = BorderSide(color: Color(0x2EFFFFFF));

  /// The thin line around cards on the main tabs (CardOutline).
  static const cardOutlineGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x2EFFFFFF), Color(0x24FFFFFF), Color(0x0FFFFFFF)],
    stops: [0, 0.6, 1],
  );

  /// On the glow and its see-through cards, gray text and thin lines are
  /// lighter than elsewhere, to stay readable.
  static const glowTextMuted = Color(0xFFC4CACE);
  static const glowTextFaint = Color(0xFFA9B0B5);
  static const glowTrack = Color(0x26FFFFFF);
  static const glowGridLine = Color(0x14FFFFFF);

  /// Feature cards (mockup "card-gold-gradient" in Aurora).
  static const featureCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x7A2F2464), Color(0x385B92B8), Color(0xF20A0718)],
    stops: [0, 0.52, 1],
  );
}
