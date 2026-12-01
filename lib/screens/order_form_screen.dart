import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../services/db.dart';
import '../utils.dart';

class _Line {
  final Product p;
  int qty;
  _Line(this.p, this.qty);
}

class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key});
  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  List<Customer> _customers = [];
  List<Product> _products = [];
  bool _loading = true, _saving = false;
  String? _customerId;
  String _method = paymentMethods.first;
  String _pay = paymentStatuses.first;
  final _notes = TextEditingController();
  final _lines = <_Line>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await Db.customers();
      final p = await Db.products();
      if (!mounted) return;
      setState(() {
        _customers = c;
        _products = p;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      toast(context, 'Failed to load: $e');
    }
  }

  double get _total =>
      _lines.fold<double>(0, (s, l) => s + l.p.price * l.qty);

  Future<void> _pickProduct() async {
    final available = _products.where((p) => p.stock > 0).toList();
    final p = await showModalBottomSheet<Product>(
      context: context,
      builder: (_) => available.isEmpty
          ? const SizedBox(
              height: 120, child: Center(child: Text('No products in stock.')))
          : ListView(
              children: available
                  .map((p) => ListTile(
                        title: Text(p.name),
                        subtitle: Text(
                            '${money.format(p.price)}  |  Stock: ${p.stock}'),
                        onTap: () => Navigator.pop(context, p),
                      ))
                  .toList(),
            ),
    );
    if (p == null) return;
    setState(() {
      final existing = _lines.where((l) => l.p.id == p.id);
      if (existing.isEmpty) {
        _lines.add(_Line(p, 1));
      } else if (existing.first.qty < p.stock) {
        existing.first.qty++;
      }
    });
  }

  Future<void> _save() async {
    if (_customerId == null) return toast(context, 'Select a customer.');
    if (_lines.isEmpty) return toast(context, 'Add at least one product.');
    setState(() => _saving = true);
    try {
      await Db.createOrder(
        customerId: _customerId!,
        method: _method,
        payment: _pay,
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        items: _lines
            .map((l) => {'product_id': l.p.id, 'quantity': l.qty})
            .toList(),
      );
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        toast(context, 'Could not save order: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_customers.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Add a customer first (Customers tab).'),
                    ),
                  ),
                DropdownButtonFormField<String>(
                  value: _customerId,
                  decoration: const InputDecoration(
                      labelText: 'Customer', border: OutlineInputBorder()),
                  items: _customers
                      .map((c) => DropdownMenuItem(
                          value: c.id, child: Text('${c.name} (${c.channel})')))
                      .toList(),
                  onChanged: (v) => setState(() => _customerId = v),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text('Items',
                        style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _pickProduct,
                      icon: const Icon(Icons.add),
                      label: const Text('Add product'),
                    ),
                  ],
                ),
                if (_lines.isEmpty) const Text('No items yet.'),
                ..._lines.map((l) => Card(
                      child: ListTile(
                        title: Text(l.p.name),
                        subtitle: Text(
                            '${money.format(l.p.price)}  |  Stock: ${l.p.stock}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => setState(() {
                                l.qty--;
                                if (l.qty <= 0) _lines.remove(l);
                              }),
                            ),
                            Text('${l.qty}',
                                style: const TextStyle(fontSize: 16)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: l.qty < l.p.stock
                                  ? () => setState(() => l.qty++)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    )),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('Total: ${money.format(_total)}',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _method,
                  decoration: const InputDecoration(
                      labelText: 'Payment method',
                      border: OutlineInputBorder()),
                  items: paymentMethods
                      .map((m) =>
                          DropdownMenuItem(value: m, child: Text(cap(m))))
                      .toList(),
                  onChanged: (v) => setState(() => _method = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _pay,
                  decoration: const InputDecoration(
                      labelText: 'Payment status',
                      border: OutlineInputBorder()),
                  items: paymentStatuses
                      .map((m) =>
                          DropdownMenuItem(value: m, child: Text(cap(m))))
                      .toList(),
                  onChanged: (v) => setState(() => _pay = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Save order'),
                ),
              ],
            ),
    );
  }
}
