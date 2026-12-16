import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/export.dart';
import '../utils.dart';
import 'order_detail_screen.dart';
import 'order_form_screen.dart';

const Color _navy = Color(0xFF172B4D);
const Color _teal = Color(0xFF0F9D8A);
const Color _background = Color(0xFFF4F6FA);
const Color _muted = Color(0xFF8993A4);

class OrdersScreen extends StatefulWidget {
  final String? customerId;
  final String? title;

  const OrdersScreen({
    super.key,
    this.customerId,
    this.title,
  });

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late Future<List<Order>> _future;

  String? _status;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _future = Db.orders(customerId: widget.customerId);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = Db.orders(customerId: widget.customerId);
    });
  }

  /// Downloads the orders shown now (same search and status filter).
  Future<void> _exportCsv() async {
    try {
      final orders = _filterOrders(await _future);
      if (orders.isEmpty) {
        if (mounted) toast(context, 'There are no orders to export.');
        return;
      }
      final now = DateTime.now();
      final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}';
      await CsvExport.orders('orderflow_orders_$stamp', orders);
    } catch (e) {
      if (mounted) toast(context, Db.errorMessage(e));
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );

    if (mounted) {
      _reload();
    }
  }

  void _createOrder() {
    _open(const OrderFormScreen());
  }

  List<Order> _filterOrders(List<Order> orders) {
    final query = _query.trim().toLowerCase();

    return orders.where((order) {
      final matchesStatus =
          _status == null || order.status.toLowerCase() == _status;

      final matchesSearch = query.isEmpty ||
          order.customerName.toLowerCase().contains(query) ||
          order.invoiceNo.toLowerCase().contains(query) ||
          order.id.toString().toLowerCase().contains(query);

      return matchesStatus && matchesSearch;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 22,
        title: Text(
          widget.title ?? 'Orders',
          style: const TextStyle(
            color: _navy,
            fontSize: 23,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Download CSV (Excel) of these orders',
            onPressed: _exportCsv,
            icon: const Icon(
              Icons.download_rounded,
              color: _navy,
            ),
          ),
          IconButton(
            tooltip: 'Refresh orders',
            onPressed: _reload,
            icon: const Icon(
              Icons.refresh_rounded,
              color: _navy,
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'ordersNewOrderFab',
        onPressed: _createOrder,
        backgroundColor: _teal,
        foregroundColor: Colors.white,
        elevation: 3,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'New order',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: FutureBuilder<List<Order>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: _teal),
            );
          }

          if (snapshot.hasError) {
            return _ErrorState(
              onRetry: _reload,
              message: Db.errorMessage(snapshot.error!),
            );
          }

          final orders = snapshot.data ?? [];
          final filteredOrders = _filterOrders(orders);

          final pending =
              orders.where((o) => o.status.toLowerCase() == 'pending').length;

          final processing = orders
              .where((o) => o.status.toLowerCase() == 'processing')
              .length;

          final completed =
              orders.where((o) => o.status.toLowerCase() == 'completed').length;

          // Cancelled orders are not money owed, so they are left out
          // (same rule as the Dashboard and Reports).
          final unpaidOrders = orders
              .where((o) =>
                  o.status.toLowerCase() != 'cancelled' &&
                  o.paymentStatus.toLowerCase() != 'paid')
              .toList();

          final outstanding =
              unpaidOrders.fold<double>(0, (sum, o) => sum + o.total);

          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1000;
              final medium = constraints.maxWidth >= 650;

              return Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      color: _teal,
                      onRefresh: () async {
                        _reload();
                        await _future;
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          wide ? 32 : 18,
                          8,
                          wide ? 32 : 18,
                          110,
                        ),
                        children: [
                          // PAGE INTRODUCTION
                          const Text(
                            'Manage your business transactions',
                            style: TextStyle(
                              color: _muted,
                              fontSize: 13,
                            ),
                          ),

                          const SizedBox(height: 22),

                          // SUMMARY CARDS
                          _SummaryGrid(
                            columns: wide ? 4 : (medium ? 2 : 2),
                            children: [
                              _MetricCard(
                                title: 'Total orders',
                                value: '${orders.length}',
                                icon: Icons.receipt_long_rounded,
                                color: const Color(0xFF5865D8),
                                background: const Color(0xFFEEF0FF),
                              ),
                              _MetricCard(
                                title: 'Pending',
                                value: '$pending',
                                icon: Icons.schedule_rounded,
                                color: const Color(0xFFE39A35),
                                background: const Color(0xFFFFF5E7),
                              ),
                              _MetricCard(
                                title: 'Processing',
                                value: '$processing',
                                icon: Icons.local_shipping_rounded,
                                color: const Color(0xFF5575D9),
                                background: const Color(0xFFEEF2FF),
                              ),
                              _MetricCard(
                                title: 'Completed',
                                value: '$completed',
                                icon: Icons.check_circle_outline_rounded,
                                color: _teal,
                                background: const Color(0xFFE6F6F2),
                              ),
                            ],
                          ),

                          const SizedBox(height: 17),

                          // UNPAID / PARTIAL ORDER VALUE SUMMARY
                          _OutstandingCard(
                            amount: money.format(outstanding),
                            unpaidCount: unpaidOrders.length,
                          ),

                          const SizedBox(height: 28),

                          // ORDER LIST HEADING
                          Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'All orders',
                                      style: TextStyle(
                                        color: _navy,
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'View and manage your transactions',
                                      style: TextStyle(
                                        color: _muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _CountBadge(count: filteredOrders.length),
                            ],
                          ),

                          const SizedBox(height: 17),

                          // SEARCH
                          TextField(
                            controller: _searchController,
                            onChanged: (value) {
                              setState(() => _query = value);
                            },
                            decoration: InputDecoration(
                              hintText:
                                  'Search customer, invoice or order ID...',
                              hintStyle: const TextStyle(
                                fontSize: 12,
                                color: _muted,
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: _muted,
                              ),
                              suffixIcon: _query.isNotEmpty
                                  ? IconButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _query = '');
                                      },
                                      icon: const Icon(Icons.close_rounded),
                                    )
                                  : null,
                              filled: true,
                              fillColor: Colors.white,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 15,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                                borderSide: const BorderSide(
                                  color: Color(0xFFEBEEF3),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                                borderSide: const BorderSide(
                                  color: Color(0xFFEBEEF3),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                                borderSide: const BorderSide(
                                  color: _teal,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // STATUS FILTERS
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _FilterChip(
                                  label: 'All',
                                  selected: _status == null,
                                  onTap: () {
                                    setState(() => _status = null);
                                  },
                                ),
                                ...orderStatuses.map(
                                  (status) => _FilterChip(
                                    label: cap(status),
                                    selected: _status == status,
                                    onTap: () {
                                      setState(() => _status = status);
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 17),

                          // ORDERS
                          if (filteredOrders.isEmpty)
                            _EmptyOrders(
                              hasFilters: _query.isNotEmpty || _status != null,
                              onClear: () {
                                _searchController.clear();
                                setState(() {
                                  _query = '';
                                  _status = null;
                                });
                              },
                              onCreate: _createOrder,
                            )
                          else if (wide)
                            _DesktopOrders(
                              orders: filteredOrders,
                              statusColor: _statusColor,
                              paymentColor: _paymentColor,
                              onOpen: (order) {
                                _open(OrderDetailScreen(order: order));
                              },
                            )
                          else
                            ...filteredOrders.map(
                              (order) => _OrderCard(
                                order: order,
                                statusColor: _statusColor(order.status),
                                paymentColor:
                                    _paymentColor(order.paymentStatus),
                                onTap: () {
                                  _open(OrderDetailScreen(order: order));
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// --------------------------------------------------
// SUMMARY GRID
// --------------------------------------------------

class _SummaryGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;

  const _SummaryGrid({
    required this.columns,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: children.map((child) {
            return SizedBox(
              width: width,
              child: child,
            );
          }).toList(),
        );
      },
    );
  }
}

// --------------------------------------------------
// METRIC CARD
// --------------------------------------------------

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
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
                  color: background,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const Spacer(),
              Icon(
                Icons.more_horiz_rounded,
                color: _muted.withValues(alpha: 0.7),
              ),
            ],
          ),
          const SizedBox(height: 17),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: _navy,
                fontSize: 25,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            title,
            style: const TextStyle(
              color: _muted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------
// OUTSTANDING PAYMENT CARD
// --------------------------------------------------

class _OutstandingCard extends StatelessWidget {
  final String amount;
  final int unpaidCount;

  const _OutstandingCard({
    required this.amount,
    required this.unpaidCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF172B4D),
            Color(0xFF254B70),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unpaid/partial order value',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    amount,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Full order value across $unpaidCount unpaid or partial orders',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------
// COUNT BADGE
// --------------------------------------------------

class _CountBadge extends StatelessWidget {
  final int count;

  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE6F6F2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count orders',
        style: const TextStyle(
          color: _teal,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// --------------------------------------------------
// FILTER CHIP
// --------------------------------------------------

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        backgroundColor: Colors.white,
        selectedColor: const Color(0xFFE6F6F2),
        side: BorderSide(
          color: selected ? _teal : const Color(0xFFEBEEF3),
        ),
        labelStyle: TextStyle(
          color: selected ? _teal : _muted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// ORDER CARD
// --------------------------------------------------

class _OrderCard extends StatelessWidget {
  final Order order;
  final Color statusColor;
  final Color paymentColor;
  final VoidCallback onTap;

  const _OrderCard({
    required this.order,
    required this.statusColor,
    required this.paymentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFEBEEF3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.invoiceNo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: _muted.withValues(alpha: 0.6),
                    size: 14,
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                order.customerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: _muted.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    dateFmt.format(order.createdAt),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 10,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    money.format(order.total),
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _StatusBadge(
                    label: cap(order.status),
                    color: statusColor,
                  ),
                  _StatusBadge(
                    label: cap(order.paymentStatus),
                    color: paymentColor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// DESKTOP ORDER TABLE
// --------------------------------------------------

class _DesktopOrders extends StatelessWidget {
  final List<Order> orders;
  final Color Function(String) statusColor;
  final Color Function(String) paymentColor;
  final ValueChanged<Order> onOpen;

  const _DesktopOrders({
    required this.orders,
    required this.statusColor,
    required this.paymentColor,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEBEEF3)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: const WidgetStatePropertyAll(
              Color(0xFFF8F9FB),
            ),
            horizontalMargin: 20,
            columnSpacing: 35,
            headingTextStyle: const TextStyle(
              color: _muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
            dataTextStyle: const TextStyle(
              color: _navy,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            columns: const [
              DataColumn(label: Text('INVOICE')),
              DataColumn(label: Text('CUSTOMER')),
              DataColumn(label: Text('DATE')),
              DataColumn(label: Text('TOTAL')),
              DataColumn(label: Text('ORDER STATUS')),
              DataColumn(label: Text('PAYMENT')),
              DataColumn(label: Text('ACTION')),
            ],
            rows: orders.map((order) {
              return DataRow(
                cells: [
                  DataCell(
                    Text(
                      order.invoiceNo,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onTap: () => onOpen(order),
                  ),
                  DataCell(
                    Text(order.customerName),
                    onTap: () => onOpen(order),
                  ),
                  DataCell(
                    Text(dateFmt.format(order.createdAt)),
                  ),
                  DataCell(
                    Text(money.format(order.total)),
                  ),
                  DataCell(
                    _StatusBadge(
                      label: cap(order.status),
                      color: statusColor(order.status),
                    ),
                  ),
                  DataCell(
                    _StatusBadge(
                      label: cap(order.paymentStatus),
                      color: paymentColor(order.paymentStatus),
                    ),
                  ),
                  DataCell(
                    IconButton(
                      tooltip: 'View order',
                      onPressed: () => onOpen(order),
                      icon: const Icon(
                        Icons.arrow_forward_rounded,
                        color: _teal,
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------
// STATUS BADGE
// --------------------------------------------------

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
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

// --------------------------------------------------
// EMPTY STATE
// --------------------------------------------------

class _EmptyOrders extends StatelessWidget {
  final bool hasFilters;
  final VoidCallback onClear;
  final VoidCallback onCreate;

  const _EmptyOrders({
    required this.hasFilters,
    required this.onClear,
    required this.onCreate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 40,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEBEEF3)),
      ),
      child: Column(
        children: [
          Container(
            width: 65,
            height: 65,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF5F3),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 30,
              color: _teal,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            hasFilters ? 'No matching orders' : 'No orders yet',
            style: const TextStyle(
              color: _navy,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            hasFilters
                ? 'Try changing your search or filters.'
                : 'Create your first order to get started.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 18),
          if (hasFilters)
            OutlinedButton(
              onPressed: onClear,
              child: const Text('Clear filters'),
            )
          else
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create order'),
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
            ),
        ],
      ),
    );
  }
}

// --------------------------------------------------
// ERROR STATE
// --------------------------------------------------

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  final String message;

  const _ErrorState({
    required this.onRetry,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 45,
              color: _muted,
            ),
            const SizedBox(height: 14),
            const Text(
              'Unable to load orders',
              style: TextStyle(
                color: _navy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
