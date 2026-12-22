import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/auth_validators.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../admin_router.dart';
import '../foods/food_form_parts.dart';
import '../shell/admin_page_frame.dart';
import '../shell/admin_widgets.dart';
import '../shell/unsaved_changes.dart';
import '../users/user_dialogs.dart' show leaveIfAccessLost;
import 'admin_profile_repository.dart';
import 'profile_dialogs.dart';

/// Admin Profile (SPEC section 9): the admin's own name, email, password and
/// this browser's PIN.
class AdminProfilePage extends ConsumerStatefulWidget {
  const AdminProfilePage({super.key});

  @override
  ConsumerState<AdminProfilePage> createState() => _AdminProfilePageState();
}

class _AdminProfilePageState extends ConsumerState<AdminProfilePage> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  late final UnsavedChanges _unsaved = ref.read(unsavedChangesProvider);

  /// The saved name; null while loading.
  AdminName? _saved;
  String? _loadError;
  bool _tried = false;
  bool _busy = false;
  String? _problem;

  /// What was changed, when the other browsers could not be logged out.
  String? _othersStillIn;
  bool _loggingOut = false;

  AdminName get _now => (first: _tidy(_first.text), last: _tidy(_last.text));
  bool get _changed => _saved != null && _now != _saved;

  static String _tidy(String name) =>
      name.trim().replaceAll(RegExp(r'\s+'), ' ');

  String? get _firstError =>
      AuthValidators.requiredName(_first.text, 'first name');
  String? get _lastError =>
      AuthValidators.requiredName(_last.text, 'last name');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authRepositoryProvider);
    try {
      final name = await ref.read(adminProfileRepositoryProvider).name();
      if (!mounted) return;
      setState(() {
        _saved = name;
        _first.text = name.first;
        _last.text = name.last;
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
      await leaveIfAccessLost(e, auth, ScaffoldMessenger.of(context));
    }
  }

  void _edited([String? _]) => setState(() {
    _problem = null;
    _unsaved.any = _changed;
  });

  Future<void> _save() async {
    if (_busy || !_changed) return;
    setState(() {
      _tried = true;
      _problem = null;
    });
    if (_firstError != null || _lastError != null) return;
    final auth = ref.read(authRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final name = _now;
    setState(() => _busy = true);
    try {
      await ref.read(adminProfileRepositoryProvider).saveName(name);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _tried = false;
        _saved = name;
        // Something typed while it was saving is still unsaved.
        _unsaved.any = _changed;
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('Your name was saved.')),
      );
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = e.message;
      });
      await leaveIfAccessLost(e, auth, messenger);
    }
  }

  Future<void> _changeEmail() async {
    if (await showChangeEmail(context)) await _logOutOthers('Email changed.');
  }

  Future<void> _changePassword() async {
    if (await showChangePassword(context)) {
      await _logOutOthers('Password changed.');
    }
  }

  /// After a new email or password: only this browser stays logged in.
  Future<void> _logOutOthers(String done) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _loggingOut = true);
    try {
      await ref.read(authRepositoryProvider).logOutOtherBrowsers();
      if (!mounted) return;
      setState(() => _othersStillIn = null);
      messenger.showSnackBar(
        SnackBar(content: Text('$done Other browsers were logged out.')),
      );
    } on AuthFailure catch (_) {
      if (mounted) setState(() => _othersStillIn = done);
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  Future<void> _changePin() async {
    final messenger = ScaffoldMessenger.of(context);
    if (await showChangePin(context)) {
      messenger.showSnackBar(const SnackBar(content: Text('PIN changed.')));
    }
  }

  @override
  Widget build(BuildContext context) => AdminPageFrame(
    title: AdminPage.profile.title,
    subtitle: AdminPage.profile.subtitle,
    child: LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_othersStillIn != null) ...[
              FormMessage(
                '$_othersStillIn But the other browsers could not be logged '
                'out yet.',
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: AdminPillButton(
                  key: const Key('log-out-others'),
                  label: 'Try Again',
                  onPressed: _loggingOut
                      ? null
                      : () => _logOutOthers(_othersStillIn!),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (box.maxWidth >= wideWindow)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _nameCard()),
                  const SizedBox(width: 14),
                  Expanded(child: _signInCard()),
                ],
              )
            else ...[
              _nameCard(),
              const SizedBox(height: 14),
              _signInCard(),
            ],
            const SizedBox(height: 14),
            const Text(
              'You cannot delete your own account. Another admin can, on the '
              'Users page.',
              style: adminMuted,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _nameCard() => FormCard('Your name', [
    if (_loadError != null) ...[
      FormMessage(_loadError!),
      Align(
        alignment: Alignment.centerLeft,
        child: AdminPillButton(
          label: 'Try Again',
          onPressed: () {
            setState(() => _loadError = null);
            _load();
          },
        ),
      ),
    ] else if (_saved == null)
      const Center(child: CircularProgressIndicator())
    else ...[
      LabeledField(
        label: 'First Name',
        controller: _first,
        fieldKey: const Key('first-name'),
        textCapitalization: TextCapitalization.words,
        error: _tried ? _firstError : null,
        onChanged: _edited,
      ),
      LabeledField(
        label: 'Last Name',
        controller: _last,
        fieldKey: const Key('last-name'),
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        error: _tried ? _lastError : null,
        onChanged: _edited,
        onSubmitted: (_) => _save(),
      ),
      const Text(
        'Everything you added shows this name ("Added by …"), also what you '
        'added before.',
        style: adminMuted,
      ),
      if (_problem != null) FormMessage(_problem!),
      Align(
        alignment: Alignment.centerLeft,
        child: AdminPillButton(
          key: const Key('save-name'),
          label: _busy ? 'Saving…' : 'Save Changes',
          main: true,
          onPressed: _busy || !_changed ? null : _save,
        ),
      ),
    ],
  ]);

  Widget _signInCard() {
    final auth = ref.read(authRepositoryProvider);
    return FormCard('Sign-in', [
      ListenableBuilder(
        listenable: auth,
        builder: (context, _) => _SignInLine(
          title: 'Email',
          text: auth.currentEmail ?? '',
          buttonKey: const Key('change-email'),
          button: 'Change Email',
          onPressed: _loggingOut ? null : _changeEmail,
        ),
      ),
      _SignInLine(
        title: 'Password',
        text: 'Changing it logs out your other browsers.',
        buttonKey: const Key('change-password'),
        button: 'Change Password',
        onPressed: _loggingOut ? null : _changePassword,
      ),
      _SignInLine(
        title: 'PIN',
        text: 'Only for this browser.',
        buttonKey: const Key('change-pin'),
        button: 'Change PIN',
        onPressed: _changePin,
      ),
    ]);
  }
}

class _SignInLine extends StatelessWidget {
  const _SignInLine({
    required this.title,
    required this.text,
    required this.buttonKey,
    required this.button,
    required this.onPressed,
  });

  final String title;
  final String text;
  final Key buttonKey;
  final String button;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Wrap(
      spacing: 14,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            Text(text, style: adminMuted),
          ],
        ),
        AdminPillButton(key: buttonKey, label: button, onPressed: onPressed),
      ],
    ),
  );
}
