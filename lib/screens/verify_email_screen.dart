import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils.dart';

const Color _navy = Color(0xFF14243A);
const Color _teal = Color(0xFF0F8B83);
const Color _muted = Color(0xFF718096);

/// "Confirm your email" page.
///
/// Shown after creating an account (when Supabase asks for email
/// confirmation) and when someone tries to sign in before confirming.
/// The user types the code from the email. A correct code confirms the
/// email and signs the user in, so the app opens straight away.
class VerifyEmailScreen extends StatefulWidget {
  final String email;

  /// True when we should send a new code as soon as the page opens
  /// (used when an unconfirmed user tries to sign in).
  final bool sendCodeOnOpen;

  const VerifyEmailScreen({
    super.key,
    required this.email,
    this.sendCodeOnOpen = false,
  });

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.sendCodeOnOpen) {
      // Wait until the page is on screen so messages can be shown.
      WidgetsBinding.instance.addPostFrameCallback((_) => _resend());
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.signup,
        email: widget.email,
        token: _code.text.trim(),
      );
      if (!mounted) return;
      toast(context, 'Email confirmed. Welcome to OrderFlow!');
      // The user is now signed in; main.dart shows their app underneath.
      Navigator.of(context).popUntil((route) => route.isFirst);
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

  Future<void> _resend() async {
    if (_loading) return;
    setState(() => _loading = true);

    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: widget.email,
      );
      if (mounted) toast(context, 'We sent a new code to ${widget.email}.');
    } on AuthException catch (e) {
      if (!mounted) return;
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
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      appBar: AppBar(backgroundColor: Colors.transparent),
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
                        const Icon(
                          Icons.mark_email_unread_outlined,
                          size: 44,
                          color: _teal,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Confirm your email',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _navy,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'We sent a code to ${widget.email}. Enter it below '
                          'to finish creating your account. No email? Check '
                          'your spam folder.',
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
                          maxLength: 10,
                          style: const TextStyle(
                            fontSize: 22,
                            letterSpacing: 6,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: const InputDecoration(
                            hintText: '000000',
                            counterText: '',
                          ),
                          validator: (value) {
                            final code = value?.trim() ?? '';
                            return RegExp(r'^[0-9]{6,10}$').hasMatch(code)
                                ? null
                                : 'Enter the code from the email';
                          },
                          onFieldSubmitted: (_) => _verify(),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: _loading ? null : _verify,
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Confirm email'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _loading ? null : _resend,
                          child: const Text('Send a new code'),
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
