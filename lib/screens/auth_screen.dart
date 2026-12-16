import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/db.dart';
import '../utils.dart';
import 'privacy_policy_screen.dart';
import 'reset_password_screen.dart';
import 'verify_email_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  // Sign-up details
  final _businessName = TextEditingController();
  final _fullName = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();

  /// Sign-up account type: false = customer, true = business owner.
  bool _isOwner = false;

  bool _isLogin = true;
  bool _loading = false;
  bool _showPassword = false;

  // Live check while creating an account: is the email / phone taken?
  Timer? _checkTimer;
  bool _checking = false;
  bool _emailTaken = false;
  bool _phoneTaken = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(_scheduleCheck);
    _phone.addListener(_scheduleCheck);
  }

  /// Waits until typing stops (0.6 s), then asks the server.
  void _scheduleCheck() {
    if (_isLogin) return;
    _checkTimer?.cancel();
    _checkTimer = Timer(const Duration(milliseconds: 600), _runCheck);
  }

  Future<void> _runCheck() async {
    if (_isLogin || !mounted) return;
    final email = _email.text.trim();
    final phone = _isOwner ? '' : _phone.text.trim();
    if (email.isEmpty && phone.isEmpty) return;

    setState(() => _checking = true);
    try {
      final result = await Db.signupCheck(email: email, phone: phone);
      if (!mounted) return;
      // Ignore an old answer if the text changed meanwhile
      if (email != _email.text.trim()) return;
      setState(() {
        _emailTaken = result['email_taken'] == true;
        _phoneTaken = !_isOwner && result['phone_taken'] == true;
      });
    } catch (_) {
      // Not fatal: the server still checks when the account is created.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF718096);

  @override
  void dispose() {
    _checkTimer?.cancel();
    _email.dispose();
    _password.dispose();
    _businessName.dispose();
    _fullName.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;

    if (!_isLogin && (_emailTaken || _phoneTaken)) {
      toast(
        context,
        _emailTaken
            ? 'This email already has an account. Please sign in instead.'
            : 'This phone number is already used by another account.',
      );
      return;
    }

    setState(() => _loading = true);
    final auth = Supabase.instance.client.auth;

    try {
      if (_isLogin) {
        await auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      } else {
        // The database reads account_type to give the new account
        // the right role. Owners also get their own business.
        final result = await auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: _isOwner
              ? {
                  'account_type': 'owner',
                  'business_name': _businessName.text.trim(),
                }
              : {
                  'account_type': 'customer',
                  'full_name': _fullName.text.trim(),
                  'phone': _phone.text.trim(),
                  'address': _address.text.trim(),
                },
        );

        // When email confirmation is on, there is no session yet:
        // the user must type the code we just emailed them.
        if (result.session == null && mounted) {
          final email = _email.text.trim();
          setState(() => _isLogin = true);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => VerifyEmailScreen(email: email),
            ),
          );
        }
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      // Signing in before confirming the email: send a new code and
      // open the confirm page.
      if (_isLogin && e.code == 'email_not_confirmed') {
        toast(context, 'Please confirm your email first.');
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VerifyEmailScreen(
              email: _email.text.trim(),
              sendCodeOnOpen: true,
            ),
          ),
        );
      } else {
        toast(context, e.message);
      }
    } catch (e) {
      if (mounted) toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleMode() {
    if (_loading) return;
    setState(() {
      _isLogin = !_isLogin;
      _formKey.currentState?.reset();
      _password.clear();
      _emailTaken = false;
      _phoneTaken = false;
    });
    _scheduleCheck();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= 900;
            final compact = constraints.maxWidth < 480;

            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(compact ? 18 : 32),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: desktop ? 1040 : 470,
                  ),
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: const Color(0xFFE4EAF1)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1414263D),
                          blurRadius: 40,
                          offset: Offset(0, 18),
                        ),
                      ],
                    ),
                    child: desktop
                        // IntrinsicHeight + stretch: the brand panel is
                        // always exactly as tall as the form beside it.
                        ? IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _BrandPanel(
                                    navy: _navy,
                                    teal: _teal,
                                    forCustomer: !_isLogin && !_isOwner,
                                  ),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 54,
                                      vertical: 52,
                                    ),
                                    child: _buildForm(compact: false),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 24 : 38,
                              vertical: compact ? 30 : 42,
                            ),
                            child: _buildForm(compact: compact),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildForm({required bool compact}) {
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact || MediaQuery.sizeOf(context).width < 900) ...[
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_teal, Color(0xFF16A69B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    color: Colors.white,
                    size: 29,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'OrderFlow',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _navy,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Your business, beautifully organised.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 13),
              ),
              const SizedBox(height: 34),
            ],
            _buildModeTabs(),
            const SizedBox(height: 26),
            Text(
              _isLogin ? 'Welcome back' : 'Create your account',
              style: const TextStyle(
                color: _navy,
                fontSize: 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.7,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isLogin
                  ? 'Sign in to your OrderFlow account.'
                  : _isOwner
                      ? 'Create your business and start managing orders.'
                      : 'Create your account to start ordering.',
              style: const TextStyle(
                color: _muted,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            if (!_isLogin) ...[
              const _FieldLabel('I WANT TO'),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: _RoleCard(
                      title: "I'm a customer",
                      subtitle: 'Order from a shop',
                      icon: Icons.shopping_bag_outlined,
                      selected: !_isOwner,
                      onTap: _loading
                          ? null
                          : () {
                              setState(() => _isOwner = false);
                              _scheduleCheck();
                            },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RoleCard(
                      title: 'I run a business',
                      subtitle: 'Manage my shop',
                      icon: Icons.storefront_outlined,
                      selected: _isOwner,
                      onTap: _loading
                          ? null
                          : () {
                              setState(() {
                                _isOwner = true;
                                _phoneTaken = false;
                              });
                              _scheduleCheck();
                            },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 19),
              if (_isOwner) ...[
                const _FieldLabel('BUSINESS NAME'),
                const SizedBox(height: 9),
                TextFormField(
                  controller: _businessName,
                  enabled: !_loading,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  decoration: _inputDecoration(
                    hint: 'e.g. Ema Bakery',
                    icon: Icons.storefront_outlined,
                  ),
                  validator: (value) =>
                      _required(value, 'Enter your business name', max: 80),
                ),
              ] else ...[
                const _FieldLabel('FULL NAME'),
                const SizedBox(height: 9),
                TextFormField(
                  controller: _fullName,
                  enabled: !_loading,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: _inputDecoration(
                    hint: 'Your full name',
                    icon: Icons.person_outline_rounded,
                  ),
                  validator: (value) =>
                      _required(value, 'Enter your full name', max: 100),
                ),
                const SizedBox(height: 19),
                const _FieldLabel('PHONE NUMBER'),
                const SizedBox(height: 9),
                TextFormField(
                  controller: _phone,
                  enabled: !_loading,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  decoration: _inputDecoration(
                    hint: 'e.g. +60 12 345 6789',
                    icon: Icons.phone_outlined,
                  ).copyWith(
                    errorMaxLines: 2,
                    errorText: _phoneTaken
                        ? 'This phone number is already registered. '
                            'Sign in, or use another number.'
                        : null,
                    suffixIcon: _liveCheckIcon(
                      taken: _phoneTaken,
                      filled: _phone.text.trim().length >= 7,
                    ),
                  ),
                  validator: (value) {
                    if (_phoneTaken) {
                      return 'This phone number is already registered.';
                    }
                    final message =
                        _required(value, 'Enter your phone number', max: 30);
                    if (message != null) return message;
                    final digits =
                        value!.replaceAll(RegExp(r'[^0-9]'), '').length;
                    return digits < 7 ? 'Enter a valid phone number' : null;
                  },
                ),
                const SizedBox(height: 19),
                const _FieldLabel('DELIVERY ADDRESS'),
                const SizedBox(height: 9),
                TextFormField(
                  controller: _address,
                  enabled: !_loading,
                  minLines: 2,
                  maxLines: 3,
                  keyboardType: TextInputType.streetAddress,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.fullStreetAddress],
                  decoration: _inputDecoration(
                    hint: 'Street, city, postcode',
                    icon: Icons.location_on_outlined,
                  ),
                  validator: (value) =>
                      _required(value, 'Enter your delivery address', max: 300),
                ),
              ],
              const SizedBox(height: 19),
            ],
            const _FieldLabel('EMAIL ADDRESS'),
            const SizedBox(height: 9),
            TextFormField(
              controller: _email,
              enabled: !_loading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email
              ],
              decoration: _inputDecoration(
                hint: 'you@example.com',
                icon: Icons.mail_outline_rounded,
              ).copyWith(
                errorMaxLines: 2,
                errorText: !_isLogin && _emailTaken
                    ? 'This email already has an account. Sign in instead.'
                    : null,
                suffixIcon: _isLogin
                    ? null
                    : _liveCheckIcon(
                        taken: _emailTaken,
                        filled: _email.text.contains('@'),
                      ),
              ),
              validator: (value) {
                if (!_isLogin && _emailTaken) {
                  return 'This email already has an account.';
                }
                final email = value?.trim() ?? '';
                final valid =
                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
                return valid ? null : 'Enter a valid email address';
              },
            ),
            const SizedBox(height: 19),
            const _FieldLabel('PASSWORD'),
            const SizedBox(height: 9),
            TextFormField(
              controller: _password,
              enabled: !_loading,
              obscureText: !_showPassword,
              textInputAction: TextInputAction.done,
              autofillHints: _isLogin
                  ? const [AutofillHints.password]
                  : const [AutofillHints.newPassword],
              onFieldSubmitted: (_) {
                if (!_loading) _submit();
              },
              decoration: _inputDecoration(
                hint: 'Enter your password',
                icon: Icons.lock_outline_rounded,
              ).copyWith(
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  onPressed: _loading
                      ? null
                      : () => setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: _muted,
                    size: 20,
                  ),
                ),
              ),
              validator: (value) => (value == null || value.length < 6)
                  ? 'Password must be at least 6 characters'
                  : null,
            ),
            if (_isLogin)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _loading
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ForgotPasswordScreen(
                                initialEmail: _email.text,
                              ),
                            ),
                          ),
                  child: const Text(
                    'Forgot password?',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            SizedBox(height: _isLogin ? 12 : 26),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _loading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _teal.withValues(alpha: 0.55),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                  elevation: 0,
                ),
                child: _loading
                    ? const SizedBox(
                        width: 21,
                        height: 21,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _isLogin ? 'Sign in' : 'Create account',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 9),
                          const Icon(Icons.arrow_forward_rounded, size: 19),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: Divider(color: Color(0xFFE8EDF2))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR',
                    style: TextStyle(
                      color: Colors.blueGrey.shade300,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: Color(0xFFE8EDF2))),
              ],
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: _loading ? null : _toggleMode,
              style: TextButton.styleFrom(
                foregroundColor: _teal,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: Text(
                _isLogin
                    ? "Don't have an account?  Create one"
                    : 'Already have an account?  Sign in',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'SECURE ACCESS TO YOUR ORDERFLOW WORKSPACE',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFA0AAB7),
                fontSize: 9,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PrivacyPolicyScreen(),
                  ),
                ),
                child: const Text(
                  'Privacy policy',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Sign in | Create account" switch at the top of the form.
  Widget _buildModeTabs() {
    Widget tab(String label, bool active) {
      return Expanded(
        child: Material(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          elevation: active ? 1 : 0,
          shadowColor: const Color(0x22000000),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: active || _loading ? null : _toggleMode,
            child: SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    color: active ? _navy : _muted,
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab('Sign in', _isLogin),
          tab('Create account', !_isLogin),
        ],
      ),
    );
  }

  /// Returns an error message if the field is empty or too long.
  String? _required(String? value, String message, {required int max}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return message;
    if (text.length > max) return 'Too long (maximum $max characters)';
    return null;
  }

  /// Small icon at the end of a field: spinner, red cross or green tick.
  Widget? _liveCheckIcon({required bool taken, required bool filled}) {
    if (!filled) return null;
    if (_checking) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return Icon(
      taken ? Icons.cancel_rounded : Icons.check_circle_rounded,
      color: taken ? const Color(0xFFD64545) : _teal,
      size: 20,
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: const Color(0xFF8492A4)),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 17,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _teal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFD9485F)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFD9485F), width: 1.4),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF526174),
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.9,
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({
    required this.navy,
    required this.teal,
    this.forCustomer = false,
  });

  final Color navy;
  final Color teal;

  /// Customer sign-up shows shopping benefits instead of business ones.
  final bool forCustomer;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 600),
      padding: const EdgeInsets.all(48),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [navy, const Color(0xFF203B56), const Color(0xFF145B62)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -100,
            top: -100,
            child: _GlowCircle(size: 300, color: teal),
          ),
          const Positioned(
            left: -120,
            bottom: -130,
            child: _GlowCircle(size: 340, color: Color(0xFF2F8E91)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      color: Colors.white,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 13),
                  const Text(
                    'OrderFlow',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 48),
                  Text(
                    forCustomer
                        ? 'Shop local.\nOrder in a few taps.'
                        : 'Run your business.\nNot your paperwork.',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 37,
                      height: 1.18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.1,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    forCustomer
                        ? 'Browse products from every shop on OrderFlow, order '
                            'for pickup or delivery and follow each order live.'
                        : 'Orders, customers, stock and invoices in one place, '
                            'and an online shop your customers can order from.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.76),
                      fontSize: 15,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: 34),
                  _FeatureLine(
                    icon: forCustomer
                        ? Icons.storefront_outlined
                        : Icons.shopping_bag_outlined,
                    text: forCustomer
                        ? 'Products from many shops in one app'
                        : 'Manage orders and live stock',
                  ),
                  const SizedBox(height: 17),
                  _FeatureLine(
                    icon: forCustomer
                        ? Icons.local_shipping_outlined
                        : Icons.inventory_2_outlined,
                    text: forCustomer
                        ? 'Pickup or delivery, your choice'
                        : 'Your shop in the OrderFlow marketplace',
                  ),
                  const SizedBox(height: 17),
                  _FeatureLine(
                    icon: forCustomer
                        ? Icons.notifications_active_outlined
                        : Icons.insights_rounded,
                    text: forCustomer
                        ? 'Alerts when your order is ready'
                        : 'Invoices, delivery and reports',
                  ),
                  const SizedBox(height: 48),
                ],
              ),
              Text(
                'ONE WORKSPACE. MORE CONTROL.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  const _FeatureLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF71D8CE), size: 20),
        const SizedBox(width: 12),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.10),
      ),
    );
  }
}

/// One of the two account-type choices on the sign-up form.
class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  static const _teal = Color(0xFF0F8B83);
  static const _navy = Color(0xFF14243A);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFE6F6F2) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? _teal : const Color(0xFFE4EAF1),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? _teal : const Color(0xFF718096)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFF4A5A6E),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
