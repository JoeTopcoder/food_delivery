import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../utils/est_datetime.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import '../../../config/supabase_config.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../providers/comms/chat_provider.dart';
import '../finance/admin_wallet_history_screen.dart';
import '../../../widgets/orders/order_countdown_timer.dart';
import '../../../widgets/orders/order_status_timeline.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../widgets/common/app_cached_image.dart';
import '../../restaurant/orders/order_picking_screen.dart';
import 'package:food_driver/config/app_constants.dart';
import '../finance/admin_wallet_adjust_sheet.dart';
import '../../../modules/gas/providers/gas_providers.dart';
import '../../../modules/gas/models/gas_models.dart';

/// Opens the device dialer to call a number locally (e.g. the order's
/// restaurant). Strips formatting to digits/+ so the tel: URI is valid.
Future<void> _dialPhone(BuildContext context, String phone) async {
  final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (cleaned.isEmpty) return;
  try {
    final ok = await launchUrl(Uri(scheme: 'tel', path: cleaned),
        mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      AppSnackbar.error(context, 'Could not open the dialer');
    }
  } catch (_) {
    if (context.mounted) AppSnackbar.error(context, 'Could not open the dialer');
  }
}

/// Realtime listener that auto-refreshes admin orders on any change.
final _adminOrderRealtimeProvider = Provider.autoDispose<void>((ref) {
  final channel = SupabaseConfig.client
      .channel('admin_all_orders')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'orders',
        callback: (_) => ref.invalidate(_adminAllOrdersProvider),
      )
      .subscribe();
  ref.onDispose(() => SupabaseConfig.client.removeChannel(channel));
});

/// Provider that fetches all orders with restaurant name joined.
final _adminAllOrdersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final data = await SupabaseConfig.client
          .from('orders')
          // Disambiguate the users embed: `orders` has two FKs to `users`
          // (user_id = customer, student_id = student-verification link), so
          // PostgREST needs the explicit relationship or the query errors.
          .select(
            '*, restaurants(name, store_type, is_fast_food, phone), '
            'users!orders_user_id_fkey(name, email, phone), '
            // Assigned rider: orders.driver_id -> drivers -> users(name, phone)
            'driver:drivers!orders_driver_id_fkey(id, vehicle_type, '
            'user:users(name, phone))',
          )
          // `*` already includes the stage timestamp columns (confirmed_at,
          // preparing_started_at, ready_at, picked_up_at, on_the_way_at,
          // delivered_at, cancelled_at) used by the status timeline.
          .order('ordered_at', ascending: false)
          .limit(200);
      return List<Map<String, dynamic>>.from(data as List);
    });

/// Provider for available verified drivers (used by assign-rider sheet).
final _availableDriversProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final rawDrivers = await SupabaseConfig.client
          .from('drivers')
          .select(
            'id, user_id, vehicle_type, vehicle_number, rating, completed_deliveries',
          )
          .eq('is_available', true)
          .eq('is_verified', true)
          .order('rating', ascending: false);
      final drivers = List<Map<String, dynamic>>.from(rawDrivers as List);
      if (drivers.isEmpty) return drivers;
      final userIds = drivers
          .map((d) => d['user_id'] as String?)
          .whereType<String>()
          .toList();
      final rawUsers = await SupabaseConfig.client
          .from('users')
          .select('id, name, phone')
          .inFilter('id', userIds);
      final userMap = <String, Map<String, dynamic>>{
        for (final u in (rawUsers as List))
          (u as Map<String, dynamic>)['id'] as String: u,
      };
      return drivers
          .map(
            (d) => <String, dynamic>{
              ...d,
              'user': userMap[d['user_id'] as String? ?? ''],
            },
          )
          .toList();
    });

class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  // Vertical filter: 'all' | 'food' | 'grocery'. Separates grocery orders from
  // regular food orders on top of the status tabs.
  String _typeFilter = 'all';

  static const _tabs = ['All', 'Pending', 'Active', 'Delivered', 'Cancelled'];

  /// Whether an order belongs to the grocery vertical (its store is a grocery
  /// store). Non-grocery = regular food order.
  static bool _isGroceryOrder(Map<String, dynamic> o) {
    final st = (o['restaurants'] as Map?)?['store_type']?.toString();
    return st == 'grocery' || st == 'both';
  }

  /// Whether an order's store is flagged as fast food (KFC, Church's, Bubble
  /// Chick, etc.).
  static bool _isFastFood(Map<String, dynamic> o) =>
      (o['restaurants'] as Map?)?['is_fast_food'] == true;

  static bool _isActiveStatus(Map<String, dynamic> o) =>
      !_terminalStatuses.contains((o['status'] ?? '').toString());

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(_adminAllOrdersProvider);
  }

  // Completed/closed orders — excluded from the "All" tab so it shows only
  // active, in-progress orders.
  static const _terminalStatuses = {
    'delivered', 'completed', 'cancelled', 'rejected', 'declined',
    'failed', 'refunded', 'expired',
  };

  /// Whether [ts] falls on today, by the device's local clock. Used so the
  /// Delivered/Cancelled tabs reset to 0 at local midnight (12 AM) each day.
  static bool _isToday(dynamic ts) {
    if (ts == null) return false;
    final dt = DateTime.tryParse(ts.toString())?.toLocal();
    if (dt == null) return false;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day); // local 12 AM
    return !dt.isBefore(startOfToday);
  }

  List<String> _statusesForTab(int index) {
    switch (index) {
      case 1:
        return ['pending'];
      case 2:
        return ['confirmed', 'preparing', 'ready', 'picked_up', 'out_for_delivery'];
      case 3:
        return ['delivered'];
      case 4:
        return ['cancelled'];
      default:
        return [];
    }
  }

  List<Map<String, dynamic>> _filter(
    List<Map<String, dynamic>> orders,
    int tabIndex,
  ) {
    var filtered = orders;

    // Vertical filter: food / grocery / fast food / regular / ready / no driver
    switch (_typeFilter) {
      case 'grocery':
        filtered = filtered.where(_isGroceryOrder).toList();
        break;
      case 'food':
        filtered = filtered.where((o) => !_isGroceryOrder(o)).toList();
        break;
      case 'fast_food':
        filtered = filtered.where(_isFastFood).toList();
        break;
      case 'regular':
        // Regular food = non-grocery, non-fast-food.
        filtered = filtered
            .where((o) => !_isGroceryOrder(o) && !_isFastFood(o))
            .toList();
        break;
      case 'ready':
        filtered =
            filtered.where((o) => (o['status'] ?? '').toString() == 'ready').toList();
        break;
      case 'no_driver':
        filtered = filtered
            .where((o) => o['driver_id'] == null && _isActiveStatus(o))
            .toList();
        break;
    }

    // Tab filter
    final statuses = _statusesForTab(tabIndex);
    if (statuses.isNotEmpty) {
      filtered = filtered.where((o) => statuses.contains(o['status'])).toList();
    } else if (tabIndex == 0) {
      // "All" shows only active (in-progress) orders — everything except the
      // terminal statuses. Excluding (rather than listing active statuses) keeps
      // any intermediate status visible without needing to enumerate them.
      filtered = filtered.where(_isActiveStatus).toList();
    }

    // Delivered / Cancelled tabs reset daily: only show orders that reached that
    // state during the current Jamaica day, so both read 0 at the start of a day.
    if (tabIndex == 3) {
      filtered = filtered
          .where((o) => _isToday(o['delivered_at'] ?? o['ordered_at']))
          .toList();
    } else if (tabIndex == 4) {
      filtered = filtered
          .where((o) => _isToday(o['cancelled_at'] ?? o['ordered_at']))
          .toList();
    }

    // Search filter
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered.where((o) {
        final id = (o['id'] ?? '').toString().toLowerCase();
        final userName = ((o['users'] as Map?)?['name'] ?? '')
            .toString()
            .toLowerCase();
        final userEmail = ((o['users'] as Map?)?['email'] ?? '')
            .toString()
            .toLowerCase();
        final restaurant = ((o['restaurants'] as Map?)?['name'] ?? '')
            .toString()
            .toLowerCase();
        final status = (o['status'] ?? '').toString().toLowerCase();
        return id.contains(q) ||
            userName.contains(q) ||
            userEmail.contains(q) ||
            restaurant.contains(q) ||
            status.contains(q);
      }).toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(_adminOrderRealtimeProvider);
    final ordersAsync = ref.watch(_adminAllOrdersProvider);
    // Gas orders (separate table) — merged into the "All" category below.
    final gasAll = ref.watch(allGasOrdersProvider).valueOrNull ?? const <GasOrder>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Order Management',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: ordersAsync.when(
          data: (allOrders) {
            final counts = List.generate(_tabs.length, (i) {
              // Gas category: gas orders only.
              if (_typeFilter == 'gas') {
                return gasAll.where((g) => _gasMatchesTab(g, i)).length;
              }
              final foodCount = _filter(allOrders, i).length;
              // "All" category includes gas orders too, matching the list.
              if (_typeFilter == 'all') {
                return foodCount +
                    gasAll.where((g) => _gasMatchesTab(g, i)).length;
              }
              return foodCount;
            });
            return TabBar(
              controller: _tabController,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              isScrollable: true,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              tabs: List.generate(_tabs.length, (i) {
                final count = counts[i];
                return Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_tabs[i]),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
            );
          },
          loading: () => TabBar(
            controller: _tabController,
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            isScrollable: true,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            tabs: _tabs.map((t) => Tab(text: t)).toList(),
          ),
          error: (_, __) => TabBar(
            controller: _tabController,
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            isScrollable: true,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            tabs: _tabs.map((t) => Tab(text: t)).toList(),
          ),
        ),
      ),
      body: Column(
        children: [
          // Search bar
          Container(
            color: AppTheme.primaryColor,
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search by Order ID, receipt, customer…',
                  hintStyle: const TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 14,
                  ),
                  prefixIcon: Icon(
                    Icons.search,
                    color: AppTheme.primaryColor,
                    size: 20,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: Color(0xFF9CA3AF),
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: AppTheme.primaryColor,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Category filter: All / Food / Grocery / Fast Food / Regular /
          // Ready / No Driver. Scrolls horizontally so all chips fit.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
              children: [
                for (final t in const [
                  ('all', 'All'),
                  ('food', 'Food'),
                  ('grocery', 'Grocery'),
                  ('fast_food', 'Fast Food'),
                  ('regular', 'Regular'),
                  ('ready', 'Ready'),
                  ('no_driver', 'No Driver'),
                  ('gas', 'Gas'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t.$2),
                      selected: _typeFilter == t.$1,
                      onSelected: (_) => setState(() => _typeFilter = t.$1),
                      selectedColor: AppTheme.primaryColor.withValues(
                        alpha: 0.15,
                      ),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: _typeFilter == t.$1
                            ? AppTheme.primaryColor
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            ),
          ),

          // Orders list. Gas orders live in a separate table/model, so the
          // 'gas' category swaps in a dedicated gas tab view.
          Expanded(
            child: _typeFilter == 'gas'
                ? _GasOrdersTabView(
                    tabController: _tabController,
                    tabs: _tabs,
                    searchQuery: _searchQuery,
                  )
                : ordersAsync.when(
              data: (allOrders) {
                return TabBarView(
                  controller: _tabController,
                  children: List.generate(_tabs.length, (tabIdx) {
                    // In search mode, query the DB directly so an older order
                    // (e.g. a delivered order beyond the recent list) can be
                    // found by its full/partial Order ID, receipt or customer.
                    if (_searchQuery.isNotEmpty) {
                      return _ServerOrderSearch(
                        query: _searchQuery,
                        statuses: _statusesForTab(tabIdx),
                        typeFilter: _typeFilter,
                        onRefresh: _refresh,
                      );
                    }
                    final orders = _filter(allOrders, tabIdx);

                    // In the "All" category, interleave gas orders (they live in
                    // a separate table) with food/grocery, newest first.
                    if (_typeFilter == 'all') {
                      final gasForTab =
                          gasAll.where((g) => _gasMatchesTab(g, tabIdx)).toList();
                      if (orders.isEmpty && gasForTab.isEmpty) {
                        return _emptyState(tabIdx);
                      }
                      final rows = <({DateTime date, Map<String, dynamic>? food, GasOrder? gas})>[
                        ...orders.map((o) => (
                              date: DateTime.tryParse(o['ordered_at']?.toString() ?? '') ??
                                  DateTime.fromMillisecondsSinceEpoch(0),
                              food: o,
                              gas: null,
                            )),
                        ...gasForTab.map((g) => (
                              date: g.placedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                              food: null,
                              gas: g,
                            )),
                      ]..sort((a, b) => b.date.compareTo(a.date));
                      return RefreshIndicator(
                        onRefresh: _refresh,
                        color: AppTheme.primaryColor,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: rows.length,
                          itemBuilder: (_, i) {
                            final r = rows[i];
                            return r.gas != null
                                ? _GasAdminOrderCard(order: r.gas!)
                                : _OrderCard(order: r.food!, onRefresh: _refresh);
                          },
                        ),
                      );
                    }

                    if (orders.isEmpty) {
                      return _emptyState(tabIdx);
                    }
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      color: AppTheme.primaryColor,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: orders.length,
                        itemBuilder: (_, i) =>
                            _OrderCard(order: orders[i], onRefresh: _refresh),
                      ),
                    );
                  }),
                );
              },
              loading: () =>
                  const AppLoadingIndicator(message: 'Loading orders…'),
              error: (e, _) =>
                  AppErrorState(message: friendlyError(e), onRetry: _refresh),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(int tabIdx) {
    return AppEmptyState(
      icon: tabIdx == 4 ? Icons.cancel_outlined : Icons.receipt_long_outlined,
      title: tabIdx == 0
          ? 'No orders found'
          : 'No ${_tabs[tabIdx].toLowerCase()} orders',
    );
  }
}

// ─── Gas orders (admin) ─────────────────────────────────────────────────────

const _gasTerminalStatuses = {
  'cancelled', 'rejected', 'refunded', 'refund_pending',
  'delivered', 'exchange_completed', 'completed', 'failed_delivery',
};

/// Maps a gas order's status onto the admin status tabs
/// (0 All · 1 Pending · 2 Active · 3 Delivered · 4 Cancelled).
bool _gasMatchesTab(GasOrder o, int tabIdx) {
  final s = o.status;
  switch (tabIdx) {
    case 1:
      return s == 'pending_supplier';
    case 2:
      return const {
        'supplier_accepted', 'payment_confirmed', 'awaiting_payment',
        'preparing', 'assigned', 'out_for_delivery',
      }.contains(s);
    case 3:
      return const {'delivered', 'completed', 'exchange_completed'}.contains(s);
    case 4:
      return const {
        'cancelled', 'rejected', 'refunded', 'refund_pending', 'failed_delivery',
      }.contains(s);
    default:
      return !_gasTerminalStatuses.contains(s);
  }
}

/// Gas orders live in their own table (gas_orders) with a different model and
/// status set, so the admin "Gas" category renders them here instead of the
/// food TabBarView. Status tabs map onto gas statuses.
class _GasOrdersTabView extends ConsumerWidget {
  const _GasOrdersTabView({
    required this.tabController,
    required this.tabs,
    required this.searchQuery,
  });

  final TabController tabController;
  final List<String> tabs;
  final String searchQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allGasOrdersProvider);
    return async.when(
      loading: () => const AppLoadingIndicator(message: 'Loading gas orders…'),
      error: (e, _) => AppErrorState(
        message: friendlyError(e),
        onRetry: () => ref.invalidate(allGasOrdersProvider),
      ),
      data: (all) {
        final q = searchQuery.trim().toLowerCase();
        return TabBarView(
          controller: tabController,
          children: List.generate(tabs.length, (tabIdx) {
            var list = all.where((o) => _gasMatchesTab(o, tabIdx)).toList();
            if (q.isNotEmpty) {
              list = list
                  .where((o) =>
                      o.id.toLowerCase().contains(q) ||
                      (o.deliveryAddress ?? '').toLowerCase().contains(q))
                  .toList();
            }
            if (list.isEmpty) {
              return const AppEmptyState(
                icon: Icons.propane_tank_outlined,
                title: 'No gas orders',
              );
            }
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(allGasOrdersProvider),
              color: AppTheme.primaryColor,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: list.length,
                itemBuilder: (_, i) => _GasAdminOrderCard(order: list[i]),
              ),
            );
          }),
        );
      },
    );
  }
}

