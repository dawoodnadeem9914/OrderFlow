import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/invoice.dart';
import '../utils.dart';
import 'order_form_screen.dart';

const Color _navy = Color(0xFF172B4D);
const Color _teal = Color(0xFF0F9D8A);
const Color _background = Color(0xFFF4F6FA);
const Color _muted = Color(0xFF8993A4);

class OrderDetailScreen extends StatefulWidget {
  final Order order;

  const OrderDetailScreen({
    super.key,
    required this.order,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late Order _order;
  late String _status;
  late String _paymentStatus;

  bool _updating = false;
  bool _sharing = false;
  bool _deleting = false;
  bool _cancelling = false;
  bool _refreshing = false;

  bool get _isBusy =>
      _updating || _sharing || _deleting || _cancelling || _refreshing;

  bool get _isCancelled => _status.toLowerCase() == 'cancelled';

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _status = _order.status;
    _paymentStatus = _order.paymentStatus;
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return const Color(0xFF159B77);
      case 'processing':
        return const Color(0xFF5575D9);
      case 'ready':
        return const Color(0xFF0F9D8A);
      case 'shipped':
        return const Color(0xFF8A5CD6);
      case 'pending':
        return const Color(0xFFE39A35);
      case 'cancelled':
        return const Color(0xFFD75E70);
      default:
        return const Color(0xFF7C8798);
    }
  }

  Color _paymentColor(String status) {
    switch (status.toLowerCase()) {
      case 'paid':
        return const Color(0xFF159B77);
      case 'partial':
      case 'partially paid':
        return const Color(0xFFE39A35);
      default:
        return const Color(0xFFD75E70);
    }
  }

  Future<Order> _fetchLatestOrder() async {
    final orders = await Db.orders();
    return orders.firstWhere((order) => order.id == _order.id);
  }

  void _applyOrder(Order order) {
    if (!mounted) return;

    setState(() {
      _order = order;
      _status = order.status;
      _paymentStatus = order.paymentStatus;
    });
  }

  Future<void> _update({
    String? status,
    String? pay,
  }) async {
    if (_isBusy) return;

    setState(() => _updating = true);

    try {
      await Db.updateOrder(
        _order.id,
        status: status,
        paymentStatus: pay,
      );

      if (!mounted) return;

      // Reflect the successful update immediately in the visible UI.
      setState(() {
        if (status != null) _status = status;
        if (pay != null) _paymentStatus = pay;
      });

      // Reload the complete order so its data stays in sync with Supabase.
      try {
        final refreshed = await _fetchLatestOrder();
        _applyOrder(refreshed);
        if (mounted) {
          toast(context, 'Order updated successfully.');
        }
      } catch (_) {
        if (mounted) {
          toast(
            context,
            'Status updated, but order details could not refresh. '
            'The invoice will refresh before sharing.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        toast(context, 'Update failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _updating = false);
      }
    }
  }

  Future<void> _editOrder() async {
    if (_isBusy) return;

    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OrderFormScreen(order: _order),
      ),
    );

    if (saved != true || !mounted) return;

    setState(() => _refreshing = true);

    try {
      final refreshed = await _fetchLatestOrder();
      _applyOrder(refreshed);

      if (mounted) {
        toast(context, 'Order details refreshed.');
      }
    } catch (e) {
      if (mounted) {
        toast(context, 'Order was saved, but refresh failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _shareInvoice() async {
    if (_isBusy) return;

    setState(() => _sharing = true);

    try {
      // Always fetch the latest database record before creating the PDF.
      // This prevents the invoice from using an outdated status or payment status.
      final latestOrder = await _fetchLatestOrder();

      if (!mounted) return;

      _applyOrder(latestOrder);
      await shareInvoice(latestOrder);
    } catch (e) {
      if (mounted) {
        toast(context, 'Unable to share the latest invoice: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  Future<void> _cancelOrder() async {
    if (_isBusy || _isCancelled) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.cancel_outlined,
                color: Color(0xFFD75E70),
              ),
              SizedBox(width: 10),
              Text('Cancel this order?'),
            ],
          ),
          content: const Text(
            'This order will remain in your order and invoice history. '
            'Its item quantities will be returned to stock. '
            'You cannot undo this action.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep order'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD75E70),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Cancel order'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);

    try {
      await Db.cancelOrder(_order.id);

      if (!mounted) return;

      // The RPC has completed successfully. Reflect cancellation immediately.
      setState(() => _status = 'cancelled');

      // Refresh the full order record without risking a second cancellation.
      try {
        final refreshed = await _fetchLatestOrder();
        _applyOrder(refreshed);
      } catch (_) {
        // The cancellation itself already succeeded in Supabase.
      }

      if (mounted) {
        toast(context, 'Order cancelled and stock restored successfully.');
      }
    } catch (e) {
      if (mounted) {
        toast(context, 'Unable to cancel order: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _cancelling = false);
      }
    }
  }

  Future<void> _delete() async {
    if (_isBusy || _isCancelled) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFD75E70),
              ),
              SizedBox(width: 10),
              Text('Delete order?'),
            ],
          ),
          content: const Text(
            'Are you sure you want to delete this order? '
            'Stock for its items will be restored.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep order'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD75E70),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete order'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);

