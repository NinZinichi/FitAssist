import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/ph_date.dart';
import '../../../core/widgets/back_pill.dart';
import '../../../core/widgets/glow_scaffold.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/data/auth_providers.dart';
import '../../auth/domain/auth_repository.dart';
import '../../onboarding/domain/onboarding_options.dart';
import '../../onboarding/presentation/widgets/choice_widgets.dart';
import '../data/profile_providers.dart';
import '../domain/profile_controller.dart';
import '../domain/user_profile.dart';
import 'edit_section_screen.dart';
import 'profile_dialogs.dart';
import 'widgets/profile_widgets.dart';

/// Picks a photo from the camera or gallery (replaced in tests).
typedef PhotoPicker = Future<XFile?> Function(ImageSource source);

Future<XFile?> _pickWithImagePicker(ImageSource source) =>
    ImagePicker().pickImage(
      source: source,
      // Small square-ish picture: well under the 2 MB limit.
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );

/// Lets tests use a pretend photo picker.
final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => _pickWithImagePicker,
);

/// Profile & Settings (mockup 13; SPEC section 3).
class ProfileSettingsScreen extends ConsumerStatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  ConsumerState<ProfileSettingsScreen> createState() =>
      _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends ConsumerState<ProfileSettingsScreen> {
  bool _photoBusy = false;

  ProfileController get _controller => ref.read(profileControllerProvider);

  @override
  void initState() {
    super.initState();
    final c = _controller;
    if (c.profile == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => c.refresh());
    }
  }

  Future<void> _photoMenu() async {
    final hasPhoto = _controller.profile?.photoPath != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const Key('photo-camera'),
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              ListTile(
                key: const Key('photo-gallery'),
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              if (hasPhoto)
                ListTile(
                  key: const Key('photo-remove'),
                  leading: const Icon(
                    Icons.delete_outline,
                    color: AppColors.error,
                  ),
                  title: const Text(
                    'Remove photo',
                    style: TextStyle(color: AppColors.error),
                  ),
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      final ok = await confirmDialog(
        context,
        title: 'Remove photo?',
        message: 'Your initials will show instead.',
        confirmLabel: 'Remove',
      );
      if (ok) await _run((c) => c.save((repo) => repo.removePhoto()));
      return;
    }
    final XFile? file;
    try {
      file = await ref.read(photoPickerProvider)(
        choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
    } catch (_) {
      _show('Could not open the ${choice == 'camera' ? 'camera' : 'gallery'}.');
      return;
    }
    if (file == null) return;
    final name = file.name.isNotEmpty ? file.name : file.path;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
      _show('Use a JPG, PNG or WEBP photo.');
      return;
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 2 * 1024 * 1024) {
      _show('That photo is too big. Pick a smaller one (up to 2 MB).');
      return;
    }
    await _run((c) => c.save((repo) => repo.uploadPhoto(bytes, ext)));
  }

  Future<void> _run(Future<void> Function(ProfileController c) step) async {
    setState(() => _photoBusy = true);
    try {
      await step(_controller);
    } on AuthFailure catch (e) {
      _show(e.message);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _logOut() async {
    final ok = await confirmDialog(
      context,
      title: 'Log out?',
      message: 'You can log in again with your email and password.',
      confirmLabel: 'Log Out',
    );
    if (ok) await ref.read(authRepositoryProvider).signOut();
  }

  /// Sections 2-6 need saved answers; without them, fill them all first.
  void _openSection(UserProfile p, int step) {
    context.push(
      p.onboardingCompleted
          ? AppRoutes.profileEdit(step)
          : AppRoutes.completeProfile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(profileControllerProvider);
    final pin = ref.watch(pinLockProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, pin]),
      builder: (context, _) {
        final p = controller.profile;
        return GlowScaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      BackPill(onPressed: () => context.pop()),
                      const Spacer(),
                      const Text(
                        'Profile & Settings',
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (p == null)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    _HeaderCard(
                      profile: p,
                      controller: controller,
                      busy: _photoBusy,
                      onPhoto: _photoMenu,
                    ),
                    const SizedBox(height: 22),
                    const SectionLabel('Edit Profile Sections'),
                    const SizedBox(height: 10),
                    ..._rows(p, controller, pin.hasPin),
                  ],
                  const SizedBox(height: 14),
                  SecondaryButton(
                    key: const Key('log-out'),
                    danger: true,
                    label: 'Log Out',
                    onPressed: _logOut,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _rows(UserProfile p, ProfileController c, bool hasPin) {
    final done = p.onboardingCompleted;
    final missing = done ? null : 'Not answered yet';
    final activity = p.activityFactor == null
        ? ''
        : '${labelOf(ActivityLevels.all, p.activityFactor)} '
              '(${p.activityFactor}×)';
    final goal = p.goal == null
        ? ''
        : [
            labelOf(Goals.all, p.goal),
            if (c.target != null)
              '${NumberFormat('#,##0').format(c.target!.calories.round())} kcal/day',
          ].join(' • ');
    return [
      SettingsRow(
        key: const Key('row-account'),
        title: 'Account & Personal Info',
        subtitle: 'Name, Contact, Email & Password',
        onTap: () => context.push(AppRoutes.profileAccount),
      ),
      SettingsRow(
        key: const Key('row-body'),
        title: 'Physical Characteristics',
        subtitle: missing ?? p.bioLine(PhDate.today()),
        onTap: () => _openSection(p, ProfileSections.body),
      ),
      SettingsRow(
        key: const Key('row-activity'),
        title: 'Activity Level',
        subtitle: missing ?? activity,
        onTap: () => _openSection(p, ProfileSections.activity),
      ),
      SettingsRow(
        key: const Key('row-fitness'),
        title: 'Fitness Level & Schedule',
        subtitle: missing ?? p.scheduleLine,
        onTap: () => _openSection(p, ProfileSections.fitness),
      ),
      SettingsRow(
        key: const Key('row-conditions'),
        title: 'Physical Conditions & Allergies',
        subtitle: missing ?? p.conditionsLine,
        onTap: () => _openSection(p, ProfileSections.conditions),
      ),
      SettingsRow(
        key: const Key('row-goal'),
        title: 'Fitness Goals',
        subtitle: missing ?? goal,
        onTap: () => _openSection(p, ProfileSections.goal),
      ),
      SettingsRow(
        key: const Key('row-security'),
        title: 'Security & PIN',
        subtitle: hasPin ? 'PIN is set' : 'No PIN yet: set one up',
        onTap: () => context.push(AppRoutes.profileSecurity),
      ),
    ];
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.profile,
    required this.controller,
    required this.busy,
    required this.onPhoto,
  });

  final UserProfile profile;
  final ProfileController controller;
  final bool busy;
  final VoidCallback onPhoto;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Change profile photo',
            child: InkWell(
              key: const Key('change-photo'),
              customBorder: const CircleBorder(),
              onTap: busy ? null : onPhoto,
              child: Stack(
                children: [
                  Avatar(
                    photo: controller.photo,
                    initials: profile.initials,
                    size: 68,
                  ),
                  if (busy)
                    const Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(
                        color: AppColors.text,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.photo_camera,
                        size: 13,
                        color: AppColors.background,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.fullName.isEmpty
                      ? 'FitAssist Member'
                      : profile.fullName,
                  key: const Key('profile-full-name'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  profile.email,
                  key: const Key('profile-email'),
                  style: const TextStyle(
                    color: AppColors.glowTextMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
