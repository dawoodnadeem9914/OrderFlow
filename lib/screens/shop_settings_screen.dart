import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account.dart';
import '../services/db.dart';
import '../services/images.dart';
import '../utils.dart';
import 'privacy_policy_screen.dart';

/// Owner: shop name, logo, shop join code and pickup & delivery.
/// (Invitations have their own page: invitations_screen.dart.)
class ShopSettingsScreen extends StatefulWidget {
  const ShopSettingsScreen({super.key});

  @override
  State<ShopSettingsScreen> createState() => _ShopSettingsScreenState();
}

class _ShopSettingsScreenState extends State<ShopSettingsScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF718096);

  Map<String, dynamic>? _business;
  bool _loading = true;
  bool _busy = false;
  String? _error;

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

      if (!mounted) return;

      setState(() {
        _business = business;
        _applyDeliverySettings(business);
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

  // ---- Marketplace ----

  Future<void> _setMarketplace(bool listed) async {
    await _run(() async {
      await Db.updateMyBusinessMarketplace(listed);
      if (mounted) {
        toast(
          context,
          listed
              ? 'Your shop is now shown in the marketplace'
              : 'Your shop is hidden. Customers need your shop code.',
        );
      }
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

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;

          final left = Column(
            children: [
              _buildShopCodeCard(),
              const SizedBox(height: 16),
              _buildMarketplaceCard(),
            ],
          );
          final right = _buildDeliveryCard();

          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildPageHeader(),
                      const SizedBox(height: 20),
                      _buildProfileHero(),
                      const SizedBox(height: 16),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: left),
                            const SizedBox(width: 16),
                            Expanded(flex: 6, child: right),
                          ],
                        )
                      else ...[
                        left,
                        const SizedBox(height: 16),
                        right,
                      ],
                      const SizedBox(height: 16),
                      _buildAccountCard(),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPageHeader() {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Shop settings',
                style: TextStyle(
                  color: _navy,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'How customers see and order from your shop',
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
    );
  }

  /// Navy card: logo, shop name and a summary of the settings.
  Widget _buildProfileHero() {
    final name = (_business?['name'] ?? '').toString();
    final logoPath = _business?['logo_path'] as String?;
    final listed = _business?['marketplace_listed'] != false;
    final pickup = _business?['pickup_enabled'] != false;
    final delivery = _business?['delivery_enabled'] == true;
    final fee = (_business?['delivery_fee'] as num?)?.toDouble() ?? 0;

    final logo = InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => showImagePreview(
        context,
        path: logoPath,
        title: name.isEmpty ? 'Shop logo' : name,
      ),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: StoredImage(
          path: logoPath,
          width: 84,
          height: 84,
          radius: 16,
          fit: BoxFit.contain,
          placeholderIcon: Icons.storefront_outlined,
        ),
      ),
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Rename shop',
              onPressed: _busy ? null : _editBusinessName,
              color: Colors.white70,
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _heroChip(
              listed ? Icons.public_rounded : Icons.lock_outline_rounded,
              listed ? 'In marketplace' : 'Hidden · code only',
            ),
            if (pickup) _heroChip(Icons.storefront_outlined, 'Pickup'),
            if (delivery)
              _heroChip(
                Icons.local_shipping_outlined,
                fee <= 0 ? 'Free delivery' : 'Delivery ${money.format(fee)}',
              ),
          ],
        ),
      ],
    );

    final logoButtons = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          onPressed: _busy ? null : _changeLogo,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: _navy,
          ),
          icon: const Icon(Icons.image_outlined, size: 18),
          label: Text(logoPath == null ? 'Add logo' : 'Change logo'),
        ),
        if (logoPath != null)
          OutlinedButton.icon(
            onPressed: _busy ? null : _removeLogo,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFFB4AB),
              side: const BorderSide(color: Color(0x66FFB4AB)),
              minimumSize: const Size(0, 46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Remove'),
          ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14243A), Color(0xFF1E4A5F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    logo,
                    const SizedBox(width: 16),
                    Expanded(child: details),
                  ],
                ),
                const SizedBox(height: 16),
                logoButtons,
              ],
            );
          }

          return Row(
            children: [
              logo,
              const SizedBox(width: 20),
              Expanded(child: details),
              const SizedBox(width: 16),
              logoButtons,
            ],
          );
        },
      ),
    );
  }

  Widget _heroChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF7FE0D3)),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  /// White card with an icon title row.
  Widget _settingsCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F6F4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: _teal),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _navy,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(color: _muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildShopCodeCard() {
    final code = (_business?['join_code'] ?? '').toString();

    return _settingsCard(
      icon: Icons.qr_code_2_rounded,
      title: 'Shop code',
      subtitle: 'Share it so customers can join your shop',
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6FA),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE4EAF1)),
          ),
          child: SelectableText(
            code,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _navy,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: 8,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _copy(code, 'Shop code'),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy code'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _regenerateCode,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: const Text('New code'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Privacy policy + delete account (Google Play requirement).
  Widget _buildAccountCard() {
    return _settingsCard(
      icon: Icons.manage_accounts_outlined,
      title: 'Account',
      subtitle: 'Privacy and your account',
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PrivacyPolicyScreen(),
                ),
              ),
              icon: const Icon(Icons.privacy_tip_outlined, size: 18),
              label: const Text('Privacy policy'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => confirmDeleteAccount(context, isOwner: true),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFD64545),
                side: const BorderSide(color: Color(0x66D64545)),
              ),
              icon: const Icon(Icons.delete_forever_outlined, size: 18),
              label: const Text('Delete my account'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMarketplaceCard() {
    final listed = _business?['marketplace_listed'] != false;

    return _settingsCard(
      icon: Icons.public_rounded,
      title: 'Marketplace',
      subtitle: 'Let every OrderFlow customer find your shop',
      children: [
        _optionTile(
          title: 'Show my shop in the marketplace',
          subtitle: listed
              ? 'Any customer can see your products and order.'
              : 'Hidden. Only customers with your code can order.',
          value: listed,
          onChanged: _busy ? null : _setMarketplace,
        ),
      ],
    );
  }

  /// Switch row inside a light box.
  Widget _optionTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    IconData? icon,
    Widget? child,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      decoration: BoxDecoration(
        color: value ? const Color(0xFFF0FAF8) : const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value ? const Color(0xFFB8E3DC) : const Color(0xFFE4EAF1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: value ? _teal : _muted),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(color: _muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
          if (child != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: child,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeliveryCard() {
    return _settingsCard(
      icon: Icons.local_shipping_outlined,
      title: 'Pickup & delivery',
      subtitle: 'How customers receive their orders',
      children: [
        _optionTile(
          icon: Icons.storefront_outlined,
          title: 'Pickup from the shop',
          subtitle: 'Customers collect their order',
          value: _pickupEnabled,
          onChanged: (v) => setState(() => _pickupEnabled = v),
          child: _pickupEnabled
              ? TextField(
                  controller: _pickupAddressController,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: 'Pickup address (shown to customers)',
                    hintText: 'e.g. 12 Jalan Bunga, Sungai Besi',
                    prefixIcon: Icon(Icons.place_outlined),
                    counterText: '',
                    filled: true,
                    fillColor: Colors.white,
                  ),
                )
              : null,
        ),
        const SizedBox(height: 12),
        _optionTile(
          icon: Icons.delivery_dining_outlined,
          title: 'Delivery',
          subtitle: 'You deliver to the customer\'s address',
          value: _deliveryEnabled,
          onChanged: (v) => setState(() => _deliveryEnabled = v),
          child: _deliveryEnabled
              ? TextField(
                  controller: _feeController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Delivery fee',
                    prefixText: 'RM ',
                    helperText: 'Use 0.00 for free delivery',
                    prefixIcon: Icon(Icons.payments_outlined),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                )
              : null,
        ),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _savingDelivery ? null : _saveDelivery,
            icon: _savingDelivery
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(_savingDelivery ? 'Saving...' : 'Save changes'),
          ),
        ),
      ],
    );
  }
}
