import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';

/// All Supabase access lives here.
class Db {
  static SupabaseClient get _c => Supabase.instance.client;

  // ---- Customers (Owner) ----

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

  // ---- Customer Portal Invitations ----

  static Future<String> createCustomerPortalInvitation(
    String customerId,
  ) async {
    final result = await _c.rpc(
      'create_customer_portal_invitation',
      params: {'p_customer_id': customerId},
    );

    return result.toString();
  }

  /// Customer accepts an invitation. The name, phone and address are
  /// only used when the invitation is for a brand-new customer.
  static Future<String> acceptCustomerPortalInvitation(
    String token, {
    String? name,
    String? phone,
    String? address,
  }) async {
    final result = await _c.rpc(
      'accept_customer_portal_invitation',
      params: {
        'p_token': token.trim(),
        'p_name': name,
        'p_phone': phone,
        'p_address': address,
      },
    );

    return result.toString();
  }

  /// Owner invites someone who is not in their customer list yet.
  static Future<String> createNewCustomerInvitation(String? inviteeName) async {
    final result = await _c.rpc(
      'create_new_customer_invitation',
      params: {'p_invitee_name': inviteeName},
    );

    return result.toString();
  }

  /// Owner's invitations, newest first. Each row has: id, customer_id,
  /// display_name, is_new_customer, token, status, expires_at,
  /// created_at, used_at.
  static Future<List<Map<String, dynamic>>> customerPortalInvitations() async {
    final result = await _c.rpc('list_customer_portal_invitations');

    return (result as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  static Future<void> revokeCustomerPortalInvitation(String invitationId) =>
      _c.rpc(
        'revoke_customer_portal_invitation',
        params: {'p_invitation_id': invitationId},
      );

  // ---- Business (Owner) ----

  /// The owner's business: name, join_code, portal_enabled.
  static Future<Map<String, dynamic>> myBusiness() async {
    final result = await _c.rpc('my_business');
    return Map<String, dynamic>.from((result as List).first as Map);
  }

  static Future<void> updateMyBusiness(String name) =>
      _c.rpc('update_my_business', params: {'p_name': name.trim()});

  /// Makes a new join code. The old code stops working.
  static Future<String> regenerateJoinCode() async {
    final result = await _c.rpc('regenerate_join_code');
    return result.toString();
  }

  // ---- Customer Account ----

  /// Customer joins a business using its join code.
  /// Returns the business name.
  static Future<String> joinBusiness({
    required String joinCode,
    required String name,
    required String phone,
    required String address,
  }) async {
    final result = await _c.rpc(
      'join_business',
      params: {
        'p_join_code': joinCode.trim(),
        'p_name': name.trim(),
        'p_phone': phone.trim(),
        'p_address': address.trim(),
      },
    );

    return result.toString();
  }

  static Future<void> updateMyCustomerProfile({
    required String name,
    required String phone,
    required String address,
  }) =>
      _c.rpc(
        'update_my_customer_profile',
        params: {
          'p_name': name.trim(),
          'p_phone': phone.trim(),
          'p_address': address.trim(),
        },
      );

  /// Details the customer typed when they signed up
  /// (used to fill in the "Join a shop" form).
  static Map<String, String> signUpDetails() {
    final data = _c.auth.currentUser?.userMetadata ?? {};
    String read(String key) => (data[key] ?? '').toString();

    return {
      'name': read('full_name'),
      'phone': read('phone'),
      'address': read('address'),
    };
  }

  static String? currentEmail() => _c.auth.currentUser?.email;

  /// Returns the business customer record linked to the signed-in
  /// customer account, or null if no invitation has been accepted yet.
  static Future<Map<String, dynamic>?> myCustomerProfile() async {
    final result = await _c.rpc('my_customer_profile');
    final rows = result as List;

    if (rows.isEmpty) return null;

    return Map<String, dynamic>.from(rows.first as Map);
  }

  /// Turns a Supabase error into a short message for the user.
  static String errorMessage(Object error) {
    if (error is PostgrestException) return error.message;
    if (error is AuthException) return error.message;
    return error.toString();
  }

  // ---- Products (Owner) ----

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

  // ---- Customer Portal: Products ----

  static Future<List<Product>> customerProducts() async {
    final r = await _c.from('products').select().order('name');
    return r.map<Product>((e) => Product.fromMap(e)).toList();
  }

  // ---- Stock movements (Owner) ----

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

  // ---- Orders (Owner) ----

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

  static Future<void> updateOrder(
    String id, {
    String? status,
    String? paymentStatus,
  }) async {
    final data = <String, dynamic>{};

    if (status != null) data['status'] = status;
    if (paymentStatus != null) data['payment_status'] = paymentStatus;

    if (data.isEmpty) return;

    await _c.from('orders').update(data).eq('id', id);
  }

  static Future<void> cancelOrder(String id) async {
    await _c.rpc('cancel_order', params: {
      'p_order_id': id,
    });
  }

  static Future<void> deleteOrder(String id) =>
      _c.from('orders').delete().eq('id', id);

  // ---- Customer Portal: Orders ----

  static Future<List<Map<String, dynamic>>> customerOrders() async {
    final rows = await _c
        .from('orders')
        .select('*, customers(name, phone, address), order_items(*)')
        .order('created_at', ascending: false);

    return rows
        .map<Map<String, dynamic>>(
          (row) => Map<String, dynamic>.from(row),
        )
        .toList();
  }

  // ---- Customer Portal: Checkout ----

  static Future<String> customerCheckout({
    required String paymentMethod,
    String? notes,
    required List<Map<String, dynamic>> items,
  }) async {
    final result = await _c.rpc(
      'customer_checkout',
      params: {
        'p_payment_method': paymentMethod,
        'p_notes': notes,
        'p_items': items,
      },
    );

    return result.toString();
  }

  // ---- Authentication ----

  static Future<void> signOut() => _c.auth.signOut();
}