class _GasAdminOrderCard extends ConsumerStatefulWidget {
  const _GasAdminOrderCard({required this.order});
  final GasOrder order;

  @override
  ConsumerState<_GasAdminOrderCard> createState() => _GasAdminOrderCardState();
}

class _GasAdminOrderCardState extends ConsumerState<_GasAdminOrderCard> {
  bool _busy = false;

  // Valid forward transitions, mirroring gas_order_transition() in the DB.
  static const Map<String, List<String>> _next = {
    'pending_supplier': ['supplier_accepted', 'rejected', 'cancelled'],
    'supplier_accepted': ['preparing', 'awaiting_payment', 'cancelled'],
    'awaiting_payment': ['payment_confirmed', 'preparing', 'cancelled'],
    'payment_confirmed': ['preparing', 'refund_pending'],
    'preparing': ['assigned', 'refund_pending'],
    'assigned': ['out_for_delivery', 'refund_pending'],
    'out_for_delivery': ['delivered', 'failed_delivery'],
    'delivered': ['exchange_completed', 'completed'],
    'exchange_completed': ['completed'],
    'failed_delivery': ['assigned', 'refund_pending'],
    'refund_pending': ['refunded'],
  };

  static const Map<String, String> _actionLabel = {
    'supplier_accepted': 'Accept order',
    'rejected': 'Reject order',
    'cancelled': 'Cancel order',
    'preparing': 'Mark preparing',
    'awaiting_payment': 'Request payment',
    'payment_confirmed': 'Confirm payment',
    'assigned': 'Mark assigned to driver',
    'out_for_delivery': 'Mark out for delivery',
    'delivered': 'Mark delivered',
    'failed_delivery': 'Mark delivery failed',
    'exchange_completed': 'Mark exchange complete',
    'completed': 'Mark completed',
    'refund_pending': 'Start refund',
    'refunded': 'Mark refunded',
  };

