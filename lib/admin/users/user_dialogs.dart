import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/labeled_field.dart';
import '../../features/auth/data/auth_providers.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/auth_validators.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../auth/admin_card.dart' show AdminLink;
import '../shell/admin_widgets.dart';
import 'admin_users_repository.dart';

/// Signs out when [e] says this account may not use the Web Admin any more.
Future<void> leaveIfAccessLost(
  AuthFailure e,
  AuthRepository auth,
  ScaffoldMessengerState messenger,
) async {
  if (e is! AdminAccessLost) return;
  messenger.showSnackBar(SnackBar(content: Text(e.message)));
  await auth.signOut();
}

Future<bool> _open(BuildContext context, Widget dialog) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => dialog,
    ) ==
    true;

/// Add admin. Returns true when an account was made.
Future<bool> showAddAdmin(BuildContext context) =>
    _open(context, const _AddAdminDialog());

/// Delete a user or another admin. Returns true when the account is gone.
Future<bool> showDeleteUser(BuildContext context, AccountRow account) =>
    _open(context, _DeleteUserDialog(account));

/// What the three windows share: the admin's password, waiting, problems.
abstract class _PasswordDialogState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  final password = TextEditingController();
  bool tried = false;
  bool busy = false;
  String? problem;

  /// Everything except the password is filled in right.
  bool get formOk => true;

  Future<void> send(AdminUsersRepository repo);

  void onDone() => Navigator.of(context).pop(true);

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      tried = true;
      problem = null;
    });
    if (!formOk || password.text.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authRepositoryProvider);
    setState(() => busy = true);
    try {
      await send(ref.read(adminUsersRepositoryProvider));
      if (!mounted) return;
      setState(() => busy = false);
      onDone();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        problem = e.message;
      });
      await leaveIfAccessLost(e, auth, messenger);
    }
  }

  void edited(String _) => setState(() {});

  Widget get passwordField => LabeledField(
    label: 'Your Password',
    hint: 'Your own admin password',
    controller: password,
    fieldKey: const Key('admin-password'),
    obscure: true,
    textInputAction: TextInputAction.done,
    error: tried && password.text.isEmpty ? 'Enter your password' : null,
    onChanged: edited,
    onSubmitted: (_) => submit(),
  );

  List<Widget> get problemBox => [
    if (problem != null) ...[FormMessage(problem!), const SizedBox(height: 14)],
  ];

  Widget get cancelLink => AdminLink(
    label: 'Cancel',
    onPressed: busy ? null : () => Navigator.of(context).pop(false),
  );
}

const _muted = TextStyle(color: AppColors.textMuted, fontSize: 14, height: 1.5);

/// Whose account a window is about.
class _Who extends StatelessWidget {
  const _Who(this.account);
  final AccountRow account;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (account.fullName.isNotEmpty)
        Text(
          account.fullName,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      Text(account.email, style: _muted),
    ],
  );
}

class _AddAdminDialog extends ConsumerStatefulWidget {
  const _AddAdminDialog();

  @override
  ConsumerState<_AddAdminDialog> createState() => _AddAdminDialogState();
}

