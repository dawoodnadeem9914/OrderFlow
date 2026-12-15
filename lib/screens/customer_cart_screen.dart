import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/images.dart';
import '../utils.dart';

/// Customer Portal: the shopping cart and checkout.
///
/// [cart] is the same map the catalogue uses (product id -> quantity),
/// so changes made here are kept when the customer goes back.
/// Returns the new order id after a successful checkout, or null.
/// Prices, stock and totals are checked again on the server.
class CustomerCartScreen extends StatefulWidget {
  final List<Product> products;
  final Map<String, int> cart;

  // The shop's options (the server checks them again at checkout)
  final bool pickupEnabled;
  final bool deliveryEnabled;
  final double deliveryFee;
  final String? pickupAddress;

  /// The customer's saved address, used to fill in the delivery address.
  final String? savedAddress;

  const CustomerCartScreen({
    super.key,
    required this.products,
    required this.cart,
    this.pickupEnabled = true,
    this.deliveryEnabled = false,
    this.deliveryFee = 0,
    this.pickupAddress,
    this.savedAddress,
  });

  @override
  State<CustomerCartScreen> createState() => _CustomerCartScreenState();
}

class _CustomerCartScreenState extends State<CustomerCartScreen> {
  static const _paymentMethods = ['Cash', 'Bank Transfer', 'Online Payment'];

  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  String _paymentMethod = 'Cash';
  bool _placingOrder = false;

  /// 'pickup' or 'delivery'
  late String _fulfillment;

  Map<String, int> get _cart => widget.cart;
  bool get _isDelivery => _fulfillment == 'delivery';
  double get _fee => _isDelivery ? widget.deliveryFee : 0;

  @override
  void initState() {
    super.initState();
    _fulfillment = widget.pickupEnabled ? 'pickup' : 'delivery';
    _addressController.text = widget.savedAddress ?? '';
  }

  @override
  void dispose() {
    _notesController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  List<Product> get _cartProducts =>
      widget.products.where((p) => (_cart[p.id] ?? 0) > 0).toList();

  int get _itemCount => _cart.values.fold(0, (sum, q) => sum + q);

  double get _total => _cartProducts.fold(
        0,
        (sum, p) => sum + p.price * (_cart[p.id] ?? 0),
      );

  void _setQuantity(Product product, int quantity) {
    setState(() {
      if (quantity <= 0) {
        _cart.remove(product.id);
      } else {
        _cart[product.id] = quantity > product.stock ? product.stock : quantity;
      }
    });
  }

  Future<void> _placeOrder() async {
    if (_cart.isEmpty || _placingOrder) return;

    if (_isDelivery && _addressController.text.trim().isEmpty) {
      toast(context, 'Please enter your delivery address.');
      return;
    }

    setState(() => _placingOrder = true);

    try {
      final items = _cart.entries
          .map((e) => <String, dynamic>{
                'product_id': e.key,
                'quantity': e.value,
              })
          .toList();

      final notes = _notesController.text.trim();

      final orderId = await Db.customerCheckout(
        paymentMethod: _paymentMethod,
        notes: notes.isEmpty ? null : notes,
        items: items,
        fulfillment: _fulfillment,
        deliveryAddress: _isDelivery ? _addressController.text.trim() : null,
      );

      if (mounted) Navigator.pop(context, orderId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder = false);
      toast(context, 'Checkout failed: ${Db.errorMessage(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = _cartProducts;

    return Scaffold(
      appBar: AppBar(
        title: Text(_itemCount == 0 ? 'Your cart' : 'Your cart ($_itemCount)'),
      ),
      body: products.isEmpty
          ? _buildEmpty()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ...products.map(_buildItem),
                    const SizedBox(height: 8),
                    _buildCheckoutCard(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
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
            const Icon(Icons.shopping_cart_outlined, size: 64),
            const SizedBox(height: 14),
            const Text(
              'Your cart is empty',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text('Add products from the shop to place an order.'),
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

  Widget _buildItem(Product product) {
    final quantity = _cart[product.id] ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            StoredImage(
              path: product.imagePath,
              width: 64,
              height: 64,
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
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${money.format(product.price)} each',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _stepButton(
                        icon: Icons.remove,
                        onPressed: _placingOrder
                            ? null
                            : () => _setQuantity(product, quantity - 1),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          '$quantity',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      _stepButton(
                        icon: Icons.add,
                        onPressed: _placingOrder || quantity >= product.stock
                            ? null
                            : () => _setQuantity(product, quantity + 1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money.format(product.price * quantity),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed:
                      _placingOrder ? null : () => _setQuantity(product, 0),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Remove'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepButton({required IconData icon, VoidCallback? onPressed}) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton.outlined(
        padding: EdgeInsets.zero,
        iconSize: 16,
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    );
  }

  Widget _summaryLine(String label, String value) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey)),
        const Spacer(),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }

  /// Pickup / Delivery cards (only the options the shop offers).
  Widget _buildFulfillmentChoice() {
    Widget option({
      required String value,
      required IconData icon,
      required String title,
      required String subtitle,
    }) {
      final selected = _fulfillment == value;

      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap:
              _placingOrder ? null : () => setState(() => _fulfillment = value),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFE6F6F2) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? const Color(0xFF0F8B83)
                    : const Color(0xFFE4EAF1),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: selected ? const Color(0xFF0F8B83) : Colors.grey,
                ),
                const SizedBox(width: 10),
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
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_circle,
                    color: Color(0xFF0F8B83),
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final pickupAddress = (widget.pickupAddress ?? '').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (widget.pickupEnabled)
              option(
                value: 'pickup',
                icon: Icons.storefront_outlined,
                title: 'Pickup',
                subtitle: 'Free • collect at the shop',
              ),
            if (widget.pickupEnabled && widget.deliveryEnabled)
              const SizedBox(width: 10),
            if (widget.deliveryEnabled)
              option(
                value: 'delivery',
                icon: Icons.local_shipping_outlined,
                title: 'Delivery',
                subtitle: widget.deliveryFee == 0
                    ? 'Free delivery'
                    : '${money.format(widget.deliveryFee)} fee',
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (!_isDelivery && pickupAddress.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.place_outlined, size: 18, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(child: Text('Pick up at: $pickupAddress')),
              ],
            ),
          ),
        if (_isDelivery) ...[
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
        ],
      ],
    );
  }

  Widget _buildCheckoutCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Checkout',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              'How do you want to receive your order?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            _buildFulfillmentChoice(),
            const SizedBox(height: 16),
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
                hintText: 'Delivery instructions or anything the shop '
                    'should know...',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            const Divider(height: 32),
            _summaryLine(
              '$_itemCount ${_itemCount == 1 ? 'item' : 'items'}',
              money.format(_total),
            ),
            if (_isDelivery) ...[
              const SizedBox(height: 6),
              _summaryLine(
                'Delivery fee',
                widget.deliveryFee == 0 ? 'FREE' : money.format(_fee),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  _isDelivery ? 'Delivery' : 'Pickup',
                  style: const TextStyle(color: Colors.grey),
                ),
                const Spacer(),
                const Text(
                  'Total  ',
                  style: TextStyle(fontSize: 16),
                ),
                Text(
                  money.format(_total + _fee),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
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
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shopping_bag_outlined),
                label: Text(_placingOrder ? 'Placing order...' : 'Place order'),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Prices and stock are confirmed by the shop when you place '
              'the order.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
