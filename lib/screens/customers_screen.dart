import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../services/db.dart';
import '../services/invoice.dart';
import '../utils.dart';
import 'orders_screen.dart';
import '../widgets/customer_portal_invitation_button.dart';

const Color _customerNavy = Color(0xFF172B4D);
const Color _customerTeal = Color(0xFF0F9D8A);
const Color _customerBackground = Color(0xFFF4F6FA);
const Color _customerMuted = Color(0xFF8993A4);
const Color _customerBorder = Color(0xFFEBEEF3);
const Color _customerRed = Color(0xFFD75E70);

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  late Future<List<Customer>> _customersFuture;
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String _channelFilter = 'All';

  @override
  void initState() {
    super.initState();
    _customersFuture = Db.customers();
    _searchController.addListener(_handleSearch);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_handleSearch)
      ..dispose();
    super.dispose();
  }

  void _handleSearch() {
    if (!mounted) return;
    setState(() => _search = _searchController.text.trim().toLowerCase());
  }

  Future<void> _reload() async {
    final future = Db.customers();
    setState(() {
      _customersFuture = future;
    });
    await future;
  }

  Future<void> _openForm([Customer? customer]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CustomerForm(customer: customer),
    );

    if (saved == true && mounted) {
      await _reload();
      if (mounted) {
        toast(
          context,
          customer == null
              ? 'Customer added successfully.'
              : 'Customer updated successfully.',
        );
      }
    }
  }

  Future<void> _delete(Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: _customerRed),
            SizedBox(width: 10),
            Text('Delete customer?'),
          ],
        ),
        content: Text(
          'Are you sure you want to delete ${customer.name}? '
          'Customers linked to existing orders may not be deletable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep customer'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _customerRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete customer'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await Db.deleteCustomer(customer.id);
      if (!mounted) return;
      await _reload();
      if (mounted) toast(context, 'Customer deleted successfully.');
    } on PostgrestException catch (error) {
      if (!mounted) return;
      toast(
        context,
        error.code == '23503'
            ? 'This customer has existing orders and cannot be deleted.'
            : error.message,
      );
    } catch (error) {
      if (mounted) toast(context, 'Delete failed: $error');
    }
  }

  List<Customer> _filterCustomers(List<Customer> customers) {
    return customers.where((customer) {
      final searchable = [
        customer.name,
        customer.phone ?? '',
        customer.address ?? '',
        customer.channel,
      ].join(' ').toLowerCase();

      final matchesSearch = searchable.contains(_search);
      final matchesChannel =
          _channelFilter == 'All' || customer.channel == _channelFilter;
      return matchesSearch && matchesChannel;
    }).toList();
  }

  Future<void> _openProfile(Customer customer) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerProfileScreen(customer: customer),
      ),
    );
  }

  Future<void> _openOrderHistory(Customer customer) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrdersScreen(
          customerId: customer.id,
          title: '${customer.name} · orders',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _customerBackground,
      appBar: AppBar(
        backgroundColor: _customerBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Customers',
          style: TextStyle(
            color: _customerNavy,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh customers',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded, color: _customerNavy),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'customersAddFab',
        onPressed: () => _openForm(),
        backgroundColor: _customerNavy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add customer'),
      ),
      body: FutureBuilder<List<Customer>>(
        future: _customersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _customerTeal),
            );
          }

          if (snapshot.hasError) {
            return _CustomerMessage(
              icon: Icons.cloud_off_outlined,
              title: 'Unable to load customers',
              message: snapshot.error.toString(),
              actionLabel: 'Try again',
              onAction: _reload,
            );
          }

          final customers = snapshot.data ?? const <Customer>[];
          final visibleCustomers = _filterCustomers(customers);
          final channelCounts = <String, int>{
            for (final channel in channels)
              channel: customers.where((c) => c.channel == channel).length,
          };

          return RefreshIndicator(
            color: _customerTeal,
            onRefresh: _reload,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: _CustomerOverview(
                      total: customers.length,
                      channelCounts: channelCounts,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search name, phone or address...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: _searchController.clear,
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 15,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: _ChannelFilters(
                      selected: _channelFilter,
                      counts: channelCounts,
                      total: customers.length,
                      onChanged: (value) =>
                          setState(() => _channelFilter = value),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Customer directory',
                            style: TextStyle(
                              color: _customerNavy,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${visibleCustomers.length} ${visibleCustomers.length == 1 ? 'customer' : 'customers'}',
                          style: const TextStyle(
                            color: _customerMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (visibleCustomers.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _CustomerMessage(
                      icon: customers.isEmpty
                          ? Icons.people_outline_rounded
                          : Icons.search_off_rounded,
                      title: customers.isEmpty
                          ? 'Your customer list is empty'
                          : 'No matching customers',
                      message: customers.isEmpty
                          ? 'Add your first customer to start building your directory.'
                          : 'Try another search or select a different channel.',
                      actionLabel:
                          customers.isEmpty ? 'Add customer' : 'Clear filters',
                      onAction: customers.isEmpty
                          ? () => _openForm()
                          : () {
                              _searchController.clear();
                              setState(() => _channelFilter = 'All');
                            },
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 100),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final columns = width >= 1050
                            ? 3
                            : width >= 650
                                ? 2
                                : 1;

                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisSpacing: 13,
                            crossAxisSpacing: 13,
                            childAspectRatio: columns == 1 ? 1.55 : 1.65,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final customer = visibleCustomers[index];
                              return _CustomerCard(
                                customer: customer,
                                onTap: () => _openProfile(customer),
                                onEdit: () => _openForm(customer),
                                onHistory: () => _openOrderHistory(customer),
                                onDelete: () => _delete(customer),
                              );
                            },
                            childCount: visibleCustomers.length,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class CustomerProfileScreen extends StatefulWidget {
  final Customer customer;

  const CustomerProfileScreen({super.key, required this.customer});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  late Future<List<Order>> _ordersFuture;

  @override
  void initState() {
    super.initState();
    _ordersFuture = Db.orders(customerId: widget.customer.id);
  }

  Future<void> _reload() async {
    final future = Db.orders(customerId: widget.customer.id);
    setState(() {
      _ordersFuture = future;
    });
    await future;
  }

  Future<void> _openAllOrders() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrdersScreen(
          customerId: widget.customer.id,
          title: '${widget.customer.name} · orders',
        ),
      ),
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.customer;
    final initial = customer.name.trim().isEmpty
        ? '?'
        : customer.name.trim()[0].toUpperCase();

    return Scaffold(
      backgroundColor: _customerBackground,
      appBar: AppBar(
        backgroundColor: _customerBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Customer profile',
          style: TextStyle(
            color: _customerNavy,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: FutureBuilder<List<Order>>(
        future: _ordersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _customerTeal),
            );
          }
          if (snapshot.hasError) {
            return _CustomerMessage(
              icon: Icons.cloud_off_outlined,
              title: 'Unable to load customer activity',
              message: snapshot.error.toString(),
              actionLabel: 'Try again',
              onAction: _reload,
            );
          }

          final orders = snapshot.data ?? const <Order>[];
          final totalValue =
              orders.fold<double>(0, (sum, order) => sum + order.total);
          final openValue = orders
              .where((order) =>
                  order.paymentStatus.toLowerCase() == 'unpaid' ||
                  order.paymentStatus.toLowerCase() == 'partial')
              .fold<double>(0, (sum, order) => sum + order.total);
          final completedCount = orders
              .where((order) => order.status.toLowerCase() == 'completed')
              .length;
          final sortedOrders = [...orders]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return RefreshIndicator(
            color: _customerTeal,
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_customerNavy, Color(0xFF254B70)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(21),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x17172B4D),
                        blurRadius: 18,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 58,
                            height: 58,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(17),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  customer.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  customer.channel,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.verified_user_outlined,
                            color: Color(0xFF8BE2D0),
                            size: 23,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _ProfileContactLine(
                        icon: Icons.phone_outlined,
                        value: (customer.phone ?? '').trim().isEmpty
                            ? 'No phone number'
                            : customer.phone!.trim(),
                      ),
                      const SizedBox(height: 10),
                      _ProfileContactLine(
                        icon: Icons.location_on_outlined,
                        value: (customer.address ?? '').trim().isEmpty
                            ? 'No address added'
                            : customer.address!.trim(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                CustomerPortalInvitationButton(
                  customerId: customer.id,
                  customerName: customer.name,
                ),
                const SizedBox(height: 18),
                const _ProfileSectionTitle(
                  title: 'Customer performance',
                  subtitle: 'Summary based on this customer’s orders',
                ),
                const SizedBox(height: 11),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 520;
                    final cards = [
                      _MetricCard(
                        title: 'Total orders',
                        value: '${orders.length}',
                        icon: Icons.receipt_long_outlined,
                        color: const Color(0xFF3975C6),
                      ),
                      _MetricCard(
                        title: 'Order value',
                        value: money.format(totalValue),
                        icon: Icons.account_balance_wallet_outlined,
                        color: _customerTeal,
                      ),
                      _MetricCard(
                        title: 'Unpaid / partial order value',
                        value: money.format(openValue),
                        icon: Icons.pending_actions_rounded,
                        color: const Color(0xFFD58A36),
                      ),
                      _MetricCard(
                        title: 'Completed orders',
                        value: '$completedCount',
                        icon: Icons.check_circle_outline_rounded,
                        color: const Color(0xFF498A69),
                      ),
                    ];

                    if (wide) {
                      return GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.8,
                        children: cards,
                      );
                    }
                    return Column(
                      children: [
                        for (var i = 0; i < cards.length; i += 2)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: i + 2 < cards.length ? 10 : 0,
                            ),
                            child: Row(
                              children: [
                                Expanded(child: cards[i]),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: i + 1 < cards.length
                                      ? cards[i + 1]
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7E8),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF3E4C4)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: Color(0xFFAA762D),
                        size: 17,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Unpaid / partial order value is the full value of those orders, not the remaining amount owed. Exact balances are not stored in the current order model.',
                          style: TextStyle(
                            color: Color(0xFF795B2D),
                            fontSize: 10,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Expanded(
                      child: _ProfileSectionTitle(
                        title: 'Order activity',
                        subtitle: 'Recent purchases and invoice access',
                      ),
                    ),
                    TextButton(
                      onPressed: _openAllOrders,
                      child: const Text('View all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (sortedOrders.isEmpty)
                  const _EmptyActivity()
                else
                  ...sortedOrders.take(20).map(
                        (order) => _CustomerOrderTile(order: order),
                      ),
                if (sortedOrders.length > 20)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton(
                      onPressed: _openAllOrders,
                      child: Text('View all ${sortedOrders.length} orders'),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomerOrderTile extends StatelessWidget {
  final Order order;

  const _CustomerOrderTile({required this.order});

  Color get _statusColor {
    switch (order.status.toLowerCase()) {
      case 'completed':
        return const Color(0xFF39865F);
      case 'shipped':
        return const Color(0xFF3975C6);
      case 'processing':
        return const Color(0xFFD58A36);
      default:
        return const Color(0xFF8993A4);
    }
  }

  Color get _paymentColor {
    switch (order.paymentStatus.toLowerCase()) {
      case 'paid':
        return const Color(0xFF39865F);
      case 'partial':
        return const Color(0xFFD58A36);
      default:
        return _customerRed;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _customerBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF0F8),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.receipt_long_outlined,
                  color: _customerNavy,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.invoiceNo,
                      style: const TextStyle(
                        color: _customerNavy,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      dateFmt.format(order.createdAt),
                      style: const TextStyle(
                        color: _customerMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                money.format(order.total),
                style: const TextStyle(
                  color: _customerNavy,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StatusPill(label: cap(order.status), color: _statusColor),
              const SizedBox(width: 7),
              _StatusPill(
                label: cap(order.paymentStatus),
                color: _paymentColor,
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () async {
                  try {
                    await shareInvoice(order);
                  } catch (error) {
                    if (context.mounted) {
                      toast(context, 'Could not share invoice: $error');
                    }
                  }
                },
                style: TextButton.styleFrom(
                  foregroundColor: _customerTeal,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                label: const Text(
                  'Share invoice',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ProfileContactLine extends StatelessWidget {
  final IconData icon;
  final String value;

  const _ProfileContactLine({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF8BE2D0), size: 17),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileSectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const _ProfileSectionTitle({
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
            color: _customerNavy,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(
            color: _customerMuted,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _customerBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _customerMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _customerNavy,
                    fontSize: 14,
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

class _EmptyActivity extends StatelessWidget {
  const _EmptyActivity();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _customerBorder),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            color: _customerMuted,
            size: 30,
          ),
          SizedBox(height: 9),
          Text(
            'No orders yet',
            style: TextStyle(
              color: _customerNavy,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Orders for this customer will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _customerMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _CustomerOverview extends StatelessWidget {
  final int total;
  final Map<String, int> channelCounts;

  const _CustomerOverview({
    required this.total,
    required this.channelCounts,
  });

  @override
  Widget build(BuildContext context) {
    final activeChannels =
        channelCounts.values.where((count) => count > 0).length;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_customerNavy, Color(0xFF254B70)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x17172B4D),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CUSTOMER OVERVIEW',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Know the people behind your business.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _CustomerOverviewValue(
                  label: 'Total customers',
                  value: '$total',
                  icon: Icons.people_alt_outlined,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _CustomerOverviewValue(
                  label: 'Channels used',
                  value: '$activeChannels',
                  icon: Icons.storefront_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.campaign_outlined,
                  color: Color(0xFF8BE2D0),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'WhatsApp ${channelCounts['WhatsApp'] ?? 0}  ·  '
                    'Instagram ${channelCounts['Instagram'] ?? 0}  ·  '
                    'Walk-in ${channelCounts['Walk-in'] ?? 0}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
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

class _CustomerOverviewValue extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _CustomerOverviewValue({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF8BE2D0), size: 20),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChannelFilters extends StatelessWidget {
  final String selected;
  final Map<String, int> counts;
  final int total;
  final ValueChanged<String> onChanged;

  const _ChannelFilters({
    required this.selected,
    required this.counts,
    required this.total,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final options = <(String, int)>[
      ('All', total),
      ...channels.map((channel) => (channel, counts[channel] ?? 0)),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((option) {
          final active = selected == option.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: active,
              onSelected: (_) => onChanged(option.$1),
              label: Text('${option.$1} (${option.$2})'),
              selectedColor: const Color(0xFFDDF4EF),
              backgroundColor: Colors.white,
              side: BorderSide(
                color: active
                    ? _customerTeal.withValues(alpha: 0.35)
                    : _customerBorder,
              ),
              labelStyle: TextStyle(
                color: active ? _customerTeal : _customerNavy,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
              showCheckmark: false,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  final Customer customer;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onHistory;
  final VoidCallback onDelete;

  const _CustomerCard({
    required this.customer,
    required this.onTap,
    required this.onEdit,
    required this.onHistory,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final initial = customer.name.trim().isEmpty
        ? '?'
        : customer.name.trim()[0].toUpperCase();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: _customerBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x05000000),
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
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F6F2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: _customerTeal,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      customer.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _customerNavy,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Customer actions',
                    onSelected: (value) {
                      if (value == 'profile') onTap();
                      if (value == 'edit') onEdit();
                      if (value == 'history') onHistory();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'profile',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.person_outline_rounded),
                          title: Text('View profile'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Edit customer'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'history',
                        child: ListTile(
                          dense: true,
                          leading: Icon(Icons.history_rounded),
                          title: Text('Order history'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.delete_outline_rounded,
                            color: _customerRed,
                          ),
                          title: Text('Delete customer'),
                        ),
                      ),
                    ],
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: _customerMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              _CustomerDetailLine(
                icon: Icons.phone_outlined,
                text: (customer.phone ?? '').trim().isEmpty
                    ? 'No phone number'
                    : customer.phone!.trim(),
              ),
              const SizedBox(height: 7),
              _CustomerDetailLine(
                icon: Icons.location_on_outlined,
                text: (customer.address ?? '').trim().isEmpty
                    ? 'No address added'
                    : customer.address!.trim(),
              ),
              const Spacer(),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF0F8),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      customer.channel,
                      style: const TextStyle(
                        color: _customerNavy,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onTap,
                    style: TextButton.styleFrom(
                      foregroundColor: _customerTeal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.person_outline_rounded, size: 15),
                    label: const Text(
                      'Profile',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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

class _CustomerDetailLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _CustomerDetailLine({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: _customerMuted, size: 15),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _customerMuted,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _CustomerMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _CustomerMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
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
              child: Icon(icon, color: _customerTeal, size: 31),
            ),
            const SizedBox(height: 17),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _customerNavy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _customerMuted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 17),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: _customerNavy,
                foregroundColor: Colors.white,
              ),
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerForm extends StatefulWidget {
  final Customer? customer;

  const _CustomerForm({this.customer});

  @override
  State<_CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends State<_CustomerForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late String _channel;
  bool _saving = false;

  bool get _isEditing => widget.customer != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.customer?.name ?? '');
    _phoneController =
        TextEditingController(text: widget.customer?.phone ?? '');
    _addressController =
        TextEditingController(text: widget.customer?.address ?? '');
    _channel = channels.contains(widget.customer?.channel)
        ? widget.customer!.channel
        : channels.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      await Db.saveCustomer(
        id: widget.customer?.id,
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        address: _addressController.text.trim().isEmpty
            ? null
            : _addressController.text.trim(),
        channel: _channel,
      );

      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, 'Could not save customer: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, keyboardInset + 20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9DEE7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      width: 43,
                      height: 43,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F6F2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.person_outline_rounded,
                        color: _customerTeal,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing ? 'Edit customer' : 'Add a customer',
                            style: const TextStyle(
                              color: _customerNavy,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Keep customer contact details organised.',
                            style: TextStyle(
                              color: _customerMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 23),
                const _CustomerFormLabel('Customer name'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _nameController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.words,
                  decoration: _customerInputDecoration(
                    hint: 'e.g. Alex Morgan',
                    icon: Icons.person_outline_rounded,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Customer name is required';
                    }
                    if (value.trim().length > 100) {
                      return 'Name must be 100 characters or fewer';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 17),
                const _CustomerFormLabel('Phone number'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _phoneController,
                  enabled: !_saving,
                  keyboardType: TextInputType.phone,
                  decoration: _customerInputDecoration(
                    hint: 'e.g. +60 12 345 6789',
                    icon: Icons.phone_outlined,
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().length > 30) {
                      return 'Phone number is too long';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 17),
                const _CustomerFormLabel('Address'),
                const SizedBox(height: 7),
                TextFormField(
                  controller: _addressController,
                  enabled: !_saving,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: _customerInputDecoration(
                    hint: 'Customer address (optional)',
                    icon: Icons.location_on_outlined,
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().length > 500) {
                      return 'Address must be 500 characters or fewer';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 17),
                const _CustomerFormLabel('Customer channel'),
                const SizedBox(height: 7),
                DropdownButtonFormField<String>(
                  initialValue: _channel,
                  decoration: _customerInputDecoration(
                    hint: 'Select channel',
                    icon: Icons.storefront_outlined,
                  ),
                  items: channels.map((channel) {
                    return DropdownMenuItem(
                      value: channel,
                      child: Text(channel),
                    );
                  }).toList(),
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _channel = value);
                          }
                        },
                ),
                const SizedBox(height: 23),
                SizedBox(
                  width: double.infinity,
                  height: 49,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: _customerNavy,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _isEditing
                                ? Icons.save_outlined
                                : Icons.person_add_alt_1_rounded,
                          ),
                    label: Text(
                      _saving
                          ? 'Saving...'
                          : _isEditing
                              ? 'Save changes'
                              : 'Add customer',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _customerInputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: _customerMuted, size: 20),
      filled: true,
      fillColor: _customerBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _customerBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _customerTeal, width: 1.4),
      ),
    );
  }
}

class _CustomerFormLabel extends StatelessWidget {
  final String text;

  const _CustomerFormLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: _customerNavy,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
