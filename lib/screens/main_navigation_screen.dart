import '../utils/est_datetime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'customer/home/home_screen.dart';
import 'customer/grocery/grocery_screen.dart';
import 'customer/account/profile_screen.dart';
import '../modules/car_services/screens/customer/car_services_home_screen.dart';
import '../modules/gas/screens/customer/gas_landing_screen.dart';
import '../flight/flight_module.dart';
import '../providers/auth_user/user_provider.dart';
import '../providers/auth_user/auth_provider.dart';
import '../providers/money/wallet_provider.dart';
import '../models/ordering/order_model.dart';
import '../models/ordering/master_order_model.dart';
import '../utils/app_theme.dart';
import '../utils/context_extensions.dart';
import '../utils/friendly_error.dart';
import '../widgets/orders/order_countdown_timer.dart';
import '../widgets/common/ai_fab.dart';
import '../widgets/common/update_prompt.dart';
import '../services/platform/app_update_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:food_driver/config/app_constants.dart';
import '../providers/platform/feature_providers.dart';

class MainNavigationScreen extends ConsumerStatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  ConsumerState<MainNavigationScreen> createState() =>
      _MainNavigationScreenState();
}

class _MainNavigationScreenState extends ConsumerState<MainNavigationScreen> {
  int _selectedIndex = 0;
  bool _redirecting = false;

  /// Tracks which tabs have been visited so we only build them on first access.
  final Set<int> _loadedTabs = {0}; // Home tab loaded immediately

