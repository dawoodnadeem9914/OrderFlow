import 'dart:async';

import 'package:flutter/material.dart';

import '../services/db.dart';
import '../utils.dart';

/// In-app notifications for owners and customers.
///
/// Notifications are created by the database (new orders, status and
/// payment changes). The list updates live through Supabase Realtime,
/// and RLS means each user only ever receives their own.
class NotificationsScreen extends StatefulWidget {
  /// true when opened as its own page (customer); false when shown
  /// inside the owner's navigation (no back arrow needed).
  final bool showAppBar;

  const NotificationsScreen({super.key, this.showAppBar = true});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _navy = Color(0xFF14243A);
  static const _teal = Color(0xFF0F8B83);
  static const _muted = Color(0xFF718096);

  late Stream<List<Map<String, dynamic>>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = Db.notificationsStream();
  }

  void _reconnect() {
    setState(() => _stream = Db.notificationsStream());
  }

  Future<void> _markAllRead() async {
    try {
      await Db.markNotificationsRead();
    } catch (e) {
      if (mounted) toast(context, Db.errorMessage(e));
    }
  }

  Future<void> _markRead(Map<String, dynamic> n) async {
    if (n['read_at'] != null) return;

    try {
      await Db.markNotificationsRead([n['id'].toString()]);
    } catch (_) {
      // Not important enough to show an error.
    }
  }

  IconData _iconFor(String title) {
    final t = title.toLowerCase();
    if (t.startsWith('new order')) return Icons.shopping_bag_outlined;
    if (t.startsWith('payment')) return Icons.payments_outlined;
    if (t.contains('cancelled')) return Icons.cancel_outlined;
    if (t.contains('ready')) return Icons.inventory_2_outlined;
    if (t.contains('shipped')) return Icons.local_shipping_outlined;
    if (t.contains('completed')) return Icons.check_circle_outline;
    return Icons.notifications_none_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const [];
        final unread = rows.where((n) => n['read_at'] == null).length;

        final markAllButton = TextButton.icon(
          onPressed: unread == 0 ? null : _markAllRead,
          icon: const Icon(Icons.done_all_rounded, size: 18),
          label: const Text('Mark all read'),
        );

        final Widget body;

        if (snapshot.hasError) {
          body = Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 52),
                  const SizedBox(height: 12),
                  const Text('Could not load notifications.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _reconnect,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
                ],
              ),
            ),
          );
        } else if (!snapshot.hasData) {
          body = const Center(child: CircularProgressIndicator());
        } else if (rows.isEmpty) {
          body = const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.notifications_none_rounded, size: 60),
                SizedBox(height: 12),
                Text(
                  'No notifications yet',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text('Order updates will appear here.'),
              ],
            ),
          );
        } else {
          body = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) => _buildTile(rows[i]),
              ),
            ),
          );
        }

        if (widget.showAppBar) {
          return Scaffold(
            appBar: AppBar(
              title: Text(
                unread == 0 ? 'Notifications' : 'Notifications ($unread)',
              ),
              actions: [markAllButton],
            ),
            body: body,
          );
        }

        // Inside the owner's navigation: simple page header instead.
        return Scaffold(
          backgroundColor: const Color(0xFFF3F6FA),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Notifications',
                              style: TextStyle(
                                color: _navy,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              unread == 0
                                  ? 'You are all caught up'
                                  : '$unread unread',
                              style: const TextStyle(color: _muted),
                            ),
                          ],
                        ),
                      ),
                      markAllButton,
                    ],
                  ),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTile(Map<String, dynamic> n) {
    final unread = n['read_at'] == null;
    final title = (n['title'] ?? '').toString();
    final created = DateTime.tryParse((n['created_at'] ?? '').toString());

    return Material(
      color: unread ? const Color(0xFFE9F7F4) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _markRead(n),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: unread ? _teal : const Color(0xFFEFF2F6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _iconFor(title),
                  color: unread ? Colors.white : _muted,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: _navy,
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text((n['body'] ?? '').toString()),
                    if (created != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        dateFmt.format(created.toLocal()),
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
              if (unread)
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.only(top: 6, left: 8),
                  decoration: const BoxDecoration(
                    color: _teal,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps a live count of MY unread notifications (for badges).
/// Call [dispose] when the screen using it is disposed.
class UnreadNotificationsCounter {
  final ValueNotifier<int> count = ValueNotifier<int>(0);
  StreamSubscription<List<Map<String, dynamic>>>? _sub;

  void start() {
    _sub?.cancel();
    _sub = Db.notificationsStream().listen(
      (rows) => count.value = rows.where((n) => n['read_at'] == null).length,
      onError: (_) {}, // badge is optional; ignore connection errors
    );
  }

  void dispose() {
    _sub?.cancel();
    count.dispose();
  }
}

/// Bell icon with the number of unread notifications.
class NotificationsBell extends StatelessWidget {
  final ValueNotifier<int> unread;
  final VoidCallback onPressed;
  final Color? color;

  const NotificationsBell({
    super.key,
    required this.unread,
    required this.onPressed,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: unread,
      builder: (context, count, _) => IconButton(
        tooltip: 'Notifications',
        onPressed: onPressed,
        icon: Badge(
          label: Text(count > 99 ? '99+' : '$count'),
          isLabelVisible: count > 0,
          child: Icon(Icons.notifications_none_rounded, color: color),
        ),
      ),
    );
  }
}
