import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// The one app theme: dark only, the mockup's "Aurora" colors, Inter font.
/// Main buttons and big titles use a color fade: see GradientButton and
/// GradientText in lib/core/widgets/.
abstract final class AppTheme {
  /// Corner rounding of cards, inputs and buttons (mockup rounded-2xl).
  static const radius = 16.0;

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.midnight,
      secondary: AppColors.steelBlue,
      onSecondary: AppColors.text,
      tertiary: AppColors.violet,
      onTertiary: AppColors.text,
      surface: AppColors.card,
      onSurface: AppColors.text,
      onSurfaceVariant: AppColors.textMuted,
      error: AppColors.error,
      onError: AppColors.text,
      outline: AppColors.border,
      outlineVariant: AppColors.divider,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: AppColors.background,
    );

    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: const BorderSide(color: AppColors.border),
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      // Date and time windows: the same look as every pop-up (Popup).
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.popup,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: AppColors.popupOutline,
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AppColors.popup,
        dialBackgroundColor: AppColors.glassCard,
        hourMinuteColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.glassCard,
        ),
        shape: RoundedRectangleBorder(
          side: AppColors.popupOutline,
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divider),
      // Plain filled buttons (when the fade is not used): steel blue.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.steelBlue,
          foregroundColor: AppColors.text,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
          shape: rounded,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          backgroundColor: AppColors.buttonFill,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide.none,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
          shape: rounded,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.accent),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.background,
        hintStyle: const TextStyle(color: AppColors.textFaint),
        labelStyle: const TextStyle(color: AppColors.textMuted),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
        ),
        errorBorder: border.copyWith(
          borderSide: const BorderSide(color: AppColors.errorLine),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: const BorderSide(color: AppColors.errorLine, width: 1.5),
        ),
      ),
      // Mockup: black-and-white checkboxes.
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.text
              : AppColors.background,
        ),
        checkColor: const WidgetStatePropertyAll(AppColors.background),
        side: const BorderSide(color: AppColors.textFaint, width: 1.5),
      ),
      // Mockup: white progress bars (BMI, calories, onboarding steps).
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.text,
        linearTrackColor: AppColors.track,
      ),
      // Mockup: black bottom bar; the chosen item is a white pill.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.text,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.background
                : AppColors.textMuted,
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.violet,
        contentTextStyle: TextStyle(color: AppColors.text, fontFamily: 'Inter'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
