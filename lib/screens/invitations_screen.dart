import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/db.dart';
import '../utils.dart';

/// Owner: business name, shop join code and all invitations.
///
/// - Shop code: anyone with it can join this shop as a customer.
/// - Invite someone new: a single-use code for one person who is
///   not in the customer list yet.
/// - Existing customers are invited from their customer profile.
class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({super.key});

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF718096);

  Map<String, dynamic>? _business;
  List<Map<String, dynamic>> _invitations = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final business = await Db.myBusiness();
      final invitations = await Db.customerPortalInvitations();

      if (!mounted) return;

      setState(() {
        _business = business;
        _invitations = invitations;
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

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load();
  }

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) toast(context, '$what copied');
  }

  /// Runs an action with a busy flag and shows any error.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      await action();
    } catch (e) {
      if (mounted) toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Business name ----

  Future<void> _editBusinessName() async {
    final controller = TextEditingController(
      text: (_business?['name'] ?? '').toString(),
    );

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Business name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g. Ema Bakery',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    // The controller is not disposed here on purpose: the dialog may
    // still be animating closed. It is freed automatically.

    if (newName == null || newName.isEmpty) return;

    await _run(() async {
      await Db.updateMyBusiness(newName);
      if (mounted) toast(context, 'Business name saved');
      await _load();
    });
  }

  // ---- Shop code ----

  Future<void> _regenerateCode() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Make a new shop code?'),
        content: const Text(
          'The current code will stop working. Customers who already '
          'joined are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep current code'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Make new code'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _run(() async {
      await Db.regenerateJoinCode();
      if (mounted) toast(context, 'New shop code created');
      await _load();
    });
  }

  // ---- Invite someone new ----

  Future<void> _inviteNewCustomer() async {
    final controller = TextEditingController();

    final label = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invite a new customer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Creates a single-use invitation code for one person. '
              'They enter their own name, phone and address when they '
              'join, and appear in your Customers list automatically.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 100,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Who is it for? (optional)',
                hintText: 'e.g. Aisha from Instagram',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Create invitation'),
          ),
        ],
      ),
    );

    // The controller is not disposed here on purpose: the dialog may
    // still be animating closed. It is freed automatically.

    // null = cancelled; empty text = no label (allowed)
    if (label == null) return;

    await _run(() async {
      final token =
          await Db.createNewCustomerInvitation(label.isEmpty ? null : label);
      await _load();
      if (mounted) await _showToken(token, label);
    });
  }

  Future<void> _showToken(String token, String label) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.verified_user_outlined, color: _teal),
        title: const Text('Invitation created'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.isEmpty
                  ? 'Share this invitation code privately.'
                  : 'Share this invitation code privately with $label.',
            ),
            const SizedBox(height: 12),
            SelectableText(
              token,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            const Text(
              'It expires after 7 days and can only be used once.',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: token));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) toast(context, 'Invitation code copied');
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy code'),
          ),
        ],
      ),
    );
  }

  Future<void> _revoke(Map<String, dynamic> invitation) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Revoke invitation?'),
        content: Text(
          'The code for ${invitation['display_name']} will stop working.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _run(() async {
      await Db.revokeCustomerPortalInvitation(invitation['id'].toString());
      if (mounted) toast(context, 'Invitation revoked');
      await _load();
    });
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      body: SafeArea(child: _buildBody()),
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
              const Icon(Icons.cloud_off_outlined, size: 56),
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    final pending = _invitations.where((i) => i['status'] == 'pending').length;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Invitations',
                      style: TextStyle(
                        color: _navy,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Let customers join your shop and order online',
                      style: TextStyle(color: _muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _busy ? null : _reload,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _buildShopCodeCard(),
          const SizedBox(height: 16),
          _buildInviteNewCard(),
          const SizedBox(height: 28),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'All invitations',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '$pending pending',
                style: const TextStyle(color: _muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_invitations.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No invitations yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted),
                ),
              ),
            )
          else
            ..._invitations.map(_buildInvitationTile),
        ],
      ),
    );
  }

  Widget _buildShopCodeCard() {
    final name = (_business?['name'] ?? '').toString();
    final code = (_business?['join_code'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14243A), Color(0xFF1E4A5F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_outlined, color: Colors.white70),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _busy ? null : _editBusinessName,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Rename'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'SHOP CODE',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            code,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: 6,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Anyone with this code can create a customer account and '
            'order from your shop. Share it on WhatsApp, Instagram or '
            'your receipts.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _copy(code, 'Shop code'),
                style: FilledButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy code'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _regenerateCode,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: const Text('New code'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInviteNewCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.person_add_alt_outlined, color: _teal),
                SizedBox(width: 10),
                Text(
                  'Invite one person',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Single-use code for someone who is not in your Customers '
              'list yet. To link an EXISTING customer, open Customers → '
              'their profile → Invite to Customer Portal.',
              style: TextStyle(color: _muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : _inviteNewCustomer,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Invite a new customer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvitationTile(Map<String, dynamic> invitation) {
    final status = (invitation['status'] ?? '').toString();
    final isNew = invitation['is_new_customer'] == true;
    final created =
        DateTime.tryParse((invitation['created_at'] ?? '').toString());
    final expires =
        DateTime.tryParse((invitation['expires_at'] ?? '').toString());

    final Color color;
    switch (status) {
      case 'pending':
        color = Colors.orange;
        break;
      case 'used':
        color = Colors.green;
        break;
      case 'expired':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
    }

    String subtitle = isNew ? 'New customer' : 'Existing customer';
    if (created != null) {
      subtitle += '  •  Created ${dateFmt.format(created.toLocal())}';
    }
    if (status == 'pending' && expires != null) {
      subtitle += '\nExpires ${dateFmt.format(expires.toLocal())}';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          (invitation['display_name'] ?? '').toString(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          cap(status),
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (status == 'pending') ...[
              IconButton(
                tooltip: 'Copy invitation code',
                onPressed: _busy
                    ? null
                    : () => _copy(
                          invitation['token'].toString(),
                          'Invitation code',
                        ),
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: 'Revoke',
                onPressed: _busy ? null : () => _revoke(invitation),
                icon: const Icon(Icons.block_rounded, color: Colors.red),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
