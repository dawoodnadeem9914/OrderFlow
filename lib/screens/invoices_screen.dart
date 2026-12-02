import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/invoice.dart';
import '../utils.dart';

const Color _navy = Color(0xFF172B4D);
const Color _teal = Color(0xFF0F9D8A);
const Color _pageBackground = Color(0xFFF4F6FA);
const Color _muted = Color(0xFF8993A4);

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  late Future<List<Order>> _ordersFuture;
  final TextEditingController _searchController = TextEditingController();

  String _filter = 'All';
  String _search = '';

  @override
  void initState() {
    super.initState();
    _ordersFuture = Db.orders();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final future = Db.orders();
    setState(() => _ordersFuture = future);
    await future;
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _search = '';
      _filter = 'All';
    });
  }

  List<Order> _filteredOrders(List<Order> orders) {
    return orders.where((order) {
      final status = order.paymentStatus.toLowerCase().trim();
      final matchesFilter = switch (_filter) {
        'Paid' => status == 'paid',
        'Unpaid' => status == 'unpaid',
        'Partial' => status == 'partial',
        _ => true,
      };

      final query = _search.trim().toLowerCase();
      final matchesSearch = query.isEmpty ||
          order.invoiceNo.toLowerCase().contains(query) ||
          order.customerName.toLowerCase().contains(query);

      return matchesFilter && matchesSearch;
    }).toList();
  }

  Future<void> _share(Order order) async {
    try {
      await shareInvoice(order);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not create invoice: $error'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _pageBackground,
      child: SafeArea(
        child: FutureBuilder<List<Order>>(
          future: _ordersFuture,
          builder: (context, snapshot) {
            final allOrders = snapshot.data ?? const <Order>[];
            final orders = _filteredOrders(allOrders);

            return RefreshIndicator(
              onRefresh: _refresh,
              color: _teal,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 25, 24, 12),
                    sliver: SliverToBoxAdapter(
                      child: _buildHeader(allOrders),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                    sliver: SliverToBoxAdapter(
                      child: _buildSearchAndFilters(),
                    ),
                  ),
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: CircularProgressIndicator(color: _teal),
                      ),
                    )
                  else if (snapshot.hasError)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildError(snapshot.error),
                    )
                  else if (orders.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(
                        allOrders.isEmpty,
                        onClear: _clearFilters,
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _InvoiceCard(
                              order: orders[index],
                              onShare: () => _share(orders[index]),
                            ),
                          ),
                          childCount: orders.length,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(List<Order> orders) {
    final totalValue = orders.fold<double>(
      0,
      (sum, order) => sum + order.total,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Invoice Management',
          style: TextStyle(
            color: _navy,
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Find, review and share your customer invoices.',
          style: TextStyle(color: _muted, fontSize: 13),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 520;
            final countCard = _SummaryCard(
              title: 'TOTAL INVOICES',
              value: '${orders.length}',
              icon: Icons.receipt_long_rounded,
              color: _teal,
            );
            final valueCard = _SummaryCard(
              title: 'TOTAL ORDER VALUE',
              value: money.format(totalValue),
              icon: Icons.account_balance_wallet_outlined,
              color: const Color(0xFF5276C8),
            );

            if (compact) {
              return Column(
                children: [
                  countCard,
                  const SizedBox(height: 10),
                  valueCard,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: countCard),
                const SizedBox(width: 12),
                Expanded(child: valueCard),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildSearchAndFilters() {
    const filters = ['All', 'Paid', 'Unpaid', 'Partial'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _search = value),
          decoration: InputDecoration(
            hintText: 'Search invoice number or customer...',
            hintStyle: const TextStyle(color: _muted, fontSize: 13),
            prefixIcon: const Icon(Icons.search_rounded, color: _muted),
            suffixIcon: _search.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _search = '');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: Color(0xFFE8ECF2)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _teal, width: 1.3),
            ),
          ),
        ),
        const SizedBox(height: 13),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: filters.map((filter) {
            final selected = _filter == filter;
            return ChoiceChip(
              label: Text(filter),
              selected: selected,
              onSelected: (_) => setState(() => _filter = filter),
              selectedColor: const Color(0xFFDDF4EF),
              backgroundColor: Colors.white,
              side: BorderSide(
                color: selected ? _teal.withAlpha(89) : const Color(0xFFE8ECF2),
              ),
              labelStyle: TextStyle(
                color: selected ? _teal : _muted,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 12,
              ),
              showCheckmark: false,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildError(Object? error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: _muted, size: 42),
            const SizedBox(height: 12),
            const Text(
              'Could not load invoices',
              style: TextStyle(
                color: _navy,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: FilledButton.styleFrom(backgroundColor: _teal),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    bool hasAnyInvoices, {
    required VoidCallback onClear,
  }) {
    final title = hasAnyInvoices ? 'No matching invoices' : 'No invoices yet';
    final message = hasAnyInvoices
        ? 'Try another search term or payment filter.'
        : 'Invoices will appear here when you create customer orders.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: Color(0xFFE6F6F2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                color: _teal,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                color: _navy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            if (hasAnyInvoices) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                label: const Text('Clear filters'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _teal,
                  side: const BorderSide(color: Color(0xFFBDE5DC)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8ECF2)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withAlpha(26),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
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

class _InvoiceCard extends StatelessWidget {
  final Order order;
  final VoidCallback onShare;

  const _InvoiceCard({
    required this.order,
    required this.onShare,
  });

  Color get _paymentColor {
    switch (order.paymentStatus.toLowerCase().trim()) {
      case 'paid':
        return const Color(0xFF16845D);
      case 'partial':
        return const Color(0xFFB7791F);
      default:
        return const Color(0xFFD14B4B);
    }
  }

  String get _paymentLabel {
    final value = order.paymentStatus.trim();
    if (value.isEmpty) return 'Unknown';
    return '${value[0].toUpperCase()}${value.substring(1).toLowerCase()}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE8ECF2)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 440;

          final invoiceDetails = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                order.invoiceNo,
                style: const TextStyle(
                  color: _navy,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                order.customerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF596579),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                dateFmt.format(order.createdAt),
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          );

          final amountAndStatus = Column(
            crossAxisAlignment:
                narrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            children: [
              Text(
                money.format(order.total),
                style: const TextStyle(
                  color: _navy,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _paymentColor.withAlpha(26),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  _paymentLabel,
                  style: TextStyle(
                    color: _paymentColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          );

          if (narrow) {
            final veryNarrow = constraints.maxWidth < 340;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                invoiceDetails,
                const SizedBox(height: 13),
                if (veryNarrow) ...[
                  amountAndStatus,
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _ShareInvoiceButton(onPressed: onShare),
                  ),
                ] else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      amountAndStatus,
                      _ShareInvoiceButton(onPressed: onShare),
                    ],
                  ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 5, child: invoiceDetails),
              Expanded(flex: 2, child: amountAndStatus),
              const SizedBox(width: 12),
              _ShareInvoiceButton(onPressed: onShare),
            ],
          );
        },
      ),
    );
  }
}

class _ShareInvoiceButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ShareInvoiceButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
      label: const Text('Share PDF'),
      style: OutlinedButton.styleFrom(
        foregroundColor: _teal,
        side: const BorderSide(color: Color(0xFFBDE5DC)),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
