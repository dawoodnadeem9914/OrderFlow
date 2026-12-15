import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/db.dart';
import '../services/images.dart';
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

  /// Invitation list filter: all, pending, used, revoked or expired.
  String _filter = 'all';

  // Pickup & delivery settings (edited here, saved with one button)
  bool _pickupEnabled = true;
  bool _deliveryEnabled = false;
  final TextEditingController _feeController = TextEditingController();
  final TextEditingController _pickupAddressController =
      TextEditingController();
  bool _savingDelivery = false;

  @override
  void dispose() {
    _feeController.dispose();
    _pickupAddressController.dispose();
    super.dispose();
  }

  void _applyDeliverySettings(Map<String, dynamic> business) {
    _pickupEnabled = business['pickup_enabled'] != false;
    _deliveryEnabled = business['delivery_enabled'] == true;
    final fee = (business['delivery_fee'] as num?)?.toDouble() ?? 0;
    _feeController.text = fee.toStringAsFixed(2);
    _pickupAddressController.text =
        (business['pickup_address'] ?? '').toString();
  }

  Future<void> _saveDelivery() async {
    final fee = double.tryParse(_feeController.text.trim());

    if (!_pickupEnabled && !_deliveryEnabled) {
      toast(context, 'Turn on pickup, delivery or both.');
      return;
    }
    if (fee == null || fee < 0 || fee > 1000) {
      toast(context, 'Enter a delivery fee between RM 0 and RM 1000.');
      return;
    }

    setState(() => _savingDelivery = true);

    try {
      await Db.updateMyBusinessDelivery(
        pickupEnabled: _pickupEnabled,
        deliveryEnabled: _deliveryEnabled,
        deliveryFee: fee,
        pickupAddress: _pickupAddressController.text.trim(),
      );
      if (mounted) toast(context, 'Pickup & delivery settings saved');
    } catch (e) {
      if (mounted) toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _savingDelivery = false);
    }
  }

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
        _applyDeliverySettings(business);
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

  // ---- Shop logo ----

  Future<void> _changeLogo() async {
    final image = await ImageService.pick(context, maxSize: 600);
    if (image == null || !mounted) return;

    await _run(() async {
      final newPath = await ImageService.upload('logo', image);

      try {
        final oldPath = await Db.updateMyBusinessLogo(newPath);
        await ImageService.delete(oldPath);
      } catch (e) {
        await ImageService.delete(newPath); // don't keep an unused file
        rethrow;
      }

      if (mounted) toast(context, 'Shop logo updated');
      await _load();
    });
  }

  Future<void> _removeLogo() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove shop logo?'),
        content: const Text('Customers will see a plain shop icon instead.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep logo'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _run(() async {
      final oldPath = await Db.updateMyBusinessLogo(null);
      await ImageService.delete(oldPath);
      if (mounted) toast(context, 'Shop logo removed');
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

  Future<void> _delete(Map<String, dynamic> invitation) async {
    final status = (invitation['status'] ?? '').toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete invitation?'),
        content: Text(
          status == 'used'
              ? 'This removes the invitation for '
                  '${invitation['display_name']} from the list. '
                  'The customer stays linked to your shop.'
              : 'The invitation for ${invitation['display_name']} will be '
                  'removed and its code will stop working.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _run(() async {
      await Db.deleteCustomerPortalInvitation(invitation['id'].toString());
      if (mounted) toast(context, 'Invitation deleted');
      await _load();
    });
  }

  int _count(String status) => status == 'all'
      ? _invitations.length
      : _invitations.where((i) => i['status'] == status).length;

  Widget _buildFilterChips() {
    const filters = [
      ('all', 'All'),
      ('pending', 'Pending'),
      ('used', 'Used'),
      ('revoked', 'Revoked'),
      ('expired', 'Expired'),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in filters)
          ChoiceChip(
            label: Text('$label (${_count(value)})'),
            selected: _filter == value,
            onSelected: (_) => setState(() => _filter = value),
          ),
      ],
    );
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
    final visible = _filter == 'all'
        ? _invitations
        : _invitations.where((i) => i['status'] == _filter).toList();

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
          _buildDeliveryCard(),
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
          _buildFilterChips(),
          const SizedBox(height: 14),
          if (visible.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _invitations.isEmpty
                      ? 'No invitations yet.'
                      : 'No $_filter invitations.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted),
                ),
              ),
            )
          else
            ...visible.map(_buildInvitationTile),
        ],
      ),
    );
  }

  Widget _buildShopCodeCard() {
    final name = (_business?['name'] ?? '').toString();
    final code = (_business?['join_code'] ?? '').toString();
    final logoPath = _business?['logo_path'] as String?;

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
              Tooltip(
                message: logoPath == null ? 'No logo yet' : 'View shop logo',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  // Tapping only SHOWS the logo; changing it is a button.
                  onTap: logoPath == null
                      ? null
                      : () => showImagePreview(
                            context,
                            path: logoPath,
                            title: name,
                          ),
                  child: StoredImage(
                    path: logoPath,
                    width: 56,
                    height: 56,
                    radius: 14,
                    fit: BoxFit.contain,
                    placeholderIcon: Icons.storefront_outlined,
                  ),
                ),
              ),
              const SizedBox(width: 14),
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
                onPressed: _busy ? null : _changeLogo,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                icon: const Icon(Icons.image_outlined, size: 18),
                label: Text(logoPath == null ? 'Add logo' : 'Change logo'),
              ),
              if (logoPath != null)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _removeLogo,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFFB4B4),
                    side: const BorderSide(color: Color(0x80FFB4B4)),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Remove logo'),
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

  Widget _buildDeliveryCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.local_shipping_outlined, color: _teal),
                SizedBox(width: 10),
                Text(
                  'Pickup & delivery',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose how customers receive their orders. The delivery fee '
              'is added to the order total by the server.',
              style: TextStyle(color: _muted, fontSize: 13),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _pickupEnabled,
              onChanged: _savingDelivery
                  ? null
                  : (v) => setState(() => _pickupEnabled = v),
              title: const Text('Pickup from the shop'),
              subtitle: const Text('Customers collect their order'),
            ),
            if (_pickupEnabled)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _pickupAddressController,
                  enabled: !_savingDelivery,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: 'Pickup address (shown to customers)',
                    prefixIcon: Icon(Icons.storefront_outlined),
                  ),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _deliveryEnabled,
              onChanged: _savingDelivery
                  ? null
                  : (v) => setState(() => _deliveryEnabled = v),
              title: const Text('Delivery'),
              subtitle: const Text('You deliver to the customer\'s address'),
            ),
            if (_deliveryEnabled)
              TextField(
                controller: _feeController,
                enabled: !_savingDelivery,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Delivery fee',
                  prefixText: 'RM ',
                  prefixIcon: Icon(Icons.payments_outlined),
                  helperText: 'Use 0.00 for free delivery',
                ),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _savingDelivery ? null : _saveDelivery,
              icon: _savingDelivery
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Save settings'),
            ),
          ],
        ),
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
                tooltip: 'Revoke (stop the code working)',
                onPressed: _busy ? null : () => _revoke(invitation),
                icon: const Icon(Icons.block_rounded, color: Colors.orange),
              ),
            ],
            IconButton(
              tooltip: 'Delete invitation',
              onPressed: _busy ? null : () => _delete(invitation),
              icon: const Icon(Icons.delete_outline, color: Colors.red),
            ),
          ],
        ),
      ),
    );
  }
}
