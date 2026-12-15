import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/images.dart';
import '../utils.dart';

/// Customer cart with products from one or many shops.
///
/// Everything is checked out with ONE "Place order" button. The server
/// makes a separate order for each shop (all or nothing), so every shop
/// only receives its own order. Each shop has its own pickup / delivery
/// choice because each shop has its own delivery fee.
///
/// The [cart] map is shared with the shop page, so quantity changes and
/// removals made here are kept. After a successful checkout this page
/// returns the list of new order ids.
class CustomerCartScreen extends StatefulWidget {
  /// All products the customer can see (from every shop).
  final List<Product> products;

  /// product id -> quantity (shared with the shop page)
  final Map<String, int> cart;

  /// Shops from marketplace_shops (name, logo, pickup/delivery, fee...)
  final List<Map<String, dynamic>> shops;

  /// The customer's saved address, used to fill in the delivery address.
  final String? savedAddress;

  /// Called after every quantity change, so the cart can be saved.
  final VoidCallback? onCartChanged;

  const CustomerCartScreen({
    super.key,
    required this.products,
    required this.cart,
    required this.shops,
    this.savedAddress,
    this.onCartChanged,
  });

  @override
  State<CustomerCartScreen> createState() => _CustomerCartScreenState();
}

class _CustomerCartScreenState extends State<CustomerCartScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF5A6B80);
  static const _border = Color(0xFFE4EAF1);
  static const _paymentMethods = ['Cash', 'Bank Transfer', 'Online Payment'];

  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  String _paymentMethod = 'Cash';
  bool _placingOrder = false;

  /// Pickup or delivery for each shop: shop id -> 'pickup' / 'delivery'
  final Map<String, String> _fulfillment = {};

  Map<String, int> get _cart => widget.cart;

  @override
  void initState() {
    super.initState();
    _addressController.text = widget.savedAddress ?? '';

    // Default choice per shop: pickup if offered, otherwise delivery.
    for (final shop in widget.shops) {
      final id = shop['owner_user_id'].toString();
      _fulfillment[id] =
          shop['pickup_enabled'] != false ? 'pickup' : 'delivery';
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Cart helpers
  // ---------------------------------------------------------------------

  Map<String, dynamic>? _shop(String id) {
    for (final s in widget.shops) {
      if (s['owner_user_id'].toString() == id) return s;
    }
    return null;
  }

  List<Product> get _cartProducts =>
      widget.products.where((p) => (_cart[p.id] ?? 0) > 0).toList();

  /// Shops with items in the cart (in shop-list order).
  List<String> get _shopIds {
    final ids =
        _cartProducts.map((p) => p.sellerId).whereType<String>().toSet();
    return widget.shops
        .map((s) => s['owner_user_id'].toString())
        .where(ids.contains)
        .toList();
  }

  List<Product> _productsOf(String shopId) =>
      _cartProducts.where((p) => p.sellerId == shopId).toList();

  double _itemsTotal(String shopId) => _productsOf(shopId)
      .fold(0, (sum, p) => sum + p.price * (_cart[p.id] ?? 0));

  bool _isDelivery(String shopId) => _fulfillment[shopId] == 'delivery';

  double _fee(String shopId) => _isDelivery(shopId)
      ? ((_shop(shopId)?['delivery_fee'] as num?)?.toDouble() ?? 0)
      : 0;

  int get _itemCount =>
      _cartProducts.fold(0, (sum, p) => sum + (_cart[p.id] ?? 0));

  double get _grandTotal => _shopIds.fold(
        0,
        (sum, id) => sum + _itemsTotal(id) + _fee(id),
      );

  bool get _anyDelivery => _shopIds.any(_isDelivery);

  void _setQuantity(Product product, int quantity) {
    setState(() {
      if (quantity <= 0) {
        _cart.remove(product.id);
      } else {
        _cart[product.id] = quantity > product.stock ? product.stock : quantity;
      }
    });
    widget.onCartChanged?.call();
  }

  // ---------------------------------------------------------------------
  // Checkout
  // ---------------------------------------------------------------------

  Future<void> _placeOrder() async {
    final shopIds = _shopIds;
    if (shopIds.isEmpty || _placingOrder) return;

    if (_anyDelivery && _addressController.text.trim().isEmpty) {
      toast(context, 'Please enter your delivery address.');
      return;
    }

    setState(() => _placingOrder = true);

    try {
      // One entry per shop; the server makes one order for each.
      final orders = shopIds
          .map((id) => <String, dynamic>{
                'seller_user_id': id,
                'fulfillment': _fulfillment[id] ?? 'pickup',
                'items': _productsOf(id)
                    .map((p) => <String, dynamic>{
                          'product_id': p.id,
                          'quantity': _cart[p.id] ?? 0,
                        })
                    .toList(),
              })
          .toList();

      final notes = _notesController.text.trim();

      final orderIds = await Db.customerCheckoutAll(
        paymentMethod: _paymentMethod,
        notes: notes.isEmpty ? null : notes,
        deliveryAddress: _anyDelivery ? _addressController.text.trim() : null,
        orders: orders,
      );

      if (mounted) Navigator.pop(context, orderIds);
    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder = false);
      toast(context, Db.errorMessage(e));
    }
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final shopIds = _shopIds;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_itemCount == 0 ? 'Your cart' : 'Your cart ($_itemCount)'),
            if (shopIds.length > 1)
              Text(
                'From ${shopIds.length} shops · one order per shop',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: _muted,
                ),
              ),
          ],
        ),
      ),
      body: shopIds.isEmpty
          ? _buildEmpty()
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 980;

                final shopsColumn = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final id in shopIds) ...[
                      _buildShopSection(id),
                      const SizedBox(height: 14),
                    ],
                  ],
                );

                if (wide) {
                  // Shops on the left, payment & total on the right.
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: shopsColumn),
                            const SizedBox(width: 18),
                            Expanded(flex: 2, child: _buildCheckoutCard()),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        shopsColumn,
                        _buildCheckoutCard(),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shopping_cart_outlined, size: 64, color: _muted),
            const SizedBox(height: 14),
            const Text(
              'Your cart is empty',
              style: TextStyle(
                color: _navy,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Add products from any shop to place an order.',
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.storefront_outlined),
              label: const Text('Continue shopping'),
            ),
          ],
        ),
      ),
    );
  }

  /// One shop: header, its items, pickup/delivery choice and subtotal.
  Widget _buildShopSection(String shopId) {
    final shop = _shop(shopId) ?? {};
    final name = (shop['name'] ?? 'Shop').toString();
    final fee = _fee(shopId);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StoredImage(
                  path: shop['logo_path'] as String?,
                  width: 38,
                  height: 38,
                  radius: 10,
                  fit: BoxFit.contain,
                  placeholderIcon: Icons.storefront_outlined,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ..._productsOf(shopId).map(_buildItem),
            const SizedBox(height: 4),
            _buildFulfillmentChoice(shopId),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  fee > 0
                      ? 'Items ${money.format(_itemsTotal(shopId))} + '
                          'delivery ${money.format(fee)}'
                      : 'Shop total',
                  style: const TextStyle(color: _muted, fontSize: 13),
                ),
                const Spacer(),
                Text(
                  money.format(_itemsTotal(shopId) + fee),
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItem(Product product) {
    final quantity = _cart[product.id] ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          StoredImage(
            path: product.imagePath,
            width: 56,
            height: 56,
            radius: 10,
            fit: BoxFit.contain,
            placeholderIcon: Icons.inventory_2_outlined,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${money.format(product.price)} each',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _stepButton(
                      icon: quantity <= 1
                          ? Icons.delete_outline_rounded
                          : Icons.remove,
                      tooltip: quantity <= 1 ? 'Remove' : 'Less',
                      onPressed: _placingOrder
                          ? null
                          : () => _setQuantity(product, quantity - 1),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text(
                        '$quantity',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    _stepButton(
                      icon: Icons.add,
                      tooltip: 'More',
                      onPressed: _placingOrder || quantity >= product.stock
                          ? null
                          : () => _setQuantity(product, quantity + 1),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            money.format(product.price * quantity),
            style: const TextStyle(
              color: _navy,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepButton({
    required IconData icon,
    required String tooltip,
    VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton.outlined(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        iconSize: 16,
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }

  /// Pickup / Delivery for one shop (only the options the shop offers).
  Widget _buildFulfillmentChoice(String shopId) {
    final shop = _shop(shopId) ?? {};
    final pickupEnabled = shop['pickup_enabled'] != false;
    final deliveryEnabled = shop['delivery_enabled'] == true;
    final deliveryFee = (shop['delivery_fee'] as num?)?.toDouble() ?? 0;
    final pickupAddress = (shop['pickup_address'] ?? '').toString().trim();

    Widget option({
      required String value,
      required IconData icon,
      required String title,
      required String subtitle,
    }) {
      final selected = _fulfillment[shopId] == value;

      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _placingOrder
              ? null
              : () => setState(() => _fulfillment[shopId] = value),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFE8F6F4) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? _teal : _border,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: selected ? _teal : _muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: _muted),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (pickupEnabled)
              option(
                value: 'pickup',
                icon: Icons.storefront_outlined,
                title: 'Pickup',
                subtitle: 'Free · collect at the shop',
              ),
            if (pickupEnabled && deliveryEnabled) const SizedBox(width: 10),
            if (deliveryEnabled)
              option(
                value: 'delivery',
                icon: Icons.local_shipping_outlined,
                title: 'Delivery',
                subtitle: deliveryFee == 0
                    ? 'Free delivery'
                    : '${money.format(deliveryFee)} fee',
              ),
          ],
        ),
        if (!_isDelivery(shopId) && pickupAddress.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Pick up at: $pickupAddress',
                  style: const TextStyle(color: _muted, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Payment, address, notes, totals and the single "Place order" button.
  Widget _buildCheckoutCard() {
    final shopIds = _shopIds;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Checkout',
              style: TextStyle(
                color: _navy,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            if (_anyDelivery) ...[
              const Text(
                'Delivery address',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _addressController,
                enabled: !_placingOrder,
                minLines: 2,
                maxLines: 3,
                maxLength: 300,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Street, city, postcode',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 8),
            ],
            const Text(
              'Payment method',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _paymentMethod,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              items: _paymentMethods
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: _placingOrder
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _paymentMethod = value);
                      }
                    },
            ),
            const SizedBox(height: 16),
            const Text(
              'Order notes (optional)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              enabled: !_placingOrder,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Anything the shops should know...',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            const Divider(height: 32),
            for (final id in shopIds) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      (_shop(id)?['name'] ?? 'Shop').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted),
                    ),
                  ),
                  Text(
                    money.format(_itemsTotal(id) + _fee(id)),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                const Text('Total', style: TextStyle(fontSize: 16)),
                const Spacer(),
                Text(
                  money.format(_grandTotal),
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _placingOrder ? null : _placeOrder,
                icon: _placingOrder
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.shopping_bag_outlined),
                label: Text(
                  _placingOrder
                      ? 'Placing order...'
                      : shopIds.length > 1
                          ? 'Place ${shopIds.length} orders'
                          : 'Place order',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              shopIds.length > 1
                  ? 'Each shop gets its own order and invoice. If one shop '
                      'cannot accept its order, no order is placed at all.'
                  : 'Prices and stock are confirmed by the shop when you '
                      'place the order.',
              style: const TextStyle(fontSize: 11.5, color: _muted),
            ),
          ],
        ),
      ),
    );
  }
}
