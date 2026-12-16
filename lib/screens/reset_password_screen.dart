import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../utils.dart';

const Color _navy = Color(0xFF14243A);
const Color _teal = Color(0xFF0F8B83);
const Color _muted = Color(0xFF718096);

/// The OrderFlow website. If a user clicks the link in the reset email
/// instead of typing the code, the link opens this site.
const String _webAppUrl = 'https://orderflow-my.netlify.app';

/// "Forgot password?" page, opened from the sign-in screen.
///
/// Step 1: enter your email and tap "Send code".
/// Step 2: enter the code from the email and tap "Verify code".
/// Step 3: enter and confirm a new password and tap "Reset password".
/// Then the user is signed out and sees the sign-in page again.
class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _codeFormKey = GlobalKey<FormState>();
  late final TextEditingController _email;
  final _code = TextEditingController();

  /// 0 = enter email, 1 = enter code, 2 = choose a new password.
  int _step = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  // ---- Step 1: send the email with the code ----

  Future<void> _sendCode() async {
    if (_loading || !_emailFormKey.currentState!.validate()) return;
    setState(() => _loading = true);

    // A small extra client that uses the "implicit" flow only for this email,
    // so the link in the email (if the user clicks it instead of typing the
    // code) works on any device. Typing the code works either way.
    final resetClient = SupabaseClient(
      supabaseUrl,
      supabaseAnonKey,
      authOptions: const AuthClientOptions(
        authFlowType: AuthFlowType.implicit,
        autoRefreshToken: false,
      ),
    );

    try {
      await resetClient.auth.resetPasswordForEmail(
        _email.text.trim(),
        redirectTo: kIsWeb ? '${Uri.base.origin}/' : '$_webAppUrl/',
      );
      if (!mounted) return;
      setState(() {
        _step = 1;
        _code.clear();
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      // Too many emails in a short time
      toast(
        context,
        e.statusCode == '429'
            ? 'Please wait a little before asking for another code.'
            : e.message,
      );
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not send the email. Check your connection.');
      }
    } finally {
      await resetClient.dispose();
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---- Step 2: check the code ----

  Future<void> _verifyCode() async {
    if (_loading || !_codeFormKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      // A correct code signs the user in for this one purpose.
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.recovery,
        email: _email.text.trim(),
        token: _code.text.trim(),
      );
      if (!mounted) return;
      setState(() => _step = 2);
    } on AuthException catch (_) {
      if (mounted) {
        toast(context, 'This code is wrong or has expired. Try again.');
      }
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not check the code. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---- Leaving the page ----

  /// Back / cancel: if the code was already accepted, sign out again so the
  /// user is not left signed in without a new password.
  Future<void> _leave() async {
    if (_step == 2) {
      await Supabase.instance.client.auth.signOut();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Forgot your password?',
      'Enter the code',
      'Set a new password',
    ];

    return PopScope(
      canPop: _step < 2,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6FA),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _loading ? null : _leave,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StepDots(step: _step),
                        const SizedBox(height: 20),
                        Icon(
                          [
                            Icons.mail_outline_rounded,
                            Icons.pin_outlined,
                            Icons.lock_reset_rounded,
                          ][_step],
                          size: 44,
                          color: _teal,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          titles[_step],
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _navy,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 22),
                        if (_step == 0) _buildEmailStep(),
                        if (_step == 1) _buildCodeStep(),
                        if (_step == 2)
                          NewPasswordForm(onSaved: _passwordSaved),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// After step 3: sign out and go back to the sign-in page.
  Future<void> _passwordSaved() async {
    toast(context, 'Password changed. Sign in with your new password.');
    await Supabase.instance.client.auth.signOut();
    if (mounted) Navigator.of(context).pop();
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Enter the email you use for OrderFlow. We will send you a code '
            'to reset your password.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.5),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _email,
            enabled: !_loading,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Email address',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              final valid =
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
              return valid ? null : 'Enter a valid email address';
            },
            onFieldSubmitted: (_) => _sendCode(),
          ),
          const SizedBox(height: 20),
          _MainButton(
            label: 'Send code',
            loading: _loading,
            onPressed: _sendCode,
          ),
        ],
      ),
    );
  }

  Widget _buildCodeStep() {
    return Form(
      key: _codeFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'If an account exists for ${_email.text.trim()}, we have sent a '
            'code to it. Enter the code below. No email? Check your spam '
            'folder.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, height: 1.5),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _code,
            enabled: !_loading,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            autofillHints: const [AutofillHints.oneTimeCode],
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 6,
              fontWeight: FontWeight.w700,
            ),
            decoration: const InputDecoration(
              hintText: '000000',
              counterText: '',
            ),
            maxLength: 10,
            validator: (value) {
              final code = value?.trim() ?? '';
              return RegExp(r'^[0-9]{6,10}$').hasMatch(code)
                  ? null
                  : 'Enter the code from the email';
            },
            onFieldSubmitted: (_) => _verifyCode(),
          ),
          const SizedBox(height: 20),
          _MainButton(
            label: 'Verify code',
            loading: _loading,
            onPressed: _verifyCode,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _loading ? null : () => setState(() => _step = 0),
                child: const Text('Change email'),
              ),
              TextButton(
                onPressed: _loading ? null : _sendCode,
                child: const Text('Send a new code'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// New password + confirm password + "Reset password" button.
/// Used on the forgot-password page and on [SetNewPasswordScreen].
class NewPasswordForm extends StatefulWidget {
  /// Called after the new password was saved.
  final Future<void> Function() onSaved;

  const NewPasswordForm({super.key, required this.onSaved});

  @override
  State<NewPasswordForm> createState() => _NewPasswordFormState();
}

class _NewPasswordFormState extends State<NewPasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _loading = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: _password.text),
      );
      await widget.onSaved();
    } on AuthException catch (e) {
      if (!mounted) return;
      // Supabase refuses a new password that is the same as the old one.
      toast(
        context,
        e.message.toLowerCase().contains('different')
            ? 'Choose a password that is different from your old one.'
            : e.message,
      );
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not change the password. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Choose a new password for your OrderFlow account.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.5),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _password,
            enabled: !_loading,
            autofocus: true,
            obscureText: !_showPassword,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: 'New password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            validator: (value) => (value == null || value.length < 6)
                ? 'Password must be at least 6 characters'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirm,
            enabled: !_loading,
            obscureText: !_showPassword,
            decoration: const InputDecoration(
              labelText: 'Confirm new password',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
            validator: (value) =>
                value != _password.text ? 'The passwords do not match' : null,
            onFieldSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 20),
          _MainButton(
            label: 'Reset password',
            loading: _loading,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// Shown by main.dart when the user clicked the link in the reset email
/// (on the website) instead of typing the code.
class SetNewPasswordScreen extends StatelessWidget {
  const SetNewPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.lock_reset_rounded,
                        size: 44,
                        color: _teal,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Set a new password',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _navy,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 22),
                      NewPasswordForm(
                        onSaved: () async {
                          toast(
                            context,
                            'Password changed. Sign in with your new '
                            'password.',
                          );
                          // Signing out shows the sign-in page again.
                          await Supabase.instance.client.auth.signOut();
                        },
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () =>
                            Supabase.instance.client.auth.signOut(),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The big teal button with a loading spinner.
class _MainButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback onPressed;

  const _MainButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(label),
      ),
    );
  }
}

/// Three small dots that show which step the user is on.
class _StepDots extends StatelessWidget {
  final int step;

  const _StepDots({required this.step});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (i) {
        final active = i <= step;
        return Container(
          width: i == step ? 26 : 10,
          height: 10,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: active ? _teal : const Color(0xFFD5DDE7),
            borderRadius: BorderRadius.circular(10),
          ),
        );
      }),
    );
  }
}
