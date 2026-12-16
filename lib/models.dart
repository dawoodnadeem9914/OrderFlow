double _d(dynamic v) => (v as num).toDouble();

class Customer {
  final String id, name, channel;
  final String? phone, address, portalUserId;

  Customer({
    required this.id,
    required this.name,
    required this.channel,
    this.phone,
    this.address,
    this.portalUserId,
  });

  bool get hasPortalAccount => portalUserId != null && portalUserId!.isNotEmpty;

  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
        id: m['id'],
        name: m['name'],
        channel: m['channel'] ?? 'Other',
        phone: m['phone'],
        address: m['address'],
        portalUserId: m['portal_user_id']?.toString(),
      );
}

class Product {
  final String id, name;
  final double price;
  final int stock;
  final String? description, category, imagePath;

  /// The shop (owner user id) that sells this product.
  final String? sellerId;

  /// Owner is warned when stock drops to this number (default 5).
  final int lowStockLevel;

  /// Stock is at or below the owner's warning level (but not sold out).
  bool get isLowStock => stock > 0 && stock <= lowStockLevel;

  Product({
    required this.id,
    required this.name,
    required this.price,
    required this.stock,
    this.description,
    this.category,
    this.imagePath,
    this.sellerId,
    this.lowStockLevel = 5,
  });

  factory Product.fromMap(Map<String, dynamic> m) => Product(
        id: m['id'],
        name: m['name'],
        price: _d(m['price']),
        stock: m['stock'] as int,
        description: m['description'] as String?,
        category: m['category'] as String?,
        imagePath: m['image_path'] as String?,
        sellerId: m['user_id']?.toString(),
        lowStockLevel: (m['low_stock_level'] as num?)?.toInt() ?? 5,
      );
}

class OrderItem {
  final String? productId;
  final String productName;
  final double unitPrice;
  final int quantity;

  OrderItem(
    this.productName,
    this.unitPrice,
    this.quantity, {
    this.productId,
  });

  double get subtotal => unitPrice * quantity;

  factory OrderItem.fromMap(Map<String, dynamic> m) => OrderItem(
        m['product_name'],
        _d(m['unit_price']),
        m['quantity'] as int,
        productId: m['product_id']?.toString(),
      );
}

class Order {
  final String id, customerId, customerName;
  final String status, paymentStatus, paymentMethod;
  final String? customerPhone, customerAddress, notes;
  final double total;
  final DateTime createdAt;
  final List<OrderItem> items;

  /// 'pickup', 'delivery', or null (orders made before delivery existed
  /// and orders created by the owner).
  final String? fulfillment;
  final double deliveryFee;
  final String? deliveryAddress;

  /// The shop (owner user id) the order belongs to.
  final String? sellerId;

  Order({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.total,
    required this.createdAt,
    required this.items,
    this.customerPhone,
    this.customerAddress,
    this.notes,
    this.fulfillment,
    this.deliveryFee = 0,
    this.deliveryAddress,
    this.sellerId,
  });

  bool get isDelivery => fulfillment == 'delivery';

  /// Items only, without the delivery fee.
  double get itemsTotal => items.fold(0, (sum, item) => sum + item.subtotal);

  String get invoiceNo => 'INV-${id.substring(0, 8).toUpperCase()}';

  factory Order.fromMap(Map<String, dynamic> m) {
    final c = (m['customers'] as Map?) ?? {};

    return Order(
      id: m['id'],
      customerId: m['customer_id'],
      customerName: c['name'] ?? 'Unknown',
      customerPhone: c['phone'],
      customerAddress: c['address'],
      status: m['status'],
      paymentStatus: m['payment_status'],
      paymentMethod: m['payment_method'],
      notes: m['notes'],
      fulfillment: m['fulfillment'] as String?,
      deliveryFee: m['delivery_fee'] == null ? 0 : _d(m['delivery_fee']),
      deliveryAddress: m['delivery_address'] as String?,
      sellerId: m['user_id']?.toString(),
      total: _d(m['total']),
      createdAt: DateTime.parse(m['created_at']).toLocal(),
      items: ((m['order_items'] as List?) ?? [])
          .map((e) => OrderItem.fromMap(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
