// Welcome, sign up, sign in and forgot password (mvp.md, Everyone). Same layout as pass_v1's auth screens,
// without Sign in with Apple (not in the MVP).
import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/alerts.dart';
import '../../widgets/controls.dart';
import '../../widgets/layout.dart';
import 'auth_scaffold.dart';
import 'step_frame.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AuthScaffold(
      bottomAligned: true,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PassSpace.xxl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('PASS', style: PassText.wordmark.copyWith(color: c.tint)),
            const SizedBox(height: PassSpace.ml),
            Text('Book a court, train with your coach, run your club.',
                style: PassText.title1.copyWith(color: c.label, height: 34 / 28, letterSpacing: 0)),
            const SizedBox(height: PassSpace.ml),
            Text('See prices and free times, book in a few taps.', style: PassText.body.copyWith(color: c.label2)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(PassSpace.gutter, PassSpace.xxxl, PassSpace.gutter, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PassButton('Create account', margin: EdgeInsets.zero, onPressed: () => context.push('/signup')),
            const SizedBox(height: PassSpace.m),
            PassButton('Sign in',
                kind: PassButtonKind.fill, margin: EdgeInsets.zero, onPressed: () => context.push('/signin')),
          ]),
        ),
      ],
    );
  }
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;

  bool get _ok => _email.text.trim().isNotEmpty && _pass.text.isNotEmpty;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_ok || _busy) return;
    setState(() => _busy = true);
    try {
      await AppState.instance.login(_email.text.trim(), _pass.text);
      // The router redirects to Book once signed in.
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e, title: 'Sign in failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
        back: '/welcome',
        children: [
          const AuthHeader('Sign in', 'Welcome back.'),
          GroupedCard(
            inset: 0,
            margin: authButtonMargin(PassSpace.xxl),
            children: [
              FormFieldRow(
                  controller: _email,
                  placeholder: 'Email',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {})),
              FormFieldRow(
                  controller: _pass,
                  placeholder: 'Password',
                  obscure: true,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit()),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(36, PassSpace.m, 0, 0),
              child: PassLink('Forgot password?',
                  padding: const EdgeInsets.symmetric(vertical: PassSpace.s), onTap: () => context.push('/forgot')),
            ),
          ),
          PassButton('Sign in', margin: authButtonMargin(PassSpace.gutter), enabled: _ok, busy: _busy, onPressed: _submit),
        ],
      );
}

/// Sign-up, one question per screen: first name, last name, email, password. The rest is onboarding.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  int _step = 0;
  bool _forward = true;
  bool _busy = false;

  static final _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get _ok => switch (_step) {
        0 => _first.text.trim().isNotEmpty,
        1 => _last.text.trim().isNotEmpty,
        2 => _emailShape.hasMatch(_email.text.trim()),
        _ => _pass.text.length >= 8,
      };

  @override
  void dispose() {
    for (final c in [_first, _last, _email, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(int step) => setState(() {
        _forward = step > _step;
        _step = step;
      });

  void _back() => _step == 0 ? (context.canPop() ? context.pop() : context.go('/welcome')) : _go(_step - 1);

  Future<void> _next() async {
    if (!_ok || _busy) return;
    if (_step < 3) return _go(_step + 1);
    setState(() => _busy = true);
    try {
      await AppState.instance
          .register('${_first.text.trim()} ${_last.text.trim()}', _email.text.trim(), _pass.text);
      // The router moves on to onboarding once signed in.
    } on ApiException catch (e) {
      if (!mounted) return;
      final body = e.body;
      if (body is Map && body.containsKey('email')) _go(2);
      await showErrorAlert(context, e, title: 'Sign up failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void changed(String _) => setState(() {});
    void submit(String _) => _next();
    final (title, subtitle, field) = switch (_step) {
      0 => (
          "What's your first name?",
          'Friends find you by your name.',
          BigField(
              controller: _first,
              placeholder: 'First name',
              words: true,
              autofillHints: const [AutofillHints.givenName],
              onChanged: changed,
              onSubmitted: submit),
        ),
      1 => (
          'And your last name, ${_first.text.trim()}?',
          null,
          BigField(
              controller: _last,
              placeholder: 'Last name',
              words: true,
              autofillHints: const [AutofillHints.familyName],
              onChanged: changed,
              onSubmitted: submit),
        ),
      2 => (
          "What's your email?",
          'You sign in with it. We never show it to anyone.',
          BigField(
              controller: _email,
              placeholder: 'you@example.com',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onChanged: changed,
              onSubmitted: submit),
        ),
      _ => (
          'Pick a password',
          'At least 8 characters.',
          BigField(
              controller: _pass,
              placeholder: 'Password',
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              onChanged: changed,
              onSubmitted: submit),
        ),
    };
    return StepFrame(
      step: _step,
      count: 4,
      forward: _forward,
      title: title,
      subtitle: subtitle,
      button: _step == 3 ? 'Create account' : 'Continue',
      enabled: _ok,
      busy: _busy,
      onBack: _back,
      onNext: _next,
      footer: Center(
              child: Pressable(
                onTap: () => context.go('/signin'),
                child: Padding(
                  padding: const EdgeInsets.all(PassSpace.m),
                  child: Text.rich(
                    TextSpan(text: 'Already have an account? ', children: [
                      TextSpan(text: 'Sign in', style: TextStyle(color: c.tint, fontWeight: PassText.semibold)),
                    ]),
                    style: PassText.subhead.copyWith(color: c.label2),
                  ),
                ),
              ),
            ),
      child: field,
    );
  }
}

/// ACC-32: sends the reset link; the new password is set on the backend's own page.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await ApiClient.instance.post('/api/auth/password-reset/', body: {'email': _email.text.trim()});
      if (!mounted) return;
      await showPassAlert(context,
          title: 'Check your email',
          message: 'If an account uses this email, a link to set a new password is on its way. It works for one hour.',
          actions: const [AlertAction('OK', kind: AlertKind.primary)]);
      if (mounted) context.go('/signin');
    } on ApiException catch (e) {
      if (mounted) await showErrorAlert(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
        back: '/signin',
        children: [
          const AuthHeader('Forgot password', 'We email you a link to set a new one.'),
          GroupedCard(
            inset: 0,
            margin: authButtonMargin(PassSpace.xxl),
            children: [
              FormFieldRow(
                  controller: _email,
                  placeholder: 'Email',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit()),
            ],
          ),
          PassButton('Send link',
              margin: authButtonMargin(PassSpace.xxl),
              enabled: _email.text.trim().isNotEmpty,
              busy: _busy,
              onPressed: _submit),
        ],
      );
}
