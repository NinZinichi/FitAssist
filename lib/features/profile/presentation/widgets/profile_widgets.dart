import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/gradient_button.dart';
import '../../../auth/domain/auth_repository.dart';
import '../../../onboarding/domain/body_math.dart';
import '../../domain/profile_controller.dart';

/// Round profile picture: the photo, or the initials on the brand fill.
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.photo,
    required this.initials,
    this.size = 40,
  });

  final Uint8List? photo;
  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.fillGradient,
      ),
      alignment: Alignment.center,
      child: photo == null
          ? Text(
              initials,
              key: const Key('avatar-initials'),
              style: TextStyle(
                fontSize: size * 0.36,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            )
          : Image.memory(
              photo!,
              key: const Key('avatar-photo'),
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
    );
  }
}

/// Card with no outline (mockup style), optionally tappable.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        gradient: AppColors.cardGradient,
        shape: shape,
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// One row of Profile & Settings: title, a short summary, and an arrow.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InfoCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Small rounded label, e.g. the fitness level on the profile card.
class LevelBadge extends StatelessWidget {
  const LevelBadge(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      gradient: AppColors.fillGradient,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
    ),
  );
}

/// Quick "Log Weight" sheet (mockup weight log). Saves today's weight;
/// a second log today replaces the first. Same limits as sign-up.
Future<void> showLogWeightSheet(
  BuildContext context,
  ProfileController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _LogWeightSheet(controller: controller),
  );
}

class _LogWeightSheet extends StatefulWidget {
  const _LogWeightSheet({required this.controller});
  final ProfileController controller;

  @override
  State<_LogWeightSheet> createState() => _LogWeightSheetState();
}

class _LogWeightSheetState extends State<_LogWeightSheet> {
  late final _kg = TextEditingController(
    text: widget.controller.profile?.weightKg == null
        ? ''
        : BodyMath.trim1(widget.controller.profile!.weightKg!),
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _kg.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _kg.text.trim();
    final v = double.tryParse(text);
    String? error;
    if (text.isEmpty) {
      error = 'Enter your weight';
    } else if (v == null) {
      error = 'Weight is not a valid number';
    } else if (!BodyMath.weightOk(BodyMath.round1(v))) {
      error = 'Weight must be 25 to 300 kg';
    }
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.controller.save(
        (repo) => repo.logWeight(BodyMath.round1(v!)),
      );
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(content: Text("Saved as today's weight.")),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Log Weight',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            "Saved as today's weight. Your earlier weights stay in your history.",
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('log-weight'),
            controller: _kg,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d?')),
              LengthLimitingTextInputFormatter(5),
            ],
            decoration: InputDecoration(
              labelText: 'Current Weight',
              suffixText: 'kg',
              errorText: _error,
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 16),
          GradientButton(
            key: const Key('save-weight'),
            label: 'Save Weight',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
