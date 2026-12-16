import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../utils.dart';

const Color _navy = Color(0xFF14243A);
const Color _teal = Color(0xFF0F8B83);
const Color _muted = Color(0xFF718096);

/// The OrderFlow website. Reset links in the email always open this site.
const String _webAppUrl = 'https://orderflow-my.netlify.app';

/// "Forgot password?" dialog.
///
/// The user types their email and Supabase sends a reset link. The link
/// opens the OrderFlow website, signs the user in for this one purpose and
/// sends the "passwordRecovery" event. main.dart listens for it and opens
/// [SetNewPasswordScreen]. Android users reset on the website and then sign
/// in to the app with the new password.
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

  bool _sent = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendEmail() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    // A small extra client that uses the "implicit" flow only for this email.
    // The app's normal client uses PKCE, whose reset link only works in the
    // same browser that asked for it. With the implicit flow the link works
    // on any device, for example on the phone of an Android user.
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
      setState(() => _sent = true);
    } on AuthException catch (e) {
      if (!mounted) return;
      // Too many emails in a short time
      if (e.statusCode == '429') {
        toast(context, 'Please wait a little before asking for another email.');
      } else {
        toast(context, e.message);
      }
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not send the email. Check your connection.');
      }
    } finally {
      await resetClient.dispose();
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
              if (_sent) ...[
                const Icon(Icons.mark_email_read_outlined,
                    size: 42, color: _teal),
                const SizedBox(height: 12),
                Text(
                  'If an account exists for ${_email.text.trim()}, we have '
                  'sent a reset link. Open the email and click the link. '
                  'It opens the OrderFlow website, where you choose a new '
                  'password.'
                  '${kIsWeb ? '' : ' Then sign in here with your new password.'}',
                  style: const TextStyle(color: _muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                const Text(
                  'No email? Check your spam folder.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ] else ...[
                const Text(
                  'Enter the email you use for OrderFlow. We will send you '
                  'a link to reset your password.',
                  style: TextStyle(color: _muted, height: 1.5),
                ),
                const SizedBox(height: 18),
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
                  onFieldSubmitted: (_) => _sendEmail(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: _sent
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ]
          : [
              TextButton(
                onPressed: _loading ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: _loading ? null : _sendEmail,
                child: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Send reset link'),
              ),
            ],
    );
  }
}

/// Shown after the reset link was opened.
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
