import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';

/// All Supabase access lives here (CRUD for customers, products, orders).
class Db {
  static SupabaseClient get _c => Supabase.instance.client;

  // ---- Customers ----

  static Future<List<Customer>> customers() async {
    final r = await _c.from('customers').select().order('name');
    return r.map<Customer>((e) => Customer.fromMap(e)).toList();
  }

  static Future<void> saveCustomer({
    String? id,
    required String name,
    String? phone,
    String? address,
    required String channel,
  }) async {
    final data = {
      'name': name,
      'phone': phone,
      'address': address,
      'channel': channel,
    };

    if (id == null) {
      await _c.from('customers').insert(data);
    } else {
      await _c.from('customers').update(data).eq('id', id);
    }
  }

  static Future<void> deleteCustomer(String id) =>
      _c.from('customers').delete().eq('id', id);

  // ---- Products ----

  static Future<List<Product>> products() async {
    final r = await _c.from('products').select().order('name');
    return r.map<Product>((e) => Product.fromMap(e)).toList();
  }

  static Future<void> saveProduct({
    String? id,
    required String name,
    required double price,
    required int stock,
  }) async {
    final data = {
      'name': name,
      'price': price,
      'stock': stock,
    };

    if (id == null) {
      await _c.from('products').insert(data);
    } else {
      await _c.from('products').update(data).eq('id', id);
    }
  }

  static Future<void> deleteProduct(String id) =>
      _c.from('products').delete().eq('id', id);

  // ---- Stock movements ----

  /// Read the signed-in user's stock movement history.
  static Future<List<Map<String, dynamic>>> stockMovements({
    String? productId,
  }) async {
    var query = _c.from('stock_movements').select();

    if (productId != null) {
      query = query.eq('product_id', productId);
    }

    final rows = await query.order('created_at', ascending: false);

    return rows
        .map<Map<String, dynamic>>(
          (row) => Map<String, dynamic>.from(row),
        )
        .toList();
  }

  /// Adjust stock through the secure database function.
  static Future<int> adjustProductStock({
    required String productId,
    required int quantity,
    required String direction,
    required String reason,
  }) async {
    final result = await _c.rpc('adjust_product_stock', params: {
      'p_product_id': productId,
      'p_quantity': quantity,
      'p_direction': direction,
      'p_reason': reason,
    });

    return (result as num).toInt();
  }

  // ---- Orders ----

  static Future<List<Order>> orders({String? customerId}) async {
    var q = _c
        .from('orders')
        .select('*, customers(name, phone, address), order_items(*)');

    if (customerId != null) {
      q = q.eq('customer_id', customerId);
    }

    final r = await q.order('created_at', ascending: false);
    return r.map<Order>((e) => Order.fromMap(e)).toList();
  }

  /// Create a new order.
  /// Supabase handles item insertion, stock deduction and total calculation.
  static Future<void> createOrder({
    required String customerId,
    required String method,
    required String payment,
    String? notes,
    required List<Map<String, dynamic>> items,
  }) async {
    await _c.rpc('create_order', params: {
      'p_customer_id': customerId,
      'p_payment_method': method,
      'p_payment_status': payment,
      'p_notes': notes,
      'p_items': items,
    });
  }

  /// Edit an existing order.
  /// Supabase handles old stock restoration, new stock deduction
  /// and order total recalculation in one transaction.
  static Future<void> editOrder({
    required String orderId,
    required String customerId,
    required String method,
    required String payment,
    String? notes,
    required List<Map<String, dynamic>> items,
  }) async {
    await _c.rpc('edit_order', params: {
      'p_order_id': orderId,
      'p_customer_id': customerId,
      'p_payment_method': method,
      'p_payment_status': payment,
      'p_notes': notes,
      'p_items': items,
    });
  }

  /// Update order status or payment status.
  static Future<void> updateOrder(
    String id, {
    String? status,
    String? paymentStatus,
  }) async {
    final data = <String, dynamic>{};

    if (status != null) {
      data['status'] = status;
    }

    if (paymentStatus != null) {
      data['payment_status'] = paymentStatus;
    }

    if (data.isEmpty) return;

    await _c.from('orders').update(data).eq('id', id);
  }

  /// Cancel an order and restore its stock through Supabase.
  /// The order and its invoice remain in the database.
  static Future<void> cancelOrder(String id) async {
    await _c.rpc(
      'cancel_order',
      params: {
        'p_order_id': id,
      },
    );
  }

  /// Delete an order.
  /// Existing database triggers restore its product stock.
  static Future<void> deleteOrder(String id) =>
      _c.from('orders').delete().eq('id', id);

  // ---- Authentication ----

  static Future<void> signOut() => _c.auth.signOut();
}