  /// Prompt the app-update check at most once per app session.
  static bool _updateChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePromptUpdate());
  }

  /// Compares the installed version against the server-configured min/latest
  /// versions and shows the update prompt (blocking for a forced update).
  Future<void> _maybePromptUpdate() async {
    if (_updateChecked) return;
    _updateChecked = true;
    try {
      final decision =
          await AppUpdateService(Supabase.instance.client).check();
      if (!mounted) return;
      await showUpdatePromptIfNeeded(context, decision);
    } catch (_) {
      // Never let the update check disrupt the app.
    }
  }

  static const List<Widget> _screens = [
    CustomerHomeScreen(),
    GroceryScreen(),
    OrdersScreen(),
    CarServicesHomeScreen(),
    CustomerProfileScreen(),
    GasLandingScreen(embedded: true),
    FlightModule(),
  ];

  void _showGuestSignInPrompt(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            const Icon(
              Icons.lock_outline_rounded,
              size: 40,
              color: Color(0xFFFF7A1A),
            ),
            const SizedBox(height: 12),
            const Text(
              'Sign in to continue',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Create a free account to access orders, favourites, and more.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  Navigator.pushNamed(context, '/role-selection');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF7A1A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Sign In / Create Account',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(sheetCtx),
              child: const Text('Continue browsing'),
            ),
          ],
        ),
      ),
    );
  }

  static String _dashboardRouteForRole(String role) {
    switch (role) {
      case 'driver':
        return '/driver-dashboard';
      case 'restaurant':
        return '/restaurant-dashboard';
      case 'admin':
        return '/admin-dashboard';
      case 'service_provider':
        return '/car-services/provider';
      case 'laundry_provider':
        return '/laundry/provider-dashboard';
      default:
        return '/role-selection';
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);

    // Authenticated non-customer roles (driver, restaurant, admin) belong on
    // their own dashboards — redirect them immediately.
    if (authState.isAuthenticated) {
      final role = authState.user?.role;
      if (role != null && role != 'user' && role != 'customer') {
        if (!_redirecting) {
          _redirecting = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            Navigator.of(context).pushNamedAndRemoveUntil(
              _dashboardRouteForRole(role),
              (_) => false,
            );
          });
        }
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
    }
    // Unauthenticated (guest) users are allowed through; tabs 0–3 load freely
    // and the profile tab (4) redirects guests to sign-in.

    final userId = ref.watch(currentUserIdProvider);

    // Keep the customer-orders realtime channel alive for the whole app
    // session (not only when the Orders tab is mounted) so newly placed /
    // cancelled orders show up instantly anywhere — Orders tab, AI FAB
    // active-order context, etc.
    if (userId != null) {
      ref.watch(customerOrderRealtimeProvider(userId));
    }

    // Find active orders to pass as context to the AI
    final ordersAsync = userId != null
        ? ref.watch(userOrdersProvider(userId))
        : null;
    final allActiveOrders =
        ordersAsync?.valueOrNull
            ?.where((o) => o.status != 'delivered' && o.status != 'cancelled')
            .toList() ??
        [];
    final activeOrderId = allActiveOrders.length == 1
        ? allActiveOrders.first.id
        : null;

    // Hold the nav until the admin screen-visibility flags have loaded, so a
    // disabled tab never flashes on a cold, slow start. configReady flips true
    // once AppConfigService.load() completes (even if it fails — defaults then
    // apply), so this never sticks. In practice the launch splash covers the
    // load, so this loader is rarely seen.
    if (!ref.watch(configReadyProvider)) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // ── Customer tabs, filtered by admin screen-visibility flags ──
    // A tab whose screen_*_enabled flag is false is removed entirely (not shown
    // to customers), unlike the service "coming soon" state which greys it.
    final l10n = context.l10n;
    final allTabs = <_NavTab>[
      _NavTab(
        0,
        'home',
        _screens[0],
        Icons.home_outlined,
        Icons.home,
        l10n.home,
      ),
      _NavTab(
        1,
        'grocery',
        _screens[1],
        Icons.local_grocery_store_outlined,
        Icons.local_grocery_store,
        l10n.grocery,
        serviceKey: 'grocery',
      ),
      // Gas tab — hidden entirely when the gas service is off (see filter below),
      // so it never needs the "coming soon" grey state (no serviceKey).
      _NavTab(
        5,
        'gas',
        _screens[5],
        Icons.propane_tank_outlined,
        Icons.propane_tank,
        'Gas',
      ),
      _NavTab(
        2,
        'orders',
        _screens[2],
        Icons.receipt_outlined,
        Icons.receipt,
        l10n.orders,
        guestGated: true,
      ),
      _NavTab(
        3,
        'car_services',
        _screens[3],
        Icons.car_repair,
        Icons.car_repair,
        'Services',
        serviceKey: 'car_service',
      ),
      _NavTab(
        6,
        'flight',
        _screens[6],
        Icons.flight_outlined,
        Icons.flight,
        'Flight',
      ),
      _NavTab(
        4,
        'profile',
        _screens[4],
        Icons.account_circle_outlined,
        Icons.account_circle,
        l10n.profile,
        guestGated: true,
      ),
    ];
    final tabs = allTabs.where((t) {
      // The gas tab appears only when the Cooking Gas service is enabled.
      if (t.key == 'gas') return ref.watch(serviceEnabledProvider('gas'));
      return ref.watch(screenEnabledProvider(t.key));
    }).toList();
    if (tabs.isEmpty) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'The app is temporarily unavailable. Please check back soon.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final sel = _selectedIndex.clamp(0, tabs.length - 1);
    _loadedTabs.add(tabs[sel].originalIndex);
    final groceryEnabled = ref.watch(serviceEnabledProvider('grocery'));
    final carEnabled = ref.watch(serviceEnabledProvider('car_service'));

    return Scaffold(
      // Not on Home. Home has its own concierge button next to the delivery
      // address, and a floating robot on top of it was a second AI entry
      // point competing with the first — as well as covering the last card of
      // the services row. The other tabs keep it.
      floatingActionButton: tabs[sel].key == 'home'
          ? null
          : AiFab(
              role: 'customer',
              orderId: activeOrderId,
              activeOrders: allActiveOrders.isNotEmpty ? allActiveOrders : null,
            ),
      body: IndexedStack(
        index: sel,
        children: [
          for (final t in tabs)
            _loadedTabs.contains(t.originalIndex)
                ? t.screen
                : const SizedBox.shrink(),
        ],
      ),
      // A BottomNavigationBar needs >= 2 items; if the admin hid all but one
      // tab, show that single screen with no bar rather than crash.
      bottomNavigationBar: tabs.length < 2
          ? null
          : BottomNavigationBar(
              currentIndex: sel,
              onTap: (index) {
                final tab = tabs[index];
                if (tab.guestGated && !authState.isAuthenticated) {
                  _showGuestSignInPrompt(context);
                  return;
                }
                if (tab.serviceKey != null) {
                  final on = tab.serviceKey == 'grocery'
                      ? groceryEnabled
                      : carEnabled;
                  if (!on) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('${tab.label} is coming soon!'),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                }
                // The flight module is a self-contained world with its own
                // bottom nav; open it full-screen rather than inside the
                // IndexedStack (which would stack two nav bars). Back returns
                // to the customer app, and the current tab stays selected.
                if (tab.key == 'flight') {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FlightModule(),
                    ),
                  );
                  return;
                }
                // Opening the Orders tab: force a fresh fetch so the list can
                // never show a stale status (e.g. "Preparing" for an order that
                // was already delivered while a realtime event was missed). The
                // list provider is keepAlive-cached, so without this it only
                // updates on live realtime events, which can be dropped if the
                // app was backgrounded when the status changed.
                if (tab.key == 'orders' && userId != null) {
                  ref.invalidate(userOrdersProvider(userId));
                  ref.invalidate(customerMasterOrdersProvider(userId));
                }
                ref.read(currentTabIndexProvider.notifier).state = index;
                setState(() {
                  _loadedTabs.add(tab.originalIndex);
                  _selectedIndex = index;
                });
              },
              type: BottomNavigationBarType.fixed,
              backgroundColor: context.theme.cardColor,
              selectedItemColor: AppTheme.primaryColor,
              unselectedItemColor: context.colors.onSurfaceVariant,
              items: [
                for (final t in tabs)
                  BottomNavigationBarItem(
                    icon:
                        (t.serviceKey != null &&
                            !(t.serviceKey == 'grocery'
                                ? groceryEnabled
                                : carEnabled))
                        ? Stack(
                            clipBehavior: Clip.none,
                            children: [Icon(t.icon), _ComingSoonDot()],
                          )
                        : Icon(t.icon),
                    activeIcon: Icon(t.activeIcon),
                    label: t.label,
                  ),
              ],
            ),
    );
  }
}

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUserId = ref.watch(currentUserIdProvider);

    if (currentUserId == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.orders),
          centerTitle: true,
          elevation: 0,
        ),
        body: const Center(child: Text('Please log in to see your orders')),
      );
    }

    final ordersAsync = ref.watch(userOrdersProvider(currentUserId));
    final masterOrdersAsync = ref.watch(
      customerMasterOrdersProvider(currentUserId),
    );

    ref.watch(customerOrderRealtimeProvider(currentUserId));
    ref.watch(masterOrderRealtimeProvider(currentUserId));

    final isLoading = ordersAsync.isLoading || masterOrdersAsync.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.orders),
        centerTitle: true,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(userOrdersProvider(currentUserId));
          ref.invalidate(customerMasterOrdersProvider(currentUserId));
          await Future.wait([
            ref.read(userOrdersProvider(currentUserId).future),
            ref.read(customerMasterOrdersProvider(currentUserId).future),
          ]);
        },
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : ordersAsync.hasError
            ? Center(child: Text(friendlyError(ordersAsync.error!)))
            : _buildBody(
                context,
                ref,
                orders: ordersAsync.valueOrNull ?? [],
                masterOrders: masterOrdersAsync.valueOrNull ?? [],
              ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref, {
    required List orders,
    required List<MasterOrder> masterOrders,
  }) {
    final masterOrderIds = masterOrders.map((m) => m.id).toSet();

    // Exclude multi-restaurant sub-orders whose master order is already shown
    final filteredOrders = orders.where((o) {
      return !(o.isMultiRestaurant == true &&
          o.orderGroupId != null &&
          masterOrderIds.contains(o.orderGroupId));
    }).toList();

    final activeSingle = filteredOrders
        .where(
          (o) => !['delivered', 'cancelled'].contains((o as dynamic).status),
        )
        .toList();
    final pastSingle = filteredOrders
        .where(
          (o) => ['delivered', 'cancelled'].contains((o as dynamic).status),
        )
        .toList();

    final activeMaster = masterOrders.where((m) => m.isActive).toList();
    final pastMaster = masterOrders.where((m) => !m.isActive).toList();

    final hasActive = activeSingle.isNotEmpty || activeMaster.isNotEmpty;
    final hasPast = pastSingle.isNotEmpty || pastMaster.isNotEmpty;

    if (!hasActive && !hasPast) {
      return ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 64,
                    color: Colors.grey[300],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No orders yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your order history will appear here',
                    style: TextStyle(color: Colors.grey[700]),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasActive) ...[
            const Text(
              'Active Orders',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...activeMaster.map((m) => _MasterOrderCard(masterOrder: m)),
            ...activeSingle.map((o) {
              final order = o as Order;
              final isCancellable = const {
                'draft',
                'pending',
                'confirmed',
                'accepted',
                'preparing',
              }.contains(order.status);
              return _OrderCard(
                // Canonical order id, matching the rest of the app / receipts.
                orderId: '#${order.id.substring(0, 8).toUpperCase()}',
                status: order.status.replaceAll('_', ' '),
                date: DateFormat('MMM d, h:mm a').format(toJamaicaOf(order.orderedAt)),
                total:
                    '${AppConstants.currencySymbol}${order.totalAmount.toStringAsFixed(2)}',
                itemCount: order.items.length,
                statusColor: _getStatusColor(order.status),
                orderedAt: order.orderedAt,
                estimatedPrepMinutes: order.estimatedPrepMinutes,
                scheduledFor: order.scheduledFor,
                isActive: true,
                onTap: () => Navigator.pushNamed(
                  context,
                  '/order-tracking',
                  arguments: order.id,
                ),
                onCancel: isCancellable
                    ? () => _confirmCancel(context, ref, order)
                    : null,
              );
            }),
            const SizedBox(height: 24),
          ],
          if (hasPast) ...[
            const Text(
              'Past Orders',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...pastMaster.map((m) => _MasterOrderCard(masterOrder: m)),
            ...pastSingle.map(
              (o) => _OrderCard(
                orderId: '#${(o as dynamic).id.substring(0, 8).toUpperCase()}',
                status: o.status.replaceAll('_', ' '),
                date: DateFormat('MMM d, h:mm a').format(toJamaicaOf(o.orderedAt)),
                total:
                    '${AppConstants.currencySymbol}${o.totalAmount.toStringAsFixed(2)}',
                itemCount: o.items.length,
                statusColor: _getStatusColor(o.status),
                onTap: () => Navigator.pushNamed(
                  context,
                  '/order-tracking',
                  arguments: o.id,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      case 'preparing':
        return Colors.orange;
      case 'out_for_delivery':
      case 'picked_up':
        return Colors.blue;
      default:
        return Colors.amber;
    }
  }

  void _confirmCancel(BuildContext context, WidgetRef ref, Order order) {
    final isWalletPayment = order.paymentMethod == 'wallet';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Order?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cancellation within 5 minutes is free.\n'
              'After 5 minutes a \$1.00 cancellation fee applies.',
            ),
            if (isWalletPayment) ...[
              const SizedBox(height: 10),
              const Text(
                'Your refund will be returned to your wallet balance.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Keep Order'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final userId = ref.read(currentUserIdProvider);
                await ref
                    .read(walletNotifierProvider.notifier)
                    .cancelOrder(
                      order.id,
                      refundMethod: isWalletPayment ? 'wallet' : null,
                    );
                if (userId != null) ref.invalidate(userOrdersProvider(userId));
                if (userId != null)
                  ref.invalidate(customerMasterOrdersProvider(userId));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isWalletPayment
                            ? 'Order cancelled. Refund sent to your wallet.'
                            : 'Order cancelled.',
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed to cancel: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final String orderId;
  final String status;
  final String date;
  final String total;
  final int itemCount;
  final Color statusColor;
  final VoidCallback onTap;
  final VoidCallback? onCancel;
  final DateTime? orderedAt;
  final int? estimatedPrepMinutes;
  final DateTime? scheduledFor;
  final bool isActive;

  const _OrderCard({
    required this.orderId,
    required this.status,
    required this.date,
    required this.total,
    required this.itemCount,
    required this.statusColor,
    required this.onTap,
    this.onCancel,
    this.orderedAt,
    this.estimatedPrepMinutes,
    this.scheduledFor,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Main content ──
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      status == 'delivered'
                          ? Icons.check_circle
                          : status == 'cancelled'
                          ? Icons.cancel
                          : Icons.receipt,
                      size: 30,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order $orderId',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$itemCount items · $date',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              color: statusColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        total,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      if (isActive && orderedAt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: OrderCountdownTimer(
                            orderedAt: orderedAt!,
                            estimatedMinutes: estimatedPrepMinutes,
                            scheduledFor: scheduledFor,
                            compact: true,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Cancel button ──
            if (onCancel != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: OutlinedButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.cancel_outlined, size: 15),
                  label: const Text('Cancel Order'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MasterOrderCard extends StatelessWidget {
  final MasterOrder masterOrder;
  const _MasterOrderCard({required this.masterOrder});

  static String _masterStatusLabel(String status) {
    switch (status) {
      case 'partially_cancelled':
        return 'PART CANCELLED';
      case 'out_for_delivery':
        return 'DELIVERING';
      case 'ready_for_pickup':
        return 'READY';
      default:
        return status.replaceAll('_', ' ').toUpperCase();
    }
  }

  Color get _statusColor {
    switch (masterOrder.status) {
      case 'delivered':
        return Colors.green;
      case 'cancelled':
      case 'partially_cancelled':
        return Colors.red;
      case 'out_for_delivery':
        return Colors.blue;
      case 'preparing':
        return Colors.orange;
      default:
        return AppTheme.primaryColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _statusColor;
    final currency = AppConstants.currencySymbol;
    final date = DateFormat('MMM d, h:mm a').format(toJamaicaOf(masterOrder.createdAt));
    final itemCount =
        masterOrder.restaurantOrders?.fold<int>(
          0,
          (s, ro) => s + (ro.items?.length ?? 0),
        ) ??
        0;
    final restCount = masterOrder.restaurantCount;

    return GestureDetector(
      onTap: () => Navigator.pushNamed(
        context,
        '/multi-order-detail',
        arguments: masterOrder.id,
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.store_mall_directory_rounded,
                    size: 28,
                    color: color,
                  ),
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.deepOrange,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '$restCount',
                        style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Multi-Restaurant Order',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$itemCount items · $restCount restaurants · $date',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _masterStatusLabel(masterOrder.status),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '$currency${masterOrder.totalAmount.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

// Small orange dot shown on bottom-nav icons when a service is disabled
class _ComingSoonDot extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: -2,
      right: -4,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: Colors.orange.shade600,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1),
        ),
      ),
    );
  }
}

/// One customer bottom-nav tab. `originalIndex` is its position in the fixed
/// _screens list (stable regardless of which tabs are hidden), used to key the
/// lazy-load set so hiding a tab never reshuffles which screens are built.
class _NavTab {
  const _NavTab(
    this.originalIndex,
    this.key,
    this.screen,
    this.icon,
    this.activeIcon,
    this.label, {
    this.serviceKey,
    this.guestGated = false,
  });

  final int originalIndex;
  final String key;
  final Widget screen;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String? serviceKey; // grocery / car_service -> "coming soon" behaviour
  final bool guestGated; // requires sign-in (Orders, Profile)
}