  Future<void> _update(String newStatus) async {
    setState(() => _busy = true);
    try {
      await ref.read(gasServiceProvider).transition(widget.order.id, newStatus);
      ref.invalidate(allGasOrdersProvider);
      if (mounted) {
        AppSnackbar.success(context, 'Order updated to ${_statusText(newStatus)}');
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _statusText(String s) => s.replaceAll('_', ' ');

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final paid = order.paymentStatus == 'paid';
    final nextOptions = _next[order.status] ?? const [];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.propane_tank_rounded, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gas order #${order.id.length >= 8 ? order.id.substring(0, 8) : order.id}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                Text(gasMoney(order.totalCents),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ],
            ),
            const SizedBox(height: 6),
            Text(order.statusLabel,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600)),
            if ((order.deliveryAddress ?? '').isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(order.deliveryAddress!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (paid ? Colors.green : Colors.orange).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    paid ? 'PAID' : order.paymentStatus.toUpperCase(),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: paid ? Colors.green.shade700 : Colors.orange.shade800),
                  ),
                ),
                if (order.paymentMethod != null) ...[
                  const SizedBox(width: 8),
                  Text(order.paymentMethod!.toUpperCase(),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                ],
                const Spacer(),
                if (order.placedAt != null)
                  Text(
                    EstDateTime.format(toJamaicaOf(order.placedAt), 'MMM d, h:mm a'),
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
            if (nextOptions.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(6),
                        child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : PopupMenuButton<String>(
                        onSelected: _update,
                        itemBuilder: (_) => [
                          for (final s in nextOptions)
                            PopupMenuItem(
                                value: s,
                                child: Text(_actionLabel[s] ?? _statusText(s))),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Update Status',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                              SizedBox(width: 2),
                              Icon(Icons.arrow_drop_down,
                                  color: Colors.white, size: 20),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Order Card ─────────────────────────────────────────────────────────────

class _OrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final Future<void> Function() onRefresh;

  const _OrderCard({required this.order, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final id = (order['id'] ?? '').toString();
    final shortId = id.length > 8 ? id.substring(0, 8) : id;
    final status = (order['status'] ?? 'unknown').toString();
    final totalAmount = (order['total_amount'] ?? 0).toDouble();
    final paymentStatus = (order['payment_status'] ?? 'pending').toString();
    final paymentMethod = (order['payment_method'] ?? 'N/A').toString();
    final deliveryAddress = (order['delivery_address'] ?? '').toString();
    final orderedAt = DateTime.tryParse(order['ordered_at'] ?? '');
    final restaurant = order['restaurants'] as Map?;
    final user = order['users'] as Map?;
    final restaurantName = (restaurant?['name'] ?? 'Unknown Restaurant')
        .toString();
    final restaurantPhone = (restaurant?['phone'] ?? '').toString().trim();
    final customerName = (user?['name'] ?? user?['email'] ?? 'Customer')
        .toString();
    final customerPhone = (user?['phone'] ?? '').toString().trim();
    final driverId = order['driver_id']?.toString();
    final riderName =
        ((order['driver'] as Map?)?['user'] as Map?)?['name']?.toString();

    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => _OrderDetailSheet(order: order),
      ),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: Order ID + status badge
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _statusColor(status).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _statusIcon(status),
                    color: _statusColor(status),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        restaurantName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        '#${shortId.toUpperCase()}  ·  '
                        '${orderedAt != null ? _formatDate(orderedAt) : 'Date N/A'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Tap the status badge to set the order to any status.
                      GestureDetector(
                        onTap: () => showOrderStatusPicker(
                          context,
                          orderId: id,
                          currentStatus: status,
                          onUpdated: onRefresh,
                        ),
                        child: _StatusBadge(status: status),
                      ),
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: () => _showTimeline(context, id),
                        child: Icon(Icons.history_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
              ],
            ),

            const SizedBox(height: 8),
            // Fulfilment type: ASAP vs Scheduled (with the Jamaica-time slot).
            Builder(builder: (_) {
              final schedRaw = order['scheduled_for'];
              final sched = schedRaw != null
                  ? DateTime.tryParse(schedRaw.toString())
                  : null;
              final isScheduled =
                  (order['is_scheduled'] == true) && sched != null;
              final color = isScheduled
                  ? const Color(0xFF6366F1)
                  : const Color(0xFF10B981);
              final label = isScheduled
                  ? 'Scheduled · ${sched.jmFormat("MMM d 'at' h:mm a")}'
                  : 'ASAP';
              return Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withValues(alpha: 0.30)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                          isScheduled
                              ? Icons.event_rounded
                              : Icons.bolt_rounded,
                          size: 15,
                          color: color),
                      const SizedBox(width: 6),
                      Text(label,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: color)),
                    ],
                  ),
                ),
              );
            }),

            const SizedBox(height: 12),
            Divider(height: 1, color: Theme.of(context).dividerColor),
            const SizedBox(height: 10),

            // Countdown timer (active orders only). For an order scheduled
            // further out than the prep window, the countdown is hidden (the
            // Scheduled chip shows the slot). Once the slot is within the prep
            // window, the live countdown toward it appears.
            if (orderedAt != null &&
                status != 'delivered' &&
                status != 'cancelled' &&
                !(order['is_scheduled'] == true &&
                    order['scheduled_for'] != null &&
                    (DateTime.tryParse(order['scheduled_for'].toString())
                            ?.toUtc()
                            .isAfter(DateTime.now().toUtc().add(Duration(
                                minutes:
                                    (order['estimated_prep_minutes'] as int?) ??
                                        45))) ??
                        false))) ...[
              OrderCountdownTimer(
                orderedAt: orderedAt,
                estimatedMinutes:
                    (order['estimated_prep_minutes'] as int?) ?? 45,
                scheduledFor: order['scheduled_for'] != null
                    ? DateTime.tryParse(order['scheduled_for'].toString())
                    : null,
              ),
              const SizedBox(height: 10),
            ],

            // Customer & Restaurant
            _DetailRow(icon: Icons.person_outline, text: customerName),
            if (customerPhone.isNotEmpty) ...[
              const SizedBox(height: 4),
              _DetailRow(icon: Icons.phone_outlined, text: customerPhone),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _DetailRow(
                      icon: Icons.store_outlined, text: restaurantName),
                ),
                if (restaurantPhone.isNotEmpty)
                  InkWell(
                    onTap: () => _dialPhone(context, restaurantPhone),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.call_rounded,
                              size: 15, color: Color(0xFF16A34A)),
                          SizedBox(width: 5),
                          Text('Call',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF16A34A))),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (deliveryAddress.isNotEmpty) ...[
              const SizedBox(height: 4),
              _DetailRow(
                icon: Icons.location_on_outlined,
                text: deliveryAddress,
              ),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.two_wheeler_rounded,
                  size: 14,
                  color: Color(0xFF9CA3AF),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    driverId != null
                        ? (riderName != null && riderName.isNotEmpty
                              ? 'Rider: $riderName'
                              : 'Rider assigned')
                        : 'No rider assigned',
                    style: TextStyle(
                      fontSize: 12,
                      color: driverId != null
                          ? const Color(0xFF10B981)
                          : const Color(0xFF9CA3AF),
                      fontStyle: driverId == null
                          ? FontStyle.italic
                          : FontStyle.normal,
                    ),
                  ),
                ),
                if (status != 'delivered' && status != 'cancelled')
                  TextButton(
                    onPressed: () => _showAssignSheet(context, id),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.primaryColor,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      driverId != null ? 'Reassign' : 'Assign Rider',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 10),

            // Amount + Payment row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${AppConstants.currencySymbol}${totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _PaymentBadge(status: paymentStatus, method: paymentMethod),
                const Spacer(),
                // Update status button for non-terminal orders
                if (status != 'delivered' && status != 'cancelled')
                  _UpdateStatusButton(
                    orderId: id,
                    currentStatus: status,
                    onUpdated: onRefresh,
                  ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _showTimeline(BuildContext context, String orderId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text('Order status timeline',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            OrderStatusTimeline(orderId: orderId),
          ],
        ),
      ),
    );
  }

  static String _formatDate(DateTime dtRaw) {
    final dt = toJamaicaOf(dtRaw); // show Jamaica local time, not UTC
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} · $h:${dt.minute.toString().padLeft(2, '0')} $ampm';
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return const Color(0xFFF59E0B);
      case 'confirmed':
      case 'preparing':
        return const Color(0xFF6366F1);
      case 'ready':
      case 'picked_up':
      case 'out_for_delivery':
        return const Color(0xFF3B82F6);
      case 'delivered':
        return const Color(0xFF10B981);
      case 'cancelled':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF6B7280);
    }
  }

  static IconData _statusIcon(String status) {
    switch (status) {
      case 'pending':
        return Icons.hourglass_top_rounded;
      case 'confirmed':
        return Icons.check_circle_outline;
      case 'preparing':
        return Icons.restaurant_rounded;
      case 'ready':
        return Icons.takeout_dining_rounded;
      case 'picked_up':
      case 'out_for_delivery':
        return Icons.delivery_dining_rounded;
      case 'delivered':
        return Icons.check_circle_rounded;
      case 'cancelled':
        return Icons.cancel_rounded;
      default:
        return Icons.receipt_long_rounded;
    }
  }

  void _showAssignSheet(BuildContext context, String orderId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _AssignDriverSheet(orderId: orderId, onAssigned: onRefresh),
    );
  }
}

// ─── Update Status Button ───────────────────────────────────────────────────

class _UpdateStatusButton extends StatelessWidget {
  final String orderId;
  final String currentStatus;
  final Future<void> Function() onUpdated;

  const _UpdateStatusButton({
    required this.orderId,
    required this.currentStatus,
    required this.onUpdated,
  });

  String? get _nextStatus {
    switch (currentStatus) {
      case 'pending':
        return 'confirmed';
      case 'confirmed':
        return 'preparing';
      case 'preparing':
        return 'ready';
      case 'ready':
        return 'picked_up';
      case 'picked_up':
        return 'out_for_delivery';
      case 'out_for_delivery':
        return 'delivered';
      default:
        return null;
    }
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'confirmed':
        return 'Confirm';
      case 'preparing':
        return 'Preparing';
      case 'ready':
        return 'Ready';
      case 'picked_up':
        return 'Picked Up';
      case 'out_for_delivery':
        return 'Out for Delivery';
      case 'delivered':
        return 'Delivered';
      default:
        return s;
    }
  }

  @override
  Widget build(BuildContext context) {
    final next = _nextStatus;
    if (next == null) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Cancel button
        SizedBox(
          height: 30,
          child: OutlinedButton(
            onPressed: () => _updateStatus(context, 'cancelled'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Cancel', style: TextStyle(fontSize: 11)),
          ),
        ),
        const SizedBox(width: 6),
        // Next status button
        SizedBox(
          height: 30,
          child: ElevatedButton(
            onPressed: () => _updateStatus(context, next),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 0,
            ),
            child: Text(
              _statusLabel(next),
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _updateStatus(BuildContext context, String newStatus) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          newStatus == 'cancelled' ? 'Cancel Order?' : 'Update Status?',
        ),
        content: Text(
          newStatus == 'cancelled'
              ? 'Are you sure you want to cancel this order?'
              : 'Move order to "${_statusLabel(newStatus)}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: newStatus == 'cancelled'
                  ? Colors.red
                  : AppTheme.primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      if (newStatus == 'delivered') {
        // Route through the Edge Function so driver stats, cash float,
        // customer notification and referral earnings all fire correctly.
        final res = await SupabaseConfig.client.functions.invoke(
          'complete-delivery',
          body: {'order_id': orderId},
        );
        if (res.status != 200) {
          final err = (res.data is Map ? res.data['error'] : null)
              ?? 'Failed to mark as delivered (${res.status})';
          throw Exception(err);
        }
        final data = res.data as Map?;
        if (data?['success'] != true) {
          throw Exception(data?['error'] ?? 'Delivery completion failed');
        }
      } else {
        final updates = <String, dynamic>{
          'status': newStatus,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (newStatus == 'confirmed') {
          updates['confirmed_at'] = DateTime.now().toUtc().toIso8601String();
        } else if (newStatus == 'cancelled') {
          updates['cancelled_at'] = DateTime.now().toUtc().toIso8601String();
        }
        await SupabaseConfig.client
            .from('orders')
            .update(updates)
            .eq('id', orderId);
      }

      await onUpdated();
      if (context.mounted) {
        if (newStatus == 'cancelled') {
          AppSnackbar.warning(context, 'Order cancelled');
        } else {
          AppSnackbar.success(
            context,
            'Order updated to ${_statusLabel(newStatus)}',
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }
}

// ─── Admin status picker: set an order to ANY status from the card ──────────
const List<String> _orderStatusFlow = [
  'pending',
  'confirmed',
  'preparing',
  'ready',
  'picked_up',
  'out_for_delivery',
  'delivered',
  'cancelled',
];

String _statusDisplay(String s) => switch (s) {
      'pending' => 'Pending',
      'confirmed' => 'Confirmed',
      'preparing' => 'Preparing',
      'ready' => 'Ready',
      'picked_up' => 'Picked Up',
      'out_for_delivery' => 'Out for Delivery',
      'delivered' => 'Delivered',
      'cancelled' => 'Cancelled',
      _ => s,
    };

/// Bottom sheet letting an admin set the order to any status directly.
Future<void> showOrderStatusPicker(
  BuildContext context, {
  required String orderId,
  required String currentStatus,
  required Future<void> Function() onUpdated,
}) async {
  final chosen = await showModalBottomSheet<String>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final bottom = MediaQuery.of(ctx).padding.bottom;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8, left: 4),
                child: Text('Set order status',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              ..._orderStatusFlow.map((s) {
                final isCurrent = s == currentStatus;
                return ListTile(
                  dense: true,
                  leading: Icon(
                    isCurrent ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: isCurrent ? AppTheme.primaryColor : null,
                  ),
                  title: Text(_statusDisplay(s),
                      style: TextStyle(
                          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                          color: s == 'cancelled' ? Colors.red : null)),
                  onTap: () => Navigator.pop(ctx, s),
                );
              }),
            ],
          ),
        ),
      );
    },
  );
  if (chosen == null || chosen == currentStatus) return;
  if (context.mounted) {
    await _applyAdminOrderStatus(context,
        orderId: orderId, newStatus: chosen, onUpdated: onUpdated);
  }
}

