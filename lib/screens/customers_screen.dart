import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../services/db.dart';
import '../utils.dart';
import 'orders_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  late Future<List<Customer>> _f;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _f = Db.customers();
  }

  // Refresh the customer list safely.
  void _reload() {
    setState(() {
      _f = Db.customers();
    });
  }

  Future<void> _edit([Customer? c]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomerForm(customer: c),
    );

    if (!mounted) return;

    if (saved == true) {
      _reload();
    }
  }

  Future<void> _delete(Customer c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete ${c.name}?'),
        content: const Text(
          'Are you sure you want to delete this customer?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    try {
      await Db.deleteCustomer(c.id);

      if (!mounted) return;
      _reload();
      toast(context, 'Customer deleted successfully.');
    } on PostgrestException catch (e) {
      if (!mounted) return;

      toast(
        context,
        e.code == '23503'
            ? 'This customer has orders and cannot be deleted.'
            : e.message,
      );
    } catch (e) {
      if (!mounted) return;
      toast(context, 'Delete failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers'),
        actions: [
          IconButton(
            tooltip: 'Refresh customers',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'customersAddFab',
        tooltip: 'Add customer',
        onPressed: () => _edit(),
        child: const Icon(Icons.person_add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or phone',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                setState(() {
                  _q = v.toLowerCase().trim();
                });
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Customer>>(
              future: _f,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 42,
                          ),
                          const SizedBox(height: 12),
                          const Text('Could not load customers.'),
                          const SizedBox(height: 8),
                          Text(
                            '${snap.error}',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final customers = snap.data ?? [];

                final list = customers.where((c) {
                  return c.name.toLowerCase().contains(_q) ||
                      (c.phone ?? '').toLowerCase().contains(_q);
                }).toList();

                if (list.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _q.isEmpty ? Icons.people_outline : Icons.search_off,
                          size: 52,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _q.isEmpty
                              ? 'No customers yet.'
                              : 'No matching customers found.',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (_q.isEmpty) ...[
                          const SizedBox(height: 8),
                          const Text('Add your first customer to get started.'),
                        ],
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    final future = Db.customers();
                    setState(() {
                      _f = future;
                    });
                    await future;
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 90),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final c = list[i];

                      return ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            c.name.isNotEmpty ? c.name[0].toUpperCase() : '?',
                          ),
                        ),
                        title: Text(c.name),
                        subtitle: Text([
                          c.channel,
                          if ((c.phone ?? '').isNotEmpty) c.phone!,
                        ].join(' - ')),
                        onTap: () => _edit(c),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Order history',
                              icon: const Icon(Icons.history),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => OrdersScreen(
                                      customerId: c.id,
                                      title: '${c.name} - orders',
                                    ),
                                  ),
                                );
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(c),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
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
  final _key = GlobalKey<FormState>();

  late final _name = TextEditingController(
    text: widget.customer?.name,
  );

  late final _phone = TextEditingController(
    text: widget.customer?.phone,
  );

  late final _address = TextEditingController(
    text: widget.customer?.address,
  );

  late String _channel = channels.contains(widget.customer?.channel)
      ? widget.customer!.channel
      : channels.first;

  bool _saving = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;

    setState(() {
      _saving = true;
    });

    try {
      await Db.saveCustomer(
        id: widget.customer?.id,
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        address: _address.text.trim(),
        channel: _channel,
      );

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      toast(context, 'Save failed: $e');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.customer == null ? 'New customer' : 'Edit customer',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _address,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _channel,
                decoration: const InputDecoration(
                  labelText: 'Order channel',
                  border: OutlineInputBorder(),
                ),
                items: channels
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (v) {
                        if (v != null) {
                          setState(() {
                            _channel = v;
                          });
                        }
                      },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
