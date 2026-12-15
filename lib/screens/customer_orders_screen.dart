import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/invoice.dart';
import '../utils.dart';

/// Customer Portal: the signed-in customer's own order history.
/// Supabase RLS makes sure only this customer's orders are returned.
class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  List<Order> _orders = [];
  bool _loading = true;
  String? _error;

  /// Shop names by owner id, to show which shop each order is from.
  Map<String, String> _shopNames = {};

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    try {
      final rows = await Db.customerOrders();
      final orders = rows.map(Order.fromMap).toList();

      // Shop names are a nice extra: orders still show if this fails.
      final shopNames = <String, String>{};
      try {
        for (final shop in await Db.marketplaceShops()) {
          shopNames[shop['owner_user_id'].toString()] =
              (shop['name'] ?? '').toString();
        }
      } catch (_) {}

      if (!mounted) return;

      setState(() {
        _orders = orders;
        _shopNames = shopNames;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = Db.errorMessage(e);
      });
    }
  }

  Future<void> _retry() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    await _loadOrders();
  }

  void _openOrder(Order order) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerOrderDetailScreen(order: order),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Orders'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _retry,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 56),
              const SizedBox(height: 14),
              const Text(
                'Could not load your orders',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: _orders.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 150),
                Icon(Icons.receipt_long_outlined, size: 60),
                SizedBox(height: 16),
                Center(
                  child: Text(
                    'No orders yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(height: 6),
                Center(
                  child: Text('Your orders will appear here.'),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSummary(),
                const SizedBox(height: 18),
                Text(
                  '${_orders.length} '
                  '${_orders.length == 1 ? 'order' : 'orders'}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                ..._orders.map(_buildOrderCard),
              ],
            ),
    );
  }

  Widget _buildSummary() {
    final active = _orders.where((o) =>
        o.status == 'pending' ||
        o.status == 'processing' ||
        o.status == 'ready' ||
        o.status == 'shipped');

    final toPay = _orders
        .where((o) => o.status != 'cancelled' && o.paymentStatus != 'paid')
        .fold<double>(0, (sum, o) => sum + o.total);

    return Row(
      children: [
        Expanded(
          child: _summaryTile(
            icon: Icons.local_shipping_outlined,
            label: 'Active orders',
            value: '${active.length}',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _summaryTile(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Amount to pay',
            value: money.format(toPay),
          ),
        ),
      ],
    );
  }

  Widget _summaryTile({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.secondary),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final itemCount = order.items.fold<int>(0, (sum, i) => sum + i.quantity);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openOrder(order),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.invoiceNo,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    money.format(order.total),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (_shopNames[order.sellerId] != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.storefront_outlined,
                      size: 15,
                      color: Color(0xFF0F8B83),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _shopNames[order.sellerId]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF0F8B83),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '${dateFmt.format(order.createdAt)}  •  '
                '$itemCount ${itemCount == 1 ? 'item' : 'items'}'
                '${order.fulfillment == null ? '' : order.isDelivery ? '  •  Delivery' : '  •  Pickup'}',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  orderStatusPill(order.status),
                  const SizedBox(width: 8),
                  pill(order.paymentStatus),
                  const Spacer(),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One order's details, read-only, with invoice download.
class CustomerOrderDetailScreen extends StatefulWidget {
  final Order order;

  const CustomerOrderDetailScreen({super.key, required this.order});

  @override
  State<CustomerOrderDetailScreen> createState() =>
      _CustomerOrderDetailScreenState();
}

class _CustomerOrderDetailScreenState extends State<CustomerOrderDetailScreen> {
  bool _sharing = false;

  Future<void> _shareInvoice() async {
    setState(() => _sharing = true);

    try {
      await shareInvoice(widget.order);
    } catch (e) {
      if (mounted) toast(context, 'Could not create invoice: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final isCancelled = order.status == 'cancelled';

    return Scaffold(
      appBar: AppBar(title: Text(order.invoiceNo)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ---- Status ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateFmt.format(order.createdAt),
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    money.format(order.total),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _infoRow('Order status', orderStatusPill(order.status)),
                  const SizedBox(height: 10),
                  _infoRow('Payment status', pill(order.paymentStatus)),
                  const SizedBox(height: 10),
                  _infoRow(
                    'Payment method',
                    Text(
                      cap(order.paymentMethod),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (isCancelled) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'This order was cancelled by the business.',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ---- Progress tracker ----
          if (!isCancelled) ...[
            _OrderTracker(order: order),
            const SizedBox(height: 12),
          ],

          // ---- Pickup / delivery ----
          if (order.fulfillment != null) ...[
            Card(
              child: ListTile(
                leading: Icon(
                  order.isDelivery
                      ? Icons.local_shipping_outlined
                      : Icons.storefront_outlined,
                ),
                title: Text(order.isDelivery ? 'Delivery' : 'Pickup'),
                subtitle: Text(
                  order.isDelivery
                      ? (order.deliveryAddress ?? 'Delivery address not set')
                      : 'Collect your order at the shop',
                ),
                trailing: order.isDelivery
                    ? Text(
                        order.deliveryFee == 0
                            ? 'FREE'
                            : money.format(order.deliveryFee),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // ---- Items ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Items',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...order.items.map(
                    (item) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.productName),
                      subtitle: Text(
                        '${item.quantity} × ${money.format(item.unitPrice)}',
                      ),
                      trailing: Text(
                        money.format(item.subtotal),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const Divider(),
                  if (order.deliveryFee > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Expanded(child: Text('Delivery fee')),
                          Text(money.format(order.deliveryFee)),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Total',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        money.format(order.total),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ---- Notes ----
          if ((order.notes ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Notes',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(order.notes!),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 20),

          // ---- Invoice ----
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _sharing ? null : _shareInvoice,
              icon: _sharing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(_sharing ? 'Preparing...' : 'Download invoice (PDF)'),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _infoRow(String label, Widget value) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: Colors.grey)),
        ),
        value,
      ],
    );
  }
}

/// Like pill() from utils.dart, but shows "cancelled" in red.
/// (utils.dart has no colour for cancelled, so it would show green.)
Widget orderStatusPill(String status) {
  if (status != 'cancelled') return pill(status);

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.red.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(20),
    ),
    child: const Text(
      'Cancelled',
      style: TextStyle(
        color: Colors.red,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Step-by-step progress of an order:
/// Placed -> Preparing -> Ready -> (On the way) -> Completed.
/// "On the way" is only shown for delivery orders.
class _OrderTracker extends StatelessWidget {
  final Order order;

  const _OrderTracker({required this.order});

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF0F8B83);

    final steps = <(String status, String label, IconData icon)>[
      ('pending', 'Order placed', Icons.receipt_long_outlined),
      ('processing', 'Being prepared', Icons.inventory_outlined),
      (
        'ready',
        order.isDelivery ? 'Ready for delivery' : 'Ready for pickup',
        Icons.inventory_2_outlined,
      ),
      if (order.isDelivery || order.status == 'shipped')
        ('shipped', 'On the way', Icons.local_shipping_outlined),
      ('completed', 'Completed', Icons.check_circle_outline),
    ];

    var current = steps.indexWhere((s) => s.$1 == order.status);
    if (current < 0) current = 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Order progress',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < steps.length; i++)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: i <= current ? teal : const Color(0xFFEFF2F6),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          i < current ? Icons.check_rounded : steps[i].$3,
                          size: 18,
                          color: i <= current ? Colors.white : Colors.grey,
                        ),
                      ),
                      if (i < steps.length - 1)
                        Container(
                          width: 3,
                          height: 26,
                          color: i < current ? teal : const Color(0xFFE4EAF1),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      steps[i].$2,
                      style: TextStyle(
                        fontWeight:
                            i == current ? FontWeight.w800 : FontWeight.w500,
                        color: i <= current ? null : Colors.grey,
                      ),
                    ),
                  ),
                  if (i == current) ...[
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F6F2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'Now',
                          style: TextStyle(
                            color: teal,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}
