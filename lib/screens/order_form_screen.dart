import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../services/db.dart';
import '../utils.dart';

class _Line {
  final Product product;
  int quantity;
  int maxQuantity;

  _Line(
    this.product,
    this.quantity, {
    required this.maxQuantity,
  });
}

class OrderFormScreen extends StatefulWidget {
  final Order? order;

  const OrderFormScreen({
    super.key,
    this.order,
  });

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  List<Customer> _customers = [];
  List<Product> _products = [];

  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  String? _customerId;
  String _method = paymentMethods.first;
  String _pay = paymentStatuses.first;

  final _notes = TextEditingController();
  final List<_Line> _lines = [];

  bool get _isEditing => widget.order != null;

  double get _total => _lines.fold<double>(
        0,
        (sum, line) => sum + line.product.price * line.quantity,
      );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
        _lines.clear();
        _customerId = null;
        _method = paymentMethods.first;
        _pay = paymentStatuses.first;
        _notes.clear();
      });
    }

    try {
      final customers = await Db.customers();
      final products = await Db.products();

      if (!mounted) return;

      if (_isEditing) {
        final order = widget.order!;

        final customerExists = customers.any(
          (customer) => customer.id == order.customerId,
        );

        if (!customerExists) {
          throw Exception(
            'The customer linked to this order could not be found. '
            'Please restore the customer before editing this order.',
          );
        }

        _customerId = order.customerId;

        if (paymentMethods.contains(order.paymentMethod)) {
          _method = order.paymentMethod;
        }

        if (paymentStatuses.contains(order.paymentStatus)) {
          _pay = order.paymentStatus;
        }

        _notes.text = order.notes ?? '';

        for (final item in order.items) {
          if (item.productId == null) {
            throw Exception(
              'An existing order item no longer has a linked product. '
              'It cannot be edited safely.',
            );
          }

          final product = products.where(
            (p) => p.id == item.productId,
          );

          if (product.isEmpty) {
            throw Exception(
              'Could not find product ${item.productName}.',
            );
          }

          final p = product.first;

          final existingLine = _lines.where(
            (line) => line.product.id == p.id,
          );

          if (existingLine.isNotEmpty) {
            existingLine.first.quantity += item.quantity;
            existingLine.first.maxQuantity += item.quantity;
          } else {
            _lines.add(
              _Line(
                p,
                item.quantity,
                maxQuantity: p.stock + item.quantity,
              ),
            );
          }
        }
      }

      setState(() {
        _customers = customers;
        _products = products;
        _loading = false;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _loadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _pickProduct() async {
    final available = _products.where((product) {
      final existing = _lines.where(
        (line) => line.product.id == product.id,
      );

      if (existing.isNotEmpty) {
        return existing.first.quantity < existing.first.maxQuantity;
      }

      return product.stock > 0;
    }).toList();

    if (available.isEmpty) {
      toast(context, 'No additional stock available.');
      return;
    }

    final product = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: 420,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Select a product',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    itemCount: available.length,
                    itemBuilder: (context, index) {
                      final p = available[index];

                      final existing = _lines.where(
                        (line) => line.product.id == p.id,
                      );

                      final remaining = existing.isNotEmpty
                          ? existing.first.maxQuantity - existing.first.quantity
                          : p.stock;

                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.inventory_2_outlined),
                        ),
                        title: Text(p.name),
                        subtitle: Text(
                          '${money.format(p.price)}  •  Available: $remaining',
                        ),
                        trailing: const Icon(Icons.add_circle_outline),
                        onTap: () {
                          Navigator.pop(sheetContext, p);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (product == null || !mounted) return;

    setState(() {
      final existing = _lines.where(
        (line) => line.product.id == product.id,
      );

      if (existing.isEmpty) {
        _lines.add(
          _Line(
            product,
            1,
            maxQuantity: product.stock,
          ),
        );
      } else if (existing.first.quantity < existing.first.maxQuantity) {
        existing.first.quantity++;
      }
    });
  }

  void _changeQuantity(_Line line, int change) {
    setState(() {
      final newQuantity = line.quantity + change;

      if (newQuantity <= 0) {
        _lines.remove(line);
      } else if (newQuantity <= line.maxQuantity) {
        line.quantity = newQuantity;
      }
    });
  }

  Future<void> _save() async {
    if (_customerId == null) {
      toast(context, 'Please select a customer.');
      return;
    }

    if (_lines.isEmpty) {
      toast(context, 'Please add at least one product.');
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final items = _lines.map((line) {
        return {
          'product_id': line.product.id,
          'quantity': line.quantity,
        };
      }).toList();

      final notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();

      if (_isEditing) {
        await Db.editOrder(
          orderId: widget.order!.id,
          customerId: _customerId!,
          method: _method,
          payment: _pay,
          notes: notes,
          items: items,
        );
      } else {
        await Db.createOrder(
          customerId: _customerId!,
          method: _method,
          payment: _pay,
          notes: notes,
          items: items,
        );
      }

      if (!mounted) return;

      toast(
        context,
        _isEditing
            ? 'Order updated successfully.'
            : 'Order created successfully.',
      );

      Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      toast(context, e.message);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      toast(context, 'Could not save order: $e');
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit order' : 'New order',
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : _loadError != null
              ? _buildLoadError(theme)
              : _buildForm(theme),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.dividerColor,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order total',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            money.format(_total),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : Icon(
                              _isEditing ? Icons.save : Icons.add,
                            ),
                      label: Text(
                        _saving
                            ? 'Saving...'
                            : _isEditing
                                ? 'Save changes'
                                : 'Create order',
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildLoadError(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 54,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                'Unable to load order',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                _loadError ?? 'Something went wrong while loading this order.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForm(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        _sectionTitle(
          'Customer information',
          Icons.person_outline,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _customerId,
          decoration: const InputDecoration(
            labelText: 'Customer',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(),
          ),
          items: _customers.map((customer) {
            return DropdownMenuItem(
              value: customer.id,
              child: Text(
                '${customer.name} (${customer.channel})',
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: _saving
              ? null
              : (value) {
                  setState(() {
                    _customerId = value;
                  });
                },
        ),
        if (_customers.isEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'Add a customer first from the Customers page.',
          ),
        ],
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: _sectionTitle(
                'Order items',
                Icons.shopping_bag_outlined,
              ),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickProduct,
              icon: const Icon(Icons.add),
              label: const Text('Add product'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_lines.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              border: Border.all(
                color: theme.dividerColor,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.shopping_bag_outlined,
                  size: 42,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                const Text('No products added yet.'),
                const SizedBox(height: 4),
                const Text(
                  'Select products to build this order.',
                ),
              ],
            ),
          ),
        ..._lines.map((line) {
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.inventory_2_outlined,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.product.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${money.format(line.product.price)} each',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Subtotal: ${money.format(line.product.price * line.quantity)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            _saving ? null : () => _changeQuantity(line, -1),
                        icon: const Icon(
                          Icons.remove_circle_outline,
                        ),
                      ),
                      Text(
                        '${line.quantity}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: _saving || line.quantity >= line.maxQuantity
                            ? null
                            : () => _changeQuantity(line, 1),
                        icon: const Icon(
                          Icons.add_circle_outline,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 24),
        _sectionTitle(
          'Payment information',
          Icons.payments_outlined,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _method,
          decoration: const InputDecoration(
            labelText: 'Payment method',
            prefixIcon: Icon(Icons.credit_card),
            border: OutlineInputBorder(),
          ),
          items: paymentMethods.map((method) {
            return DropdownMenuItem(
              value: method,
              child: Text(cap(method)),
            );
          }).toList(),
          onChanged: _saving
              ? null
              : (value) {
                  if (value != null) {
                    setState(() {
                      _method = value;
                    });
                  }
                },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _pay,
          decoration: const InputDecoration(
            labelText: 'Payment status',
            prefixIcon: Icon(Icons.receipt_long_outlined),
            border: OutlineInputBorder(),
          ),
          items: paymentStatuses.map((status) {
            return DropdownMenuItem(
              value: status,
              child: Text(cap(status)),
            );
          }).toList(),
          onChanged: _saving
              ? null
              : (value) {
                  if (value != null) {
                    setState(() {
                      _pay = value;
                    });
                  }
                },
        ),
        const SizedBox(height: 24),
        _sectionTitle(
          'Additional information',
          Icons.notes,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          enabled: !_saving,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Order notes',
            hintText: 'Add any additional details...',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(
          icon,
          size: 21,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 9),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
      ],
    );
  }
}
