import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/gradient_button.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/domain/auth_validators.dart';
import '../../features/auth/presentation/widgets/auth_page.dart'
    show FormMessage;
import '../../features/auth/presentation/widgets/code_input.dart';
import 'admin_card.dart';

/// Type the 6-digit email code (Forgot password and Forgot PIN).
/// [onCode] throws an [AuthFailure] when the code is wrong.
class AdminCodeForm extends StatefulWidget {
  const AdminCodeForm({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onCode,
    required this.onResend,
    required this.onBack,
  });

  final String title;
  final String subtitle;
  final Future<void> Function(String code) onCode;
  final Future<void> Function() onResend;
  final VoidCallback onBack;

  /// Supabase allows one email per minute.
  static const resendWait = 60;

  @override
  State<AdminCodeForm> createState() => _AdminCodeFormState();
}

class _AdminCodeFormState extends State<AdminCodeForm> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;
  int _secondsLeft = AdminCodeForm.resendWait;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _secondsLeft = AdminCodeForm.resendWait;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = AuthValidators.code(_code.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.onCode(_code.text);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _code.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _error = null;
      _info = null;
    });
    try {
      await widget.onResend();
      if (!mounted) return;
      setState(() {
        _startTimer();
        _info = 'New code sent. Use the newest email.';
      });
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      title: widget.title,
      subtitle: widget.subtitle,
      children: [
        CodeInput(
          controller: _code,
          hasError: _error != null,
          onCompleted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          FormMessage(_error!),
          const SizedBox(height: 16),
        ],
        if (_info != null) ...[
          FormMessage(_info!, isError: false),
          const SizedBox(height: 16),
        ],
        GradientButton(label: 'Confirm', busy: _busy, onPressed: _submit),
        const SizedBox(height: 10),
        AdminLink(
          label: _secondsLeft > 0
              ? 'Resend code in $_secondsLeft s'
              : 'Resend code',
          onPressed: _secondsLeft > 0 ? null : _resend,
        ),
        AdminLink(label: 'Back', onPressed: widget.onBack),
      ],
    );
  }
}