/// Confirms + applies an admin status change (delivered routes through the
/// complete-delivery edge function so payouts/notifications/float fire).
Future<void> _applyAdminOrderStatus(
  BuildContext context, {
  required String orderId,
  required String newStatus,
  required Future<void> Function() onUpdated,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(newStatus == 'cancelled' ? 'Cancel order?' : 'Set status?'),
      content: Text(newStatus == 'cancelled'
          ? 'Are you sure you want to cancel this order?'
          : 'Set this order to "${_statusDisplay(newStatus)}"?'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No')),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor:
                newStatus == 'cancelled' ? Colors.red : AppTheme.primaryColor,
            foregroundColor: Colors.white,
          ),
          child: const Text('Yes'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    if (newStatus == 'delivered') {
      final res = await SupabaseConfig.client.functions
          .invoke('complete-delivery', body: {'order_id': orderId});
      final data = res.data as Map?;
      if (res.status != 200 || data?['success'] != true) {
        throw Exception((data?['error'] ?? 'Delivery completion failed').toString());
      }
    } else {
      final updates = <String, dynamic>{
        'status': newStatus,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (newStatus == 'confirmed') {
        updates['confirmed_at'] = DateTime.now().toUtc().toIso8601String();
      } else if (newStatus == 'cancelled') {
        updates['cancelled_at'] = DateTime.now().toUtc().toIso8601String();
      }
      await SupabaseConfig.client.from('orders').update(updates).eq('id', orderId);
    }
    await onUpdated();
    if (context.mounted) {
      AppSnackbar.success(context, 'Order set to ${_statusDisplay(newStatus)}');
    }
  } catch (e) {
    if (context.mounted) AppSnackbar.error(context, friendlyError(e));
  }
}

// ─── Status Badge ───────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _OrderCard._statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status[0].toUpperCase() + status.substring(1).replaceAll('_', ' '),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

// ─── Payment Badge ──────────────────────────────────────────────────────────

class _PaymentBadge extends StatelessWidget {
  final String status;
  final String method;
  const _PaymentBadge({required this.status, required this.method});

  @override
  Widget build(BuildContext context) {
    final isPaid = status == 'completed';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isPaid
            ? const Color(0xFF10B981).withValues(alpha: 0.08)
            : const Color(0xFFF59E0B).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPaid ? Icons.check_circle : Icons.pending,
            size: 12,
            color: isPaid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
          ),
          const SizedBox(width: 4),
          Text(
            method,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: isPaid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Detail Row ─────────────────────────────────────────────────────────────

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _DetailRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF9CA3AF)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ─── Assign Driver Sheet ─────────────────────────────────────────────────────

class _AssignDriverSheet extends ConsumerStatefulWidget {
  final String orderId;
  final Future<void> Function() onAssigned;

  const _AssignDriverSheet({required this.orderId, required this.onAssigned});

  @override
  ConsumerState<_AssignDriverSheet> createState() => _AssignDriverSheetState();
}

class _AssignDriverSheetState extends ConsumerState<_AssignDriverSheet> {
  String _search = '';
  final _searchCtrl = TextEditingController();
  bool _assigning = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _assign(Map<String, dynamic> driver) async {
    if (_assigning) return;
    setState(() => _assigning = true);
    try {
      await SupabaseConfig.client
          .from('orders')
          .update({
            'driver_id': driver['id'] as String,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', widget.orderId);
      await widget.onAssigned();
      if (mounted) {
        Navigator.pop(context);
        final user = driver['user'] as Map?;
        final name = (user?['name'] ?? 'Rider').toString();
        AppSnackbar.success(context, '$name assigned to order');
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final driversAsync = ref.watch(_availableDriversProvider);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.two_wheeler_rounded,
                    color: AppTheme.primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Assign Rider',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        'Select an available active rider',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF9CA3AF)),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Search
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) =>
                  setState(() => _search = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search riders…',
                hintStyle: const TextStyle(
                  color: Color(0xFF9CA3AF),
                  fontSize: 13,
                ),
                prefixIcon: Icon(
                  Icons.search,
                  color: AppTheme.primaryColor,
                  size: 18,
                ),
                filled: true,
                fillColor: Theme.of(context).inputDecorationTheme.fillColor,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // Drivers list
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.45,
            ),
            child: driversAsync.when(
              data: (drivers) {
                final filtered = _search.isEmpty
                    ? drivers
                    : drivers.where((d) {
                        final user = d['user'] as Map?;
                        final name = (user?['name'] ?? '')
                            .toString()
                            .toLowerCase();
                        final phone = (user?['phone'] ?? '')
                            .toString()
                            .toLowerCase();
                        final vehicle = (d['vehicle_type'] ?? '')
                            .toString()
                            .toLowerCase();
                        return name.contains(_search) ||
                            phone.contains(_search) ||
                            vehicle.contains(_search);
                      }).toList();

                if (filtered.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.two_wheeler_outlined,
                    title: 'No available riders found',
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final d = filtered[i];
                    final user = d['user'] as Map?;
                    final name = (user?['name'] ?? 'Unknown Rider').toString();
                    final phone = (user?['phone'] ?? '').toString();
                    final vehicle = (d['vehicle_type'] ?? 'vehicle').toString();
                    final vehicleNum = (d['vehicle_number'] ?? '').toString();
                    final rating = (d['rating'] as num?)?.toDouble() ?? 0.0;
                    final deliveries = (d['completed_deliveries'] as int?) ?? 0;
                    final vehicleLabel = vehicle.isEmpty
                        ? 'Vehicle'
                        : vehicle[0].toUpperCase() + vehicle.substring(1);

                    return InkWell(
                      onTap: _assigning ? null : () => _assign(d),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: AppTheme.primaryColor.withValues(
                                alpha: 0.12,
                              ),
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: TextStyle(
                                  color: AppTheme.primaryColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.two_wheeler_rounded,
                                        size: 12,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        vehicleNum.isNotEmpty
                                            ? '$vehicleLabel · $vehicleNum'
                                            : vehicleLabel,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      if (phone.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Icon(
                                          Icons.phone,
                                          size: 11,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            phone,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 14,
                                      color: Color(0xFFF59E0B),
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      rating > 0
                                          ? rating.toStringAsFixed(1)
                                          : 'N/A',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$deliveries trips',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF9CA3AF),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.all(32),
                child: AppLoadingIndicator(fullScreen: false),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: AppErrorState(message: friendlyError(e)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Order Detail Sheet ─────────────────────────────────────────────────────
// Full detail view for a single order, opened when an admin taps an order card.
// Shows the vertical (Food/Grocery), customer, store, address, payment, totals,
// and the itemised line items (fetched on open).

class _OrderDetailSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> order;
  const _OrderDetailSheet({required this.order});

  @override
  ConsumerState<_OrderDetailSheet> createState() => _OrderDetailSheetState();
}

class _OrderDetailSheetState extends ConsumerState<_OrderDetailSheet> {
  Map<String, dynamic> get order => widget.order;

  bool get _isGrocery {
    final st = (order['restaurants'] as Map?)?['store_type']?.toString();
    return st == 'grocery' || st == 'both';
  }

  String _money(dynamic v) =>
      '${AppConstants.currencySymbol}${(v ?? 0).toDouble().toStringAsFixed(2)}';

  // Admin can call the customer (in-app Agora) while the order is live —
  // anything that isn't finished/cancelled/draft (includes pending).
  static const _terminalStatuses = {'delivered', 'cancelled', 'draft'};
  bool get _orderIsLive => !_terminalStatuses.contains((order['status'] ?? '').toString());

  Future<void> _callCustomer(BuildContext context, WidgetRef ref, String name) async {
    final customerId = (order['user_id'] ?? '').toString();
    final orderId = (order['id'] ?? '').toString();
    if (customerId.isEmpty) {
      AppSnackbar.warning(context, 'Cannot call — no customer on this order');
      return;
    }
    try {
      final call = await ref.read(chatServiceProvider).initiateCall(
            orderId: orderId, receiverId: customerId);
      if (context.mounted) {
        Navigator.pushNamed(context, '/call',
            arguments: {'call': call, 'isCaller': true, 'otherPartyName': name});
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  // Admin opens the order's chat thread with the customer. send_message_secure
  // authorizes admins and auto-creates the conversation, so a brand-new thread
  // works too. chat_messages RLS (is_admin()) lets the admin read the history.
  void _openChat(BuildContext context, String name) {
    final customerId = (order['user_id'] ?? '').toString();
    final orderId = (order['id'] ?? '').toString();
    if (orderId.isEmpty) {
      AppSnackbar.warning(context, 'Cannot open chat — order id missing');
      return;
    }
    Navigator.pushNamed(context, '/chat', arguments: {
      'orderId': orderId,
      'receiverId': customerId.isEmpty ? null : customerId,
      'otherPartyName': name,
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final id = (order['id'] ?? '').toString();
    final shortId = id.length > 8 ? id.substring(0, 8) : id;
    final status = (order['status'] ?? 'unknown').toString();
    final user = order['users'] as Map?;
    final restaurant = order['restaurants'] as Map?;
    final restaurantPhone = (restaurant?['phone'] ?? '').toString().trim();
    final address = (order['delivery_address'] ?? '').toString();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header: type badge + status
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (_isGrocery
                          ? const Color(0xFF059669)
                          : const Color(0xFFFF6B35))
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isGrocery
                          ? Icons.local_grocery_store_rounded
                          : Icons.fastfood_rounded,
                      size: 15,
                      color: _isGrocery
                          ? const Color(0xFF059669)
                          : const Color(0xFFFF6B35),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _isGrocery ? 'Grocery' : 'Food',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _isGrocery
                            ? const Color(0xFF059669)
                            : const Color(0xFFFF6B35),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              _StatusBadge(status: status),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Order #${shortId.toUpperCase()}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: _detailRow(context, Icons.storefront_rounded,
                    _isGrocery ? 'Store' : 'Restaurant',
                    (restaurant?['name'] ?? 'Unknown').toString()),
              ),
              if (restaurantPhone.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: InkWell(
                    onTap: () => _dialPhone(context, restaurantPhone),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.call_rounded,
                              size: 16, color: Color(0xFF16A34A)),
                          SizedBox(width: 5),
                          Text('Call',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF16A34A))),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          _detailRow(context, Icons.person_rounded, 'Customer',
              (user?['name'] ?? user?['email'] ?? 'Customer').toString()),
          // Customer phone — always shown to admins/super-admins; tap to copy.
          _phoneRow(context, (user?['phone'] ?? '').toString().trim()),
          if ((order['user_id'] ?? '').toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Column(children: [
                // Call + Chat (live orders only) sit together on their own row.
                if (_orderIsLive)
                  Row(children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _callCustomer(context, ref,
                            (user?['name'] ?? 'Customer').toString()),
                        icon: const Icon(Icons.phone_in_talk_rounded),
                        label: const Text('Call'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _openChat(context,
                            (user?['name'] ?? 'Customer').toString()),
                        icon: const Icon(Icons.chat_bubble_rounded),
                        label: const Text('Chat'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ]),
                if (_orderIsLive) const SizedBox(height: 10),
                Row(children: [
                  // Finished orders can still open the chat to review history.
                  if (!_orderIsLive) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openChat(context,
                            (user?['name'] ?? 'Customer').toString()),
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        label: const Text('Chat'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => AdminWalletHistoryScreen(
                          userId: (order['user_id']).toString(),
                          userName: (user?['name'] ?? 'Customer').toString(),
                        ),
                      )),
                      icon: const Icon(Icons.account_balance_wallet_rounded),
                      label: const Text('Wallet history'),
                    ),
                  ),
                ]),
              ]),
            ),
          if (user?['email'] != null)
            _detailRow(context, Icons.email_rounded, 'Email',
                user!['email'].toString()),
          if (address.isNotEmpty)
            _detailRow(context, Icons.location_on_rounded, 'Delivery',
                address),
          _detailRow(context, Icons.payment_rounded, 'Payment',
              '${order['payment_method'] ?? 'N/A'} · ${order['payment_status'] ?? 'pending'}'),
          _detailRow(
            context,
            Icons.two_wheeler_rounded,
            'Rider',
            () {
              final drv = order['driver'] as Map?;
              final name = (drv?['user'] as Map?)?['name']?.toString();
              if (order['driver_id'] == null) return 'Not assigned';
              final veh = drv?['vehicle_type']?.toString();
              return [
                if (name != null && name.isNotEmpty) name else 'Assigned',
                if (veh != null && veh.isNotEmpty) '($veh)',
              ].join(' ');
            }(),
          ),

          const SizedBox(height: 20),
          Text('Status timeline',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          OrderStatusTimeline(
            orderId: id,
            extraTimestamps: _stageTimestamps(),
          ),

          const SizedBox(height: 18),
          Text('Items',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _fetchItems(id),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final items = snap.data ?? [];
              if (items.isEmpty) {
                return Text('No line items recorded.',
                    style: TextStyle(color: scheme.onSurfaceVariant));
              }
              return Column(
                children: [
                  for (final it in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Text('${it['quantity'] ?? 1}×',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13)),
                          ),
                          const SizedBox(width: 8),
                          _ItemThumb(url: it['image_url'] as String?),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Item name + line total on the same row.
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                          (it['item_name'] ?? 'Item')
                                              .toString(),
                                          style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                        _money(
                                            it['subtotal'] ?? it['price']),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13)),
                                  ],
                                ),
                                // Selected options/sides, each on its own
                                // bulleted line with its add-on price.
                                if ((it['sides'] as List?)?.isNotEmpty ?? false)
                                  ...(it['sides'] as List).map((s) {
                                    final sm = s as Map;
                                    final sp =
                                        (sm['price'] as num?)?.toDouble() ?? 0;
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                top: 4, right: 6),
                                            child: Icon(Icons.circle,
                                                size: 5,
                                                color: scheme.primary),
                                          ),
                                          Expanded(
                                            child: Text(
                                              '${sm['name']}',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: scheme.primary,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                          if (sp > 0)
                                            Text(
                                              '+${_money(sp)}',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: scheme.onSurfaceVariant,
                                                  fontWeight: FontWeight.w500),
                                            ),
                                        ],
                                      ),
                                    );
                                  }),
                                if (((it['special_instructions'] ?? '')
                                        .toString()
                                        .trim()
                                        .isNotEmpty))
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      'Note: ${it['special_instructions']}',
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontStyle: FontStyle.italic,
                                          color: scheme.onSurfaceVariant),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),

          const Divider(height: 28),
          ..._buildTotals(context),

          const SizedBox(height: 8),
          _RefundedLine(orderId: id),
          const SizedBox(height: 16),
          if (_isGrocery) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED)),
                icon: const Icon(Icons.checklist_rounded),
                label: const Text('Pick / Pack Order'),
                onPressed: () {
                  final receipt = (order['receipt_number'] ??
                          order['restaurant_order_number'])
                      ?.toString();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OrderPickingScreen(
                        orderId: id,
                        orderLabel: receipt,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
          ],
          _AdminOrderOptionsButton(
            order: order,
            // Rebuild the sheet after an options change (e.g. payment method)
            // so the updated order is actually reflected, and refresh the list.
            onChanged: () {
              ref.invalidate(_adminAllOrdersProvider);
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 16),
          _AdminMoneyActions(order: order),
        ],
      ),
    );
  }

  /// Canonical stage timestamps from the order row's own *_at columns, merged
  /// into the timeline for stages that have no explicit status event.
  Map<String, DateTime> _stageTimestamps() {
    final map = <String, DateTime>{};
    void add(String stage, String col) {
      final v = order[col];
      if (v == null) return;
      final t = DateTime.tryParse(v.toString());
      if (t != null) map[stage] = t;
    }

    add('pending', 'ordered_at');
    add('confirmed', 'confirmed_at');
    add('preparing', 'preparing_started_at');
    add('ready', 'ready_at');
    add('picked_up', 'picked_up_at');
    add('out_for_delivery', 'on_the_way_at');
    add('delivered', 'delivered_at');
    add('cancelled', 'cancelled_at');
    return map;
  }

  /// Builds the totals breakdown. The grocery/food order flows charge a service
  /// fee into the total but don't always persist it to `platform_service_fee`,
  /// so when it's missing we derive it as the residual that reconciles the
  /// stored total — otherwise the breakdown wouldn't add up to the total.
  List<Widget> _buildTotals(BuildContext context) {
    double d(String k) => (order[k] ?? 0).toDouble();
    final subtotal = d('subtotal');
    final delivery = d('delivery_fee');
    final tax = d('tax_amount');
    final discount = d('discount');
    final tip = d('driver_tip');
    final total = d('total_amount');
    var service = d('platform_service_fee');

    // Derive the service fee from the residual when it isn't stored.
    if (service == 0) {
      final residual = total - subtotal - delivery - tax - tip + discount;
      if (residual > 0.009) service = residual;
    }

    return [
      _totalRow(context, 'Subtotal', _money(subtotal)),
      if (delivery != 0) _totalRow(context, 'Delivery fee', _money(delivery)),
      if (service != 0) _totalRow(context, 'Service fee', _money(service)),
      if (tax != 0) _totalRow(context, 'Tax', _money(tax)),
      if (tip != 0) _totalRow(context, 'Driver tip', _money(tip)),
      if (discount != 0)
        _totalRow(context, 'Discount', '-${_money(discount)}'),
      const SizedBox(height: 4),
      _totalRow(context, 'Total', _money(total), bold: true),
      // ── What the DRIVER pays the restaurant (cost), separate from what the
      // customer pays. Only on CASH_PAYMENT orders (driver hands over cash from
      // float); shows the HotBite margin kept on the items.
      ..._buildDriverPayRows(context, subtotal),
    ];
  }

  List<Widget> _buildDriverPayRows(BuildContext context, double subtotal) {
    final snapshot =
        (order['restaurant_payment_method_snapshot'] ?? 'CASH_PAYMENT')
            .toString();
    if (snapshot != 'CASH_PAYMENT') return const [];
    final raw = order['restaurant_cost_total'];
    if (raw == null) return const [];
    final cost = (raw as num).toDouble();
    final margin = subtotal - cost;
    final scheme = Theme.of(context).colorScheme;
    return [
      const SizedBox(height: 10),
      Divider(height: 1, color: scheme.outlineVariant),
      const SizedBox(height: 8),
      Row(
        children: [
          Icon(Icons.storefront_rounded, size: 15, color: scheme.primary),
          const SizedBox(width: 6),
          Text('Driver pays restaurant',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary)),
        ],
      ),
      const SizedBox(height: 6),
      _totalRow(context, 'Restaurant cost (driver pays)', _money(cost),
          bold: true),
      if (margin.abs() > 0.009)
        _totalRow(context, 'HotBite margin on items', _money(margin)),
    ];
  }

  Future<List<Map<String, dynamic>>> _fetchItems(String orderId) async {
    final items = List<Map<String, dynamic>>.from(
        (await SupabaseConfig.client
            .from('order_items')
            .select(
                'id, item_name, quantity, price, subtotal, special_instructions, menu_item_id')
            .eq('order_id', orderId)) as List);

    // Attach the selected options/sides (e.g. meat flavor) for each line.
    final itemIds = items
        .map((e) => e['id'])
        .where((e) => e != null)
        .toList();
    if (itemIds.isNotEmpty) {
      try {
        final sideRows = await SupabaseConfig.client
            .from('order_item_sides')
            .select('order_item_id, side_name, side_price')
            .inFilter('order_item_id', itemIds);
        final sidesByItem = <dynamic, List<Map<String, dynamic>>>{};
        for (final s in (sideRows as List)) {
          final oid = s['order_item_id'];
          final name = (s['side_name'] as String?)?.trim();
          if (name != null && name.isNotEmpty) {
            (sidesByItem[oid] ??= <Map<String, dynamic>>[]).add({
              'name': name,
              'price': (s['side_price'] as num?)?.toDouble() ?? 0,
            });
          }
        }
        for (final it in items) {
          it['sides'] = sidesByItem[it['id']] ?? const <Map<String, dynamic>>[];
        }
      } catch (_) {/* options are best-effort */}
    }

    // Attach each line's product image (order_items has no image column, so
    // look it up from the menu item it came from).
    final ids = items
        .map((e) => e['menu_item_id'])
        .where((e) => e != null)
        .toSet()
        .toList();
    if (ids.isNotEmpty) {
      try {
        final menuRows = await SupabaseConfig.client
            .from('menus')
            .select('id, image_url')
            .inFilter('id', ids);
        final imageById = {
          for (final m in (menuRows as List))
            m['id']: (m['image_url'] as String?),
        };
        for (final it in items) {
          it['image_url'] = imageById[it['menu_item_id']];
        }
      } catch (_) {/* images are best-effort */}
    }
    return items;
  }

  /// Customer phone row — always visible to admins/super-admins. Shows the
  /// number (or "Not on file"), tappable to copy to the clipboard.
  Widget _phoneRow(BuildContext context, String phone) {
    final scheme = Theme.of(context).colorScheme;
    final has = phone.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.phone_rounded, size: 17, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          SizedBox(
            width: 78,
            child: Text('Phone',
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
          ),
          Expanded(
            child: Text(has ? phone : 'Not on file',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: has ? null : scheme.onSurfaceVariant)),
          ),
          if (has)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: phone));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Phone copied: $phone'), duration: const Duration(seconds: 2)),
                );
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.copy_rounded, size: 16, color: scheme.primary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _detailRow(
      BuildContext context, IconData icon, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          SizedBox(
            width: 78,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12.5, color: scheme.onSurfaceVariant)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(BuildContext context, String label, String value,
      {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: bold ? 15 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          Text(value,
              style: TextStyle(
                  fontSize: bold ? 15 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: bold ? AppTheme.primaryColor : null)),
        ],
      ),
    );
  }
}

// Shows how much of an order has already been refunded (admin view).
class _RefundedLine extends StatelessWidget {
  final String orderId;
  const _RefundedLine({required this.orderId});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<num>(
      future: SupabaseConfig.client
          .rpc('admin_order_refunded_total', params: {'p_order_id': orderId})
          .then((v) => (v as num?) ?? 0),
      builder: (context, snap) {
        final refunded = (snap.data ?? 0).toDouble();
        if (refunded <= 0) return const SizedBox.shrink();
        return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Refunded so far', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFDC2626))),
          Text('-${AppConstants.currencySymbol}${refunded.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFDC2626))),
        ]);
      },
    );
  }
}

