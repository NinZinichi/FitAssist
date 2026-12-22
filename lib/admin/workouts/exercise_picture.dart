import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../foods/food_form_parts.dart';
import '../shell/admin_widgets.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_workouts_repository.dart';

/// Must stay under every picture of the exercise dataset (its license), and
/// never under an admin's own picture.
const pictureCredit = '© Gym visual — https://gymvisual.com/';

/// Asks for a file from the computer; null = cancelled. Tests give a pretend
/// one.
final pictureFileProvider = Provider<Future<XFile?> Function()>(
  // No size or quality here: resizing would stop a GIF from moving.
  (ref) =>
      () => ImagePicker().pickImage(source: ImageSource.gallery),
);

/// The picture as chosen on the page, before saving.
@immutable
class PictureChoice {
  const PictureChoice({
    this.original,
    this.own,
    this.file,
    this.hidden = false,
  });

  /// The dataset's; stays online whatever is chosen.
  final String? original;

  /// An own picture that is already online.
  final String? own;

  /// A new own picture, not online yet.
  final PictureFile? file;
  final bool hidden;

  bool get isOwn => file != null || own != null;
  bool get isOriginal => !isOwn && !hidden && original != null;
  bool get isNone => !isOwn && !isOriginal;

  /// The online picture to show; null with a new file or no picture.
  String? get path =>
      file != null ? null : own ?? (isOriginal ? original : null);

  String get state => '$own $hidden ${identityHashCode(file)}';

  PictureChoice withFile(PictureFile f) =>
      PictureChoice(original: original, file: f);
  PictureChoice get removed =>
      PictureChoice(original: original, hidden: original != null);
  PictureChoice get back => PictureChoice(original: original);
}

/// The exercise's picture, its maker, and the buttons to change it. Nothing
/// is saved here; the page does that.
class PictureCard extends ConsumerStatefulWidget {
  const PictureCard(
    this.choice, {
    super.key,
    required this.credit,
    required this.creditError,
    required this.busy,
    required this.onChanged,
    required this.onCredit,
  });

  final PictureChoice choice;
  final TextEditingController credit;
  final String? creditError;
  final bool busy;
  final ValueChanged<PictureChoice> onChanged;
  final ValueChanged<String> onCredit;

  @override
  ConsumerState<PictureCard> createState() => _PictureCardState();
}

class _PictureCardState extends ConsumerState<PictureCard> {
  String? _problem;

  Future<void> _pick() async {
    setState(() => _problem = null);
    String? problem;
    PictureFile? file;
    try {
      final f = await ref.read(pictureFileProvider)();
      if (f == null) return;
      if (await f.length() > PictureFile.maxBytes) {
        problem = 'This file is larger than 5 MB. Pick a smaller one.';
      } else {
        file = PictureFile.of(await f.readAsBytes());
        if (file == null) problem = 'Pick a JPG, PNG, WebP or GIF file.';
      }
    } catch (_) {
      problem = 'This file could not be opened. Pick another one.';
    }
    if (!mounted) return;
    setState(() => _problem = problem);
    if (file != null) widget.onChanged(widget.choice.withFile(file));
  }

  void _set(PictureChoice c) {
    setState(() => _problem = null);
    widget.onChanged(c);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.choice;
    final path = c.path;
    return FormCard('Picture', [
      if (c.file case final f?)
        _Frame(_image(f.bytes))
      else if (path != null)
        _OnlinePicture(path, key: ValueKey(path))
      else
        const Text('No picture yet', style: adminMuted),
      if (c.isOriginal) const Text(pictureCredit, style: adminMuted),
      if (c.isOwn)
        LabeledField(
          label: 'Picture by',
          optional: true,
          hint: 'FitAssist team',
          controller: widget.credit,
          fieldKey: const Key('picture-credit'),
          error: widget.creditError,
          onChanged: widget.onCredit,
        ),
      if (_problem != null)
        Text(
          _problem!,
          key: const Key('picture-problem'),
          style: const TextStyle(color: AppColors.error, fontSize: 13),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          AdminPillButton(
            key: const Key('pick-picture'),
            label: c.isNone ? 'Add Picture' : 'Change Picture',
            main: true,
            onPressed: widget.busy ? null : _pick,
          ),
          if (c.original != null && !c.isOriginal)
            AdminPillButton(
              key: const Key('original-picture'),
              label: 'Use Original Picture',
              onPressed: widget.busy ? null : () => _set(c.back),
            ),
          if (!c.isNone)
            AdminPillButton(
              key: const Key('remove-picture'),
              label: 'Remove Picture',
              danger: true,
              onPressed: widget.busy ? null : () => _set(c.removed),
            ),
        ],
      ),
      const Text(
        'JPG, PNG, WebP or GIF, up to 5 MB. Use only pictures you made or '
        'may use.',
        style: adminMuted,
      ),
    ]);
  }
}

Widget _image(Uint8List bytes) => Image.memory(
  bytes,
  key: const Key('exercise-picture'),
  semanticLabel: 'How the exercise looks',
  fit: BoxFit.contain,
  gaplessPlayback: true,
  errorBuilder: (_, _, _) => const Center(
    child: Text(
      'This picture cannot be shown',
      textAlign: TextAlign.center,
      style: adminMuted,
    ),
  ),
);

class _Frame extends StatelessWidget {
  const _Frame(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      // The dataset pictures' own size.
      child: SizedBox.square(dimension: 180, child: child),
    ),
  );
}

/// A picture from the private online folder.
class _OnlinePicture extends ConsumerStatefulWidget {
  const _OnlinePicture(this.path, {super.key});
  final String path;

  @override
  ConsumerState<_OnlinePicture> createState() => _OnlinePictureState();
}

class _OnlinePictureState extends ConsumerState<_OnlinePicture> {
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
  Widget build(BuildContext context) {
    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_error!, style: adminMuted),
          const SizedBox(height: 8),
          AdminPillButton(
            label: 'Try Again',
            onPressed: () {
              setState(() => _error = null);
              _load();
            },
          ),
        ],
      );
    }
    final p = _picture;
    return _Frame(
      p == null ? const Center(child: CircularProgressIndicator()) : _image(p),
    );
  }
}
