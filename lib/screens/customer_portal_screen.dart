import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/images.dart';
import '../utils.dart';
import 'customer_cart_screen.dart';
import 'customer_orders_screen.dart';
import 'customer_product_screen.dart';
import 'customer_profile_screen.dart';
import 'notifications_screen.dart';

class CustomerPortalScreen extends StatefulWidget {
  const CustomerPortalScreen({super.key});

  @override
  State<CustomerPortalScreen> createState() => _CustomerPortalScreenState();
}

class _CustomerPortalScreenState extends State<CustomerPortalScreen> {
  List<Product> _products = [];
  final Map<String, int> _cart = {};

  bool _loading = true;

  // Account linking (invitation) state
  bool _linked = false;
  String? _customerName;
  String? _businessName;
  String? _businessLogoPath;
  String? _avatarPath;
  String? _accountError;

  // The shop's pickup / delivery options and my saved address
  Map<String, dynamic> _shopSettings = {};

  /// Live unread notification count for the bell.
  final UnreadNotificationsCounter _unread = UnreadNotificationsCounter();

  // Catalogue search and category filter
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String? _category; // null = all categories
  bool _accepting = false;
  final TextEditingController _inviteController = TextEditingController();

  // Details used when joining a shop (filled in from sign-up)
  final _joinFormKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  @override
  void initState() {
    super.initState();

    final details = Db.signUpDetails();
    _nameController.text = details['name'] ?? '';
    _phoneController.text = details['phone'] ?? '';
    _addressController.text = details['address'] ?? '';

    _checkAccount();
    _unread.start();
  }

