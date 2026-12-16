import 'package:flutter/material.dart';

import '../services/account.dart';
import '../services/db.dart';
import '../services/images.dart';
import '../utils.dart';
import 'privacy_policy_screen.dart';

/// Customer Portal: the customer's own details and profile picture.
/// Changes are saved with secure RPCs that only update the customer
/// record linked to the signed-in account.
class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF718096);
  static const _border = Color(0xFFE4EAF1);

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();

  String _savedName = '';
  String? _businessName;
  String? _avatarPath;
  bool _uploadingAvatar = false;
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
        _savedName = _name.text;
        final shopCount = (profile['shop_count'] as num?)?.toInt() ?? 0;
        _businessName = shopCount > 1
            ? '$shopCount shops'
            : profile['business_name'] as String?;
        _avatarPath = profile['avatar_path'] as String?;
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
      setState(() => _savedName = _name.text.trim());
      toast(context, 'Your details were saved.');
    } catch (e) {
      if (!mounted) return;
      toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---- Profile picture ----

  Future<void> _changeAvatar() async {
    final image = await ImageService.pick(context, maxSize: 600);
    if (image == null || !mounted) return;

    setState(() => _uploadingAvatar = true);
    String? newPath;

    try {
      newPath = await ImageService.upload('avatar', image);
      final oldPath = await Db.updateMyCustomerAvatar(newPath);
      await ImageService.delete(oldPath); // clean up the old picture

      if (!mounted) return;
      setState(() => _avatarPath = newPath);
      toast(context, 'Profile picture updated');
    } catch (e) {
      await ImageService.delete(newPath); // don't keep an unused file
      if (mounted) toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _removeAvatar() async {
    setState(() => _uploadingAvatar = true);

    try {
      final oldPath = await Db.updateMyCustomerAvatar(null);
      await ImageService.delete(oldPath);

      if (!mounted) return;
      setState(() => _avatarPath = null);
      toast(context, 'Profile picture removed');
    } catch (e) {
      if (mounted) toast(context, Db.errorMessage(e));
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  /// Tapping the picture shows it; the camera button changes it.
  void _viewAvatar() {
    if (_avatarPath == null) return;

    showImagePreview(
      context,
      path: _avatarPath,
      title: 'Profile picture',
    );
  }

  String? _requiredField(String? value, String message, int max) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return message;
    if (text.length > max) return 'Too long (maximum $max characters)';
    return null;
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          TextButton.icon(
            onPressed: () => Db.signOut(),
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Sign out'),
          ),
          const SizedBox(width: 8),
        ],
      ),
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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              _buildHeader(),
              const SizedBox(height: 18),
              _buildDetailsCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final email = Db.currentEmail() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14243A), Color(0xFF1E4A5F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          // Picture with a small camera button on its corner.
          Stack(
            clipBehavior: Clip.none,
            children: [
              GestureDetector(
                onTap: _viewAvatar,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      StoredImage(
                        path: _avatarPath,
                        width: 104,
                        height: 104,
                        radius: 52,
                        placeholderIcon: Icons.person_rounded,
                      ),
                      if (_uploadingAvatar)
                        const SizedBox(
                          width: 104,
                          height: 104,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Material(
                  color: _teal,
                  shape: const CircleBorder(
                    side: BorderSide(color: Colors.white, width: 2),
                  ),
                  child: IconButton(
                    tooltip: _avatarPath == null
                        ? 'Add profile picture'
                        : 'Change profile picture',
                    onPressed: _uploadingAvatar ? null : _changeAvatar,
                    icon: const Icon(
                      Icons.photo_camera_outlined,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _savedName.isEmpty ? 'My Profile' : _savedName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            email,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          if (_businessName != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.storefront_outlined,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Customer of $_businessName',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
          if (_avatarPath != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _uploadingAvatar ? null : _removeAvatar,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFFB4B4),
              ),
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Remove picture'),
            ),
          ],
          const SizedBox(height: 4),
          const Text(
            'Picture: JPG, PNG or WebP, maximum 2 MB',
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard() {
    InputDecoration decoration(String label, IconData icon) {
      return InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _muted),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _teal, width: 1.5),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.badge_outlined, color: _teal),
                SizedBox(width: 10),
                Text(
                  'Delivery details',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'The shop uses these for your orders, invoices and deliveries.',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: decoration('Full name', Icons.person_outline_rounded),
              validator: (v) => _requiredField(v, 'Enter your full name', 100),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              enabled: !_saving,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: decoration('Phone number', Icons.phone_outlined),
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
              decoration:
                  decoration('Delivery address', Icons.location_on_outlined),
              validator: (v) =>
                  _requiredField(v, 'Enter your delivery address', 300),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 52,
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
            const Divider(height: 40),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PrivacyPolicyScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                  label: const Text('Privacy policy'),
                ),
                TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => confirmDeleteAccount(context, isOwner: false),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFD64545),
                  ),
                  icon: const Icon(Icons.delete_forever_outlined, size: 18),
                  label: const Text('Delete my account'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