// Admin money actions on an order: refund (to wallet or manual) + wallet top-up/deduct.
class _AdminMoneyActions extends StatefulWidget {
  final Map<String, dynamic> order;
  const _AdminMoneyActions({required this.order});
  @override
  State<_AdminMoneyActions> createState() => _AdminMoneyActionsState();
}

class _AdminMoneyActionsState extends State<_AdminMoneyActions> {
  bool _busy = false;

  String? get _userId => widget.order['user_id']?.toString();
  String get _customerName =>
      ((widget.order['users'] as Map?)?['name'] ?? (widget.order['users'] as Map?)?['email'] ?? 'Customer').toString();
  double get _total => (widget.order['total_amount'] ?? 0).toDouble();
  double get _delivery => (widget.order['delivery_fee'] ?? 0).toDouble();
  String get _orderId => (widget.order['id'] ?? '').toString();

  Future<void> _refund({double? preset, String? presetReason}) async {
    final amountCtl =
        TextEditingController(text: (preset ?? _total).toStringAsFixed(2));
    final reasonCtl = TextEditingController(text: presetReason ?? '');
    bool toWallet = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: const Text('Refund order'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amountCtl, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Amount', prefixText: AppConstants.currencySymbol)),
          const SizedBox(height: 8),
          TextField(controller: reasonCtl, decoration: const InputDecoration(labelText: 'Reason')),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Refund to customer wallet', style: TextStyle(fontSize: 13)),
            subtitle: Text(toWallet ? 'Credits the wallet immediately.' : 'Logs the refund only (handle payout/Stripe manually).', style: const TextStyle(fontSize: 11)),
            value: toWallet, onChanged: (v) => setD(() => toWallet = v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Refund')),
        ],
      )),
    );
    if (ok != true || !mounted) return;
    final amount = double.tryParse(amountCtl.text.trim());
    if (amount == null || amount <= 0) { AppSnackbar.error(context, 'Enter a valid amount'); return; }
    setState(() => _busy = true);
    try {
      final adminId = SupabaseConfig.client.auth.currentUser?.id;
      final res = await SupabaseConfig.client.rpc('admin_refund_order', params: {
        'p_order_id': _orderId, 'p_amount': amount, 'p_reason': reasonCtl.text.trim(),
        'p_admin_id': adminId, 'p_to_wallet': toWallet,
      });
      final m = res is Map ? Map<String, dynamic>.from(res) : {};
      if (mounted) {
        AppSnackbar.success(context, toWallet
            ? 'Refunded ${AppConstants.currencySymbol}${amount.toStringAsFixed(2)} to wallet'
            : 'Refund logged (${AppConstants.currencySymbol}${amount.toStringAsFixed(2)})');
        setState(() {}); // refresh refunded line
      }
      if (m['remaining_refundable'] != null && mounted) {
        // no-op, value available if needed
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double get _paymentCompleted =>
      (widget.order['payment_status'] ?? '').toString() == 'completed' ? 1 : 0;

  /// Waive (reduce) what the customer pays. For an unpaid (cash) order this
  /// lowers the total they owe on delivery; for an already-paid order it refunds
  /// the waived amount to their wallet. Backed by admin_waive_order_amount.
  Future<void> _waive({double? preset, String? presetReason}) async {
    final amountCtl =
        TextEditingController(text: (preset ?? _delivery).toStringAsFixed(2));
    final reasonCtl = TextEditingController(text: presetReason ?? '');
    final paid = _paymentCompleted == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Waive amount'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: amountCtl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
                labelText: 'Amount to waive',
                prefixText: AppConstants.currencySymbol),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: reasonCtl,
            decoration: const InputDecoration(labelText: 'Reason'),
          ),
          const SizedBox(height: 8),
          Text(
            paid
                ? 'This order is already paid — the waived amount is refunded to the customer wallet.'
                : 'Unpaid order — the customer pays this much less on delivery.',
            style: const TextStyle(fontSize: 11),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Waive')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final amount = double.tryParse(amountCtl.text.trim());
    if (amount == null || amount <= 0) {
      AppSnackbar.error(context, 'Enter a valid amount');
      return;
    }
    setState(() => _busy = true);
    try {
      final adminId = SupabaseConfig.client.auth.currentUser?.id;
      final res = await SupabaseConfig.client.rpc('admin_waive_order_amount',
          params: {
            'p_order_id': _orderId,
            'p_amount': amount,
            'p_reason': reasonCtl.text.trim(),
            'p_admin_id': adminId,
          });
      final m = res is Map ? Map<String, dynamic>.from(res) : {};
      if (mounted) {
        AppSnackbar.success(
            context,
            m['method'] == 'wallet_refund'
                ? 'Waived ${AppConstants.currencySymbol}${amount.toStringAsFixed(2)} (refunded to wallet)'
                : 'Waived ${AppConstants.currencySymbol}${amount.toStringAsFixed(2)} — customer pays less');
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_userId == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Admin money actions', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: ElevatedButton.icon(
          onPressed: _busy ? null : _refund,
          icon: const Icon(Icons.currency_exchange_rounded, size: 18),
          label: const Text('Refund'),
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
        )),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(
          onPressed: _busy ? null : () => AdminWalletAdjustSheet.show(
                context, userId: _userId!, customerName: _customerName, onDone: () { if (mounted) setState(() {}); }),
          icon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
          label: const Text('Wallet'),
        )),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _busy ? null : () => _waive(),
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
            label: const Text('Waive amount'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
            ),
          ),
        ),
        if (_delivery > 0) ...[
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _waive(
                        preset: _delivery,
                        presetReason: 'Delivery fee waived',
                      ),
              icon: const Icon(Icons.local_shipping_rounded, size: 18),
              label: Text('Waive delivery (${AppConstants.currencySymbol}${_delivery.toStringAsFixed(0)})'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF2563EB),
                side: const BorderSide(color: Color(0xFF2563EB)),
              ),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 6),
      Text('Waive: reduce what the customer pays (unpaid orders pay less on delivery; paid orders get a wallet refund). Refund: give money back. Wallet: top up / deduct. All actions are audited.',
          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]);
  }
}

