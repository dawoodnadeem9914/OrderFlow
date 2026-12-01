import 'package:flutter/material.dart';
import '../models.dart';
import '../services/db.dart';
import '../utils.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<(List<Order>, List<Product>)> _f;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<(List<Order>, List<Product>)> _load() async {
    final o = await Db.orders();
    final p = await Db.products();
    return (o, p);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _f = _load()),
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: Db.signOut,
          ),
        ],
      ),
      body: FutureBuilder<(List<Order>, List<Product>)>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final (orders, products) = snap.data!;
          final now = DateTime.now();
          final monthSales = orders
              .where((o) =>
                  o.createdAt.year == now.year && o.createdAt.month == now.month)
              .fold<double>(0, (s, o) => s + o.total);
          final totalSales = orders.fold<double>(0, (s, o) => s + o.total);
          final toFulfil = orders
              .where((o) => o.status == 'pending' || o.status == 'processing')
              .length;
          final unpaid = orders.where((o) => o.paymentStatus != 'paid');
          final outstanding = unpaid.fold<double>(0, (s, o) => s + o.total);

          final qty = <String, int>{};
          for (final o in orders) {
            for (final i in o.items) {
              qty[i.productName] = (qty[i.productName] ?? 0) + i.quantity;
            }
          }
          final top = qty.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          final low = products.where((p) => p.stock <= 5).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(children: [
                _Stat('This month', money.format(monthSales), Icons.trending_up),
                _Stat('All-time sales', money.format(totalSales), Icons.payments),
              ]),
              Row(children: [
                _Stat('To fulfil', '$toFulfil orders', Icons.local_shipping),
                _Stat('Unpaid', money.format(outstanding), Icons.money_off,
                    sub: '${unpaid.length} orders'),
              ]),
              const SizedBox(height: 16),
              Text('Top products',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (top.isEmpty) const Text('No sales yet.'),
              ...top.take(5).map((e) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.star_outline),
                    title: Text(e.key),
                    trailing: Text('${e.value} sold'),
                  )),
              const SizedBox(height: 16),
              Text('Low stock (5 or fewer)',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (low.isEmpty) const Text('All products well stocked.'),
              ...low.map((p) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.warning_amber, color: Colors.red),
                    title: Text(p.name),
                    trailing: Text('${p.stock} left'),
                  )),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final String? sub;
  final IconData icon;
  const _Stat(this.label, this.value, this.icon, {this.sub});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(value,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              Text(label, style: const TextStyle(fontSize: 12)),
              if (sub != null) Text(sub!, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}
