import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/images.dart';
import '../utils.dart';

const Color _productNavy = Color(0xFF172B4D);
const Color _productTeal = Color(0xFF0F9D8A);
const Color _productBackground = Color(0xFFF4F6FA);
const Color _productMuted = Color(0xFF8993A4);

enum _ProductFilter { all, inStock, lowStock, outOfStock }

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  late Future<List<Product>> _productsFuture;
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  _ProductFilter _filter = _ProductFilter.all;

  @override
  void initState() {
    super.initState();
    _productsFuture = Db.products();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() => _search = _searchController.text.trim().toLowerCase());
  }

  Future<void> _reload() async {
    final future = Db.products();
    setState(() {
      _productsFuture = future;
    });
    await future;
  }

  Future<void> _openForm([Product? product]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductForm(product: product),
    );

    if (saved == true && mounted) {
      await _reload();
      if (mounted) {
        toast(
          context,
          product == null
              ? 'Product added successfully.'
              : 'Product updated successfully.',
        );
      }
    }
  }

  Future<void> _adjustStock(Product product) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StockAdjustmentSheet(product: product),
    );
    if (saved == true && mounted) {
      await _reload();
      if (mounted) toast(context, 'Stock adjusted and history recorded.');
    }
  }

  Future<void> _showStockHistory(Product product) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StockHistorySheet(product: product),
    );
  }

  Future<void> _delete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Color(0xFFD75E70)),
            SizedBox(width: 10),
            Text('Delete product?'),
          ],
        ),
        content: Text(
          'Delete "${product.name}"? Existing orders will keep their saved '
          'product name and price, but this product can no longer be selected '
          'for new orders.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD75E70),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete product'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await Db.deleteProduct(product.id);
      // Remove the product photo from storage too (no unused files).
      await ImageService.delete(product.imagePath);
      if (!mounted) return;
      await _reload();
      if (mounted) toast(context, 'Product deleted successfully.');
    } catch (error) {
      if (mounted) toast(context, 'Delete failed: $error');
    }
  }

  List<Product> _filteredProducts(List<Product> products) {
    return products.where((product) {
      final matchesSearch = product.name.toLowerCase().contains(_search) ||
          (product.category ?? '').toLowerCase().contains(_search);
      final matchesFilter = switch (_filter) {
        _ProductFilter.all => true,
        _ProductFilter.inStock => product.stock > 5,
        _ProductFilter.lowStock => product.isLowStock,
        _ProductFilter.outOfStock => product.stock == 0,
      };
      return matchesSearch && matchesFilter;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _productBackground,
      appBar: AppBar(
        backgroundColor: _productBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Products',
          style: TextStyle(
            color: _productNavy,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh products',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded, color: _productNavy),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'productsAddFab',
        onPressed: () => _openForm(),
        backgroundColor: _productNavy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add product'),
      ),
      body: FutureBuilder<List<Product>>(
        future: _productsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _productTeal),
            );
          }

          if (snapshot.hasError) {
            return _ProductMessage(
              icon: Icons.cloud_off_outlined,
              title: 'Unable to load products',
              message: Db.errorMessage(snapshot.error!),
              actionLabel: 'Try again',
              onAction: _reload,
            );
          }

          final products = snapshot.data ?? const <Product>[];
          final visibleProducts = _filteredProducts(products);
          final lowStockCount = products.where((p) => p.isLowStock).length;
          final outOfStockCount = products.where((p) => p.stock == 0).length;
          final totalUnits =
              products.fold<int>(0, (sum, product) => sum + product.stock);
          final inventoryValue = products.fold<double>(
            0,
            (sum, product) => sum + product.price * product.stock,
          );

          return RefreshIndicator(
            color: _productTeal,
            onRefresh: _reload,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: _ProductOverview(
                      productCount: products.length,
                      totalUnits: totalUnits,
                      lowStockCount: lowStockCount,
                      outOfStockCount: outOfStockCount,
                      inventoryValue: inventoryValue,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search products...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: _searchController.clear,
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 15,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: _FilterBar(
                      selected: _filter,
                      onChanged: (filter) => setState(() => _filter = filter),
                      allCount: products.length,
                      inStockCount: products.where((p) => p.stock > 5).length,
                      lowStockCount: lowStockCount,
                      outOfStockCount: outOfStockCount,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Product catalogue',
                            style: TextStyle(
                              color: _productNavy,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${visibleProducts.length} ${visibleProducts.length == 1 ? 'product' : 'products'}',
                          style: const TextStyle(
                            color: _productMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (visibleProducts.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ProductMessage(
                      icon: products.isEmpty
                          ? Icons.inventory_2_outlined
                          : Icons.search_off_rounded,
                      title: products.isEmpty
                          ? 'Your catalogue is empty'
                          : 'No matching products',
                      message: products.isEmpty
                          ? 'Add your first product to start managing inventory.'
                          : 'Try another search or change the stock filter.',
                      actionLabel:
                          products.isEmpty ? 'Add product' : 'Clear filters',
                      onAction: products.isEmpty
                          ? () => _openForm()
                          : () {
                              _searchController.clear();
                              setState(() => _filter = _ProductFilter.all);
                            },
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 100),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final columns = width >= 1050
                            ? 3
                            : width >= 650
                                ? 2
                                : 1;
                        final ratio =
                            columns == 1 ? (width < 420 ? 1.6 : 2.0) : 1.55;

                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisSpacing: 13,
                            crossAxisSpacing: 13,
                            childAspectRatio: ratio,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final product = visibleProducts[index];
                              return _ProductCard(
                                product: product,
                                onTap: () => _openForm(product),
                                onEdit: () => _openForm(product),
                                onDelete: () => _delete(product),
                                onAdjustStock: () => _adjustStock(product),
                                onHistory: () => _showStockHistory(product),
                              );
                            },
                            childCount: visibleProducts.length,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProductOverview extends StatelessWidget {
  final int productCount;
  final int totalUnits;
  final int lowStockCount;
  final int outOfStockCount;
  final double inventoryValue;

  const _ProductOverview({
    required this.productCount,
    required this.totalUnits,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.inventoryValue,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_productNavy, Color(0xFF254B70)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x17172B4D),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'INVENTORY OVERVIEW',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Keep your stock under control.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 22,
            runSpacing: 16,
            children: [
              _OverviewValue(
                label: 'Products',
                value: '$productCount',
                icon: Icons.inventory_2_outlined,
              ),
              _OverviewValue(
                label: 'Units in stock',
                value: '$totalUnits',
                icon: Icons.layers_outlined,
              ),
              _OverviewValue(
                label: 'Stock value',
                value: money.format(inventoryValue),
                icon: Icons.account_balance_wallet_outlined,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFFFD18A),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$lowStockCount low stock  ·  $outOfStockCount out of stock',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewValue extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _OverviewValue({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 88, maxWidth: 190),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFF8BE2D0), size: 19),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final _ProductFilter selected;
  final ValueChanged<_ProductFilter> onChanged;
  final int allCount;
  final int inStockCount;
  final int lowStockCount;
  final int outOfStockCount;

  const _FilterBar({
    required this.selected,
    required this.onChanged,
    required this.allCount,
    required this.inStockCount,
    required this.lowStockCount,
    required this.outOfStockCount,
  });

  @override
  Widget build(BuildContext context) {
    final options = [
      (_ProductFilter.all, 'All', allCount),
      (_ProductFilter.inStock, 'In stock', inStockCount),
      (_ProductFilter.lowStock, 'Low stock', lowStockCount),
      (_ProductFilter.outOfStock, 'Out of stock', outOfStockCount),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((option) {
          final active = selected == option.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: active,
              onSelected: (_) => onChanged(option.$1),
              label: Text('${option.$2} (${option.$3})'),
              selectedColor: const Color(0xFFDDF4EF),
              backgroundColor: Colors.white,
              side: BorderSide(
                color: active
                    ? _productTeal.withValues(alpha: 0.35)
                    : const Color(0xFFEBEEF3),
              ),
              labelStyle: TextStyle(
                color: active ? _productTeal : _productNavy,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
              showCheckmark: false,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAdjustStock;
  final VoidCallback onHistory;

  const _ProductCard({
    required this.product,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onAdjustStock,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final isOut = product.stock == 0;
    final isLow = product.isLowStock;
    final statusColor = isOut
        ? const Color(0xFFD75E70)
        : isLow
            ? const Color(0xFFE39A35)
            : const Color(0xFF159B77);
    final statusText = isOut
        ? 'Out of stock'
        : isLow
            ? 'Low stock'
            : 'In stock';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: const Color(0xFFEBEEF3)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x05000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F6F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.inventory_2_outlined,
                      color: _productTeal,
                      size: 21,
                    ),
                  ),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: 'Product actions',
                    onSelected: (value) {
                      if (value == 'adjust') onAdjustStock();
                      if (value == 'history') onHistory();
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'adjust',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.tune_rounded),
                          title: Text('Adjust stock'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'history',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.history_rounded),
                          title: Text('Stock history'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Edit product'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.delete_outline,
                              color: Color(0xFFD75E70)),
                          title: Text('Delete product'),
                        ),
                      ),
                    ],
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: _productMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _productNavy,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if ((product.category ?? '').isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  product.category!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _productMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              // The product photo fills the free space in the card.
              Expanded(
                child: product.imagePath == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: StoredImage(
                          path: product.imagePath,
                          width: double.infinity,
                          fit: BoxFit.contain,
                          placeholderIcon: Icons.inventory_2_outlined,
                        ),
                      ),
              ),
              Text(
                money.format(product.price),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _productTeal,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Stock: ${product.stock}',
                      style: const TextStyle(
                        color: _productMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _ProductMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: Color(0xFFE6F6F2),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: _productTeal, size: 31),
            ),
            const SizedBox(height: 17),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _productNavy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _productMuted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 17),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: _productNavy,
                foregroundColor: Colors.white,
              ),
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductForm extends StatefulWidget {
  final Product? product;

  const _ProductForm({this.product});

  @override
  State<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<_ProductForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _stockController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _categoryController;

  /// "Warn me at": low-stock alert level for this product.
  late final TextEditingController _warnController;
  bool _saving = false;

  // Photo: a newly picked image, or a request to remove the current one.
  PickedImage? _newImage;
  bool _removeImage = false;

  String? get _currentImagePath =>
      _removeImage ? null : widget.product?.imagePath;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.product?.name ?? '');
    _priceController = TextEditingController(
      text: widget.product?.price.toStringAsFixed(2) ?? '',
    );
    _stockController = TextEditingController(
      text: widget.product?.stock.toString() ?? '0',
    );
    _descriptionController = TextEditingController(
      text: widget.product?.description ?? '',
    );
    _categoryController = TextEditingController(
      text: widget.product?.category ?? '',
    );
    _warnController = TextEditingController(
      text: (widget.product?.lowStockLevel ?? 5).toString(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _warnController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final image = await ImageService.pick(context);
    if (image == null || !mounted) return;

    setState(() {
      _newImage = image;
      _removeImage = false;
    });
  }

  void _clearImage() {
    setState(() {
      _newImage = null;
      _removeImage = widget.product?.imagePath != null;
    });
  }

  String? _validatePrice(String? value) {
    final price = double.tryParse((value ?? '').trim());
    if (price == null || !price.isFinite || price < 0) {
      return 'Enter a valid price';
    }
    return null;
  }

  String? _validateStock(String? value) {
    final stock = int.tryParse((value ?? '').trim());
    if (stock == null || stock < 0) {
      return 'Enter a whole number (0 or more)';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final oldImagePath = widget.product?.imagePath;
    String? uploadedPath;

    try {
      // 1. Upload the new photo first (if any).
      if (_newImage != null) {
        uploadedPath = await ImageService.upload('products', _newImage!);
      }

      final description = _descriptionController.text.trim();
      final category = _categoryController.text.trim();

      // 2. Save the product with the new photo path.
      await Db.saveProduct(
        id: widget.product?.id,
        name: _nameController.text.trim(),
        price: double.parse(_priceController.text.trim()),
        stock: int.parse(_stockController.text.trim()),
        description: description.isEmpty ? null : description,
        category: category.isEmpty ? null : category,
        imagePath: uploadedPath ?? _currentImagePath,
        lowStockLevel: int.parse(_warnController.text.trim()),
      );

      // 3. Delete the old photo if it was replaced or removed.
      if (oldImagePath != null && (uploadedPath != null || _removeImage)) {
        await ImageService.delete(oldImagePath);
      }

      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      // Saving failed: do not leave an unused uploaded file behind.
      await ImageService.delete(uploadedPath);

      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, 'Could not save product: ${Db.errorMessage(error)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, keyboardInset + 20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9DEE7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F6F2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        color: _productTeal,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing ? 'Edit product' : 'Add a product',
                            style: const TextStyle(
                              color: _productNavy,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Enter the product and inventory details.',
                            style: TextStyle(
                              color: _productMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 23),
                const _FormLabel('Product photo (optional)'),
                const SizedBox(height: 7),
                _buildImagePicker(),
                const SizedBox(height: 17),
                const _FormLabel('Product name'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _nameController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  decoration: _formDecoration(
                    hint: 'e.g. Classic T-Shirt',
                    icon: Icons.label_outline_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Product name is required';
                    }
                    if (value.trim().length > 100) {
                      return 'Name must be 100 characters or fewer';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 17),
                const _FormLabel('Category (optional)'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _categoryController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  decoration: _formDecoration(
                    hint: 'e.g. Clothing, Drinks, Bakery',
                    icon: Icons.category_outlined,
                  ),
                  validator: (value) => (value ?? '').trim().length > 50
                      ? 'Category must be 50 characters or fewer'
                      : null,
                ),
                const SizedBox(height: 17),
                const _FormLabel('Description (optional)'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _descriptionController,
                  enabled: !_saving,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _formDecoration(
                    hint: 'Size, material, flavour, what is included...',
                    icon: Icons.notes_rounded,
                  ),
                ),
                const SizedBox(height: 10),
                const _FormLabel('Selling price'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _priceController,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: _formDecoration(
                    hint: '0.00',
                    icon: Icons.payments_outlined,
                    prefix: 'RM ',
                  ),
                  validator: _validatePrice,
                ),
                const SizedBox(height: 17),
                const _FormLabel('Available stock'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _stockController,
                  enabled: !_saving && !_isEditing,
                  keyboardType: TextInputType.number,
                  decoration: _formDecoration(
                    hint: '0',
                    icon: Icons.warehouse_outlined,
                    suffix: 'units',
                  ),
                  validator: _validateStock,
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 9),
                  const Text(
                    'Use Adjust stock to change inventory. Every adjustment will be recorded in stock history.',
                    style: TextStyle(
                      color: _productMuted,
                      fontSize: 10,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 17),
                const _FormLabel('Warn me when stock is at'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _warnController,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  decoration: _formDecoration(
                    hint: '5',
                    icon: Icons.notifications_active_outlined,
                    suffix: 'units or less',
                  ),
                  validator: (value) {
                    final level = int.tryParse((value ?? '').trim());
                    if (level == null || level < 0 || level > 1000000) {
                      return 'Enter a whole number (0 = only when sold out)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 9),
                const Text(
                  'You get a notification when stock drops to this number. '
                  'Use 0 to be told only when it is sold out.',
                  style: TextStyle(
                    color: _productMuted,
                    fontSize: 10,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 23),
                SizedBox(
                  width: double.infinity,
                  height: 49,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: _productNavy,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _isEditing
                                ? Icons.save_outlined
                                : Icons.add_rounded,
                          ),
                    label: Text(
                      _saving
                          ? 'Saving...'
                          : _isEditing
                              ? 'Save changes'
                              : 'Add product',
                      style: const TextStyle(fontWeight: FontWeight.w700),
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

  Widget _buildImagePicker() {
    final hasNew = _newImage != null;
    final hasCurrent = _currentImagePath != null;

    final Widget preview = hasNew
        ? ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              color: Colors.white,
              child: Image.memory(
                _newImage!.bytes,
                width: 84,
                height: 84,
                fit: BoxFit.contain,
              ),
            ),
          )
        : StoredImage(
            path: _currentImagePath,
            width: 84,
            height: 84,
            fit: BoxFit.contain,
            placeholderIcon: Icons.add_photo_alternate_outlined,
          );

    return Row(
      children: [
        preview,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _pickImage,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(
                      hasNew || hasCurrent ? 'Change photo' : 'Add photo',
                    ),
                  ),
                  if (hasNew || hasCurrent)
                    TextButton.icon(
                      onPressed: _saving ? null : _clearImage,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFD75E70),
                      ),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Remove'),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'JPG, PNG or WebP, maximum 2 MB.',
                style: TextStyle(color: _productMuted, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    );
  }

  InputDecoration _formDecoration({
    required String hint,
    required IconData icon,
    String? prefix,
    String? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixText: prefix,
      suffixText: suffix,
      prefixIcon: Icon(icon, color: _productMuted, size: 20),
      filled: true,
      fillColor: _productBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFEBEEF3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _productTeal, width: 1.4),
      ),
    );
  }
}

class _FormLabel extends StatelessWidget {
  final String text;

  const _FormLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: _productNavy,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _StockAdjustmentSheet extends StatefulWidget {
  final Product product;
  const _StockAdjustmentSheet({required this.product});

  @override
  State<_StockAdjustmentSheet> createState() => _StockAdjustmentSheetState();
}

class _StockAdjustmentSheetState extends State<_StockAdjustmentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController(text: '1');
  final _reasonController = TextEditingController();
  String _direction = 'add';
  bool _saving = false;

  @override
  void dispose() {
    _quantityController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Db.adjustProductStock(
        productId: widget.product.id,
        quantity: int.parse(_quantityController.text.trim()),
        direction: _direction,
        reason: _reasonController.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, 'Stock adjustment failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 18, 20, inset + 22),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.inventory_2_outlined, color: _productTeal),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(widget.product.name,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _productNavy))),
                Text('Current: ${widget.product.stock}',
                    style: const TextStyle(
                        color: _productMuted, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 20),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'add',
                      label: Text('Add stock'),
                      icon: Icon(Icons.add_rounded)),
                  ButtonSegment(
                      value: 'remove',
                      label: Text('Remove'),
                      icon: Icon(Icons.remove_rounded)),
                ],
                selected: {_direction},
                onSelectionChanged: _saving
                    ? null
                    : (value) => setState(() => _direction = value.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _quantityController,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Quantity',
                    suffixText: 'units',
                    border: OutlineInputBorder()),
                validator: (value) {
                  final quantity = int.tryParse((value ?? '').trim());

                  if (quantity == null || quantity <= 0) {
                    return 'Enter a quantity greater than zero';
                  }

                  if (_direction == 'remove' &&
                      quantity > widget.product.stock) {
                    return 'Only ${widget.product.stock} units are available';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _reasonController,
                enabled: !_saving,
                maxLength: 160,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'e.g. New stock received, damaged items',
                    border: OutlineInputBorder()),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'Please enter a reason'
                    : null,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded),
                  label: Text(_saving ? 'Saving...' : 'Confirm adjustment'),
                  style: FilledButton.styleFrom(
                      backgroundColor: _productNavy,
                      foregroundColor: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StockHistorySheet extends StatelessWidget {
  final Product product;
  const _StockHistorySheet({required this.product});

  String _movementLabel(String type) => switch (type) {
        'manual_add' => 'Manual stock added',
        'manual_remove' => 'Manual stock removed',
        'order_deduction' => 'Order deduction',
        'order_restoration' => 'Order stock restored',
        _ => type,
      };

  Color _movementColor(String type) =>
      type == 'manual_remove' || type == 'order_deduction'
          ? const Color(0xFFD75E70)
          : const Color(0xFF159B77);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      child: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 14),
            child: Row(children: [
              const Icon(Icons.history_rounded, color: _productTeal),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('Stock movement history',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _productNavy)),
                    Text(product.name,
                        style: const TextStyle(
                            fontSize: 11, color: _productMuted)),
                  ])),
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded)),
            ])),
        const Divider(height: 1),
        Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
          future: Db.stockMovements(productId: product.id),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Could not load history: ${Db.errorMessage(snapshot.error!)}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final rows = snapshot.data ?? [];

            if (rows.isEmpty) {
              return const Center(
                child: Text(
                  'No stock movements recorded yet.',
                  style: TextStyle(color: _productMuted),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final row = rows[index];
                final type = row['movement_type']?.toString() ?? '';
                final add = type == 'manual_add' || type == 'order_restoration';
                final date =
                    DateTime.tryParse(row['created_at']?.toString() ?? '')
                        ?.toLocal();
                final dateLabel = date == null
                    ? ''
                    : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 5),
                  leading: CircleAvatar(
                      backgroundColor:
                          _movementColor(type).withValues(alpha: .12),
                      child: Icon(
                          add ? Icons.add_rounded : Icons.remove_rounded,
                          color: _movementColor(type))),
                  title: Text(_movementLabel(type),
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _productNavy,
                          fontSize: 13)),
                  subtitle: Text(
                      '${row['reason'] ?? ''}\n$dateLabel\nStock: ${row['stock_before']} → ${row['stock_after']}',
                      style: const TextStyle(
                          fontSize: 11, height: 1.5, color: _productMuted)),
                  isThreeLine: true,
                  trailing: Text('${add ? '+' : '-'}${row['quantity']}',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: _movementColor(type),
                          fontSize: 15)),
                );
              },
            );
          },
        )),
      ]),
    );
  }
}
