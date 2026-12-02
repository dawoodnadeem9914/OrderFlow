import 'dart:async';

import 'package:flutter/material.dart';

import '../services/db.dart';

const Color _stockNavy = Color(0xFF172B4D);
const Color _stockTeal = Color(0xFF0F9D8A);
const Color _stockBackground = Color(0xFFF4F6FA);
const Color _stockMuted = Color(0xFF8993A4);

enum _MovementFilter { all, added, removed, orders }

class StockHistoryScreen extends StatefulWidget {
  const StockHistoryScreen({super.key});

  @override
  StockHistoryScreenState createState() => StockHistoryScreenState();
}

class StockHistoryScreenState extends State<StockHistoryScreen> {
  late Future<List<Map<String, dynamic>>> _future;
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  _MovementFilter _filter = _MovementFilter.all;

  @override
  void initState() {
    super.initState();
    _future = Db.stockMovements();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() => _search = _searchController.text.trim().toLowerCase());
  }

  void refresh() {
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final future = Db.stockMovements();
    setState(() {
      _future = future;
    });
    await future;
  }

  bool _isAddition(String type) =>
      type == 'manual_add' || type == 'order_restoration';

  bool _isRemoval(String type) =>
      type == 'manual_remove' || type == 'order_deduction';

  bool _matchesFilter(Map<String, dynamic> row) {
    final type = row['movement_type']?.toString() ?? '';
    switch (_filter) {
      case _MovementFilter.all:
        return true;
      case _MovementFilter.added:
        return _isAddition(type);
      case _MovementFilter.removed:
        return _isRemoval(type);
      case _MovementFilter.orders:
        return type == 'order_deduction' || type == 'order_restoration';
    }
  }

  List<Map<String, dynamic>> _visibleRows(
    List<Map<String, dynamic>> rows,
  ) {
    return rows.where((row) {
      final product = row['product_name']?.toString().toLowerCase() ?? '';
      final reason = row['reason']?.toString().toLowerCase() ?? '';
      final type = row['movement_type']?.toString().toLowerCase() ?? '';
      return _matchesFilter(row) &&
          (product.contains(_search) ||
              reason.contains(_search) ||
              type.contains(_search));
    }).toList();
  }

  String _label(String type) => switch (type) {
        'manual_add' => 'Stock added',
        'manual_remove' => 'Stock removed',
        'order_deduction' => 'Order deduction',
        'order_restoration' => 'Order restored',
        _ => 'Stock movement',
      };

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Date unavailable';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year}  ·  $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final pageMedia = MediaQuery.of(context);
    final androidTextScaler =
        Theme.of(context).platform == TargetPlatform.android
            ? const TextScaler.linear(1.12)
            : pageMedia.textScaler;
    return Scaffold(
      backgroundColor: _stockBackground,
      appBar: AppBar(
        backgroundColor: _stockBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Stock History',
          style: TextStyle(
            color: _stockNavy,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh history',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded, color: _stockNavy),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: MediaQuery(
        data: pageMedia.copyWith(textScaler: androidTextScaler),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(color: _stockTeal),
              );
            }

            if (snapshot.hasError) {
              return _Message(
                icon: Icons.cloud_off_outlined,
                title: 'Unable to load stock history',
                message: snapshot.error.toString(),
                action: 'Try again',
                onPressed: _refresh,
              );
            }

            final rows = snapshot.data ?? <Map<String, dynamic>>[];
            final visible = _visibleRows(rows);
            final added = rows
                .where((row) =>
                    _isAddition(row['movement_type']?.toString() ?? ''))
                .fold<int>(
                  0,
                  (sum, row) => sum + ((row['quantity'] as num?)?.toInt() ?? 0),
                );
            final removed = rows
                .where(
                    (row) => _isRemoval(row['movement_type']?.toString() ?? ''))
                .fold<int>(
                  0,
                  (sum, row) => sum + ((row['quantity'] as num?)?.toInt() ?? 0),
                );

            return RefreshIndicator(
              color: _stockTeal,
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
                children: [
                  _SummaryCard(
                    movementCount: rows.length,
                    added: added,
                    removed: removed,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search product or reason...',
                      hintStyle: const TextStyle(fontSize: 14),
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
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 13),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterChip(
                          label: 'All (${rows.length})',
                          selected: _filter == _MovementFilter.all,
                          onTap: () =>
                              setState(() => _filter = _MovementFilter.all),
                        ),
                        _FilterChip(
                          label: 'Added',
                          selected: _filter == _MovementFilter.added,
                          onTap: () =>
                              setState(() => _filter = _MovementFilter.added),
                        ),
                        _FilterChip(
                          label: 'Removed',
                          selected: _filter == _MovementFilter.removed,
                          onTap: () =>
                              setState(() => _filter = _MovementFilter.removed),
                        ),
                        _FilterChip(
                          label: 'Orders',
                          selected: _filter == _MovementFilter.orders,
                          onTap: () =>
                              setState(() => _filter = _MovementFilter.orders),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Movement records',
                          style: TextStyle(
                            color: _stockNavy,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${visible.length} records',
                        style: const TextStyle(
                          color: _stockMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  if (visible.isEmpty)
                    _Message(
                      icon: rows.isEmpty
                          ? Icons.inventory_2_outlined
                          : Icons.search_off_rounded,
                      title: rows.isEmpty
                          ? 'No stock movements yet'
                          : 'No matching movements',
                      message: rows.isEmpty
                          ? 'Stock changes from manual adjustments and orders will appear here.'
                          : 'Try another search or movement filter.',
                      action: rows.isEmpty ? 'Refresh' : 'Clear filters',
                      onPressed: rows.isEmpty
                          ? _refresh
                          : () {
                              _searchController.clear();
                              setState(() => _filter = _MovementFilter.all);
                            },
                    )
                  else
                    ...visible.map((row) {
                      final type = row['movement_type']?.toString() ?? '';
                      final addition = _isAddition(type);
                      final quantity = (row['quantity'] as num?)?.toInt() ?? 0;
                      final before =
                          (row['stock_before'] as num?)?.toInt() ?? 0;
                      final after = (row['stock_after'] as num?)?.toInt() ?? 0;
                      final color = addition
                          ? const Color(0xFF159B77)
                          : const Color(0xFFD75E70);
                      final productName =
                          row['product_name']?.toString() ?? 'Unknown product';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(17),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFEBEEF3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.11),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    addition
                                        ? Icons.add_rounded
                                        : Icons.remove_rounded,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        productName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: _stockNavy,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _label(type),
                                        style: const TextStyle(
                                          color: _stockMuted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${addition ? '+' : '-'}$quantity',
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              row['reason']?.toString() ?? 'No reason provided',
                              style: const TextStyle(
                                color: _stockNavy,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 7,
                              spacing: 12,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      size: 14,
                                      color: _stockMuted,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _dateLabel(row['created_at']),
                                      style: const TextStyle(
                                        color: _stockMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '$before  →  $after units',
                                  style: const TextStyle(
                                    color: _stockNavy,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final int movementCount;
  final int added;
  final int removed;

  const _SummaryCard({
    required this.movementCount,
    required this.added,
    required this.removed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_stockNavy, Color(0xFF254B70)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'INVENTORY ACTIVITY',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Every stock change, in one place.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 19),
          Wrap(
            spacing: 24,
            runSpacing: 15,
            children: [
              _SummaryValue(label: 'Movements', value: '$movementCount'),
              _SummaryValue(label: 'Units added', value: '+$added'),
              _SummaryValue(label: 'Units removed', value: '-$removed'),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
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
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ],
    );
  }
}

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
        selectedColor: const Color(0xFFDDF4EF),
        backgroundColor: Colors.white,
        showCheckmark: false,
        side: BorderSide(
          color: selected
              ? _stockTeal.withValues(alpha: 0.35)
              : const Color(0xFFEBEEF3),
        ),
        labelStyle: TextStyle(
          color: selected ? _stockTeal : _stockNavy,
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

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String action;
  final VoidCallback onPressed;

  const _Message({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 35, horizontal: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _stockTeal, size: 42),
          const SizedBox(height: 13),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _stockNavy,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _stockMuted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 15),
          FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: _stockNavy,
              foregroundColor: Colors.white,
            ),
            child: Text(action),
          ),
        ],
      ),
    );
  }
}
