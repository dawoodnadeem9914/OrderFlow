import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../utils.dart';

const _reportNavy = Color(0xFF172B4D);
const _reportTeal = Color(0xFF0F9D8A);
const _reportBackground = Color(0xFFF4F6FA);
const _reportMuted = Color(0xFF8993A4);

enum _ReportPeriod { sevenDays, thirtyDays, twelveMonths, allTime }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late Future<(List<Order>, List<Product>)> _future;
  _ReportPeriod _period = _ReportPeriod.thirtyDays;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<(List<Order>, List<Product>)> _load() async {
    final orders = await Db.orders();
    final products = await Db.products();
    return (orders, products);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  DateTime _startDate(DateTime now) {
    switch (_period) {
      case _ReportPeriod.sevenDays:
        return DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 6));
      case _ReportPeriod.thirtyDays:
        return DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 29));
      case _ReportPeriod.twelveMonths:
        return DateTime(now.year, now.month - 11, 1);
      case _ReportPeriod.allTime:
        return DateTime(2000);
    }
  }

  String get _periodLabel => switch (_period) {
        _ReportPeriod.sevenDays => 'Last 7 days',
        _ReportPeriod.thirtyDays => 'Last 30 days',
        _ReportPeriod.twelveMonths => 'Last 12 months',
        _ReportPeriod.allTime => 'All time',
      };

  @override
  Widget build(BuildContext context) {
    final pageMedia = MediaQuery.of(context);
    final androidTextScaler =
        Theme.of(context).platform == TargetPlatform.android
            ? const TextScaler.linear(1.12)
            : pageMedia.textScaler;
    return Scaffold(
      backgroundColor: _reportBackground,
      appBar: AppBar(
        backgroundColor: _reportBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Reports & Analytics',
          style: TextStyle(
            color: _reportNavy,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded, color: _reportNavy),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: MediaQuery(
        data: pageMedia.copyWith(textScaler: androidTextScaler),
        child: FutureBuilder<(List<Order>, List<Product>)>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done &&
                !snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: _reportTeal),
              );
            }

            if (snapshot.hasError) {
              return _ReportMessage(
                icon: Icons.cloud_off_outlined,
                title: 'Unable to load reports',
                message: snapshot.error.toString(),
                onRetry: _refresh,
              );
            }

            final (allOrders, products) =
                snapshot.data ?? (const <Order>[], const <Product>[]);
            final now = DateTime.now();
            final start = _startDate(now);
            // Keep every order for the status breakdown, but exclude cancelled
            // orders from sales, revenue, and product performance calculations.
            final periodOrders = allOrders
                .where((order) =>
                    !order.createdAt.isBefore(start) &&
                    !order.createdAt.isAfter(now))
                .toList();
            final orders = periodOrders
                .where((order) => order.status.toLowerCase() != 'cancelled')
                .toList();

            final totalValue =
                orders.fold<double>(0, (sum, order) => sum + order.total);
            final orderCount = orders.length;
            final averageOrder =
                orderCount == 0 ? 0.0 : totalValue / orderCount;
            final unpaidOrPartial = orders
                .where((order) => order.paymentStatus != 'paid')
                .fold<double>(0, (sum, order) => sum + order.total);
            final inventoryUnits =
                products.fold<int>(0, (sum, product) => sum + product.stock);
            final inventoryValue = products.fold<double>(
              0,
              (sum, product) => sum + product.price * product.stock,
            );

            final chart = _buildChartValues(orders, now);
            final topProducts = _topProducts(orders);
            final statusCounts = <String, int>{
              'Pending':
                  periodOrders.where((o) => o.status == 'pending').length,
              'Processing':
                  periodOrders.where((o) => o.status == 'processing').length,
              'Shipped':
                  periodOrders.where((o) => o.status == 'shipped').length,
              'Completed':
                  periodOrders.where((o) => o.status == 'completed').length,
              'Cancelled': periodOrders
                  .where((o) => o.status.toLowerCase() == 'cancelled')
                  .length,
            };
            final paymentCounts = <String, int>{
              'Paid': orders.where((o) => o.paymentStatus == 'paid').length,
              'Partial':
                  orders.where((o) => o.paymentStatus == 'partial').length,
              'Unpaid': orders.where((o) => o.paymentStatus == 'unpaid').length,
            };

            return RefreshIndicator(
              color: _reportTeal,
              onRefresh: _refresh,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 1050;
                  final medium = constraints.maxWidth >= 650;
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      wide ? 32 : 18,
                      10,
                      wide ? 32 : 18,
                      35,
                    ),
                    children: [
                      _ReportIntro(
                        subtitle:
                            'Understand sales, orders and inventory in one place.',
                        period: _period,
                        onPeriodChanged: (value) =>
                            setState(() => _period = value),
                      ),
                      const SizedBox(height: 18),
                      _ResponsiveReportGrid(
                        columns: wide ? 4 : (medium ? 2 : 1),
                        children: [
                          _MetricCard(
                            title: 'Order value',
                            value: money.format(totalValue),
                            subtitle:
                                'Value of non-cancelled orders in this period',
                            icon: Icons.account_balance_wallet_outlined,
                            color: _reportTeal,
                            tint: const Color(0xFFE6F6F2),
                          ),
                          _MetricCard(
                            title: 'Total orders',
                            value: '$orderCount',
                            subtitle: 'Non-cancelled orders in this period',
                            icon: Icons.receipt_long_outlined,
                            color: const Color(0xFF5865D8),
                            tint: const Color(0xFFEEF0FF),
                          ),
                          _MetricCard(
                            title: 'Average order',
                            value: money.format(averageOrder),
                            subtitle: 'Average value per order',
                            icon: Icons.shopping_bag_outlined,
                            color: const Color(0xFFE39A35),
                            tint: const Color(0xFFFFF5E7),
                          ),
                          _MetricCard(
                            title: 'Unpaid / partial value',
                            value: money.format(unpaidOrPartial),
                            subtitle: 'Full value of orders not marked paid',
                            icon: Icons.payments_outlined,
                            color: const Color(0xFFD75E70),
                            tint: const Color(0xFFFFEEF1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 25),
                      _ReportPanel(
                        title: 'Sales trend',
                        subtitle: _period == _ReportPeriod.allTime
                            ? 'Monthly order value · last 12 months shown'
                            : 'Order value grouped by ${_period == _ReportPeriod.twelveMonths ? 'month' : 'day'}',
                        trailing: _PeriodPill(label: _periodLabel),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 210,
                              width: double.infinity,
                              child: _ReportBarChart(values: chart.values),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: chart.labels.map((label) {
                                return Expanded(
                                  child: Text(
                                    label,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _reportMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _ResponsiveReportGrid(
                        columns: wide ? 2 : 1,
                        children: [
                          _ReportPanel(
                            title: 'Order status',
                            subtitle: 'How orders are progressing',
                            child: _BreakdownList(
                              values: statusCounts,
                              colors: const [
                                Color(0xFFE39A35),
                                Color(0xFF5865D8),
                                Color(0xFF2597C5),
                                _reportTeal,
                                Color(0xFFD75E70),
                              ],
                            ),
                          ),
                          _ReportPanel(
                            title: 'Payment status',
                            subtitle: 'Payment status of non-cancelled orders',
                            child: _BreakdownList(
                              values: paymentCounts,
                              colors: const [
                                _reportTeal,
                                Color(0xFFE39A35),
                                Color(0xFFD75E70),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _ResponsiveReportGrid(
                        columns: wide ? 2 : 1,
                        children: [
                          _ReportPanel(
                            title: 'Best-selling products',
                            subtitle:
                                'Ranked by units in orders during this period',
                            child: topProducts.isEmpty
                                ? const _ReportEmpty(
                                    message:
                                        'Product sales will appear here when orders are created.',
                                  )
                                : Column(
                                    children: topProducts
                                        .take(6)
                                        .toList()
                                        .asMap()
                                        .entries
                                        .map((entry) {
                                      final item = entry.value;
                                      final maximum = topProducts.first.value;
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 16),
                                        child: Column(
                                          children: [
                                            Row(
                                              children: [
                                                _RankBadge(rank: entry.key + 1),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    item.key,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: _reportNavy,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  '${item.value} sold',
                                                  style: const TextStyle(
                                                    color: _reportMuted,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  left: 37),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: LinearProgressIndicator(
                                                  value: maximum == 0
                                                      ? 0
                                                      : item.value / maximum,
                                                  minHeight: 7,
                                                  backgroundColor:
                                                      const Color(0xFFEDF0F5),
                                                  color: _reportTeal,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                          ),
                          _ReportPanel(
                            title: 'Inventory overview',
                            subtitle: 'Current stock across all products',
                            child: Column(
                              children: [
                                _InventoryLine(
                                  label: 'Products',
                                  value: '${products.length}',
                                  icon: Icons.inventory_2_outlined,
                                ),
                                _InventoryLine(
                                  label: 'Units in stock',
                                  value: '$inventoryUnits',
                                  icon: Icons.warehouse_outlined,
                                ),
                                _InventoryLine(
                                  label: 'Low stock (1–5)',
                                  value:
                                      '${products.where((p) => p.stock > 0 && p.stock <= 5).length}',
                                  icon: Icons.warning_amber_rounded,
                                ),
                                _InventoryLine(
                                  label: 'Out of stock',
                                  value:
                                      '${products.where((p) => p.stock == 0).length}',
                                  icon: Icons.remove_shopping_cart_outlined,
                                ),
                                const Divider(
                                    height: 25, color: Color(0xFFEEF0F4)),
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Inventory value',
                                        style: TextStyle(
                                          color: _reportNavy,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      money.format(inventoryValue),
                                      style: const TextStyle(
                                        color: _reportTeal,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Calculated using current product price × current stock.',
                                    style: TextStyle(
                                        color: _reportMuted, fontSize: 10),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Note: Cancelled orders are excluded from sales value, order totals, averages, unpaid / partial value, sales trends and best-selling products. The order status breakdown still includes cancelled orders. Order value is calculated from each order total. “Unpaid / partial value” shows the full value of orders not marked paid; it is not an exact remaining balance for partial payments.',
                        style: TextStyle(
                          color: _reportMuted,
                          fontSize: 10,
                          height: 1.45,
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  _ChartData _buildChartValues(List<Order> orders, DateTime now) {
    final monthly = _period == _ReportPeriod.twelveMonths ||
        _period == _ReportPeriod.allTime;
    final count = switch (_period) {
      _ReportPeriod.sevenDays => 7,
      _ReportPeriod.thirtyDays => 10,
      _ReportPeriod.twelveMonths => 12,
      _ReportPeriod.allTime => 12,
    };
    final values = <double>[];
    final labels = <String>[];

    for (var index = 0; index < count; index++) {
      late DateTime start;
      late DateTime end;
      late String label;

      if (monthly) {
        final month = DateTime(now.year, now.month - (count - 1 - index), 1);
        start = month;
        end = DateTime(month.year, month.month + 1, 1);
        label = _monthShort(month.month);
      } else if (_period == _ReportPeriod.sevenDays) {
        start = DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: count - 1 - index));
        end = start.add(const Duration(days: 1));
        label = '${start.day}/${start.month}';
      } else {
        final rangeStart = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 29));
        final bucketStart = rangeStart.add(Duration(days: index * 3));
        start = bucketStart;
        end = index == count - 1
            ? DateTime(now.year, now.month, now.day)
                .add(const Duration(days: 1))
            : bucketStart.add(const Duration(days: 3));
        label = '${start.day}/${start.month}';
      }

      final total = orders
          .where((order) =>
              !order.createdAt.isBefore(start) && order.createdAt.isBefore(end))
          .fold<double>(0, (sum, order) => sum + order.total);
      values.add(total);
      labels.add(label);
    }

    return _ChartData(values, labels);
  }

  String _monthShort(int month) {
    const names = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return names[month - 1];
  }

  List<MapEntry<String, int>> _topProducts(List<Order> orders) {
    final quantities = <String, int>{};
    for (final order in orders) {
      for (final item in order.items) {
        quantities[item.productName] =
            (quantities[item.productName] ?? 0) + item.quantity;
      }
    }
    final result = quantities.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return result;
  }
}

class _ChartData {
  final List<double> values;
  final List<String> labels;
  const _ChartData(this.values, this.labels);
}

class _ReportIntro extends StatelessWidget {
  final String subtitle;
  final _ReportPeriod period;
  final ValueChanged<_ReportPeriod> onPeriodChanged;

  const _ReportIntro({
    required this.subtitle,
    required this.period,
    required this.onPeriodChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Business performance',
          style: TextStyle(
            color: _reportNavy,
            fontSize: 24,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(color: _reportMuted, fontSize: 12),
        ),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFEBEEF3)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<_ReportPeriod>(
              value: period,
              isExpanded: false,
              icon: const Icon(Icons.keyboard_arrow_down_rounded,
                  color: _reportTeal),
              style: const TextStyle(
                color: _reportNavy,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
              items: const [
                DropdownMenuItem(
                  value: _ReportPeriod.sevenDays,
                  child: Text('Last 7 days'),
                ),
                DropdownMenuItem(
                  value: _ReportPeriod.thirtyDays,
                  child: Text('Last 30 days'),
                ),
                DropdownMenuItem(
                  value: _ReportPeriod.twelveMonths,
                  child: Text('Last 12 months'),
                ),
                DropdownMenuItem(
                  value: _ReportPeriod.allTime,
                  child: Text('All time'),
                ),
              ],
              onChanged: (value) {
                if (value != null) onPeriodChanged(value);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ResponsiveReportGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;

  const _ResponsiveReportGrid({
    required this.columns,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 14.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children
              .map((child) => SizedBox(width: width, child: child))
              .toList(),
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Color tint;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 13,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 17),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: _reportNavy,
                fontSize: 23,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              color: _reportNavy,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _reportMuted,
              fontSize: 9,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportPanel extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  const _ReportPanel({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 13,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _reportNavy,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _reportMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}

class _PeriodPill extends StatelessWidget {
  final String label;
  const _PeriodPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE6F6F2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: _reportTeal,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _BreakdownList extends StatelessWidget {
  final Map<String, int> values;
  final List<Color> colors;

  const _BreakdownList({
    required this.values,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final total = values.values.fold<int>(0, (sum, value) => sum + value);
    return Column(
      children: values.entries.toList().asMap().entries.map((entry) {
        final item = entry.value;
        final color = colors[entry.key % colors.length];
        final share = total == 0 ? 0.0 : item.value / total;
        return Padding(
          padding: const EdgeInsets.only(bottom: 15),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      item.key,
                      style: const TextStyle(
                        color: _reportNavy,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${item.value}  (${(share * 100).toStringAsFixed(0)}%)',
                    style: const TextStyle(
                      color: _reportMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: share,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFEDF0F5),
                  color: color,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _InventoryLine extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _InventoryLine({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Icon(icon, color: _reportMuted, size: 17),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: _reportNavy, fontSize: 11),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: _reportNavy,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  final int rank;
  const _RankBadge({required this.rank});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 27,
      height: 27,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: rank == 1 ? const Color(0xFFFFF1D7) : const Color(0xFFF0F2F6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$rank',
        style: TextStyle(
          color: rank == 1 ? const Color(0xFFD69A36) : _reportNavy,
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ReportEmpty extends StatelessWidget {
  final String message;
  const _ReportEmpty({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _reportMuted, fontSize: 11),
        ),
      ),
    );
  }
}

class _ReportMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onRetry;

  const _ReportMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: _reportMuted, size: 42),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: _reportNavy,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _reportMuted, fontSize: 11),
            ),
            const SizedBox(height: 15),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(backgroundColor: _reportNavy),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBarChart extends StatelessWidget {
  final List<double> values;
  const _ReportBarChart({required this.values});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ReportBarPainter(values),
      child: const SizedBox.expand(),
    );
  }
}

class _ReportBarPainter extends CustomPainter {
  final List<double> values;
  const _ReportBarPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    const left = 10.0;
    const right = 10.0;
    const top = 17.0;
    const bottom = 8.0;
    final width = size.width - left - right;
    final height = size.height - top - bottom;
    final maxValue = values.fold<double>(
      0,
      (previous, value) => value > previous ? value : previous,
    );
    final scale = maxValue == 0 ? 1.0 : maxValue * 1.2;
    final grid = Paint()
      ..color = const Color(0xFFEDF0F5)
      ..strokeWidth = 1;

    for (var i = 0; i < 4; i++) {
      final y = top + height / 3 * i;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
    }

    if (values.isEmpty) return;
    final slot = width / values.length;
    final barWidth = slot * 0.48;

    for (var i = 0; i < values.length; i++) {
      final barHeight = values[i] / scale * height;
      final x = left + slot * i + (slot - barWidth) / 2;
      final y = top + height - barHeight;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barWidth, barHeight.clamp(3.0, height)),
        const Radius.circular(6),
      );
      final paint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF19B99A), Color(0xFF0F897C)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(x, y, barWidth, height));
      canvas.drawRRect(rect, paint);

      if (values.length <= 10 && values[i] > 0) {
        final painter = TextPainter(
          text: TextSpan(
            text: values[i].toStringAsFixed(0),
            style: const TextStyle(
              color: _reportMuted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(
          canvas,
          Offset(x + barWidth / 2 - painter.width / 2, y - 14),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ReportBarPainter oldDelegate) {
    if (oldDelegate.values.length != values.length) return true;
    for (var i = 0; i < values.length; i++) {
      if (oldDelegate.values[i] != values[i]) return true;
    }
    return false;
  }
}
