import 'package:flutter/material.dart';
import '../models.dart';
import '../services/db.dart';
import '../utils.dart';
import 'order_detail_screen.dart';
import 'order_form_screen.dart';

class OrdersScreen extends StatefulWidget {
  final String? customerId;
  final String? title;
  const OrdersScreen({super.key, this.customerId, this.title});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late Future<List<Order>> _f;
  String? _status;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _f = Db.orders(customerId: widget.customerId);
  }

  void _reload() =>
      setState(() => _f = Db.orders(customerId: widget.customerId));

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? 'Orders')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(const OrderFormScreen()),
        icon: const Icon(Icons.add),
        label: const Text('New order'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search customer or invoice no.',
                  border: OutlineInputBorder()),
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _chip('All', null),
                ...orderStatuses.map((s) => _chip(cap(s), s)),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Order>>(
              future: _f,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                final list = snap.data!
                    .where((o) => _status == null || o.status == _status)
                    .where((o) =>
                        o.customerName.toLowerCase().contains(_q) ||
                        o.invoiceNo.toLowerCase().contains(_q))
                    .toList();
                if (list.isEmpty) {
                  return const Center(child: Text('No orders found.'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 90),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final o = list[i];
                    return Card(
                      margin:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                        onTap: () => _open(OrderDetailScreen(order: o)),
                        title: Text('${o.invoiceNo}  -  ${o.customerName}'),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              pill(o.status),
                              pill(o.paymentStatus),
                              Text(dateFmt.format(o.createdAt),
                                  style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                        trailing: Text(money.format(o.total),
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String? value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _status == value,
          onSelected: (_) => setState(() => _status = value),
        ),
      );
}