// Server-side order search — finds ANY order (including old delivered ones) by
// full/partial Order ID, receipt, or customer, via the admin_search_orders RPC.
class _ServerOrderSearch extends StatefulWidget {
  final String query;
  final List<String> statuses;
  final String typeFilter;
  final Future<void> Function() onRefresh;
  const _ServerOrderSearch({
    required this.query,
    required this.statuses,
    required this.typeFilter,
    required this.onRefresh,
  });
  @override
  State<_ServerOrderSearch> createState() => _ServerOrderSearchState();
}

class _ServerOrderSearchState extends State<_ServerOrderSearch> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _run();
  }

  @override
  void didUpdateWidget(covariant _ServerOrderSearch old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query ||
        old.statuses.join(',') != widget.statuses.join(',') ||
        old.typeFilter != widget.typeFilter) {
      // didUpdateWidget is already followed by build(); assign without setState.
      _future = _run();
    }
  }

  Future<List<Map<String, dynamic>>> _run() async {
    final res = await SupabaseConfig.client.rpc('admin_search_orders', params: {
      'p_q': widget.query,
      'p_statuses': widget.statuses.isEmpty ? null : widget.statuses,
      'p_limit': 50,
    });
    var list = (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    // Apply the same food/grocery vertical filter as the local list.
    if (widget.typeFilter == 'grocery') {
      list = list.where((o) => (o['restaurants'] as Map?)?['store_type'] == 'grocery' || (o['restaurants'] as Map?)?['store_type'] == 'both').toList();
    } else if (widget.typeFilter == 'food') {
      list = list.where((o) => (o['restaurants'] as Map?)?['store_type'] != 'grocery' && (o['restaurants'] as Map?)?['store_type'] != 'both').toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const AppLoadingIndicator(message: 'Searching orders…');
        }
        if (snap.hasError) {
          return AppErrorState(message: friendlyError(snap.error!), onRetry: () => setState(() { _future = _run(); }));
        }
        final orders = snap.data ?? [];
        if (orders.isEmpty) {
          return AppEmptyState(
            icon: Icons.search_off_rounded,
            title: 'No orders match "${widget.query}"',
            subtitle: 'Search by Order ID, receipt number, or customer.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async { await widget.onRefresh(); setState(() { _future = _run(); }); },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: orders.length,
            itemBuilder: (_, i) => _OrderCard(
              order: orders[i],
              onRefresh: () async { await widget.onRefresh(); setState(() { _future = _run(); }); },
            ),
          ),
        );
      },
    );
  }
}

