import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/domain/auth_repository.dart';
import '../../data/library_providers.dart';

/// A row's small still picture; an icon (or [empty]) when
/// there is none (yet). An own GIF shows only its first picture.
class ExerciseThumbnail extends ConsumerStatefulWidget {
  const ExerciseThumbnail(this.path, {super.key, this.size = 56, this.empty});
  final String? path;
  final double size;
  final Widget? empty;

  @override
  ConsumerState<ExerciseThumbnail> createState() => _ExerciseThumbnailState();
}

class _ExerciseThumbnailState extends ConsumerState<ExerciseThumbnail> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    final path = widget.path;
    if (path == null) return;
    _bytes = ref.read(libraryPicturesProvider).known(path);
    if (_bytes == null) _load(path);
  }

  Future<void> _load(String path) async {
    // Rows that only fly past while scrolling are not loaded.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    try {
      final b = await ref.read(libraryPicturesProvider).get(path);
      if (mounted) setState(() => _bytes = b);
    } on AuthFailure {
      // Keeps the icon; the row still opens.
    }
  }

  static const _icon = Icon(
    Icons.fitness_center,
    color: AppColors.glowTextFaint,
    size: 22,
  );

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final empty = widget.empty ?? _icon;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.pillFill,
          borderRadius: BorderRadius.circular(12),
          border: bytes == null
              ? const Border.fromBorderSide(AppColors.pillLine)
              : null,
        ),
        child: bytes == null
            ? empty
            : MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: Image.memory(
                  bytes,
                  excludeFromSemantics: true,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  width: widget.size,
                  height: widget.size,
                  cacheWidth: 360,
                  errorBuilder: (_, _, _) => empty,
                ),
              ),
      ),
    );
  }
}
