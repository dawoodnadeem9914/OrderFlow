import 'package:flutter/material.dart';
import '../models.dart';
import '../services/db.dart';
import '../services/invoice.dart';
import '../utils.dart';

class OrderDetailScreen extends StatefulWidget {
  final Order order;
  const OrderDetailScreen({super.key, required this.order});
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late String _status = widget.order.status;
  late String _pay = widget.order.paymentStatus;

  Future<void> _update({String? status, String? pay}) async {
    try {
      await Db.updateOrder(widget.order.id, status: status, paymentStatus: pay);
      setState(() {
        if (status != null) _status = status;
        if (pay != null) _pay = pay;
      });
    } catch (e) {
      if (mounted) toast(context, 'Update failed: $e');
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete this order?'),
        content: const Text('Stock for its items will be restored.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Db.deleteOrder(widget.order.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, 'Delete failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(
        title: Text(o.invoiceNo),
        actions: [
          IconButton(
            tooltip: 'Share invoice (PDF)',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: () => shareInvoice(o),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(o.customerName,
              style: Theme.of(context).textTheme.titleLarge),
          if ((o.customerPhone ?? '').isNotEmpty) Text(o.customerPhone!),
          if ((o.customerAddress ?? '').isNotEmpty) Text(o.customerAddress!),
          Text(dateFmt.format(o.createdAt),
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _status,
            decoration: const InputDecoration(
                labelText: 'Order status', border: OutlineInputBorder()),
            items: orderStatuses
                .map((s) => DropdownMenuItem(value: s, child: Text(cap(s))))
                .toList(),
            onChanged: (v) => _update(status: v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _pay,
            decoration: InputDecoration(
                labelText: 'Payment status (${cap(o.paymentMethod)})',
                border: const OutlineInputBorder()),
            items: paymentStatuses
                .map((s) => DropdownMenuItem(value: s, child: Text(cap(s))))
                .toList(),
            onChanged: (v) => _update(pay: v),
          ),
          const SizedBox(height: 20),
          Text('Items', style: Theme.of(context).textTheme.titleMedium),
          const Divider(),
          ...o.items.map((i) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(i.productName),
                subtitle: Text('${i.quantity} x ${money.format(i.unitPrice)}'),
                trailing: Text(money.format(i.subtotal)),
              )),
          const Divider(),
          Align(
            alignment: Alignment.centerRight,
            child: Text('Total: ${money.format(o.total)}',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          if ((o.notes ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Notes: ${o.notes}'),
          ],
        ],
      ),
    );
  }
}
