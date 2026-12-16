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

  // ---- Reports (Owner) ----

  /// All report numbers for one period, calculated by the database.
  /// [to] is exclusive. Cancelled orders are not counted in sales.
  static Future<Map<String, dynamic>> salesReport({
    required DateTime from,
    required DateTime to,
  }) async {
    final result = await _c.rpc(
      'sales_report',
      params: {
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
        'p_tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  // ---- Account ----

  /// Deletes the signed-in account (Google Play requirement).
  /// Owners: the whole business. Customers: their account; shops keep
  /// their own order records. Call signOutAfterDelete() afterwards.
  static Future<void> deleteMyAccount() => _c.rpc('delete_my_account');

  /// Clears the local session of an account that no longer exists.
  static Future<void> signOutAfterDelete() async {
    try {
      await _c.auth.signOut();
    } catch (_) {
      // The server already forgot the user; local sign-out still happens.
    }
  }

  /// Sign-up: is this email / phone already used by another account?
  /// Returns {'email_taken': bool, 'phone_taken': bool}.
  static Future<Map<String, bool>> signupCheck({
    required String email,
    required String phone,
  }) async {
    final result = await _c.rpc(
      'signup_check',
      params: {'p_email': email, 'p_phone': phone},
    );
    final row = (result as List).isEmpty
        ? const <String, dynamic>{}
        : Map<String, dynamic>.from(result.first as Map);
    return {
      'email_taken': row['email_taken'] == true,
      'phone_taken': row['phone_taken'] == true,
    };
  }

  /// Owner: merge two records of the same person. Orders move to
  /// [keepId]; [removeId] is deleted (checked on the server).
  static Future<void> mergeCustomers({
    required String keepId,
    required String removeId,
  }) =>
      _c.rpc(
        'merge_customers',
        params: {'p_keep_id': keepId, 'p_remove_id': removeId},
      );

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

  /// Removes an invitation from the list. A customer who already used
  /// it stays linked; a pending one can no longer be used.
  static Future<void> deleteCustomerPortalInvitation(String invitationId) =>
      _c.rpc(
        'delete_customer_portal_invitation',
        params: {'p_invitation_id': invitationId},
      );

  // ---- Business (Owner) ----

  /// The owner's business: name, join_code, portal_enabled.
  static Future<Map<String, dynamic>> myBusiness() async {
    final result = await _c.rpc('my_business');
    return Map<String, dynamic>.from((result as List).first as Map);
  }

  /// Sets (or clears with null) the shop logo. Returns the old path.
  static Future<String?> updateMyBusinessLogo(String? path) async {
    final result = await _c.rpc(
      'update_my_business_logo',
      params: {'p_logo_path': path},
    );
    return result as String?;
  }

  static Future<void> updateMyBusinessDelivery({
    required bool pickupEnabled,
    required bool deliveryEnabled,
    required double deliveryFee,
    String? pickupAddress,
  }) =>
      _c.rpc(
        'update_my_business_delivery',
        params: {
          'p_pickup_enabled': pickupEnabled,
          'p_delivery_enabled': deliveryEnabled,
          'p_delivery_fee': deliveryFee,
          'p_pickup_address': pickupAddress,
        },
      );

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

  /// Sets (or clears with null) the customer's profile picture.
  /// Returns the old path.
  static Future<String?> updateMyCustomerAvatar(String? path) async {
    final result = await _c.rpc(
      'update_my_customer_avatar',
      params: {'p_avatar_path': path},
    );
    return result as String?;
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
  /// Turns any error into a short message a normal person understands.
  static String errorMessage(Object error) {
    final text = error.toString();

    // No internet / server unreachable (web and mobile wording differ)
    const offlineSigns = [
      'SocketException',
      'ClientException',
      'Failed host lookup',
      'Failed to fetch',
      'XMLHttpRequest',
      'NetworkError',
      'Connection refused',
      'Connection closed',
      'Network is unreachable',
    ];
    if (offlineSigns.any(text.contains)) {
      return 'No internet connection. Check your connection and try again.';
    }
    if (text.contains('TimeoutException')) {
      return 'The server took too long to answer. Please try again.';
    }

    if (error is PostgrestException) return _friendlyDatabaseMessage(error);
    if (error is AuthException) {
      if (error.message.toLowerCase().contains('jwt')) {
        return 'Your session has expired. Please sign in again.';
      }
      return error.message;
    }
    if (error is StorageException) {
      // e.g. a file over the 2 MB limit rejected by Supabase Storage
      return error.statusCode == '413'
          ? 'Image is larger than 2 MB. Please choose a smaller image.'
          : error.message;
    }
    // Messages the app itself raises, e.g. Exception('Please sign in first.')
    if (text.startsWith('Exception: ')) return text.substring(11);
    return 'Something went wrong. Please try again.';
  }

  /// Our own database messages are already friendly; technical ones
  /// (constraints, security rules) are translated.
  static String _friendlyDatabaseMessage(PostgrestException error) {
    final message = error.message;
    final lower = message.toLowerCase();

    if (lower.contains('jwt')) {
      return 'Your session has expired. Please sign in again.';
    }
    if (lower.contains('row-level security') ||
        lower.contains('permission denied')) {
      return 'You are not allowed to do that.';
    }
    if (lower.contains('violates foreign key')) {
      return 'This is still used by other records, so it cannot be '
          'changed or deleted.';
    }
    if (lower.contains('duplicate key')) {
      return 'This already exists.';
    }
    if (lower.contains('violates check constraint') ||
        lower.contains('invalid input syntax')) {
      return 'Some details are not valid. Please check and try again.';
    }
    if (lower.contains('could not find the function') ||
        lower.contains('does not exist')) {
      return 'The app and the database are out of step. Please run the '
          'latest database update.';
    }
    return message;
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
    String? description,
    String? category,
    String? imagePath,
    int? lowStockLevel,
  }) async {
    final data = {
      'name': name,
      'price': price,
      'stock': stock,
      'description': description,
      'category': category,
      'image_path': imagePath,
      if (lowStockLevel != null) 'low_stock_level': lowStockLevel,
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

  /// Shops a customer can order from (listed shops + shops they joined).
  static Future<List<Map<String, dynamic>>> marketplaceShops() async {
    final result = await _c.rpc('marketplace_shops');
    return (result as List)
        .map<Map<String, dynamic>>((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Owner: show or hide the shop in the customer marketplace.
  static Future<void> updateMyBusinessMarketplace(bool listed) => _c.rpc(
        'update_my_business_marketplace',
        params: {'p_listed': listed},
      );

  // ---- Customer: saved cart (kept in the database) ----

  /// My saved cart: product id -> quantity.
  static Future<Map<String, int>> savedCart() async {
    final rows = await _c.from('customer_cart_items').select(
          'product_id, quantity',
        );
    return {
      for (final row in rows)
        row['product_id'].toString(): (row['quantity'] as num).toInt(),
    };
  }

  /// Saves the whole cart: adds/updates every item and removes the rest.
  static Future<void> saveCart(Map<String, int> cart) async {
    final userId = _c.auth.currentUser?.id;
    if (userId == null) return;

    final items = cart.entries.where((e) => e.value > 0).toList();

    if (items.isNotEmpty) {
      await _c.from('customer_cart_items').upsert(
            items
                .map((e) => {
                      'user_id': userId,
                      'product_id': e.key,
                      'quantity': e.value > 999 ? 999 : e.value,
                      'updated_at': DateTime.now().toUtc().toIso8601String(),
                    })
                .toList(),
            onConflict: 'user_id,product_id',
          );
    }

    var query = _c.from('customer_cart_items').delete().eq('user_id', userId);
    if (items.isNotEmpty) {
      query = query.not(
        'product_id',
        'in',
        '(${items.map((e) => e.key).join(',')})',
      );
    }
    await query;
  }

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

  /// [fulfillment] is 'pickup' or 'delivery'. The delivery fee and
  /// all prices are worked out by the server, never by the app.
  static Future<String> customerCheckout({
    required String paymentMethod,
    String? notes,
    required List<Map<String, dynamic>> items,
    String fulfillment = 'pickup',
    String? deliveryAddress,
    String? sellerId,
  }) async {
    final result = await _c.rpc(
      'customer_checkout',
      params: {
        'p_payment_method': paymentMethod,
        'p_notes': notes,
        'p_items': items,
        'p_fulfillment': fulfillment,
        'p_delivery_address': deliveryAddress,
        'p_seller_user_id': sellerId,
      },
    );

    return result.toString();
  }

  /// One checkout for a cart with many shops. The server makes one order
  /// per shop (all or nothing) and returns the new order ids.
  /// Each entry of [orders]: seller_user_id, fulfillment, items.
  static Future<List<String>> customerCheckoutAll({
    required String paymentMethod,
    String? notes,
    String? deliveryAddress,
    required List<Map<String, dynamic>> orders,
  }) async {
    final result = await _c.rpc(
      'customer_checkout_all',
      params: {
        'p_payment_method': paymentMethod,
        'p_notes': notes,
        'p_delivery_address': deliveryAddress,
        'p_orders': orders,
      },
    );

    return (result as List).map((id) => id.toString()).toList();
  }

  // ---- Notifications (owner and customer) ----

  /// Live list of MY newest notifications. Updates instantly when the
  /// database creates a new one (Supabase Realtime + RLS).
  static Stream<List<Map<String, dynamic>>> notificationsStream() {
    final userId = _c.auth.currentUser?.id;
    if (userId == null) return const Stream.empty();

    return _c
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50);
  }

  /// Marks the given notifications (or all when [ids] is null) as read.
  static Future<void> markNotificationsRead([List<String>? ids]) =>
      _c.rpc('mark_notifications_read', params: {'p_ids': ids});

  // ---- Authentication ----

  static Future<void> signOut() => _c.auth.signOut();
}
