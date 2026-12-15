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

/// Customer app: a marketplace of every listed shop (like Shopee).
///
/// - Home: all shops and all their products, search and categories.
/// - Tap a shop to see only that shop.
/// - The cart can hold products from many shops. Checkout makes one
///   order per shop. The first order from a shop makes the customer
///   that shop's customer (server side).
/// - Bottom tabs: Home, Orders, Alerts, Profile.
class CustomerPortalScreen extends StatefulWidget {
  const CustomerPortalScreen({super.key});

  @override
  State<CustomerPortalScreen> createState() => _CustomerPortalScreenState();
}

class _CustomerPortalScreenState extends State<CustomerPortalScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF5A6B80);
  static const _border = Color(0xFFE4EAF1);

  // Marketplace data
  List<Map<String, dynamic>> _shops = [];
  List<Product> _products = [];

  // Cart: product id -> quantity. It can hold products from many shops;
  // checkout makes one order per shop.
  final Map<String, int> _cart = {};

  // The cart is saved in the database, so it is kept after signing out
  // and on other devices. It is read once, when the page opens.
  bool _cartLoaded = false;
  Future<void> _cartSaving = Future.value();

  bool _loading = true;
  String? _error;

  // My details (from my_customer_profile)
  String? _customerName;
  String? _avatarPath;
  String? _address;
  bool _profileComplete = false;

  /// Live unread notification count for the Alerts tab.
  final UnreadNotificationsCounter _unread = UnreadNotificationsCounter();

  // Bottom tabs: 0 Home, 1 Orders, 2 Alerts, 3 Profile
  int _tab = 0;
  int _ordersVersion = 0; // bumped to reload the Orders tab

  // Filters
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String? _category; // null = all categories
  String? _shopId; // null = all shops

  // "Join with a code" dialog
  final TextEditingController _codeController = TextEditingController();
  bool _joining = false;

  @override
  void initState() {
    super.initState();
    _load();
    _unread.start();
  }

  @override
  void dispose() {
    _codeController.dispose();
    _searchController.dispose();
    _unread.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load();
  }

  /// Loads my details, the shops and all products I can see.
  Future<void> _load() async {
    try {
      final results = await Future.wait<Object?>([
        Db.myCustomerProfile(),
        Db.marketplaceShops(),
        Db.customerProducts(),
        _cartLoaded ? Future.value(null) : Db.savedCart(),
      ]);

      if (!mounted) return;

      final profile = results[0] as Map<String, dynamic>?;
      final shops = results[1] as List<Map<String, dynamic>>;
      final products = results[2] as List<Product>;
      final savedCart = results[3] as Map<String, int>?;
      var cartChanged = false;

      final shopIds = shops.map((s) => s['owner_user_id'].toString()).toSet();

      setState(() {
        _shops = shops;
        // Only products from shops in the list (RLS already filters).
        _products =
            products.where((p) => shopIds.contains(p.sellerId)).toList();

        final name = (profile?['name'] ?? '').toString().trim();
        final phone = (profile?['phone'] ?? '').toString().trim();
        final address = (profile?['address'] ?? '').toString().trim();
        _customerName = name.isEmpty ? null : name.split(' ').first;
        _avatarPath = profile?['avatar_path'] as String?;
        _address = address.isEmpty ? null : address;
        _profileComplete =
            name.isNotEmpty && phone.isNotEmpty && address.isNotEmpty;

        // Drop a selected shop that is no longer available.
        if (_shopId != null && !shopIds.contains(_shopId)) _shopId = null;

        // First load: bring back the saved cart.
        if (savedCart != null) {
          _cart
            ..clear()
            ..addAll(savedCart);
          _cartLoaded = true;
        }

        // Drop items that no longer exist and keep within stock.
        final stock = {for (final p in _products) p.id: p.stock};
        final before = Map<String, int>.of(_cart);
        _cart.removeWhere((id, _) => (stock[id] ?? 0) <= 0);
        _cart.updateAll(
          (id, quantity) => quantity > stock[id]! ? stock[id]! : quantity,
        );
        cartChanged = before.length != _cart.length ||
            before.entries.any((e) => _cart[e.key] != e.value);

        _loading = false;
        _error = null;
      });

      if (cartChanged) _saveCart();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = Db.errorMessage(e);
      });
    }
  }

  /// Saves the cart in the background (one save at a time, in order).
  void _saveCart() {
    if (!_cartLoaded) return; // never overwrite a cart we have not read
    final snapshot = Map<String, int>.of(_cart);
    _cartSaving =
        _cartSaving.then((_) => Db.saveCart(snapshot)).catchError((Object _) {
      // Not fatal: the cart still works on this screen.
    });
  }

  // ---------------------------------------------------------------------
  // Shops helpers
  // ---------------------------------------------------------------------

  Map<String, dynamic>? _shop(String? id) {
    if (id == null) return null;
    for (final s in _shops) {
      if (s['owner_user_id'].toString() == id) return s;
    }
    return null;
  }

  String _shopName(String? id) => (_shop(id)?['name'] ?? 'Shop').toString();

  // ---------------------------------------------------------------------
  // Tabs
  // ---------------------------------------------------------------------

  /// Shows the Orders tab with fresh data.
  void _openMyOrders() {
    setState(() {
      _tab = 1;
      _ordersVersion++;
    });
  }

  void _selectTab(int index) {
    setState(() {
      _tab = index;
      if (index == 1) _ordersVersion++; // fresh orders
    });

    // Name, picture or address may have changed on the Profile tab.
    if (index == 0) _load();
  }

  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded),
        title: const Text('Sign out?'),
        content: const Text(
          'Your cart is saved. It will be here when you sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (ok == true) await Db.signOut();
  }

  // ---------------------------------------------------------------------
  // Join a shop with a shop code or invitation code (optional now)
  // ---------------------------------------------------------------------

  /// Finds the invitation code inside whatever was typed or pasted.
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

  Future<void> _openJoinDialog() async {
    _codeController.clear();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          icon: const Icon(Icons.key_rounded, color: _teal),
          title: const Text('Join a shop with a code'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Some shops are private. Enter the shop code or the '
                  'invitation code the business gave you.',
                  style: TextStyle(color: _muted),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _codeController,
                  autofocus: true,
                  enabled: !_joining,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'e.g. K7MP2Q',
                    prefixIcon: const Icon(Icons.key_outlined),
                    suffixIcon: IconButton(
                      tooltip: 'Paste',
                      onPressed: () async {
                        final data =
                            await Clipboard.getData(Clipboard.kTextPlain);
                        _codeController.text = data?.text?.trim() ?? '';
                      },
                      icon: const Icon(Icons.content_paste_rounded),
                    ),
                  ),
                ),
                if (!_profileComplete) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Tip: add your phone and address on the Profile tab '
                    'first. The shop needs them for your orders.',
                    style: TextStyle(color: Color(0xFFB54708), fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: _joining ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: _joining
                  ? null
                  : () async {
                      setDialogState(() => _joining = true);
                      final joined = await _joinWithCode();
                      setDialogState(() => _joining = false);
                      if (joined && dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                    },
              child: Text(_joining ? 'Joining...' : 'Join shop'),
            ),
          ],
        ),
      ),
    );
  }

  /// Returns true when the shop was joined.
  Future<bool> _joinWithCode() async {
    final typed = _codeController.text.trim();
    final invitationCode = _extractInvitationCode(typed);
    final shopCode = invitationCode == null ? _extractShopCode(typed) : null;

    if (invitationCode == null && shopCode == null) {
      _showMessage('That code does not look right. A shop code has 6 '
          'letters/numbers; an invitation code is longer.');
      return false;
    }

    try {
      final profile = await Db.myCustomerProfile();
      final name = (profile?['name'] ?? '').toString();
      final phone = (profile?['phone'] ?? '').toString();
      final address = (profile?['address'] ?? '').toString();

      final String message;
      if (invitationCode != null) {
        final customerName = await Db.acceptCustomerPortalInvitation(
          invitationCode,
          name: name,
          phone: phone,
          address: address,
        );
        message = 'Invitation accepted. Welcome, $customerName!';
      } else {
        final business = await Db.joinBusiness(
          joinCode: shopCode!,
          name: name,
          phone: phone,
          address: address,
        );
        message = 'You joined $business. Happy shopping!';
      }

      _showMessage(message);
      await _load();
      return true;
    } catch (e) {
      _showMessage(Db.errorMessage(e));
      return false;
    }
  }

  // ---------------------------------------------------------------------
  // Cart
  // ---------------------------------------------------------------------

  int _quantity(Product product) => _cart[product.id] ?? 0;

  Future<void> _addToCart(Product product) async {
    final currentQuantity = _quantity(product);

    if (currentQuantity >= product.stock) {
      _showMessage('No more stock available for ${product.name}');
      return;
    }

    setState(() => _cart[product.id] = currentQuantity + 1);
    _saveCart();
    _showMessage('${product.name} added · ${_quantity(product)} in cart');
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
    _saveCart();

    _showMessage(
      wanted <= 0
          ? '${product.name} removed from cart'
          : '${product.name} × $wanted in your cart',
    );
  }

  /// Products currently in the cart.
  List<Product> get _cartProducts =>
      _products.where((p) => _quantity(p) > 0).toList();

  /// Shops that have products in the cart, in shop-list order.
  List<String> get _cartShopIds {
    final ids =
        _cartProducts.map((p) => p.sellerId).whereType<String>().toSet();
    return _shops
        .map((s) => s['owner_user_id'].toString())
        .where(ids.contains)
        .toList();
  }

  int get _cartItemCount =>
      _cartProducts.fold(0, (total, p) => total + _quantity(p));

  double get _cartTotal => _cartProducts.fold(
        0,
        (total, p) => total + p.price * _quantity(p),
      );

  /// Text for the "View cart" bar.
  String get _cartBarLabel {
    final shops = _cartShopIds;
    final items = '$_cartItemCount ${_cartItemCount == 1 ? 'item' : 'items'}';
    if (shops.length > 1) {
      return 'View cart · $items · ${shops.length} shops';
    }
    if (shops.length == 1) {
      return 'View cart · $items · ${_shopName(shops.first)}';
    }
    return 'View cart · $items';
  }

  /// Opens the cart: every shop together, one "Place order" button.
  /// The server makes a separate order for each shop.
  Future<void> _openCart() async {
    final shopIds = _cartShopIds;

    if (shopIds.isEmpty) {
      _showMessage('Your cart is empty');
      return;
    }

    // A shop I have never ordered from needs my name, phone and address.
    final needsDetails = shopIds.any((id) => _shop(id)?['is_member'] != true);

    if (needsDetails && !_profileComplete) {
      final goToProfile = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.badge_outlined, color: _teal),
          title: const Text('Add your details first'),
          content: const Text(
            'The shops need your full name, phone number and address '
            'for your order. Add them on your profile, then come back '
            'to your cart.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Open profile'),
            ),
          ],
        ),
      );

      if (goToProfile == true) _selectTab(3);
      return;
    }

    if (!mounted) return;

    final orderIds = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerCartScreen(
          products: _products,
          cart: _cart,
          shops: _shops,
          savedAddress: _address,
          onCartChanged: _saveCart,
        ),
      ),
    );

    if (!mounted) return;
    setState(() {}); // show quantity changes made on the cart page

    if (orderIds == null || orderIds.isEmpty) return;

    // Every shop in the cart was ordered: empty the cart.
    setState(() => _cart.clear());
    _saveCart();
    await _load(); // fresh stock numbers and "joined" shops

    if (mounted) _showOrderPlaced(orderIds);
  }

  void _showOrderPlaced(List<String> orderIds) {
    final invoices = orderIds
        .map((id) => 'INV-${id.substring(0, 8).toUpperCase()}')
        .join('\n');

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.check_circle,
          color: Colors.green,
          size: 55,
        ),
        title: Text(
          orderIds.length == 1
              ? 'Order placed successfully!'
              : '${orderIds.length} orders placed successfully!',
        ),
        content: Text(
          '${orderIds.length == 1 ? 'Your invoice number is' : 'One order per shop. Your invoice numbers are'}:\n'
          '$invoices\n\n'
          'Each shop will update its order and payment status. '
          'You will get an alert when it changes.',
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
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        width: 380,
        duration: const Duration(milliseconds: 1800),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Filters
  // ---------------------------------------------------------------------

  /// Products of the selected shop (or all shops).
  List<Product> get _shopProducts => _shopId == null
      ? _products
      : _products.where((p) => p.sellerId == _shopId).toList();

  /// Categories used by the products on screen, A-Z (case-insensitive).
  List<String> get _categories {
    final byKey = <String, String>{};
    for (final p in _shopProducts) {
      final c = (p.category ?? '').trim();
      if (c.isNotEmpty) byKey.putIfAbsent(c.toLowerCase(), () => c);
    }
    final list = byKey.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  List<Product> get _visibleProducts {
    return _shopProducts.where((p) {
      final text = '${p.name} ${p.category ?? ''} ${p.description ?? ''} '
              '${_shopName(p.sellerId)}'
          .toLowerCase();
      final matchesSearch = _search.isEmpty || text.contains(_search);
      final matchesCategory = _category == null ||
          (p.category ?? '').trim().toLowerCase() == _category!.toLowerCase();
      return matchesSearch && matchesCategory;
    }).toList();
  }

  void _selectShop(String? id) {
    setState(() {
      _shopId = id;
      _category = null;
    });
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          _buildHomeTab(),
          CustomerOrdersScreen(key: ValueKey('orders$_ordersVersion')),
          const NotificationsScreen(),
          const CustomerProfileScreen(),
        ],
      ),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // "View cart" bar on the Home tab when the cart has items.
          if (_tab == 0 && _cartItemCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      onPressed: _openCart,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.shopping_cart_checkout_rounded),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _cartBarLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(money.format(_cartTotal)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ValueListenableBuilder<int>(
                valueListenable: _unread.count,
                builder: (context, unread, _) => NavigationBar(
                  backgroundColor: Colors.white,
                  selectedIndex: _tab,
                  onDestinationSelected: _selectTab,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Home',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      selectedIcon: Icon(Icons.receipt_long_rounded),
                      label: 'Orders',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        label: Text(unread > 99 ? '99+' : '$unread'),
                        isLabelVisible: unread > 0,
                        child: const Icon(Icons.notifications_none_rounded),
                      ),
                      selectedIcon: const Icon(Icons.notifications_rounded),
                      label: 'Alerts',
                    ),
                    NavigationDestination(
                      icon: _avatarPath == null
                          ? const Icon(Icons.person_outline_rounded)
                          : StoredImage(
                              path: _avatarPath,
                              width: 26,
                              height: 26,
                              radius: 13,
                              fit: BoxFit.cover,
                              placeholderIcon: Icons.person_outline_rounded,
                            ),
                      label: 'Profile',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The Home tab: header, shops, categories and the product grid.
  Widget _buildHomeTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _buildHeader(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
                child: _buildHomeContent(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeContent() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return _buildMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load the shops',
        text: _error!,
        action: FilledButton.icon(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      );
    }

    if (_shops.isEmpty) {
      return _buildMessage(
        icon: Icons.storefront_outlined,
        title: 'No shops yet',
        text: 'There are no shops with products yet. If a business gave '
            'you a code, you can join their shop now.',
        action: FilledButton.icon(
          onPressed: _openJoinDialog,
          icon: const Icon(Icons.key_rounded),
          label: const Text('Join with a code'),
        ),
      );
    }

    final visible = _visibleProducts;
    final selectedShop = _shop(_shopId);
    final filtering = _search.isNotEmpty || _category != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selectedShop != null) ...[
          _buildSelectedShopBanner(selectedShop),
          const SizedBox(height: 18),
        ] else ...[
          if (!filtering) ...[
            _buildWelcomeBanner(),
            const SizedBox(height: 22),
          ],
          _buildSectionTitle(
            'Shops',
            '${_shops.length} ${_shops.length == 1 ? 'shop' : 'shops'}',
          ),
          const SizedBox(height: 10),
          _buildShopsRow(),
          const SizedBox(height: 22),
        ],
        _buildSectionTitle(
          selectedShop != null
              ? 'Products'
              : filtering
                  ? 'Results'
                  : 'All products',
          '${visible.length} '
          '${visible.length == 1 ? 'product' : 'products'}',
        ),
        const SizedBox(height: 10),
        _buildCategoryChips(),
        const SizedBox(height: 14),
        if (visible.isEmpty)
          _buildMessage(
            icon: Icons.search_off_rounded,
            title: 'Nothing found',
            text: 'No products match your search. Try another word or '
                'category.',
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 230,
              mainAxisExtent: 286,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemBuilder: (context, i) => _buildProductCard(
              visible[i],
              showShop: _shopId == null,
            ),
          ),
      ],
    );
  }

  /// Navy header: greeting, cart, sign out and search.
  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF14243A), Color(0xFF1B3B52)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _teal,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.shopping_bag_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _customerName == null
                                ? 'Welcome to OrderFlow'
                                : 'Hi $_customerName 👋',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Text(
                            'What would you like to order today?',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFFB8C4D3),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _headerButton(
                      tooltip: 'Cart',
                      onPressed: _openCart,
                      icon: Badge(
                        label: Text('$_cartItemCount'),
                        isLabelVisible: _cartItemCount > 0,
                        child: const Icon(Icons.shopping_cart_outlined),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _headerButton(
                      tooltip: 'Join a shop with a code',
                      onPressed: _openJoinDialog,
                      icon: const Icon(Icons.key_rounded),
                    ),
                    const SizedBox(width: 8),
                    _headerButton(
                      tooltip: 'Sign out',
                      onPressed: _confirmSignOut,
                      icon: const Icon(Icons.logout_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _searchController,
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: _shopId == null
                        ? 'Search products or shops'
                        : 'Search in ${_shopName(_shopId)}',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerButton({
    required String tooltip,
    required VoidCallback onPressed,
    required Widget icon,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.1),
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      icon: icon,
    );
  }

  Widget _buildWelcomeBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF0F8B83), Color(0xFF14A08F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shop from local businesses',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Order from any shop · Pickup or delivery · '
                  'Track every order',
                  style: TextStyle(color: Color(0xFFE0F5F2), fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.local_mall_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, String trailing) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: _navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(trailing, style: const TextStyle(color: _muted, fontSize: 13)),
      ],
    );
  }

  /// Horizontal list of shop cards.
  Widget _buildShopsRow() {
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _shops.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, i) => _buildShopCard(_shops[i]),
      ),
    );
  }

  Widget _buildShopCard(Map<String, dynamic> shop) {
    final id = shop['owner_user_id'].toString();
    final count = (shop['product_count'] as num?)?.toInt() ?? 0;
    final member = shop['is_member'] == true;
    final delivery = shop['delivery_enabled'] == true;

    return SizedBox(
      width: 200,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _selectShop(id),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StoredImage(
                      path: shop['logo_path'] as String?,
                      width: 44,
                      height: 44,
                      radius: 12,
                      fit: BoxFit.contain,
                      placeholderIcon: Icons.storefront_outlined,
                    ),
                    const Spacer(),
                    if (member)
                      const Tooltip(
                        message: 'You have ordered here',
                        child: Icon(
                          Icons.verified_rounded,
                          color: _teal,
                          size: 20,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  (shop['name'] ?? '').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$count ${count == 1 ? 'product' : 'products'}'
                  '${delivery ? ' · Delivery' : ' · Pickup'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Shown at the top when one shop is selected.
  Widget _buildSelectedShopBanner(Map<String, dynamic> shop) {
    final pickup = shop['pickup_enabled'] != false;
    final delivery = shop['delivery_enabled'] == true;
    final fee = (shop['delivery_fee'] as num?)?.toDouble() ?? 0;
    final pickupAddress = (shop['pickup_address'] ?? '').toString().trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => _selectShop(null),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('All shops'),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              StoredImage(
                path: shop['logo_path'] as String?,
                width: 64,
                height: 64,
                radius: 16,
                fit: BoxFit.contain,
                placeholderIcon: Icons.storefront_outlined,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (shop['name'] ?? '').toString(),
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (pickup)
                          _infoChip(
                            Icons.storefront_outlined,
                            pickupAddress.isEmpty
                                ? 'Pickup'
                                : 'Pickup · $pickupAddress',
                          ),
                        if (delivery)
                          _infoChip(
                            Icons.local_shipping_outlined,
                            fee <= 0
                                ? 'Free delivery'
                                : 'Delivery ${money.format(fee)}',
                          ),
                        if (shop['is_member'] == true)
                          _infoChip(Icons.verified_rounded, 'Your shop'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F6F4),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _teal),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _teal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Category chips (one line, scrolls sideways).
  Widget _buildCategoryChips() {
    final categories = _categories;
    if (categories.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ChoiceChip(
            label: const Text('All'),
            showCheckmark: false,
            selected: _category == null,
            onSelected: (_) => setState(() => _category = null),
          ),
          for (final c in categories) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(c),
              showCheckmark: false,
              selected: _category?.toLowerCase() == c.toLowerCase(),
              onSelected: (_) => setState(
                () => _category =
                    _category?.toLowerCase() == c.toLowerCase() ? null : c,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProductCard(Product product, {required bool showShop}) {
    final quantity = _quantity(product);
    final outOfStock = product.stock <= 0;
    final canAdd = !outOfStock && quantity < product.stock;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openProduct(product),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 128,
              width: double.infinity,
              color: const Color(0xFFF7F9FC),
              padding: const EdgeInsets.all(8),
              child: StoredImage(
                path: product.imagePath,
                width: double.infinity,
                height: 112,
                fit: BoxFit.contain,
                placeholderIcon: Icons.inventory_2_outlined,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showShop)
                      Row(
                        children: [
                          const Icon(
                            Icons.storefront_outlined,
                            size: 13,
                            color: _teal,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _shopName(product.sellerId),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _teal,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (showShop) const SizedBox(height: 3),
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      outOfStock
                          ? 'Sold out'
                          : [
                              if ((product.category ?? '').isNotEmpty)
                                product.category!,
                              '${product.stock} left',
                            ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: outOfStock ? const Color(0xFFB42318) : _muted,
                        fontSize: 12,
                        fontWeight:
                            outOfStock ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    if (quantity > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '✓ $quantity in your cart',
                        style: const TextStyle(
                          color: Color(0xFF159B77),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            money.format(product.price),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: outOfStock ? _muted : _navy,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: IconButton.filled(
                            tooltip: outOfStock
                                ? 'Sold out'
                                : 'Add ${product.name} to cart',
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              backgroundColor: _teal,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFFD5DDE7),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed:
                                canAdd ? () => _addToCart(product) : null,
                            icon: const Icon(Icons.add_rounded, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String text,
    Widget? action,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F6F4),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(icon, size: 34, color: _teal),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  color: _navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
              if (action != null) ...[
                const SizedBox(height: 18),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
