import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'glow_background.dart';

/// The look of everything that opens on top of a phone screen (menus,
/// slide-up panels, questions): solid navy-gray with a thin outline, so it
/// stands out from the dark background (Allen, 2026-12-24; before, black).
abstract final class Popup {
  static const color = AppColors.popup;

  /// Menus and questions in the middle of the screen.
  static RoundedRectangleBorder shape(double radius) => RoundedRectangleBorder(
    side: AppColors.popupOutline,
    borderRadius: BorderRadius.circular(radius),
  );

  /// A panel that slides up from the bottom.
  static Future<T?> sheet<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool isScrollControlled = false,
  }) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: color,
    shape: const RoundedRectangleBorder(
      side: AppColors.popupOutline,
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    // Cards, pills and gray text inside get the lighter glow colors.
    builder: (_) => GlowColors(child: Builder(builder: builder)),
  );
}
