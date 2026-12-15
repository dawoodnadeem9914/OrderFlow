import 'package:flutter/material.dart';

import '../services/db.dart';
import '../utils.dart';

/// Customer Portal: the customer's own details.
/// Changes are saved with a secure RPC that only updates the
/// customer record linked to the signed-in account.
class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();

  String? _businessName;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final profile = await Db.myCustomerProfile();

      if (!mounted) return;

      if (profile == null) {
        setState(() {
          _loading = false;
          _error = 'Your account is not linked to a shop yet.';
        });
        return;
      }

      setState(() {
        _name.text = (profile['name'] ?? '').toString();
        _phone.text = (profile['phone'] ?? '').toString();
        _address.text = (profile['address'] ?? '').toString();
        _businessName = profile['business_name'] as String?;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = Db.errorMessage(e);
      });
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    try {
      await Db.updateMyCustomerProfile(
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
      );

      if (!mounted) return;
      toast(context, 'Your details were saved.');
    } catch (e) {
      if (!mounted) return;
      toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _requiredField(String? value, String message, int max) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return message;
    if (text.length > max) return 'Too long (maximum $max characters)';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off_outlined, size: 56),
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _load();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    final email = Db.currentEmail();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // ---- Account (read-only) ----
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Account',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.mail_outline_rounded),
                        title: const Text('Email'),
                        subtitle: Text(email ?? '-'),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.storefront_outlined),
                        title: const Text('Shop'),
                        subtitle: Text(_businessName ?? '-'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ---- Editable details ----
              const Text(
                'Your details',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'The shop uses these for your orders, invoices and deliveries.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) =>
                    _requiredField(v, 'Enter your full name', 100),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (v) =>
                    _requiredField(v, 'Enter your phone number', 30),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _address,
                enabled: !_saving,
                minLines: 2,
                maxLines: 3,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Delivery address',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (v) =>
                    _requiredField(v, 'Enter your delivery address', 300),
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving...' : 'Save changes'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
