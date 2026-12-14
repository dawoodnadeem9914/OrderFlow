import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';

class CustomerPortalScreen extends StatefulWidget {
  const CustomerPortalScreen({super.key});

  @override
  State<CustomerPortalScreen> createState() => _CustomerPortalScreenState();
}

class _CustomerPortalScreenState extends State<CustomerPortalScreen> {
  List<Product> _products = [];
  final Map<String, int> _cart = {};

  bool _loading = true;
  bool _checkingOut = false;

  String _paymentMethod = 'Cash';
  final TextEditingController _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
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
      _showMessage('Could not load products: $e');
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
  }

  void _removeFromCart(Product product) {
    final currentQuantity = _quantity(product);

    if (currentQuantity <= 1) {
      setState(() {
        _cart.remove(product.id);
      });
    } else {
      setState(() {
        _cart[product.id] = currentQuantity - 1;
      });
    }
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

  Future<void> _checkout() async {
    if (_cart.isEmpty) {
      _showMessage('Your cart is empty');
      return;
    }

    setState(() => _checkingOut = true);

    try {
      final items = _cart.entries.map((entry) {
        return <String, dynamic>{
          'product_id': entry.key,
          'quantity': entry.value,
        };
      }).toList();

      final orderId = await Db.customerCheckout(
        paymentMethod: _paymentMethod,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        items: items,
      );

      if (!mounted) return;

      setState(() {
        _cart.clear();
        _notesController.clear();
        _checkingOut = false;
      });

      await _loadProducts();

      if (!mounted) return;

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(
            Icons.check_circle,
            color: Colors.green,
            size: 55,
          ),
          title: const Text('Order placed successfully!'),
          content: Text('Your order number is:\n$orderId'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Continue shopping'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _checkingOut = false);
      _showMessage('Checkout failed: $e');
    }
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
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 55,
              height: 55,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.inventory_2_outlined, size: 28),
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
                    outOfStock ? 'Out of stock' : '${product.stock} available',
                    style: TextStyle(
                      color: outOfStock ? Colors.red : Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (quantity == 0)
              FilledButton(
                onPressed: outOfStock ? null : () => _addToCart(product),
                child: const Text('Add'),
              )
            else
              Row(
                children: [
                  IconButton(
                    onPressed: () => _removeFromCart(product),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '$quantity',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  IconButton(
                    onPressed: quantity >= product.stock
                        ? null
                        : () => _addToCart(product),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartSection() {
    final cartProducts =
        _products.where((product) => _quantity(product) > 0).toList();

    return Card(
      margin: const EdgeInsets.only(top: 20, bottom: 24),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.shopping_cart_outlined),
                SizedBox(width: 8),
                Text(
                  'Your Cart',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (cartProducts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Your cart is empty. Add some products.'),
              )
            else
              ...cartProducts.map((product) {
                final quantity = _quantity(product);
                final subtotal = product.price * quantity;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${product.name} × $quantity',
                        ),
                      ),
                      Text('RM ${subtotal.toStringAsFixed(2)}'),
                    ],
                  ),
                );
              }),
            const Divider(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'RM ${_cartTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'Payment Method',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _paymentMethod,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'Cash',
                  child: Text('Cash'),
                ),
                DropdownMenuItem(
                  value: 'Bank Transfer',
                  child: Text('Bank Transfer'),
                ),
                DropdownMenuItem(
                  value: 'Online Payment',
                  child: Text('Online Payment'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _paymentMethod = value);
                }
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Order Notes (Optional)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Add delivery instructions or notes...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _cart.isEmpty || _checkingOut ? null : _checkout,
                icon: _checkingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.shopping_bag_outlined),
                label: Text(
                  _checkingOut ? 'Placing Order...' : 'Place Order',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Portal'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Center(
              child: Badge(
                label: Text('$_cartItemCount'),
                isLabelVisible: _cartItemCount > 0,
                child: const Icon(Icons.shopping_cart_outlined),
              ),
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadProducts,
              child: _products.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 150),
                        Icon(Icons.inventory_2_outlined, size: 60),
                        SizedBox(height: 16),
                        Center(
                          child: Text('No products available'),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Welcome!',
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Browse products and place your order.',
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'Available Products',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._products.map(_buildProductCard),
                        _buildCartSection(),
                      ],
                    ),
            ),
    );
  }
}
