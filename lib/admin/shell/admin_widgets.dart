import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// A small pill button, only as wide as its text. Indigo for the main
/// action, otherwise card gray; [danger]: red text.
class AdminPillButton extends StatelessWidget {
  const AdminPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.main = false,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool main;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.error : AppColors.text;
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: main
            ? AppColors.buttonGradient.colors.first
            : AppColors.cardGradient.colors.first,
        foregroundColor: color,
        disabledForegroundColor: AppColors.textFaint,
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

/// A drop-down filter in a pill, e.g. "Sex: All".
class AdminFilter extends StatelessWidget {
  const AdminFilter({
    super.key,
    required this.name,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  final String name;

  /// Null = all.
  final String? value;

  /// Value and label.
  final List<(String, String)> choices;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontFamily: 'Inter',
      color: AppColors.text,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    );
    return Container(
      height: 42,
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: const ShapeDecoration(
        gradient: AppColors.cardGradient,
        shape: StadiumBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: value,
          isDense: true,
          style: style,
          dropdownColor: AppColors.cardGradient.colors.first,
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          items: [
            DropdownMenuItem(value: null, child: Text('$name: All')),
            for (final (code, label) in choices)
              DropdownMenuItem(value: code, child: Text(label)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// A window on top of the page: shrinks to fit a small window and scrolls
/// when it is too tall.
class AdminDialog extends StatelessWidget {
  const AdminDialog({
    super.key,
    required this.title,
    required this.children,
    this.busy = false,
  });

  final String title;
  final List<Widget> children;

  /// While true it cannot be closed.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      child: Dialog(
        backgroundColor: AppColors.cardGradient.colors.first,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
