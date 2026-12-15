import 'package:flutter/material.dart';

import '../models.dart';
import '../services/images.dart';
import '../utils.dart';

/// Customer Portal: one product with photo, description and stock.
///
/// Returns the quantity the customer wants in the cart when they tap
/// "Add to cart" / "Update cart" (0 = remove), or null if they just
/// went back. Prices and stock are checked again by the server at
/// checkout.
class CustomerProductScreen extends StatefulWidget {
  final Product product;
  final int quantityInCart;

  const CustomerProductScreen({
    super.key,
    required this.product,
    required this.quantityInCart,
  });

  @override
  State<CustomerProductScreen> createState() => _CustomerProductScreenState();
}

class _CustomerProductScreenState extends State<CustomerProductScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF718096);
  static const _border = Color(0xFFE4EAF1);

  late int _quantity;

  Product get _product => widget.product;
  bool get _outOfStock => _product.stock <= 0;
  bool get _inCart => widget.quantityInCart > 0;

  @override
  void initState() {
    super.initState();
    // Start from what is already in the cart, or 1.
    _quantity = widget.quantityInCart > 0 ? widget.quantityInCart : 1;
    if (_quantity > _product.stock) _quantity = _product.stock;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      appBar: AppBar(title: const Text('Product details')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;

          return SingleChildScrollView(
            padding: EdgeInsets.all(wide ? 28 : 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: _buildPhoto(height: 460)),
                          const SizedBox(width: 24),
                          Expanded(flex: 6, child: _buildDetails()),
                        ],
                      )
                    : Column(
                        children: [
                          _buildPhoto(height: 300),
                          const SizedBox(height: 16),
                          _buildDetails(),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: child,
    );
  }

  Widget _buildPhoto({required double height}) {
    return _card(
      padding: const EdgeInsets.all(16),
      child: StoredImage(
        path: _product.imagePath,
        height: height,
        width: double.infinity,
        radius: 14,
        fit: BoxFit.contain,
        placeholderIcon: Icons.inventory_2_outlined,
      ),
    );
  }

  Widget _buildDetails() {
    final description = (_product.description ?? '').trim();
    final category = (_product.category ?? '').trim();
    final lowStock = !_outOfStock && _product.stock <= 5;

    final stockColor = _outOfStock
        ? Colors.red
        : lowStock
            ? Colors.orange
            : const Color(0xFF159B77);
    final stockText = _outOfStock
        ? 'Out of stock'
        : lowStock
            ? 'Only ${_product.stock} left'
            : 'In stock  •  ${_product.stock} available';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (category.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F6F2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                category.toUpperCase(),
                style: const TextStyle(
                  color: _teal,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            _product.name,
            style: const TextStyle(
              color: _navy,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            money.format(_product.price),
            style: const TextStyle(
              color: _teal,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.circle, size: 10, color: stockColor),
              const SizedBox(width: 8),
              Text(
                stockText,
                style: TextStyle(
                  color: stockColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const Divider(height: 36),
          const Text(
            'Description',
            style: TextStyle(
              color: _navy,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description.isEmpty
                ? 'No description has been added for this product.'
                : description,
            style: TextStyle(
              height: 1.6,
              color: description.isEmpty ? _muted : const Color(0xFF2D3748),
            ),
          ),
          const Divider(height: 36),
          if (_outOfStock)
            const SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: null,
                child: Text('Out of stock'),
              ),
            )
          else ...[
            const Text(
              'Quantity',
              style: TextStyle(
                color: _navy,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: _border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Less',
                        onPressed: _quantity <= 1
                            ? null
                            : () => setState(() => _quantity--),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '$_quantity',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'More',
                        onPressed: _quantity >= _product.stock
                            ? null
                            : () => setState(() => _quantity++),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Subtotal',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                    Text(
                      money.format(_product.price * _quantity),
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context, _quantity),
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: Text(_inCart ? 'Update cart' : 'Add to cart'),
              ),
            ),
            if (_inCart) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () => Navigator.pop(context, 0),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(
                    'Remove from cart (${widget.quantityInCart} in cart)',
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
