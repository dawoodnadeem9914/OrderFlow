import 'package:flutter/material.dart';
import '../models.dart';
import '../services/db.dart';
import '../utils.dart';

const _navy = Color(0xFF14243A);
const _teal = Color(0xFF0F8B83);
const _background = Color(0xFFF3F6FA);
const _muted = Color(0xFF8993A4);

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<(List<Order>, List<Product>)> _future;

  /// Shop name shown in the header (loaded separately; optional).
  String? _businessName;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadBusinessName();
  }

  Future<void> _loadBusinessName() async {
    try {
      final business = await Db.myBusiness();
      if (mounted) {
        setState(() => _businessName = (business['name'] ?? '').toString());
      }
    } catch (_) {
      // The header simply shows "OrderFlow" instead.
    }
  }

  Future<(List<Order>, List<Product>)> _load() async {
    final orders = await Db.orders();
    final products = await Db.products();
    return (orders, products);
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String get _today {
    final now = DateTime.now();
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December'
    ];
    return '${months[now.month - 1]} ${now.day}, ${now.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        top: Theme.of(context).platform == TargetPlatform.android,
        child: FutureBuilder<(List<Order>, List<Product>)>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(color: _teal),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined,
                        size: 45, color: _muted),
                    const SizedBox(height: 12),
                    const Text('Unable to load dashboard'),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _refresh,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              );
            }

            final (orders, products) = snapshot.data!;

            // Keep every order visible in history, but exclude cancelled
            // orders from all sales and product-performance calculations.
            final salesOrders = orders
                .where((o) => o.status.toLowerCase() != 'cancelled')
                .toList();

            final now = DateTime.now();

            final monthOrders = salesOrders
                .where((o) =>
                    o.createdAt.year == now.year &&
                    o.createdAt.month == now.month)
                .toList();

            final monthSales =
                monthOrders.fold<double>(0, (sum, o) => sum + o.total);

            final totalSales =
                salesOrders.fold<double>(0, (sum, o) => sum + o.total);

            final pendingOrders = orders
                .where((o) =>
                    o.status == 'pending' ||
                    o.status == 'processing' ||
                    o.status == 'ready')
                .toList();

            // "Needs attention" counts
            final newOrders = orders.where((o) => o.status == 'pending').length;
            final preparingOrders =
                orders.where((o) => o.status == 'processing').length;
            final readyOrders = orders.where((o) => o.status == 'ready').length;

            final unpaidOrders =
                salesOrders.where((o) => o.paymentStatus != 'paid').toList();

            final outstanding =
                unpaidOrders.fold<double>(0, (sum, o) => sum + o.total);

            final quantity = <String, int>{};

            for (final order in salesOrders) {
              for (final item in order.items) {
                quantity[item.productName] =
                    (quantity[item.productName] ?? 0) + item.quantity;
              }
            }

            final topProducts = quantity.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));

            final lowStock = products
                .where((p) => p.stock <= p.lowStockLevel)
                .toList()
              ..sort((a, b) => a.stock.compareTo(b.stock));

            final recentOrders = [...orders]
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

            final dailySales = List<double>.generate(7, (index) {
              final day = DateTime(now.year, now.month, now.day)
                  .subtract(Duration(days: 6 - index));

              return salesOrders
                  .where((o) =>
                      o.createdAt.year == day.year &&
                      o.createdAt.month == day.month &&
                      o.createdAt.day == day.day)
                  .fold<double>(0, (sum, o) => sum + o.total);
            });

            final todayOrders = salesOrders
                .where((o) =>
                    o.createdAt.year == now.year &&
                    o.createdAt.month == now.month &&
                    o.createdAt.day == now.day)
                .toList();
            final todaySales =
                todayOrders.fold<double>(0, (sum, o) => sum + o.total);

            return LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1050;
                final medium = constraints.maxWidth >= 650;

                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 36 : 20,
                    28,
                    wide ? 36 : 20,
                    110,
                  ),
                  children: [
                    // HEADER (navy hero with today's numbers)
                    Container(
                      padding: EdgeInsets.all(wide ? 28 : 20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF14243A), Color(0xFF1E4A5F)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: LayoutBuilder(
                        builder: (context, headerConstraints) {
                          final compact = headerConstraints.maxWidth < 460;

                          final heading = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (_businessName == null ||
                                        _businessName!.isEmpty)
                                    ? 'ORDERFLOW'
                                    : _businessName!.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF7FE0D3),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.5,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Text(
                                '$_greeting!',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: compact ? 25 : 29,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.8,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Here is your business today · $_today',
                                style: const TextStyle(
                                  color: Color(0xFFB8C4D3),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          );

                          final actions = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _HeaderButton(
                                icon: Icons.refresh_rounded,
                                onTap: () {
                                  _refresh();
                                  _loadBusinessName();
                                },
                                tooltip: 'Refresh',
                              ),
                              const SizedBox(width: 10),
                              _HeaderButton(
                                icon: Icons.logout_rounded,
                                onTap: () => Db.signOut(),
                                tooltip: 'Log out',
                              ),
                            ],
                          );

                          final todayStats = Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _HeroStat(
                                icon: Icons.payments_outlined,
                                label: "Today's sales",
                                value: money.format(todaySales),
                              ),
                              _HeroStat(
                                icon: Icons.receipt_long_outlined,
                                label: "Today's orders",
                                value: '${todayOrders.length}',
                              ),
                              _HeroStat(
                                icon: Icons.notifications_active_outlined,
                                label: 'New orders',
                                value: '$newOrders',
                                highlight: newOrders > 0,
                              ),
                            ],
                          );

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (compact) ...[
                                heading,
                                const SizedBox(height: 16),
                                actions,
                              ] else
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: heading),
                                    actions,
                                  ],
                                ),
                              const SizedBox(height: 22),
                              todayStats,
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 32),

                    // SECTION TITLE
                    const _SectionHeading(
                      title: 'Business overview',
                      subtitle:
                          'Monitor your business performance at a glance.',
                    ),

                    const SizedBox(height: 17),

                    // STATISTICS
                    _ResponsiveGrid(
                      columns: wide ? 4 : (medium ? 2 : 1),
                      children: [
                        _StatCard(
                          title: 'Revenue this month',
                          value: money.format(monthSales),
                          subtitle: '${monthOrders.length} orders this month',
                          icon: Icons.trending_up_rounded,
                          color: const Color(0xFF0F9D8A),
                          background: const Color(0xFFE6F6F2),
                        ),
                        _StatCard(
                          title: 'Total revenue',
                          value: money.format(totalSales),
                          subtitle: 'All-time sales',
                          icon: Icons.account_balance_wallet_rounded,
                          color: const Color(0xFF5865D8),
                          background: const Color(0xFFEEF0FF),
                        ),
                        _StatCard(
                          title: 'Orders to fulfil',
                          value: '${pendingOrders.length}',
                          subtitle: 'Pending, processing or ready',
                          icon: Icons.local_shipping_rounded,
                          color: const Color(0xFFE69A36),
                          background: const Color(0xFFFFF5E7),
                        ),
                        _StatCard(
                          title: 'Unpaid/partial order value',
                          value: money.format(outstanding),
                          subtitle:
                              'Full value of ${unpaidOrders.length} unpaid or partial orders',
                          icon: Icons.payments_rounded,
                          color: const Color(0xFFE16D80),
                          background: const Color(0xFFFFEEF1),
                        ),
                      ],
                    ),

                    const SizedBox(height: 34),

                    const _SectionHeading(
                      title: 'Sales performance',
                      subtitle: 'Understand how your business is performing.',
                    ),

                    const SizedBox(height: 17),

                    // SALES CHART + NEEDS ATTENTION
                    Builder(
                      builder: (context) {
                        final chart = _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Revenue overview',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: _navy,
                                      ),
                                    ),
                                  ),
                                  _Tag(
                                    label: 'Last 7 days',
                                    color: _teal,
                                    background: Color(0xFFE6F6F2),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              const Text(
                                'Daily revenue generated from your orders',
                                style: TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 25),
                              SizedBox(
                                height: 190,
                                width: double.infinity,
                                child: _SalesChart(values: dailySales),
                              ),
                              const SizedBox(height: 15),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: List.generate(7, (i) {
                                  final date = now.subtract(
                                    Duration(days: 6 - i),
                                  );
                                  const days = [
                                    'Mon',
                                    'Tue',
                                    'Wed',
                                    'Thu',
                                    'Fri',
                                    'Sat',
                                    'Sun'
                                  ];
                                  return Text(
                                    days[date.weekday - 1],
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _muted,
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        );

                        final attention = _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _PanelTitle(
                                icon: Icons.flag_rounded,
                                title: 'Needs attention',
                                subtitle: 'What to handle next',
                              ),
                              const SizedBox(height: 18),
                              if (newOrders +
                                      preparingOrders +
                                      readyOrders +
                                      unpaidOrders.length +
                                      lowStock.length ==
                                  0)
                                const _EmptyState(
                                  icon: Icons.task_alt_rounded,
                                  title: 'All caught up',
                                  subtitle: 'Nothing needs your attention.',
                                  success: true,
                                )
                              else ...[
                                _AttentionRow(
                                  icon: Icons.fiber_new_rounded,
                                  label: 'New orders to accept',
                                  count: newOrders,
                                  color: const Color(0xFFE39A35),
                                ),
                                _AttentionRow(
                                  icon: Icons.inventory_rounded,
                                  label: 'Orders being prepared',
                                  count: preparingOrders,
                                  color: const Color(0xFF5575D9),
                                ),
                                _AttentionRow(
                                  icon: Icons.shopping_bag_rounded,
                                  label: 'Ready for pickup / delivery',
                                  count: readyOrders,
                                  color: _teal,
                                ),
                                _AttentionRow(
                                  icon: Icons.payments_rounded,
                                  label: 'Unpaid or partly paid',
                                  count: unpaidOrders.length,
                                  color: const Color(0xFFD75E70),
                                ),
                                _AttentionRow(
                                  icon: Icons.warning_amber_rounded,
                                  label: 'Products low on stock',
                                  count: lowStock.length,
                                  color: const Color(0xFFCE762B),
                                ),
                              ],
                            ],
                          ),
                        );

                        if (!wide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              attention,
                              const SizedBox(height: 20),
                              chart,
                            ],
                          );
                        }

                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 3, child: chart),
                              const SizedBox(width: 20),
                              Expanded(flex: 2, child: attention),
                            ],
                          ),
                        );
                      },
                    ),

                    const SizedBox(height: 20),

                    // REVENUE SUMMARY
                    _Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Revenue summary',
                            style: TextStyle(
                              color: _navy,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 22),
                          _ResponsiveGrid(
                            columns: wide ? 4 : (medium ? 2 : 1),
                            children: [
                              _SummaryItem(
                                icon: Icons.calendar_month_rounded,
                                label: 'Monthly revenue',
                                value: money.format(monthSales),
                              ),
                              _SummaryItem(
                                icon: Icons.account_balance_rounded,
                                label: 'Total revenue',
                                value: money.format(totalSales),
                              ),
                              _SummaryItem(
                                icon: Icons.shopping_bag_outlined,
                                label: 'Monthly orders',
                                value: '${monthOrders.length}',
                              ),
                              _SummaryItem(
                                icon: Icons.receipt_long_rounded,
                                label: 'Total orders',
                                value: '${orders.length}',
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // PRODUCTS AND INVENTORY
                    _ResponsiveGrid(
                      columns: wide ? 2 : 1,
                      children: [
                        _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _PanelTitle(
                                icon: Icons.workspace_premium_rounded,
                                title: 'Top selling products',
                                subtitle: 'Products ranked by units sold',
                              ),
                              const SizedBox(height: 23),
                              if (topProducts.isEmpty)
                                const _EmptyState(
                                  icon: Icons.shopping_bag_outlined,
                                  title: 'No sales yet',
                                  subtitle:
                                      'Your best-selling products will appear here.',
                                )
                              else
                                ...topProducts
                                    .take(5)
                                    .toList()
                                    .asMap()
                                    .entries
                                    .map(
                                  (entry) {
                                    final item = entry.value;
                                    final maximum = topProducts.first.value;
                                    final progress = maximum == 0
                                        ? 0.0
                                        : item.value / maximum;

                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 19),
                                      child: Column(
                                        children: [
                                          Row(
                                            children: [
                                              _Rank(number: entry.key + 1),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(
                                                  item.key,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: _navy,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '${item.value} sold',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: _muted,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 9),
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(left: 39),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: LinearProgressIndicator(
                                                value: progress,
                                                minHeight: 7,
                                                backgroundColor:
                                                    const Color(0xFFEDF0F5),
                                                color: _teal,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                        _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _PanelTitle(
                                icon: Icons.inventory_2_rounded,
                                title: 'Inventory alerts',
                                subtitle:
                                    'Products at or below their warning level',
                              ),
                              const SizedBox(height: 23),
                              if (lowStock.isEmpty)
                                const _EmptyState(
                                  icon: Icons.check_circle_outline_rounded,
                                  title: 'Inventory looks good',
                                  subtitle:
                                      'No products currently need restocking.',
                                  success: true,
                                )
                              else
                                ...lowStock.take(5).map(
                                      (product) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 13),
                                        child: Container(
                                          padding: const EdgeInsets.all(13),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF7F0),
                                            borderRadius:
                                                BorderRadius.circular(13),
                                            border: Border.all(
                                              color: const Color(0xFFFFE5D0),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.warning_amber_rounded,
                                                color: Color(0xFFE68A36),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(
                                                  product.name,
                                                  style: const TextStyle(
                                                    color: _navy,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              _Tag(
                                                label: '${product.stock} left',
                                                color: const Color(0xFFCE762B),
                                                background:
                                                    const Color(0xFFFFE8D3),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // RECENT ORDERS
                    _Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _PanelTitle(
                            icon: Icons.receipt_long_rounded,
                            title: 'Recent orders',
                            subtitle: 'Keep track of your latest transactions',
                          ),
                          const SizedBox(height: 20),
                          if (recentOrders.isEmpty)
                            const _EmptyState(
                              icon: Icons.receipt_long_outlined,
                              title: 'No orders yet',
                              subtitle: 'New orders will appear here.',
                            )
                          else
                            ...recentOrders.take(5).map(
                                  (order) => Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 13),
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: Color(0xFFEEF0F4),
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 39,
                                          height: 39,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEAF5F3),
                                            borderRadius:
                                                BorderRadius.circular(11),
                                          ),
                                          child: const Icon(
                                            Icons.shopping_bag_outlined,
                                            color: _teal,
                                            size: 19,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${order.invoiceNo} · '
                                                '${order.customerName}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: _navy,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${order.createdAt.day}/${order.createdAt.month}/${order.createdAt.year}'
                                                '  ·  ${order.paymentStatus}',
                                                style: const TextStyle(
                                                  color: _muted,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              money.format(order.total),
                                              style: const TextStyle(
                                                color: _navy,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 5),
                                            _Tag(
                                              label: order.status,
                                              color: _statusColor(order.status),
                                              background:
                                                  _statusColor(order.status)
                                                      .withValues(alpha: 0.10),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 26),

                    Row(
                      children: [
                        const Icon(
                          Icons.auto_graph_rounded,
                          color: _teal,
                          size: 17,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'OrderFlow Business Analytics',
                          style: TextStyle(
                            color: _muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _today,
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return const Color(0xFF159B77);
      case 'processing':
        return const Color(0xFF5575D9);
      case 'ready':
        return const Color(0xFF0F8B83);
      case 'shipped':
        return const Color(0xFF7A5AF8);
      case 'pending':
        return const Color(0xFFE39A35);
      case 'cancelled':
        return const Color(0xFFD75E70);
      default:
        return const Color(0xFF7C8798);
    }
  }
}

// --------------------------------------------------
// REUSABLE COMPONENTS
// --------------------------------------------------

class _SectionHeading extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeading({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: _navy,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
  }
}

class _ResponsiveGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;

  const _ResponsiveGrid({
    required this.columns,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 15.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children.map((child) {
            return SizedBox(width: width, child: child);
          }).toList(),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Color background;

  const _StatCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF263653).withValues(alpha: 0.035),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const Spacer(),
              Icon(Icons.more_horiz_rounded,
                  color: _muted.withValues(alpha: 0.7)),
            ],
          ),
          const SizedBox(height: 23),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: _navy,
                letterSpacing: -0.7,
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            style: const TextStyle(
              color: _navy,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;

  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF263653).withValues(alpha: 0.025),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _PanelTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _PanelTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 39,
          height: 39,
          decoration: BoxDecoration(
            color: const Color(0xFFE9F7F3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _teal, size: 20),
        ),
        const SizedBox(width: 12),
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
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SummaryItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _muted, size: 20),
        const SizedBox(height: 12),
        Text(
          value,
          style: const TextStyle(
            color: _navy,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  final Color background;

  const _Tag({
    required this.label,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  const _HeaderButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFEBEEF3)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: _navy, size: 20),
          ),
        ),
      ),
    );
  }
}

class _Rank extends StatelessWidget {
  final int number;

  const _Rank({required this.number});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 27,
      height: 27,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: number == 1 ? const Color(0xFFFFF1D7) : const Color(0xFFF0F2F6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$number',
        style: TextStyle(
          color: number == 1 ? const Color(0xFFD69A36) : _navy,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool success;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.success = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = success ? _teal : _muted;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 25),
      child: Center(
        child: Column(
          children: [
            Icon(icon, color: color, size: 35),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: _navy,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------
// CUSTOM SALES CHART
// --------------------------------------------------

class _SalesChart extends StatelessWidget {
  final List<double> values;

  const _SalesChart({required this.values});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SalesChartPainter(values),
      child: const SizedBox.expand(),
    );
  }
}

class _SalesChartPainter extends CustomPainter {
  final List<double> values;

  _SalesChartPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    const left = 12.0;
    const right = 12.0;
    const top = 15.0;
    const bottom = 10.0;

    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;

    final maxValue = values.fold<double>(
      0,
      (previous, value) => value > previous ? value : previous,
    );

    final scale = maxValue == 0 ? 1.0 : maxValue * 1.2;

    final gridPaint = Paint()
      ..color = const Color(0xFFEDF0F5)
      ..strokeWidth = 1;

    for (int i = 0; i < 4; i++) {
      final y = top + (chartHeight / 3) * i;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
    }

    if (values.isEmpty) return;

    final barWidth = chartWidth / values.length * 0.38;
    final spacing = chartWidth / values.length;

    for (int i = 0; i < values.length; i++) {
      final height = (values[i] / scale) * chartHeight;
      final x = left + spacing * i + (spacing - barWidth) / 2;
      final y = top + chartHeight - height;

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x,
          y,
          barWidth,
          height.clamp(3.0, chartHeight),
        ),
        const Radius.circular(7),
      );

      final paint = Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF19B99A),
            Color(0xFF0F897C),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(x, y, barWidth, chartHeight));

      canvas.drawRRect(rect, paint);

      if (values[i] > 0) {
        final text = TextPainter(
          text: TextSpan(
            text: values[i].toStringAsFixed(0),
            style: const TextStyle(
              color: _muted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        text.paint(
          canvas,
          Offset(x + barWidth / 2 - text.width / 2, y - 15),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SalesChartPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}

/// Small white-on-navy figure in the dashboard header.
class _HeroStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  const _HeroStat({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 170),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: highlight
            ? const Color(0xFF0F8B83)
            : Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFF7FE0D3), size: 22),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFD4DEE9),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One line in the "Needs attention" panel.
class _AttentionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;

  const _AttentionRow({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final active = count > 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.07) : _background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: active ? color : _muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: active ? _navy : _muted,
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            Container(
              constraints: const BoxConstraints(minWidth: 30),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: active ? color : const Color(0xFFE4EAF1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$count',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: active ? Colors.white : _muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