  @override
  void dispose() {
    _inviteController.dispose();
    _searchController.dispose();
    _unread.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  /// Shows the loading spinner again and re-checks the account.
  /// Used by "Try again" and after an invitation is accepted.
  Future<void> _loadAccount() async {
    setState(() {
      _loading = true;
      _accountError = null;
    });

    await _checkAccount();
  }

  /// Checks whether this login is linked to a business customer record.
  /// Linked → load products. Not linked → show the invitation screen.
  Future<void> _checkAccount() async {
    try {
      final profile = await Db.myCustomerProfile();

      if (!mounted) return;

      if (profile == null) {
        setState(() {
          _linked = false;
          _customerName = null;
          _businessName = null;
          _businessLogoPath = null;
          _avatarPath = null;
          _loading = false;
        });
        return;
      }

      setState(() {
        _linked = true;
        _customerName = profile['name'] as String?;
        _businessName = profile['business_name'] as String?;
        _businessLogoPath = profile['business_logo_path'] as String?;
        _avatarPath = profile['avatar_path'] as String?;
        _shopSettings = profile;
      });

      await _loadProducts();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _accountError = Db.errorMessage(e);
      });
    }
  }

  /// Finds the invitation code inside whatever was typed or pasted.
  /// This handles extra spaces, a code pasted twice, or a code
  /// copied together with other text. The server still checks it.
  String? _extractInvitationCode(String input) {
    final match = RegExp(
      r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
      r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
    ).firstMatch(input);

    return match?.group(0);
  }

  /// A shop code looks like K7MP2Q (6 letters/numbers).
  String? _extractShopCode(String input) {
    final cleaned = input.trim().toUpperCase().replaceAll(' ', '');
    return RegExp(r'^[A-Z0-9]{6}$').hasMatch(cleaned) ? cleaned : null;
  }

  /// Joins a shop with either a shop code or an invitation code.
  Future<void> _joinShop() async {
    final typed = _inviteController.text.trim();

    if (typed.isEmpty) {
      _showMessage('Please enter a shop code or invitation code');
      return;
    }

    if (!_joinFormKey.currentState!.validate()) return;

    final invitationCode = _extractInvitationCode(typed);
    final shopCode = invitationCode == null ? _extractShopCode(typed) : null;

    if (invitationCode == null && shopCode == null) {
      _showMessage('That code does not look right. A shop code has 6 '
          'letters/numbers; an invitation code is longer.');
      return;
    }

    // Show the cleaned-up code in the box.
    _inviteController.text = invitationCode ?? shopCode!;

    FocusScope.of(context).unfocus();
    setState(() => _accepting = true);

    try {
      final String message;

      if (invitationCode != null) {
        final name = await Db.acceptCustomerPortalInvitation(
          invitationCode,
          name: _nameController.text,
          phone: _phoneController.text,
          address: _addressController.text,
        );
        message = 'Account linked successfully. Welcome, $name!';
      } else {
        final business = await Db.joinBusiness(
          joinCode: shopCode!,
          name: _nameController.text,
          phone: _phoneController.text,
          address: _addressController.text,
        );
        message = 'You joined $business. Happy shopping!';
      }

      if (!mounted) return;

      setState(() => _accepting = false);
      _inviteController.clear();
      _showMessage(message);

      // Reload the account so the product catalogue appears.
      await _loadAccount();
    } catch (e) {
      if (!mounted) return;

      setState(() => _accepting = false);
      _showMessage(Db.errorMessage(e));
    }
  }

  Future<void> _openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CustomerProfileScreen()),
    );

    // The name may have changed.
    if (mounted) await _loadAccount();
  }

  void _openMyOrders() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CustomerOrdersScreen()),
    );
  }

  Future<void> _pasteInvitationCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';

    if (!mounted) return;

    if (text.isEmpty) {
      _showMessage('Clipboard is empty');
      return;
    }

    _inviteController.text = text;
  }

  Future<void> _loadProducts() async {
    try {
      final products = await Db.customerProducts();

      if (!mounted) return;

      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);
      _showMessage('Could not load products: ${Db.errorMessage(e)}');
    }
  }

  int _quantity(Product product) {
    return _cart[product.id] ?? 0;
  }

  void _addToCart(Product product) {
    final currentQuantity = _quantity(product);

    if (currentQuantity >= product.stock) {
      _showMessage('No more stock available for ${product.name}');
      return;
    }

    setState(() {
      _cart[product.id] = currentQuantity + 1;
    });

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _showMessage('${product.name} added to cart '
        '(${currentQuantity + 1} in cart)');
  }

  /// Opens the product page; it returns the wanted quantity (0 = remove).
  Future<void> _openProduct(Product product) async {
    final wanted = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerProductScreen(
          product: product,
          quantityInCart: _quantity(product),
        ),
      ),
    );

    if (wanted == null || !mounted) return;

    setState(() {
      if (wanted <= 0) {
        _cart.remove(product.id);
      } else {
        _cart[product.id] = wanted > product.stock ? product.stock : wanted;
      }
    });

    _showMessage(
      wanted <= 0
          ? '${product.name} removed from cart'
          : '${product.name} × $wanted in your cart',
    );
  }

  /// All categories used by this shop's products, A-Z.
  List<String> get _categories {
    final set = <String>{};
    for (final p in _products) {
      final c = (p.category ?? '').trim();
      if (c.isNotEmpty) set.add(c);
    }
    final list = set.toList()..sort();
    return list;
  }

  List<Product> get _visibleProducts {
    return _products.where((p) {
      final text =
          '${p.name} ${p.category ?? ''} ${p.description ?? ''}'.toLowerCase();
      final matchesSearch = _search.isEmpty || text.contains(_search);
      final matchesCategory =
          _category == null || (p.category ?? '').trim() == _category;
      return matchesSearch && matchesCategory;
    }).toList();
  }

  int get _cartItemCount {
    return _cart.values.fold(0, (total, quantity) => total + quantity);
  }

  double get _cartTotal {
    double total = 0;

    for (final product in _products) {
      final quantity = _quantity(product);
      total += product.price * quantity;
    }

    return total;
  }

  /// Opens the cart page. It shares the same cart map, so changes made
  /// there (quantities, removals) are kept. After a successful checkout
  /// it returns the new order id.
  Future<void> _openCart() async {
    final orderId = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerCartScreen(
          products: _products,
          cart: _cart,
          pickupEnabled: _shopSettings['pickup_enabled'] != false,
          deliveryEnabled: _shopSettings['delivery_enabled'] == true,
          deliveryFee: (_shopSettings['delivery_fee'] as num?)?.toDouble() ?? 0,
          pickupAddress: _shopSettings['pickup_address'] as String?,
          savedAddress: _shopSettings['address'] as String?,
        ),
      ),
    );

    if (!mounted) return;
    setState(() {}); // show any cart changes

    if (orderId == null) return;

    setState(() => _cart.clear());
    await _loadProducts(); // fresh stock numbers

    if (mounted) _showOrderPlaced(orderId);
  }

  void _showOrderPlaced(String orderId) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.check_circle,
          color: Colors.green,
          size: 55,
        ),
        title: const Text('Order placed successfully!'),
        content: Text(
          'Your invoice number is:\n'
          'INV-${orderId.substring(0, 8).toUpperCase()}\n\n'
          'The business will update the order and payment status.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Continue shopping'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _openMyOrders();
            },
            child: const Text('View my orders'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildProductCard(Product product) {
    final quantity = _quantity(product);
    final outOfStock = product.stock <= 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProduct(product),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              StoredImage(
                path: product.imagePath,
                width: 72,
                height: 72,
                fit: BoxFit.contain,
                placeholderIcon: Icons.inventory_2_outlined,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    if ((product.category ?? '').isNotEmpty)
                      Text(
                        product.category!,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    const SizedBox(height: 5),
                    Text(
                      'RM ${product.price.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      outOfStock
                          ? 'Out of stock'
                          : '${product.stock} available',
                      style: TextStyle(
                        color: outOfStock ? Colors.red : Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                    if (quantity > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.check_circle,
                            size: 14,
                            color: Color(0xFF159B77),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$quantity in your cart',
                            style: const TextStyle(
                              color: Color(0xFF159B77),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              // Always "Add to cart"; quantities are changed in the cart.
              FilledButton.icon(
                onPressed: outOfStock || quantity >= product.stock
                    ? null
                    : () => _addToCart(product),
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                label: Text(outOfStock ? 'Sold out' : 'Add to cart'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Shop logo + welcome text at the top of the catalogue.
  Widget _buildShopHeader() {
    return Row(
      children: [
        StoredImage(
          path: _businessLogoPath,
          width: 60,
          height: 60,
          radius: 16,
          placeholderIcon: Icons.storefront_outlined,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _customerName == null ? 'Welcome!' : 'Welcome, $_customerName!',
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_businessName != null) ...[
                const SizedBox(height: 4),
                Text('Shopping at $_businessName'),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Search box + category chips.
  Widget _buildCatalogueFilters() {
    final categories = _categories;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (value) =>
              setState(() => _search = value.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Search products...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _search.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _search = '');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: _category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              ...categories.map(
                (c) => ChoiceChip(
                  label: Text(c),
                  selected: _category == c,
                  onSelected: (_) => setState(
                    () => _category = _category == c ? null : c,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Shown when this login is not yet linked to a shop.
  Widget _buildInvitationView() {
    String? requiredField(String? value, String message) =>
        (value ?? '').trim().isEmpty ? message : null;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Form(
          key: _joinFormKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 16),
              Icon(
                Icons.storefront_outlined,
                size: 64,
                color: Theme.of(context).colorScheme.secondary,
              ),
              const SizedBox(height: 18),
              const Text(
                'Join a shop',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Enter the shop code or invitation code you received '
                'from the business to start ordering.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              TextField(
                controller: _inviteController,
                enabled: !_accepting,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Shop code or invitation code',
                  hintText: 'e.g. K7MP2Q',
                  prefixIcon: const Icon(Icons.key_outlined),
                  suffixIcon: IconButton(
                    tooltip: 'Paste',
                    onPressed: _accepting ? null : _pasteInvitationCode,
                    icon: const Icon(Icons.content_paste_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Your details',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'The shop uses these for your orders and deliveries.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameController,
                enabled: !_accepting,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) => requiredField(v, 'Enter your full name'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phoneController,
                enabled: !_accepting,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (v) => requiredField(v, 'Enter your phone number'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _addressController,
                enabled: !_accepting,
                minLines: 2,
                maxLines: 3,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Delivery address',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (v) =>
                    requiredField(v, 'Enter your delivery address'),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: _accepting ? null : _joinShop,
                  icon: _accepting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.login_rounded),
                  label: Text(_accepting ? 'Joining...' : 'Join shop'),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Invitation codes expire after 7 days and can only be used '
                'once. Ask the business for a new code if yours does not work.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Shown when the account check itself failed (e.g. no internet).
  Widget _buildAccountError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 56),
            const SizedBox(height: 14),
            const Text(
              'Could not load your account',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(_accountError ?? '', textAlign: TextAlign.center),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loadAccount,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_accountError != null) {
      return _buildAccountError();
    }

    if (!_linked) {
      return _buildInvitationView();
    }

    return _buildCatalogue();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Portal'),
        actions: [
          if (_linked)
            NotificationsBell(
              unread: _unread.count,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NotificationsScreen(),
                ),
              ),
            ),
          if (_linked)
            IconButton(
              tooltip: 'My profile',
              onPressed: _openProfile,
              icon: _avatarPath == null
                  ? const Icon(Icons.person_outline_rounded)
                  : StoredImage(
                      path: _avatarPath,
                      width: 30,
                      height: 30,
                      radius: 15,
                      placeholderIcon: Icons.person_outline_rounded,
                    ),
            ),
          if (_linked)
            IconButton(
              tooltip: 'My orders',
              onPressed: _openMyOrders,
              icon: const Icon(Icons.receipt_long_outlined),
            ),
          if (_linked)
            IconButton(
              tooltip: 'Cart',
              onPressed: _openCart,
              icon: Badge(
                label: Text('$_cartItemCount'),
                isLabelVisible: _cartItemCount > 0,
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () async {
              await Db.signOut();
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _buildBody(),
      // "View cart" bar whenever something is in the cart.
      bottomNavigationBar: _linked && _cartItemCount > 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: _openCart,
                    icon: const Icon(Icons.shopping_cart_checkout_rounded),
                    label: Text(
                      'View cart  •  $_cartItemCount '
                      '${_cartItemCount == 1 ? 'item' : 'items'}  •  '
                      '${money.format(_cartTotal)}',
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildCatalogue() {
    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: _products.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildShopHeader(),
                const SizedBox(height: 100),
                const Icon(Icons.inventory_2_outlined, size: 60),
                const SizedBox(height: 16),
                const Center(
                  child: Text(
                    'No products yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(
                  child: Text(
                    'This shop has not added any products yet. '
                    'Pull down to refresh later.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildShopHeader(),
                const SizedBox(height: 20),
                _buildCatalogueFilters(),
                const SizedBox(height: 18),
                Text(
                  _search.isEmpty && _category == null
                      ? 'Available Products'
                      : '${_visibleProducts.length} matching products',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tap a product to see photos and details.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                if (_visibleProducts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                      child: Text('No products match your search.'),
                    ),
                  )
                else
                  ..._visibleProducts.map(_buildProductCard),
                // Room so the "View cart" bar never hides the last product.
                const SizedBox(height: 90),
              ],
            ),
    );
  }
}
