import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// From this width a list is a table and a page has two columns; below it,
/// one card per line and one column.
const wideWindow = 900.0;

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

  /// A long choice is cut with "…" so the pill fits a phone-size window.
  static Widget _label(String text) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 230),
    child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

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
            DropdownMenuItem(value: null, child: _label('$name: All')),
            for (final (code, label) in choices)
              DropdownMenuItem(value: code, child: _label(label)),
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

/// The red button at the bottom of a "Delete this …?" window.
class AdminDeleteButton extends StatelessWidget {
  const AdminDeleteButton({
    super.key,
    required this.onPressed,
    this.busy = false,
    this.label = 'Delete',
  });

  final VoidCallback onPressed;
  final bool busy;
  final String label;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.error,
      minimumSize: const Size.fromHeight(54),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 15,
        fontWeight: FontWeight.w800,
      ),
    ),
    onPressed: busy ? null : onPressed,
    child: Text(busy ? 'Deleting…' : label),
  );
}

/// Under a list: 10 / 25 / 50 per page, and Previous / Next.
class AdminPager extends StatelessWidget {
  const AdminPager({
    super.key,
    required this.pageSize,
    required this.page,
    required this.shown,
    required this.total,
    required this.onPageSize,
    required this.onPage,
  });

  static const sizes = [10, 25, 50];

  final int pageSize;

  /// 0 = the first page.
  final int page;

  /// Lines on this page, and how many match in all.
  final int shown;
  final int total;
  final ValueChanged<int> onPageSize;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: AppColors.textMuted, fontSize: 13);
    final before = page * pageSize;
    final last = before + shown;
    return Wrap(
      spacing: 20,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Per page', style: muted),
            const SizedBox(width: 6),
            for (final n in sizes)
              TextButton(
                key: Key('page-size-$n'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(40, 36),
                  padding: EdgeInsets.zero,
                  foregroundColor: n == pageSize
                      ? AppColors.text
                      : AppColors.textMuted,
                  backgroundColor: n == pageSize
                      ? AppColors.cardGradient.colors.first
                      : null,
                ),
                onPressed: () => onPageSize(n),
                child: Text('$n'),
              ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (shown > 0) Text('${before + 1}–$last of $total', style: muted),
            const SizedBox(width: 6),
            IconButton(
              key: const Key('previous-page'),
              tooltip: 'Previous page',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: page == 0 ? null : () => onPage(page - 1),
            ),
            IconButton(
              key: const Key('next-page'),
              tooltip: 'Next page',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: last >= total ? null : () => onPage(page + 1),
            ),
          ],
        ),
      ],
    );
  }
}
