import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils.dart';

const Color _navy = Color(0xFF14243A);
const Color _teal = Color(0xFF0F8B83);
const Color _muted = Color(0xFF718096);

/// "Forgot password?" dialog.
///
/// Step 1: the user types their email and we ask Supabase to send a reset
/// email. Step 2: the user types the code from that email.
///
/// When the code (or the link in the email) is accepted, Supabase signs the
/// user in and sends the "passwordRecovery" event. main.dart listens for it
/// and opens [SetNewPasswordScreen].
class ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;

  const ForgotPasswordDialog({super.key, this.initialEmail = ''});

  static Future<void> show(BuildContext context, {String email = ''}) {
    return showDialog<void>(
      context: context,
      builder: (_) => ForgotPasswordDialog(initialEmail: email),
    );
  }

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email;
  final _code = TextEditingController();

  bool _codeSent = false;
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

  Future<void> _sendEmail() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        _email.text.trim(),
        // On the web the link in the email opens this website again.
        // (The Android app uses the code instead, so no link is needed.)
        redirectTo: kIsWeb ? '${Uri.base.origin}/' : null,
      );
      if (!mounted) return;
      setState(() => _codeSent = true);
    } on AuthException catch (e) {
      if (!mounted) return;
      // Too many requests in a short time
      if (e.statusCode == '429') {
        toast(context, 'Please wait a minute before asking for another email.');
      } else {
        toast(context, e.message);
      }
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not send the email. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.recovery,
        email: _email.text.trim(),
        token: _code.text.trim(),
      );
      // Success: main.dart now shows the "Set a new password" screen.
      if (mounted) Navigator.of(context).pop();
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Reset your password',
        style: TextStyle(color: _navy, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _codeSent
                    ? 'If an account exists for this email, we have sent a '
                        'reset email. Enter the code from the email below.'
                        '${kIsWeb ? ' You can also click the link in the '
                            'email in this browser.' : ''}'
                    : 'Enter the email you use for OrderFlow. We will send '
                        'you a code to reset your password.',
                style: const TextStyle(color: _muted, height: 1.5),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _email,
                enabled: !_loading && !_codeSent,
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
                onFieldSubmitted: (_) => _sendEmail(),
              ),
              if (_codeSent) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _code,
                  enabled: !_loading,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  decoration: const InputDecoration(
                    labelText: 'Code from the email',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                  validator: (value) {
                    final code = value?.trim() ?? '';
                    return RegExp(r'^[0-9]{6,10}$').hasMatch(code)
                        ? null
                        : 'Enter the code from the email';
                  },
                  onFieldSubmitted: (_) => _verifyCode(),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _loading ? null : _sendEmail,
                    child: const Text('Send the email again'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _loading ? null : (_codeSent ? _verifyCode : _sendEmail),
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_codeSent ? 'Continue' : 'Send reset email'),
        ),
      ],
    );
  }
}

/// Shown after the reset code or reset link was accepted.
/// The user is signed in for this one purpose and must choose a new password.
class SetNewPasswordScreen extends StatefulWidget {
  /// Called when the password was changed (the user stays signed in).
  final VoidCallback onDone;

  const SetNewPasswordScreen({super.key, required this.onDone});

  @override
  State<SetNewPasswordScreen> createState() => _SetNewPasswordScreenState();
}

class _SetNewPasswordScreenState extends State<SetNewPasswordScreen> {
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
      if (!mounted) return;
      toast(context, 'Password changed. You are now signed in.');
      widget.onDone();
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

  /// Leaves without changing the password.
  Future<void> _cancel() async {
    await Supabase.instance.client.auth.signOut();
  }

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
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.lock_reset_rounded,
                            size: 44, color: _teal),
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
                        const SizedBox(height: 8),
                        const Text(
                          'Choose a new password for your OrderFlow account.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _muted, height: 1.5),
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _password,
                          enabled: !_loading,
                          obscureText: !_showPassword,
                          autofillHints: const [AutofillHints.newPassword],
                          decoration: InputDecoration(
                            labelText: 'New password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Hide password'
                                  : 'Show password',
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                          validator: (value) =>
                              (value == null || value.length < 6)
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
                          validator: (value) => value != _password.text
                              ? 'The passwords do not match'
                              : null,
                          onFieldSubmitted: (_) => _save(),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: _loading ? null : _save,
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Save new password'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _loading ? null : _cancel,
                          child: const Text('Cancel and sign out'),
                        ),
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
}
