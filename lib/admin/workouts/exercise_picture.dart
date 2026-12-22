import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../foods/food_form_parts.dart';
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';

/// Must stay under every picture of the exercise dataset (its license).
const pictureCredit = '© Gym visual — https://gymvisual.com/';

/// The moving picture of an exercise, with its owner's name.
class ExercisePicture extends ConsumerStatefulWidget {
  const ExercisePicture(this.path, {super.key});
  final String path;

  @override
  ConsumerState<ExercisePicture> createState() => _ExercisePictureState();
}

class _ExercisePictureState extends ConsumerState<ExercisePicture> {
  /// The pictures' own size; never shown larger.
  static const _size = 180.0;

  Uint8List? _picture;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final p = await ref
          .read(adminWorkoutsRepositoryProvider)
          .picture(widget.path);
      if (mounted) setState(() => _picture = p);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = 'The picture could not be loaded.');
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  @override
  Widget build(BuildContext context) => FormCard('Picture', [
    if (_error != null) ...[
      Text(_error!, style: adminMuted),
      Align(
        alignment: Alignment.centerLeft,
        child: AdminPillButton(
          label: 'Try Again',
          onPressed: () {
            setState(() => _error = null);
            _load();
          },
        ),
      ),
    ] else
      Align(
        alignment: Alignment.centerLeft,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox.square(
            dimension: _size,
            child: _picture == null
                ? const Center(child: CircularProgressIndicator())
                : Image.memory(
                    _picture!,
                    key: const Key('exercise-picture'),
                    semanticLabel: 'How the exercise looks',
                    errorBuilder: (_, _, _) => const Center(
                      child: Text('No picture', style: adminMuted),
                    ),
                  ),
          ),
        ),
      ),
    const Text(pictureCredit, style: adminMuted),
  ]);
}