class _AddAdminDialogState extends _PasswordDialogState<_AddAdminDialog> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();

  /// Set once the account is made.
  String? _defaultPassword;

  String? get _firstError => _nameError(_first.text, 'first');
  String? get _lastError => _nameError(_last.text, 'last');
  String? get _emailError => _email.text.trim().isEmpty
      ? 'Enter their email'
      : AuthValidators.email(_email.text);

  static String? _nameError(String value, String which) => value.trim().isEmpty
      ? 'Enter their $which name'
      : AuthValidators.optionalName(value);

  @override
  bool get formOk =>
      _firstError == null && _lastError == null && _emailError == null;

  @override
  Future<void> send(AdminUsersRepository repo) async {
    _defaultPassword = await repo.addAdmin(
      firstName: _first.text,
      lastName: _last.text,
      email: _email.text,
      password: password.text,
    );
  }

  @override
  void onDone() => setState(() {});

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final made = _defaultPassword;
    if (made != null) {
      return AdminDialog(
        title: 'Admin Added',
        children: [
          const Text('Give them this login:', style: _muted),
          const SizedBox(height: 8),
          SelectableText(
            'Email: ${_email.text.trim()}\nPassword: $made',
            style: const TextStyle(
              fontSize: 15,
              height: 1.6,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'At the first login they must choose their own password. Until '
            'then the account cannot open anything. Ask them to log in soon.',
            style: _muted,
          ),
          const SizedBox(height: 20),
          GradientButton(
            label: 'Done',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      );
    }
    return AdminDialog(
      title: 'Add an Admin',
      busy: busy,
      children: [
        const Text(
          'Use an email without a FitAssist account. Admin accounts '
          "can't use the phone app.",
          style: _muted,
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'First Name',
          controller: _first,
          fieldKey: const Key('first-name'),
          textCapitalization: TextCapitalization.words,
          error: tried ? _firstError : null,
          onChanged: edited,
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Last Name',
          controller: _last,
          fieldKey: const Key('last-name'),
          textCapitalization: TextCapitalization.words,
          error: tried ? _lastError : null,
          onChanged: edited,
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Their Email',
          hint: 'name@email.com',
          controller: _email,
          fieldKey: const Key('new-email'),
          keyboardType: TextInputType.emailAddress,
          error: tried ? _emailError : null,
          onChanged: edited,
        ),
        const SizedBox(height: 14),
        passwordField,
        const SizedBox(height: 20),
        ...problemBox,
        GradientButton(label: 'Create Account', busy: busy, onPressed: submit),
        const SizedBox(height: 6),
        cancelLink,
      ],
    );
  }
}

class _DeleteUserDialog extends ConsumerStatefulWidget {
  const _DeleteUserDialog(this.account);
  final AccountRow account;

  @override
  ConsumerState<_DeleteUserDialog> createState() => _DeleteUserDialogState();
}

class _DeleteUserDialogState extends _PasswordDialogState<_DeleteUserDialog> {
  final _email = TextEditingController();

  /// Another admin: only the password is asked (Allen, 2026-12-21).
  bool get _isAdmin => widget.account.role == AccountRole.admin;

  @override
  bool get formOk =>
      _isAdmin ||
      _email.text.trim().toLowerCase() == widget.account.email.toLowerCase();

  @override
  Future<void> send(AdminUsersRepository repo) => repo.deleteUser(
    id: widget.account.id,
    email: _email.text,
    password: password.text,
  );

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdminDialog(
    title: _isAdmin ? 'Delete this admin?' : 'Delete this user?',
    busy: busy,
    children: [
      _Who(widget.account),
      const SizedBox(height: 14),
      Text(
        _isAdmin
            ? 'They lose the Web Admin right away and their account is '
                  'deleted.'
            : 'This deletes everything in their account:\n'
                  '•  Profile and photo\n'
                  '•  Weight, goal and daily targets\n'
                  '•  Food logs and workouts\n'
                  '•  Reports and coach chats',
        style: _muted,
      ),
      const SizedBox(height: 10),
      const Text(
        'This cannot be undone.',
        style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 16),
      if (!_isAdmin) ...[
        LabeledField(
          label: "Type the User's Email",
          controller: _email,
          fieldKey: const Key('confirm-email'),
          keyboardType: TextInputType.emailAddress,
          error: tried && !formOk
              ? "The email doesn't match this account"
              : null,
          onChanged: edited,
        ),
        const SizedBox(height: 14),
      ],
      passwordField,
      const SizedBox(height: 20),
      ...problemBox,
      TextButton(
        key: const Key('confirm-delete-user'),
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
        onPressed: busy ? null : submit,
        child: Text(busy ? 'Deleting…' : 'Delete'),
      ),
      const SizedBox(height: 6),
      cancelLink,
    ],
  );
}
