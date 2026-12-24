import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../onboarding/data/onboarding_providers.dart';
import '../data/auth_providers.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_validators.dart';
import 'widgets/auth_page.dart';
import 'widgets/code_input.dart';

enum CodePurpose { signUp, resetPassword, forgotPin }

class VerifyCodeArgs {
  const VerifyCodeArgs({required this.email, required this.purpose, this.note});

  final String email;
  final CodePurpose purpose;

  /// Extra line on top, e.g. "Your email isn't confirmed yet."
  final String? note;
}

/// Enter the 6-digit code from the email (not in the mockup; same style).
/// When the code is right, the screen map moves on by itself
/// (to home after sign-up, to "new password" after a reset code).
class VerifyCodeScreen extends ConsumerStatefulWidget {
  const VerifyCodeScreen({super.key, required this.args});

  final VerifyCodeArgs args;

  /// Supabase allows one email per minute.
  static const resendWait = Duration(seconds: 60);

  @override
  ConsumerState<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends ConsumerState<VerifyCodeScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;
  int _secondsLeft = VerifyCodeScreen.resendWait.inSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = VerifyCodeScreen.resendWait.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
    final auth = ref.read(authRepositoryProvider);
    try {
      switch (widget.args.purpose) {
        case CodePurpose.signUp:
          await auth.verifySignUpCode(widget.args.email, _code.text);
        case CodePurpose.resetPassword:
          await auth.verifyResetCode(widget.args.email, _code.text);
        case CodePurpose.forgotPin:
          await auth.verifyPinCode(_code.text);
          ref.read(pinLockProvider).resetCodeAccepted();
      }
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
    final auth = ref.read(authRepositoryProvider);
    try {
      switch (widget.args.purpose) {
        case CodePurpose.signUp:
          await auth.resendSignUpCode(widget.args.email);
        case CodePurpose.resetPassword:
          await auth.sendResetCode(widget.args.email);
        case CodePurpose.forgotPin:
          await auth.sendPinCode();
      }
      if (!mounted) return;
      _startTimer();
      setState(() => _info = 'New code sent. Use the newest email.');
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// Back: after sign-up Finish, to the summary (the answers are kept);
  /// otherwise to the screen before.
  void _back() {
    final flow = ref.read(signUpFlowProvider);
    if (widget.args.purpose == CodePurpose.signUp &&
        flow.codeSent &&
        flow.email.toLowerCase() == widget.args.email.trim().toLowerCase()) {
      flow.backFromCode();
      context.go(AppRoutes.signUp);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.welcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.args.email;
    final subtitle = switch (widget.args.purpose) {
      CodePurpose.resetPassword =>
        'If an account uses $email, we sent it a 6-digit code. '
            'It can take a minute; check Spam too.',
      _ =>
        'We sent a 6-digit code to $email. '
            'It can take a minute; check Spam too.',
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthPage(
        title: switch (widget.args.purpose) {
          CodePurpose.signUp => 'Verify Your Email',
          CodePurpose.resetPassword => 'Enter Reset Code',
          CodePurpose.forgotPin => 'Enter PIN Reset Code',
        },
        subtitle: subtitle,
        onBack: _back,
        children: [
          if (widget.args.note != null) ...[
            FormMessage(widget.args.note!, isError: false),
            const SizedBox(height: 16),
          ],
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
          Center(
            child: TextButton(
              onPressed: _secondsLeft > 0 ? null : _resend,
              child: Text(
                _secondsLeft > 0
                    ? 'Resend code in $_secondsLeft s'
                    : 'Resend code',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _secondsLeft > 0 ? AppColors.glowTextFaint : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
