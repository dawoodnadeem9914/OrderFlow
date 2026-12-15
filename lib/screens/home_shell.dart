import 'package:flutter/material.dart';

import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'invitations_screen.dart';
import 'invoices_screen.dart';
import 'notifications_screen.dart';
import 'orders_screen.dart';
import 'products_screen.dart';
import 'reports_screen.dart';
import 'shop_settings_screen.dart';
import 'stock_history_screen.dart';

const Color _navy = Color(0xFF172B4D);
const Color _teal = Color(0xFF0F9D8A);
const Color _background = Color(0xFFF4F6FA);
const Color _muted = Color(0xFF8993A4);
const Color _selectedBackground = Color(0xFFE6F6F2);
const Color _border = Color(0xFFE8EDF3);

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  final GlobalKey<StockHistoryScreenState> _stockHistoryKey =
      GlobalKey<StockHistoryScreenState>();

  late final List<Widget> _pages = [
    const DashboardScreen(),
    const OrdersScreen(),
    const InvoicesScreen(),
    const ProductsScreen(),
    StockHistoryScreen(key: _stockHistoryKey),
    const ReportsScreen(),
    const CustomersScreen(),
    const ShopSettingsScreen(),
    const InvitationsScreen(),
    const NotificationsScreen(showAppBar: false),
  ];

  /// First "shop" item (a divider is drawn above it in the side menu).
  static const _shopSectionIndex = 7;

  /// Index of the Notifications page in [_pages] / [_items].
  static const _notificationsIndex = 9;

  /// Live unread count for the badge.
  final UnreadNotificationsCounter _unread = UnreadNotificationsCounter();

  @override
  void initState() {
    super.initState();
    _unread.start();
  }

  @override
  void dispose() {
    _unread.dispose();
    super.dispose();
  }

  /// Small red number shown next to "Notifications".
  Widget _unreadBadge() {
    return ValueListenableBuilder<int>(
      valueListenable: _unread.count,
      builder: (context, count, _) => count == 0
          ? const SizedBox.shrink()
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFD75E70),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }

  final List<_NavigationItem> _items = const [
    _NavigationItem(
      label: 'Dashboard',
      icon: Icons.grid_view_rounded,
      selectedIcon: Icons.grid_view_rounded,
    ),
    _NavigationItem(
      label: 'Orders',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long_rounded,
    ),
    _NavigationItem(
      label: 'Invoices',
      icon: Icons.request_quote_outlined,
      selectedIcon: Icons.request_quote_rounded,
    ),
    _NavigationItem(
      label: 'Products',
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2_rounded,
    ),
    _NavigationItem(
      label: 'Stock History',
      icon: Icons.history_outlined,
      selectedIcon: Icons.history_rounded,
    ),
    _NavigationItem(
      label: 'Reports',
      icon: Icons.analytics_outlined,
      selectedIcon: Icons.analytics_rounded,
    ),
    _NavigationItem(
      label: 'Customers',
      icon: Icons.people_outline_rounded,
      selectedIcon: Icons.people_rounded,
    ),
    _NavigationItem(
      label: 'Shop settings',
      icon: Icons.storefront_outlined,
      selectedIcon: Icons.storefront_rounded,
    ),
    _NavigationItem(
      label: 'Invitations',
      icon: Icons.person_add_alt_outlined,
      selectedIcon: Icons.person_add_alt_1_rounded,
    ),
    _NavigationItem(
      label: 'Notifications',
      icon: Icons.notifications_none_rounded,
      selectedIcon: Icons.notifications_rounded,
    ),
  ];

  void _selectPage(int index) {
    setState(() {
      _selectedIndex = index;
    });

    // Reload stock movements whenever the user opens the Stock History page.
    if (index == 4) {
      _stockHistoryKey.currentState?.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 1000;
        final isTablet = constraints.maxWidth >= 650;

        return Scaffold(
          backgroundColor: _background,
          body: Row(
            children: [
              if (isDesktop)
                _buildDesktopSidebar()
              else if (isTablet)
                _buildTabletNavigation(),
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: _pages,
                ),
              ),
            ],
          ),
          bottomNavigationBar: isTablet ? null : _buildMobileNavigation(),
        );
      },
    );
  }

  int get _mobileSelectedIndex {
    if (_selectedIndex == 0) return 0;
    if (_selectedIndex == 1) return 1;
    if (_selectedIndex == 3) return 2;
    return 3;
  }

  void _onMobileDestinationSelected(int index) {
    switch (index) {
      case 0:
        _selectPage(0);
        break;
      case 1:
        _selectPage(1);
        break;
      case 2:
        _selectPage(3);
        break;
      case 3:
        _showMoreMenu();
        break;
    }
  }

  void _showMoreMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        const moreItems = [2, 4, 5, 6, 7, 8, _notificationsIndex];

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
              const Text(
                'More sections',
                style: TextStyle(
                  color: _navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              ...moreItems.map((index) {
                final item = _items[index];
                final selected = _selectedIndex == index;

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: selected ? _selectedBackground : _background,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      selected ? item.selectedIcon : item.icon,
                      color: selected ? _teal : _muted,
                      size: 21,
                    ),
                  ),
                  title: Text(
                    item.label,
                    style: TextStyle(
                      color: selected ? _teal : _navy,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (index == _notificationsIndex) _unreadBadge(),
                      const SizedBox(width: 6),
                      selected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: _teal,
                            )
                          : const Icon(
                              Icons.chevron_right_rounded,
                              color: _muted,
                            ),
                    ],
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _selectPage(index);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileNavigation() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: _border),
        ),
      ),
      child: NavigationBar(
        height: 68,
        backgroundColor: Colors.white,
        elevation: 0,
        selectedIndex: _mobileSelectedIndex,
        onDestinationSelected: _onMobileDestinationSelected,
        indicatorColor: _selectedBackground,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(
            icon: Icon(_items[0].icon, size: 21),
            selectedIcon: const Icon(
              Icons.grid_view_rounded,
              color: _teal,
              size: 21,
            ),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(_items[1].icon, size: 21),
            selectedIcon: const Icon(
              Icons.receipt_long_rounded,
              color: _teal,
              size: 21,
            ),
            label: 'Orders',
          ),
          NavigationDestination(
            icon: Icon(_items[3].icon, size: 21),
            selectedIcon: const Icon(
              Icons.inventory_2_rounded,
              color: _teal,
              size: 21,
            ),
            label: 'Products',
          ),
          const NavigationDestination(
            icon: Icon(Icons.more_horiz_rounded, size: 23),
            selectedIcon: Icon(
              Icons.more_horiz_rounded,
              color: _teal,
              size: 23,
            ),
            label: 'More',
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopSidebar() {
    return Container(
      width: 250,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          right: BorderSide(color: _border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 30),
          _buildBrand(),
          const SizedBox(height: 43),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 25),
            child: Text(
              'WORKSPACE',
              style: TextStyle(
                fontSize: 10,
                color: _muted,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 13),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: _items.length,
              itemBuilder: (context, index) {
                if (index != _shopSectionIndex) {
                  return _buildSidebarItem(index);
                }

                // Divider + label between business pages and shop pages
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(25, 14, 25, 8),
                      child: Text(
                        'SHOP',
                        style: TextStyle(
                          fontSize: 10,
                          color: _muted,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                    _buildSidebarItem(index),
                  ],
                );
              },
            ),
          ),
          _buildWorkspaceFooter(),
        ],
      ),
    );
  }

  Widget _buildBrand() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: _teal,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.shopping_bag_rounded,
              color: Colors.white,
              size: 23,
            ),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'OrderFlow',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: _navy,
                  letterSpacing: -0.6,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'BUSINESS MANAGEMENT',
                style: TextStyle(
                  fontSize: 8,
                  color: _muted,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkspaceFooter() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: _teal,
            size: 19,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'OrderFlow Workspace',
                  style: TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Business management',
                  style: TextStyle(
                    color: _muted,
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

  Widget _buildSidebarItem(int index) {
    final item = _items[index];
    final selected = _selectedIndex == index;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
      child: Material(
        color: selected ? _selectedBackground : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => _selectPage(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
            child: Row(
              children: [
                Icon(
                  selected ? item.selectedIcon : item.icon,
                  size: 20,
                  color: selected ? _teal : _muted,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      color: selected ? _teal : _navy,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (index == _notificationsIndex) ...[
                  _unreadBadge(),
                  const SizedBox(width: 6),
                ],
                if (selected)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: _teal,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabletNavigation() {
    return Container(
      width: 96,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          right: BorderSide(color: _border),
        ),
      ),
      child: NavigationRail(
        backgroundColor: Colors.white,
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectPage,
        labelType: NavigationRailLabelType.all,
        indicatorColor: _selectedBackground,
        selectedIconTheme: const IconThemeData(color: _teal),
        unselectedIconTheme: const IconThemeData(color: _muted),
        selectedLabelTextStyle: const TextStyle(
          color: _teal,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
        unselectedLabelTextStyle: const TextStyle(
          color: _muted,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
        leading: Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 28),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _teal,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shopping_bag_rounded,
              color: Colors.white,
            ),
          ),
        ),
        destinations: _items.map((item) {
          return NavigationRailDestination(
            icon: Icon(item.icon),
            selectedIcon: Icon(item.selectedIcon),
            label: Text(item.label),
          );
        }).toList(),
      ),
    );
  }
}

class _NavigationItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _NavigationItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}