// ── Admin per-order options menu (Notes, Block, Edit Order/Fee, etc.) ────────
class _AdminOrderOptionsButton extends StatelessWidget {
  final Map<String, dynamic> order;
  /// Called after an option changes the order, so the parent sheet/list can
  /// rebuild and reflect the change (e.g. a new payment method).
  final VoidCallback? onChanged;
  const _AdminOrderOptionsButton({required this.order, this.onChanged});

  String get _orderId => (order['id'] ?? '').toString();
  String? get _userId => order['user_id']?.toString();
  String get _customerName => ((order['users'] as Map?)?['name'] ??
          (order['users'] as Map?)?['email'] ?? 'Customer').toString();
  String? get _adminId => SupabaseConfig.client.auth.currentUser?.id;

  Future<dynamic> _rpc(String fn, Map<String, dynamic> params) =>
      SupabaseConfig.client.rpc(fn, params: {...params, 'p_admin_id': _adminId});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => _openMenu(context),
        icon: const Icon(Icons.tune_rounded, size: 18),
        label: const Text('Admin options'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF4F46E5),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
  }

  void _openMenu(BuildContext context) {
    final items = <(IconData, String, Future<void> Function())>[
      (Icons.sticky_note_2_rounded, 'Notes', () => _notes(context)),
      (Icons.timeline_rounded, 'View Order Status', () async => _orderStatus(context)),
      (Icons.receipt_long_rounded, 'View Order History', () async => _orderHistory(context)),
      (Icons.account_balance_wallet_rounded, 'Wallet History', () async => _walletHistory(context)),
      (Icons.credit_card_rounded, 'Credit Card History', () async => _cardHistory(context)),
      (Icons.add_card_rounded, 'Adjust Wallet', () async => _adjustWallet(context)),
      (Icons.edit_note_rounded, 'Edit Order', () async => _editOrder(context)),
      (Icons.schedule_rounded, 'Reschedule Order', () => _reschedule(context)),
      (Icons.local_shipping_rounded, 'Edit Delivery Fee', () => _editDeliveryFee(context)),
      (Icons.storefront_rounded, 'Edit Store Cost (driver pays)', () => _editStoreCost(context)),
      (Icons.payments_rounded, 'Change Payment Method', () => _changePayment(context)),
      (Icons.money_off_rounded, 'Block / Allow Cash Payment', () => _toggleCash(context)),
      (Icons.block_rounded, 'Block Customer', () => _blockCustomer(context)),
    ];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          // Cap the sheet so a long option list never overflows the screen;
          // the options scroll within this height on small devices.
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Select Option',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final it in items)
                    ListTile(
                      leading: Icon(it.$1, color: const Color(0xFF4F46E5)),
                      title: Text(it.$2),
                      onTap: () { Navigator.pop(ctx); it.$3(); },
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _toast(BuildContext c, String m, {bool err = false}) {
    if (err) { AppSnackbar.error(c, m); } else { AppSnackbar.success(c, m); }
  }

  // ── Notes ──
  Future<void> _notes(BuildContext context) async {
    final ctl = TextEditingController(text: (order['admin_notes'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Order notes'),
        content: TextField(
          controller: ctl, maxLines: 4,
          decoration: const InputDecoration(hintText: 'Internal admin note…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await _rpc('admin_set_order_notes', {'p_order_id': _orderId, 'p_notes': ctl.text.trim()});
      order['admin_notes'] = ctl.text.trim();
      if (context.mounted) _toast(context, 'Note saved');
    } catch (e) { if (context.mounted) _toast(context, _msg(e), err: true); }
  }

  // ── Order status ──
  void _orderStatus(BuildContext context) {
    const steps = [
      ('ordered_at', 'Placed'), ('confirmed_at', 'Confirmed'),
      ('preparing_started_at', 'Preparing'), ('ready_at', 'Ready'),
      ('picked_up_at', 'Picked up'), ('on_the_way_at', 'Out for delivery'),
      ('delivered_at', 'Delivered'), ('cancelled_at', 'Cancelled'),
    ];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Status: ${(order['status'] ?? '').toString()}'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in steps)
              if (order[s.$1] != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text('${s.$2}: ${_fmt(order[s.$1])}',
                      style: const TextStyle(fontSize: 13)),
                ),
          ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  // ── Order history (this customer) ──
  void _orderHistory(BuildContext context) {
    if (_userId == null) return;
    _listSheet(context, 'Order history', () async {
      final rows = await SupabaseConfig.client
          .from('orders')
          .select('id, status, total_amount, created_at, payment_method')
          .eq('user_id', _userId!)
          .order('created_at', ascending: false)
          .limit(50);
      return (rows as List).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return '#${m['id'].toString().substring(0, 8).toUpperCase()} · '
            '${m['status']} · ${AppConstants.currencySymbol}${(m['total_amount'] ?? 0).toStringAsFixed(2)} · ${_fmt(m['created_at'])}';
      }).toList();
    });
  }

  // ── Credit card history ──
  void _cardHistory(BuildContext context) {
    if (_userId == null) return;
    _listSheet(context, 'Credit card history', () async {
      final rows = await SupabaseConfig.client
          .from('payments')
          .select('amount, method, status, created_at, order_id')
          .eq('user_id', _userId!)
          .inFilter('method', ['card', 'stripe'])
          .order('created_at', ascending: false)
          .limit(50);
      return (rows as List).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return '${AppConstants.currencySymbol}${(m['amount'] ?? 0).toStringAsFixed(2)} · '
            '${m['status']} · ${_fmt(m['created_at'])}';
      }).toList();
    });
  }

  void _walletHistory(BuildContext context) {
    if (_userId == null) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => AdminWalletHistoryScreen(userId: _userId!, userName: _customerName),
    ));
  }

  void _adjustWallet(BuildContext context) {
    if (_userId == null) return;
    AdminWalletAdjustSheet.show(context, userId: _userId!, customerName: _customerName);
  }

  // ── Reschedule order ──
  // Lets admin set a new scheduled delivery/pickup time. The admin picks a
  // Jamaica wall-clock date+time; we store it as the matching UTC instant
  // (Jamaica is UTC−5 all year), which is how the app reads scheduled_for.
  Future<void> _reschedule(BuildContext context) async {
    // Work in plain (field-based) Jamaica wall-clock DateTimes for the pickers.
    // Mixing UTC-flagged DateTimes (from toJamaicaOf / EstDateTime.now) with the
    // local firstDate confuses showDatePicker, so flatten everything to local
    // calendar values and convert to UTC only when saving.
    final nowJ = EstDateTime.now();
    final nowLocal =
        DateTime(nowJ.year, nowJ.month, nowJ.day, nowJ.hour, nowJ.minute);
    final todayLocal = DateTime(nowJ.year, nowJ.month, nowJ.day);

    final existing = order['scheduled_for'];
    DateTime? seedLocal;
    if (existing != null) {
      final j = toJamaicaOf(existing);
      seedLocal = DateTime(j.year, j.month, j.day, j.hour, j.minute);
    }
    // Default to the existing slot if it's still in the future, else to ~1 hour
    // from now today — so same-day is always the natural default.
    final defaultLocal = (seedLocal != null && seedLocal.isAfter(nowLocal))
        ? seedLocal
        : nowLocal.add(const Duration(hours: 1));

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: defaultLocal,
      firstDate: todayLocal,
      lastDate: todayLocal.add(const Duration(days: 60)),
      helpText: 'Reschedule date (Jamaica time)',
    );
    if (pickedDate == null || !context.mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: defaultLocal.hour, minute: defaultLocal.minute),
      helpText: 'Reschedule time (Jamaica time)',
    );
    if (pickedTime == null || !context.mounted) return;

    // Jamaica wall-clock -> UTC instant to store. Field-based, so it does not
    // depend on the device's timezone. The server (admin_reschedule_order)
    // validates "not in the past" against its own authoritative clock, so a
    // skewed device clock can't wrongly block a valid same-day time here.
    final pickedJ = DateTime(
      pickedDate.year, pickedDate.month, pickedDate.day,
      pickedTime.hour, pickedTime.minute,
    );
    final utcInstant = jamaicaWallClockToUtc(pickedJ);

    try {
      await _rpc('admin_reschedule_order', {
        'p_order_id': _orderId,
        'p_scheduled_for': utcInstant.toIso8601String(),
      });
      if (!context.mounted) return;
      _toast(context,
          'Rescheduled to ${utcInstant.jmFormat("MMM d 'at' h:mm a")}');
      order['scheduled_for'] = utcInstant.toIso8601String();
      order['is_scheduled'] = true;
      onChanged?.call();
    } catch (e) {
      if (context.mounted) _toast(context, friendlyError(e), err: true);
    }
  }

  // ── Edit delivery fee ──
  Future<void> _editDeliveryFee(BuildContext context) async {
    final ctl = TextEditingController(
        text: ((order['delivery_fee'] ?? 0) as num).toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit delivery fee'),
        content: TextField(controller: ctl, keyboardType: TextInputType.number,
            decoration: InputDecoration(prefixText: AppConstants.currencySymbol)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final fee = double.tryParse(ctl.text.trim());
    if (fee == null || fee < 0) { _toast(context, 'Invalid fee', err: true); return; }
    try {
      final r = await _rpc('admin_edit_delivery_fee', {'p_order_id': _orderId, 'p_new_fee': fee});
      final m = r is Map ? r : {};
      order['delivery_fee'] = m['delivery_fee'] ?? fee;
      order['tax_amount'] = m['tax_amount'] ?? order['tax_amount'];
      order['total_amount'] = m['total_amount'] ?? order['total_amount'];
      onChanged?.call();
      if (context.mounted) _toast(context, 'Delivery fee updated');
    } catch (e) { if (context.mounted) _toast(context, _msg(e), err: true); }
  }

  // ── Edit store cost (the cash the driver hands the restaurant) ──
  Future<void> _editStoreCost(BuildContext context) async {
    final current = (order['restaurant_cost_total'] ?? order['subtotal'] ?? 0) as num;
    final ctl = TextEditingController(text: current.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit store cost'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'Amount the driver pays the restaurant in cash at the store.',
                style: TextStyle(fontSize: 12.5, color: Colors.black54)),
            const SizedBox(height: 12),
            TextField(
                controller: ctl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(prefixText: AppConstants.currencySymbol)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final cost = double.tryParse(ctl.text.trim());
    if (cost == null || cost < 0) { _toast(context, 'Invalid amount', err: true); return; }
    try {
      final r = await _rpc('admin_set_order_store_cost',
          {'p_order_id': _orderId, 'p_new_cost': cost});
      final m = r is Map ? r : {};
      order['restaurant_cost_total'] = m['restaurant_cost_total'] ?? cost;
      onChanged?.call();
      if (context.mounted) _toast(context, 'Store cost updated');
    } catch (e) { if (context.mounted) _toast(context, _msg(e), err: true); }
  }

  // ── Change payment method ──
  Future<void> _changePayment(BuildContext context) async {
    const methods = ['cash', 'card', 'wallet'];
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Change payment method'),
        children: [
          for (final m in methods)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Text(m[0].toUpperCase() + m.substring(1)),
            ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    try {
      final r = await _rpc('admin_change_payment_method',
          {'p_order_id': _orderId, 'p_method': chosen});
      order['payment_method'] = chosen;
      if (chosen != 'cash') order['payment_status'] = 'completed';
      onChanged?.call();
      final charged = r is Map && r['wallet_charged'] == true;
      if (context.mounted) {
        _toast(context, charged
            ? 'Payment → wallet · customer wallet charged (carried as debt if short)'
            : 'Payment method → $chosen');
      }
    } catch (e) { if (context.mounted) _toast(context, _msg(e), err: true); }
  }

  // ── Block / allow cash payment (card-only customer) ──
  Future<void> _toggleCash(BuildContext context) async {
    if (_userId == null) return;
    bool current = false;
    try {
      final row = await SupabaseConfig.client
          .from('users').select('cash_disabled').eq('id', _userId!).maybeSingle();
      current = (row?['cash_disabled'] as bool?) ?? false;
    } catch (_) {/* assume cash allowed */}
    final willDisable = !current;
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(willDisable ? 'Block cash payment' : 'Allow cash payment'),
        content: Text(willDisable
            ? 'This customer will only be able to pay by card — the Cash on '
                'Delivery option is hidden and cash orders are rejected.'
            : 'This customer will be able to pay with cash on delivery again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: willDisable ? const Color(0xFFDC2626) : const Color(0xFF059669)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(willDisable ? 'Block cash' : 'Allow cash')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await _rpc('admin_set_cash_disabled', {'p_user_id': _userId, 'p_disabled': willDisable});
      if (context.mounted) {
        _toast(context, willDisable
            ? 'Cash blocked — customer must pay by card'
            : 'Cash payment re-enabled');
      }
    } catch (e) { if (context.mounted) _toast(context, _msg(e), err: true); }
  }

  // ── Block / unblock customer ──
  Future<void> _blockCustomer(BuildContext context) async {
    if (_userId == null) return;
    final reasonCtl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Block customer'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('They will not be able to place new orders until unblocked.',
              style: TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          TextField(controller: reasonCtl,
              decoration: const InputDecoration(labelText: 'Reason (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true), child: const Text('Block')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await _rpc('admin_block_customer',
          {'p_user_id': _userId, 'p_blocked': true, 'p_reason': reasonCtl.text.trim()});
      if (context.mounted) _toast(context, 'Customer blocked');
    } catch (e) { if (context.mounted) _toast(context, _msg(e), err: true); }
  }

  // ── Edit order (line item quantities) ──
  Future<void> _editOrder(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _EditOrderItemsSheet(orderId: _orderId, adminId: _adminId),
    );
  }

  // ── Generic list sheet (order/card history) ──
  void _listSheet(BuildContext context, String title,
      Future<List<String>> Function() loader) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => DraggableScrollableSheet(
        expand: false, initialChildSize: 0.6, maxChildSize: 0.9,
        builder: (ctx, scroll) => Column(children: [
          Padding(padding: const EdgeInsets.all(16),
              child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          Expanded(
            child: FutureBuilder<List<String>>(
              future: loader(),
              builder: (c, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
                final rows = snap.data ?? [];
                if (rows.isEmpty) return const Center(child: Text('Nothing to show'));
                return ListView.separated(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(rows[i], style: const TextStyle(fontSize: 13)),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }

  String _fmt(dynamic v) {
    final t = DateTime.tryParse((v ?? '').toString());
    if (t == null) return '';
    final l = t.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')} '
        '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  String _msg(Object e) => e.toString().replaceAll('Exception: ', '');
}

// Edit order line items (change quantity / remove) with live recompute.
class _EditOrderItemsSheet extends StatefulWidget {
  final String orderId;
  final String? adminId;
  const _EditOrderItemsSheet({required this.orderId, required this.adminId});
  @override
  State<_EditOrderItemsSheet> createState() => _EditOrderItemsSheetState();
}

class _EditOrderItemsSheetState extends State<_EditOrderItemsSheet> {
  late Future<List<Map<String, dynamic>>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await SupabaseConfig.client
        .from('order_items')
        .select('id, item_name, quantity, price, subtotal')
        .eq('order_id', widget.orderId);
    return (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> _setQty(String itemId, int qty) async {
    setState(() => _busy = true);
    try {
      final res = await SupabaseConfig.client.rpc('admin_edit_order_item', params: {
        'p_item_id': itemId, 'p_qty': qty, 'p_admin_id': widget.adminId,
      });
      final m = res is Map ? Map<String, dynamic>.from(res) : {};
      final refunded = (m['refunded'] ?? 0).toDouble();
      final total = (m['total'] ?? 0).toDouble();
      setState(() => _future = _load());
      if (mounted) {
        AppSnackbar.success(
          context,
          refunded > 0
              ? 'Updated — ${AppConstants.currencySymbol}${refunded.toStringAsFixed(2)} refunded to the customer wallet'
              : 'Updated — new total ${AppConstants.currencySymbol}${total.toStringAsFixed(2)}',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e.toString().replaceAll('Exception: ', ''));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false, initialChildSize: 0.6, maxChildSize: 0.9,
      builder: (ctx, scroll) => Column(children: [
        const Padding(padding: EdgeInsets.all(16),
            child: Text('Edit order', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (c, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = snap.data ?? [];
              if (items.isEmpty) return const Center(child: Text('No items'));
              return ListView.separated(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final it = items[i];
                  final qty = (it['quantity'] ?? 1) as int;
                  final id = it['id'].toString();
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(it['item_name']?.toString() ?? 'Item',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text('${AppConstants.currencySymbol}${((it['price'] ?? 0) as num).toStringAsFixed(2)} each'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        onPressed: _busy ? null : () => _setQty(id, qty - 1),
                        icon: const Icon(Icons.remove_circle_outline)),
                      Text('$qty', style: const TextStyle(fontWeight: FontWeight.w700)),
                      IconButton(
                        onPressed: _busy ? null : () => _setQty(id, qty + 1),
                        icon: const Icon(Icons.add_circle_outline)),
                    ]),
                  );
                },
              );
            },
          ),
        ),
        const Padding(padding: EdgeInsets.all(12),
            child: Text('Removing an item (qty 0) deletes it. Totals recompute automatically.',
                style: TextStyle(fontSize: 11))),
      ]),
    );
  }
}

/// Small rounded product thumbnail shown beside an order line item. Falls back
/// to a neutral placeholder icon when the item has no image.
class _ItemThumb extends StatelessWidget {
  final String? url;
  const _ItemThumb({this.url});

  @override
  Widget build(BuildContext context) {
    const size = 40.0;
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: (url != null && url!.trim().isNotEmpty)
          ? AppCachedImage(
              url: url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              decodeWidth: 120,
            )
          : Container(
              width: size,
              height: size,
              color: scheme.surfaceContainerHighest,
              child: Icon(Icons.fastfood_rounded,
                  size: 20, color: scheme.onSurfaceVariant),
            ),
    );
  }
}