    try {
      await Db.deleteOrder(_order.id);

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        toast(context, 'Delete failed: $e');
        setState(() => _deleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Order details',
          style: TextStyle(
            color: _navy,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            tooltip: 'Edit order',
            onPressed: (_isBusy || _isCancelled) ? null : _editOrder,
            icon: const Icon(
              Icons.edit_outlined,
              color: _navy,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            tooltip: 'Share PDF invoice',
            onPressed: _isBusy ? null : _shareInvoice,
            icon: _sharing
                ? const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _teal,
                    ),
                  )
                : const Icon(
                    Icons.picture_as_pdf_outlined,
                    color: _navy,
                  ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            tooltip: 'Delete order',
            onPressed: (_isBusy || _isCancelled) ? null : _delete,
            icon: _deleting
                ? const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFD75E70),
                  ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 950;

          final content = ListView(
            padding: EdgeInsets.fromLTRB(
              wide ? 32 : 17,
              8,
              wide ? 32 : 17,
              35,
            ),
            children: [
              _buildOrderHeader(order),
              const SizedBox(height: 18),
              _buildStatusSection(),
              const SizedBox(height: 18),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        children: [
                          _buildItemsSection(order),
                          const SizedBox(height: 18),
                          _buildNotesSection(order),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          _buildCustomerSection(order),
                          const SizedBox(height: 18),
                          _buildPaymentSection(order),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                _buildCustomerSection(order),
                const SizedBox(height: 18),
                _buildItemsSection(order),
                const SizedBox(height: 18),
                _buildPaymentSection(order),
                const SizedBox(height: 18),
                _buildNotesSection(order),
              ],
              const SizedBox(height: 25),
              Center(
                child: Text(
                  'OrderFlow · Order Management',
                  style: TextStyle(
                    color: _muted.withValues(alpha: 0.8),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );

          return wide
              ? Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1450),
                    child: content,
                  ),
                )
              : content;
        },
      ),
    );
  }

  // --------------------------------------------------
  // ORDER HEADER
  // --------------------------------------------------

  Widget _buildOrderHeader(Order order) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF172B4D),
            Color(0xFF254B70),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(19),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'ORDER INFORMATION',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.7,
                  ),
                ),
              ),
              _DarkBadge(
                label: cap(_status),
                color: _statusColor(_status),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const Text(
            'Invoice number',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 5),
          SelectableText(
            order.invoiceNo,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 17),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_rounded,
                color: Colors.white70,
                size: 14,
              ),
              const SizedBox(width: 8),
              Text(
                dateFmt.format(order.createdAt),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(color: Colors.white24),
          const SizedBox(height: 12),
          const Text(
            'ORDER TOTAL',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              money.format(order.total),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // STATUS MANAGEMENT
  // --------------------------------------------------

  Widget _buildStatusSection() {
    final availableOrderStatuses = _isCancelled
        ? <String>[_status]
        : orderStatuses
            .where((status) => status.toLowerCase() != 'cancelled')
            .toList();

    return _Panel(
      title: 'Order management',
      subtitle: _isCancelled
          ? 'This order has been cancelled'
          : 'Update the order and payment status',
      icon: Icons.tune_rounded,
      child: Column(
        children: [
          _buildDropdown(
            label: 'Order status',
            value: _status,
            values: availableOrderStatuses,
            color: _statusColor(_status),
            onChanged: (value) {
              if (value != null && value != _status) {
                _update(status: value);
              }
            },
          ),
          const SizedBox(height: 15),
          _buildDropdown(
            label: 'Payment status',
            value: _paymentStatus,
            values: paymentStatuses,
            color: _paymentColor(_paymentStatus),
            onChanged: (value) {
              if (value != null && value != _paymentStatus) {
                _update(pay: value);
              }
            },
          ),
          if (_isCancelled) ...[
            const SizedBox(height: 15),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0F2),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: const Color(0xFFF5D1D7)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFFD75E70),
                    size: 18,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'This order is cancelled. Its stock has been restored, '
                      'and it is kept here for record and invoice history.',
                      style: TextStyle(
                        color: Color(0xFF9E4352),
                        fontSize: 11,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isBusy ? null : _cancelOrder,
                icon: _cancelling
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFD75E70),
                        ),
                      )
                    : const Icon(Icons.cancel_outlined),
                label: Text(
                  _cancelling ? 'Cancelling order...' : 'Cancel order',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD75E70),
                  side: const BorderSide(color: Color(0xFFE6AAB3)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ),
          ],
          if (_updating) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(
              color: _teal,
              backgroundColor: Color(0xFFE6F6F2),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDropdown({
    required String label,
    required String value,
    required List<String> values,
    required Color color,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _navy,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: values.contains(value) ? value : null,
          isExpanded: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: _background,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(
                color: Color(0xFFEBEEF3),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(
                color: _teal,
                width: 1.4,
              ),
            ),
          ),
          items: values.map((item) {
            return DropdownMenuItem(
              value: item,
              child: Text(
                cap(item),
                style: TextStyle(
                  color: item == value ? color : _navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }).toList(),
          onChanged: (_isBusy || _isCancelled) ? null : onChanged,
        ),
      ],
    );
  }

  // --------------------------------------------------
  // CUSTOMER INFORMATION
  // --------------------------------------------------

  Widget _buildCustomerSection(Order order) {
    return _Panel(
      title: 'Customer information',
      subtitle: 'Customer details for this order',
      icon: Icons.person_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: Color(0xFFE6F6F2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_rounded,
                  color: _teal,
                  size: 23,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  order.customerName,
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if ((order.customerPhone ?? '').isNotEmpty) ...[
            const SizedBox(height: 19),
            _InfoRow(
              icon: Icons.phone_outlined,
              label: 'Phone number',
              value: order.customerPhone!,
            ),
          ],
          if ((order.customerAddress ?? '').isNotEmpty) ...[
            const SizedBox(height: 15),
            _InfoRow(
              icon: Icons.location_on_outlined,
              label: 'Address',
              value: order.customerAddress!,
            ),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------
  // ITEMS SECTION
  // --------------------------------------------------

  Widget _buildItemsSection(Order order) {
    return _Panel(
      title: 'Order items',
      subtitle: '${order.items.length} different products in this order',
      icon: Icons.shopping_bag_outlined,
      child: Column(
        children: [
          if (order.items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No items found.',
                style: TextStyle(color: _muted),
              ),
            )
          else ...[
            const _ItemTableHeader(),
            const SizedBox(height: 5),
            ...order.items.map(
              (item) => _ItemRow(
                name: item.productName,
                quantity: item.quantity,
                unitPrice: money.format(item.unitPrice),
                subtotal: money.format(item.subtotal),
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(color: Color(0xFFEBEEF3)),
          const SizedBox(height: 12),
          _TotalRow(
            label: 'Total items',
            value:
                '${order.items.fold<int>(0, (sum, item) => sum + item.quantity)}',
          ),
          if (order.deliveryFee > 0) ...[
            const SizedBox(height: 13),
            _TotalRow(
              label: 'Items subtotal',
              value: money.format(order.total - order.deliveryFee),
            ),
            const SizedBox(height: 13),
            _TotalRow(
              label: 'Delivery fee',
              value: money.format(order.deliveryFee),
            ),
          ],
          const SizedBox(height: 13),
          _TotalRow(
            label: 'Grand total',
            value: money.format(order.total),
            large: true,
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // PAYMENT SECTION
  // --------------------------------------------------

  Widget _buildPaymentSection(Order order) {
    return _Panel(
      title: 'Payment information',
      subtitle: 'Payment details for this transaction',
      icon: Icons.account_balance_wallet_outlined,
      child: Column(
        children: [
          _InfoRow(
            icon: Icons.payment_rounded,
            label: 'Payment method',
            value: cap(order.paymentMethod),
          ),
          const SizedBox(height: 17),
          _InfoRow(
            icon: Icons.verified_outlined,
            label: 'Payment status',
            value: cap(_paymentStatus),
            valueColor: _paymentColor(_paymentStatus),
          ),
          const SizedBox(height: 17),
          _InfoRow(
            icon: Icons.receipt_long_outlined,
            label: 'Invoice number',
            value: order.invoiceNo,
          ),
          if (order.fulfillment != null) ...[
            const SizedBox(height: 17),
            _InfoRow(
              icon: order.isDelivery
                  ? Icons.local_shipping_outlined
                  : Icons.storefront_outlined,
              label: 'Pickup or delivery',
              value: order.isDelivery
                  ? 'Delivery (${money.format(order.deliveryFee)})'
                  : 'Customer will pick up',
            ),
          ],
          if (order.isDelivery && (order.deliveryAddress ?? '').isNotEmpty) ...[
            const SizedBox(height: 17),
            _InfoRow(
              icon: Icons.location_on_outlined,
              label: 'Delivery address',
              value: order.deliveryAddress!,
            ),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------
  // NOTES SECTION
  // --------------------------------------------------

  Widget _buildNotesSection(Order order) {
    final notes = order.notes?.trim() ?? '';

    return _Panel(
      title: 'Order notes',
      subtitle: 'Additional information',
      icon: Icons.notes_rounded,
      child: notes.isEmpty
          ? const Text(
              'No additional notes were added to this order.',
              style: TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            )
          : Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _background,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                notes,
                style: const TextStyle(
                  color: _navy,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
    );
  }
}

// --------------------------------------------------
// REUSABLE PANEL
// --------------------------------------------------

class _Panel extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  const _Panel({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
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
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F6F2),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  color: _teal,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

// --------------------------------------------------
// ITEM TABLE HEADER
// --------------------------------------------------

class _ItemTableHeader extends StatelessWidget {
  const _ItemTableHeader();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              const Expanded(
                flex: 4,
                child: Text(
                  'PRODUCT',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (compact)
                const Expanded(
                  flex: 5,
                  child: Text(
                    'QTY / PRICE',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else ...[
                const Expanded(
                  flex: 2,
                  child: Text(
                    'QTY',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Expanded(
                  flex: 3,
                  child: Text(
                    'UNIT PRICE',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// --------------------------------------------------
// ITEM ROW
// --------------------------------------------------

class _ItemRow extends StatelessWidget {
  final String name;
  final int quantity;
  final String unitPrice;
  final String subtotal;

  const _ItemRow({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;

        return Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Color(0xFFEEF0F4)),
            ),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 4,
                          child: Text(
                            name,
                            style: const TextStyle(
                              color: _navy,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: Text(
                            'Qty: $quantity',
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Unit: $unitPrice',
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 10,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            subtotal,
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              color: _navy,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: _navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '$quantity',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            unitPrice,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 10,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtotal,
                            style: const TextStyle(
                              color: _navy,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

// --------------------------------------------------
// INFORMATION ROW
// --------------------------------------------------

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: _muted,
          size: 17,
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                value,
                style: TextStyle(
                  color: valueColor ?? _navy,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// --------------------------------------------------
// TOTAL ROW
// --------------------------------------------------

class _TotalRow extends StatelessWidget {
  final String label;
  final String value;
  final bool large;

  const _TotalRow({
    required this.label,
    required this.value,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: large ? _navy : _muted,
              fontSize: large ? 14 : 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: large ? _teal : _navy,
            fontSize: large ? 19 : 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

// --------------------------------------------------
// DARK STATUS BADGE
// --------------------------------------------------

class _DarkBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _DarkBadge({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: color.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color == const Color(0xFFE39A35)
              ? const Color(0xFFFFD18A)
              : color == const Color(0xFFD75E70)
                  ? const Color(0xFFFFA6B3)
                  : const Color(0xFF8BE2C6),
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
