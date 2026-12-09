import 'package:material_ui/material_ui.dart';
import '../../../utils/est_datetime.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/driver/driver_provider.dart';
import '../../../models/ordering/order_model.dart';
import '../../../models/ordering/master_order_model.dart';
import '../../../config/app_constants.dart';
import '../../../widgets/orders/order_countdown_timer.dart';
import '../../../widgets/orders/order_status_timeline.dart';
import '../../../providers/ordering/order_picking_provider.dart';
import '../orders/order_picking_screen.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/friendly_error.dart';
import '../../../core/utils/responsive.dart';
import '../../../config/supabase_config.dart';

/// Prep-time picker shown when a restaurant accepts an order. Returns the
/// chosen minutes (10/15/25/30) or null if the restaurant backs out. The value
/// becomes the order's estimated_prep_minutes + ready_at, which drive the
/// customer ETA and driver dispatch.
Future<int?> showPrepTimePicker(BuildContext context) {
  const options = [10, 15, 25, 30];
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20, 16, 20, 20 + MediaQuery.of(sheetCtx).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('How long until this order is ready?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('The customer sees this as their estimated time.',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              children: options
                  .map((m) => ElevatedButton(
                        onPressed: () => Navigator.pop(sheetCtx, m),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade50,
                          foregroundColor: Colors.green.shade800,
                          elevation: 0,
                          side: BorderSide(color: Colors.green.shade200),
                        ),
                        child: Text('$m min',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    ),
  );
}

class RestaurantOrderManagementScreen extends ConsumerStatefulWidget {
  const RestaurantOrderManagementScreen({super.key});

  @override
  ConsumerState<RestaurantOrderManagementScreen> createState() =>
      _RestaurantOrderManagementScreenState();
}

class _RestaurantOrderManagementScreenState
    extends ConsumerState<RestaurantOrderManagementScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  TabController? _topTabController;
  TabController? _foodStatusTabController;
  TabController? _groceryStatusTabController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Opening this screen (incl. from a push notification tap) should always
    // show the freshest orders. autoDispose means a cold mount refetches, but
    // when the screen is already alive (app was here and got backgrounded) the
    // cached list can be stale — so force a refetch once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshOrders());
  }

  void _refreshOrders() {
    final uid = ref.read(currentUserIdProvider);
    if (uid != null && uid.isNotEmpty) {
      ref.invalidate(ownerAllOrdersProvider(uid));
      ref.invalidate(ownerGroupOrdersProvider(uid));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning to the app (e.g. after tapping a new-order notification from
    // the background) refetches so new orders appear without leaving the screen.
    if (state == AppLifecycleState.resumed) _refreshOrders();
  }

  TabController get topTabController =>
      _topTabController ??= TabController(length: 3, vsync: this);
  // Default to index 1 (Preparing) — orders are auto-approved so Pending is always empty.
  TabController get foodStatusTabController => _foodStatusTabController ??=
      TabController(length: _statusTabs.length, vsync: this, initialIndex: 1);
  TabController get groceryStatusTabController =>
      _groceryStatusTabController ??= TabController(
        length: _statusTabs.length,
        vsync: this,
        initialIndex: 1,
      );

  // Tabs the restaurant owner cares about
  static const _statusTabs = [
    AppConstants.orderPending,
    AppConstants.orderPreparing,
    AppConstants.orderReady,
    AppConstants.orderPickedUp,
    AppConstants.orderDelivered,
  ];

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _topTabController?.dispose();
    _foodStatusTabController?.dispose();
    _groceryStatusTabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(currentUserIdProvider);

    if (currentUserId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Order Management')),
        body: const Center(child: Text('Please log in to manage orders.')),
      );
    }

    final restaurantAsync = ref.watch(restaurantByOwnerProvider(currentUserId));

    return restaurantAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Order Management')),
        body: const AppLoadingIndicator(message: 'Loading restaurant...'),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Order Management')),
        body: AppErrorState(
          message: friendlyError(error),
          onRetry: () =>
              ref.invalidate(restaurantByOwnerProvider(currentUserId)),
        ),
      ),
      data: (restaurant) {
        if (restaurant == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Order Management')),
            body: const AppEmptyState(
              icon: Icons.storefront_rounded,
              title: 'No restaurant found',
              subtitle: 'No restaurant found for your account.',
            ),
          );
        }

        return _buildOrderManagementScaffold(currentUserId);
      },
    );
  }

  Widget _buildOrderManagementScaffold(String ownerId) {
    // Keep the live orders subscription alive WHILE this screen is open so a new
    // order (incl. one opened straight from a push notification, when the
    // dashboard isn't mounted) refreshes the list immediately instead of only
    // after the user leaves and returns.
    ref.watch(ownerOrderRealtimeProvider(ownerId));
    final ordersAsync = ref.watch(ownerAllOrdersProvider(ownerId));
    final restaurantsAsync = ref.watch(restaurantsByOwnerProvider(ownerId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Management'),
        bottom: TabBar(
          controller: topTabController,
          tabs: const [
            Tab(icon: Icon(Icons.restaurant), text: 'Food'),
            Tab(icon: Icon(Icons.local_grocery_store), text: 'Grocery'),
            Tab(icon: Icon(Icons.store_mall_directory_rounded), text: 'Group'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh orders',
            onPressed: () {
              ref.invalidate(ownerAllOrdersProvider(ownerId));
              ref.invalidate(ownerGroupOrdersProvider(ownerId));
            },
          ),
        ],
      ),
      body: ordersAsync.when(
        loading: () => const AppLoadingIndicator(message: 'Loading orders...'),
        error: (error, _) => AppErrorState(
          message: friendlyError(error),
          onRetry: () => ref.invalidate(ownerAllOrdersProvider(ownerId)),
        ),
        data: (allOrders) {
          return restaurantsAsync.when(
            loading: () =>
                const AppLoadingIndicator(message: 'Loading orders...'),
            error: (error, _) => AppErrorState(
              message: friendlyError(error),
              onRetry: () =>
                  ref.invalidate(restaurantsByOwnerProvider(ownerId)),
            ),
            data: (restaurants) {
              final groceryIds = restaurants
                  .where((r) => r.storeType == 'grocery')
                  .map((r) => r.id)
                  .toSet();

              final foodOrders = allOrders
                  .where((o) => !groceryIds.contains(o.restaurantId))
                  .toList();
              final groceryOrders = allOrders
                  .where((o) => groceryIds.contains(o.restaurantId))
                  .toList();

              return TabBarView(
                controller: topTabController,
                children: [
                  _StatusTabSection(
                    tabController: foodStatusTabController,
                    allOrders: foodOrders,
                    ownerId: ownerId,
                    isGrocery: false,
                  ),
                  _StatusTabSection(
                    tabController: groceryStatusTabController,
                    allOrders: groceryOrders,
                    ownerId: ownerId,
                    isGrocery: true,
                  ),
                  _GroupOrdersSection(ownerId: ownerId),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Status sub-tabs (Pending / Preparing / Ready / Delivered) for each type
// ---------------------------------------------------------------------------
class _StatusTabSection extends StatelessWidget {
  final TabController tabController;
  final List<Order> allOrders;
  final String ownerId;
  final bool isGrocery;

  static const _statusTabs = [
    AppConstants.orderPending,
    AppConstants.orderPreparing,
    AppConstants.orderReady,
    AppConstants.orderPickedUp,
    AppConstants.orderDelivered,
  ];

  static const _statusLabels = [
    'Pending',
    'Preparing',
    'Ready',
    'Picked Up',
    'Delivered',
  ];

  /// The "Picked Up" tab covers the whole in-transit phase, so it also shows
  /// orders the driver has already marked out for delivery.
  static bool _statusInTab(String orderStatus, String tabStatus) {
    if (tabStatus == AppConstants.orderPickedUp) {
      return orderStatus == AppConstants.orderPickedUp ||
          orderStatus == AppConstants.orderOnTheWay;
    }
    // The "Pending" tab covers a new order awaiting the restaurant AND one just
    // accepted (prep time set) but not yet marked preparing — so an accepted
    // order stays visible for the "Preparing" step instead of disappearing.
    if (tabStatus == AppConstants.orderPending) {
      return orderStatus == AppConstants.orderPending ||
          orderStatus == 'accepted';
    }
    return orderStatus == tabStatus;
  }

  const _StatusTabSection({
    required this.tabController,
    required this.allOrders,
    required this.ownerId,
    required this.isGrocery,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: tabController,
          isScrollable: true,
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Colors.grey[700],
          indicatorSize: TabBarIndicatorSize.label,
          tabs: _statusLabels.map((label) {
            final count = allOrders
                .where(
                  (o) => _statusInTab(
                    o.status,
                    _statusTabs[_statusLabels.indexOf(label)],
                  ),
                )
                .length;
            return Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label),
                  if (count > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }).toList(),
        ),
        Expanded(
          child: TabBarView(
            controller: tabController,
            children: _statusTabs.map((status) {
              final filtered =
                  allOrders.where((o) => _statusInTab(o.status, status)).toList()
                    ..sort((a, b) => b.orderedAt.compareTo(a.orderedAt));
              return _OrderListView(
                orders: filtered,
                status: status,
                ownerId: ownerId,
                isGrocery: isGrocery,
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Order list for a single tab
// ---------------------------------------------------------------------------
class _OrderListView extends ConsumerWidget {
  final List<Order> orders;
  final String status;
  final String ownerId;
  final bool isGrocery;

  const _OrderListView({
    required this.orders,
    required this.status,
    required this.ownerId,
    this.isGrocery = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (orders.isEmpty) {
      return AppEmptyState(
        icon: Icons.receipt_long,
        title: 'No ${status.replaceAll('_', ' ')} orders',
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(ownerAllOrdersProvider(ownerId));
      },
      child: ListView.builder(
        padding: EdgeInsets.all(Responsive.cardPadding(context)),
        itemCount: orders.length,
        itemBuilder: (context, index) {
          return _OrderCard(
            order: orders[index],
            ownerId: ownerId,
            isGrocery: isGrocery,
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Individual order card
// ---------------------------------------------------------------------------
class _OrderCard extends ConsumerStatefulWidget {
  final Order order;
  final String ownerId;
  final bool isGrocery;

  const _OrderCard({
    required this.order,
    required this.ownerId,
    this.isGrocery = false,
  });

  @override
  ConsumerState<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends ConsumerState<_OrderCard> {
  bool _isUpdating = false;
  bool _itemsExpanded = false;

  Future<void> _updateStatus(String newStatus, {int? prepMinutes}) async {
    setState(() => _isUpdating = true);
    try {
      final orderService = ref.read(orderServiceProvider);
      await orderService.updateOrderStatus(
        widget.order.id,
        newStatus,
        prepMinutes: prepMinutes,
      );
      ref.invalidate(ownerAllOrdersProvider(widget.ownerId));
      if (mounted) {
        AppSnackbar.success(
          context,
          'Order #${widget.order.id.substring(0, 8)} updated to ${newStatus.replaceAll('_', ' ')}',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  /// On Accept, the restaurant must choose how long the order will take to be
  /// ready. The chosen minutes drive the customer ETA and driver dispatch.
  Future<void> _acceptWithPrepTime() async {
    final chosen = await showPrepTimePicker(context);
    if (chosen == null) return; // cancelled — do not accept
    await _updateStatus(AppConstants.orderPreparing, prepMinutes: chosen);
  }

  void _showStatusTimeline(BuildContext context, String orderId) {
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

  Color _statusColor(String status) {
    switch (status) {
      case AppConstants.orderPending:
        return Colors.orange;
      case AppConstants.orderConfirmed:
        return Colors.blue;
      case AppConstants.orderPreparing:
        return Colors.amber.shade700;
      case AppConstants.orderReady:
        return Colors.green;
      case AppConstants.orderDelivered:
        return Colors.teal;
      case AppConstants.orderCancelled:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final timeFormat = DateFormat('hh:mm a');
    final dateFormat = DateFormat('MMM dd, yyyy');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(Responsive.cardPadding(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: order id + time
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Order #${order.id.substring(0, 8).toUpperCase()}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: Responsive.headingSmall(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (order.isHotBiteNow) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF5A1F),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.bolt_rounded,
                                  size: 12, color: Colors.white),
                              SizedBox(width: 3),
                              Text(
                                'HotBite Now',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (order.isPriority) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEA580C),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.flash_on_rounded,
                                  size: 12, color: Colors.white),
                              SizedBox(width: 3),
                              Text('PRIORITY',
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white)),
                            ],
                          ),
                        ),
                      ],
                      if (order.isPickup) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF6366F1,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.shopping_bag_rounded,
                                size: 12,
                                color: Color(0xFF6366F1),
                              ),
                              SizedBox(width: 3),
                              Text(
                                'PICKUP',
                                style: TextStyle(
                                  color: Color(0xFF6366F1),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (order.isMultiRestaurant) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.deepOrange.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.store_mall_directory_rounded,
                                size: 12,
                                color: Colors.deepOrange,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'MULTI',
                                style: TextStyle(
                                  color: Colors.deepOrange,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => _showStatusTimeline(context, order.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _statusColor(order.status).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          order.status.replaceAll('_', ' ').toUpperCase(),
                          style: TextStyle(
                            color: _statusColor(order.status),
                            fontWeight: FontWeight.w600,
                            fontSize: Responsive.smallText(context),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.history_rounded,
                            size: 14, color: _statusColor(order.status)),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 4),
            Text(
              '${dateFormat.format(toJamaicaOf(order.orderedAt))} at ${timeFormat.format(toJamaicaOf(order.orderedAt))}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),

            // Countdown timer (active orders only)
            if (order.status != AppConstants.orderDelivered &&
                order.status != AppConstants.orderCancelled) ...[
              const SizedBox(height: 8),
              OrderCountdownTimer(
                orderedAt: order.orderedAt,
                estimatedMinutes: order.estimatedPrepMinutes,
                scheduledFor: order.scheduledFor,
              ),
            ],

            const Divider(height: 20),

            // Order items — tap to expand
            InkWell(
              onTap: () => setState(() => _itemsExpanded = !_itemsExpanded),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      widget.isGrocery
                          ? Icons.shopping_basket_rounded
                          : Icons.restaurant_menu_rounded,
                      size: 18,
                      color: widget.isGrocery
                          ? Colors.green[700]
                          : Colors.deepOrange[700],
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${order.items.length} item${order.items.length == 1 ? '' : 's'}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: widget.isGrocery
                              ? Colors.green[700]
                              : Colors.deepOrange[700],
                        ),
                      ),
                    ),
                    // Grocery picking progress (only while it's being fulfilled)
                    if (widget.isGrocery &&
                        (order.status == AppConstants.orderPending ||
                            order.status == AppConstants.orderConfirmed ||
                            order.status == AppConstants.orderPreparing))
                      _PickProgressChip(orderId: order.id),
                    AnimatedRotation(
                      turns: _itemsExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more,
                        color: widget.isGrocery
                            ? Colors.green[700]
                            : Colors.deepOrange[700],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Column(
                children: order.items
                    .map(
                      (item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Text(
                              '${item.quantity}x',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(item.itemName)),
                            Text(
                              '${AppConstants.currencySymbol}${item.subtotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
              crossFadeState: _itemsExpanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 200),
            ),

            const Divider(height: 20),

            // Total + payment
            Row(
              children: [
                Expanded(
                  // The store is paid the ITEMS subtotal (what the driver hands
                  // over in cash) — not the customer's total, which also carries
                  // the platform's delivery and service fees.
                  child: Text(
                    'You receive: ${AppConstants.currencySymbol}${order.subtotal.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: Responsive.headingSmall(context),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (order.paymentMethod != null)
                  Chip(
                    label: Text(
                      order.paymentMethod!,
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),

            // Delivery address
            if (order.deliveryAddress != null &&
                order.deliveryAddress!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.location_on, size: 16, color: Colors.grey[700]),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.deliveryAddress!,
                      style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                    ),
                  ),
                ],
              ),
            ],

            // Assigned driver (shown once a driver has been assigned).
            if (order.driverId != null && order.driverId!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Consumer(
                builder: (context, ref, _) {
                  final info =
                      ref.watch(orderDriverInfoProvider(order.id)).valueOrNull;
                  final name = (info?['name'] as String?) ?? 'Driver assigned';
                  final img = info?['profile_image_url'] as String?;
                  final vehicle = info?['vehicle_type'] as String?;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF22C55E).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          backgroundColor:
                              const Color(0xFF22C55E).withValues(alpha: 0.15),
                          backgroundImage: (img != null && img.isNotEmpty)
                              ? NetworkImage(img)
                              : null,
                          child: (img == null || img.isEmpty)
                              ? const Icon(Icons.delivery_dining_rounded,
                                  size: 16, color: Color(0xFF16A34A))
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Assigned Driver',
                                style: TextStyle(
                                    fontSize: 11, color: Color(0xFF6B7280)),
                              ),
                              Text(
                                vehicle != null && vehicle.isNotEmpty
                                    ? '$name  ·  $vehicle'
                                    : name,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.check_circle_rounded,
                            size: 18, color: const Color(0xFF16A34A)),
                      ],
                    ),
                  );
                },
              ),
            ],

            // Notes
            if (order.notes != null && order.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.note, size: 16, color: Colors.grey[700]),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.notes!,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey[700],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            // Pickup order notice
            if (order.isPickup) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.directions_walk_rounded,
                          size: 18,
                          color: Color(0xFF6366F1),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Customer is coming to pick up this order',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: Color(0xFF6366F1),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (order.pickupCode != null &&
                        order.pickupCode!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            'Pickup Code: ',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6366F1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              order.pickupCode!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Grocery picking: let staff scan/tick items while the order is
            // still being fulfilled (pending → preparing).
            if (widget.isGrocery &&
                (order.status == AppConstants.orderPending ||
                    order.status == AppConstants.orderConfirmed ||
                    order.status == AppConstants.orderPreparing)) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context)
                      .push(
                        MaterialPageRoute(
                          builder: (_) => OrderPickingScreen(order: order),
                        ),
                      )
                      // Refresh the progress chip after picking.
                      .then((_) =>
                          ref.invalidate(orderPickProgressProvider(order.id))),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Pick / scan items'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF059669),
                    side: const BorderSide(color: Color(0xFF059669)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Action buttons based on current status
            if (_isUpdating)
              const Center(child: CircularProgressIndicator())
            else
              _buildActionButtons(order),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(Order order) {
    switch (order.status) {
      case AppConstants.orderPending:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _confirmReject(order),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Reject'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _acceptWithPrepTime,
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Accept'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        );

      case AppConstants.orderPreparing:
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _updateStatus(AppConstants.orderReady),
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: const Text('Mark as Ready'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
        );

      case AppConstants.orderReady:
        if (order.isPickup) {
          // Pickup order: set code or verify customer code
          if (order.pickupCode == null || order.pickupCode!.isEmpty) {
            return SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showSetPickupCodeDialog(order),
                icon: const Icon(Icons.pin_rounded, size: 18),
                label: const Text('Set Pickup Code'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                ),
              ),
            );
          } else {
            return SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showVerifyPickupCodeDialog(order),
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Verify Code & Complete'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                ),
              ),
            );
          }
        }
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: null, // driver picks up; restaurant just waits
            icon: const Icon(Icons.delivery_dining, size: 18),
            label: const Text('Waiting for driver pickup'),
          ),
        );

      case AppConstants.orderDelivered:
        return const SizedBox.shrink(); // no action needed

      default:
        return const SizedBox.shrink();
    }
  }

  void _showSetPickupCodeDialog(Order order) {
    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Pickup Code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Enter a 4-digit code the customer must provide when picking up their order.',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: codeController,
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
              ),
              decoration: InputDecoration(
                hintText: '0000',
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF6366F1),
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final code = codeController.text.trim();
              if (code.length != 4) {
                AppSnackbar.error(ctx, 'Please enter a 4-digit code');
                return;
              }
              Navigator.of(ctx).pop();
              setState(() => _isUpdating = true);
              try {
                final orderService = ref.read(orderServiceProvider);
                await orderService.setPickupCode(order.id, code);
                ref.invalidate(ownerAllOrdersProvider(widget.ownerId));
                if (mounted) {
                  AppSnackbar.success(context, 'Pickup code set to $code');
                }
              } catch (e) {
                if (mounted) {
                  AppSnackbar.error(context, friendlyError(e));
                }
              } finally {
                if (mounted) setState(() => _isUpdating = false);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
            ),
            child: const Text('Set Code'),
          ),
        ],
      ),
    );
  }

  void _showVerifyPickupCodeDialog(Order order) {
    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify Pickup Code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Ask the customer for their pickup code and enter it below to complete the order.',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: codeController,
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
              ),
              decoration: InputDecoration(
                hintText: '0000',
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.green, width: 2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final code = codeController.text.trim();
              if (code.length != 4) {
                AppSnackbar.error(ctx, 'Please enter a 4-digit code');
                return;
              }
              Navigator.of(ctx).pop();
              setState(() => _isUpdating = true);
              try {
                final orderService = ref.read(orderServiceProvider);
                final verified = await orderService.verifyPickupCode(
                  order.id,
                  code,
                );
                if (verified) {
                  ref.invalidate(ownerAllOrdersProvider(widget.ownerId));
                  if (mounted) {
                    AppSnackbar.success(
                      context,
                      'Pickup verified! Order completed.',
                    );
                  }
                } else {
                  if (mounted) {
                    AppSnackbar.error(
                      context,
                      'Invalid pickup code. Please try again.',
                    );
                  }
                }
              } catch (e) {
                if (mounted) {
                  AppSnackbar.error(context, friendlyError(e));
                }
              } finally {
                if (mounted) setState(() => _isUpdating = false);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Verify & Complete'),
          ),
        ],
      ),
    );
  }

  void _confirmReject(Order order) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Order?'),
        content: Text(
          'Are you sure you want to reject order #${order.id.substring(0, 8).toUpperCase()}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _updateStatus(AppConstants.orderCancelled);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Group Orders tab — shows restaurant_orders from master_orders (new schema)
// =============================================================================

class _GroupOrdersSection extends ConsumerWidget {
  final String ownerId;
  const _GroupOrdersSection({required this.ownerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(restaurantOrdersRealtimeProvider(ownerId));
    final ordersAsync = ref.watch(ownerGroupOrdersProvider(ownerId));

    return ordersAsync.when(
      loading: () => const AppLoadingIndicator(message: 'Loading group orders…'),
      error: (e, _) => AppErrorState(
        message: friendlyError(e),
        onRetry: () => ref.invalidate(ownerGroupOrdersProvider(ownerId)),
      ),
      data: (orders) {
        if (orders.isEmpty) {
          return const AppEmptyState(
            icon: Icons.store_mall_directory_rounded,
            title: 'No group orders yet',
            subtitle: 'Multi-restaurant orders will appear here',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(ownerGroupOrdersProvider(ownerId)),
          child: ListView.builder(
            padding: EdgeInsets.all(Responsive.cardPadding(context)),
            itemCount: orders.length,
            itemBuilder: (_, i) => _GroupOrderCard(ro: orders[i], ownerId: ownerId),
          ),
        );
      },
    );
  }
}

class _GroupOrderCard extends ConsumerStatefulWidget {
  final RestaurantOrder ro;
  final String ownerId;
  const _GroupOrderCard({required this.ro, required this.ownerId});

  @override
  ConsumerState<_GroupOrderCard> createState() => _GroupOrderCardState();
}

class _GroupOrderCardState extends ConsumerState<_GroupOrderCard> {
  bool _updating = false;

  static Color _statusColor(String status) {
    switch (status) {
      case 'ready':     return const Color(0xFF528BFF);
      case 'preparing': return const Color(0xFFF59E0B);
      case 'accepted':  return const Color(0xFF3B82F6);
      case 'cancelled': return Colors.red;
      default:          return const Color(0xFF9CA3AF);
    }
  }

  Future<void> _updateStatus(String newStatus, {int? prepMinutes}) async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      final nowDt = DateTime.now();
      final now = nowDt.toIso8601String();
      final patch = <String, dynamic>{'status': newStatus, 'updated_at': now};
      if (newStatus == 'accepted')  patch['confirmed_at']  = now;
      if (newStatus == 'preparing') patch['preparing_at']  = now;
      if (newStatus == 'ready')     patch['ready_at']      = now;
      if (newStatus == 'cancelled') patch['cancelled_at']  = now;
      // Restaurant's chosen prep time on accept → estimated minutes + ready-by.
      if (prepMinutes != null && prepMinutes > 0) {
        patch['estimated_prep_minutes'] = prepMinutes;
        patch['ready_at'] = nowDt.add(Duration(minutes: prepMinutes)).toIso8601String();
      }

      await SupabaseConfig.client
          .from('restaurant_orders')
          .update(patch)
          .eq('id', widget.ro.id);

      ref.invalidate(ownerGroupOrdersProvider(widget.ownerId));
    } catch (e) {
      AppLogger.error('_GroupOrderCard._updateStatus: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ro       = widget.ro;
    final color    = _statusColor(ro.status);
    final currency = AppConstants.currencySymbol;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color:        Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              color:        color.withValues(alpha: 0.07),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order #${ro.restaurantOrderNumber ?? ro.id.substring(0, 8).toUpperCase()}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Text(
                        DateFormat('MMM d · h:mm a').format(toJamaicaOf(ro.createdAt)),
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // Multi badge
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color:        Colors.deepOrange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('MULTI',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.deepOrange)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color:        color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    ro.status.replaceAll('_', ' ').toUpperCase(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                  ),
                ),
              ],
            ),
          ),

          // ── Delivery info ────────────────────────────────────────────────
          if (ro.deliveryAddress != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 13, color: Color(0xFF6B7280)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      ro.deliveryAddress!,
                      style: TextStyle(fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (ro.contactlessDelivery)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color:        const Color(0xFF6366F1).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('Contactless',
                          style: TextStyle(fontSize: 9, color: Color(0xFF6366F1), fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ),

          // ── Items ────────────────────────────────────────────────────────
          if (ro.items != null && ro.items!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: ro.items!.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Text('${item.quantity}×',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(item.itemName,
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis),
                        ),
                        Text('$currency${item.subtotal.toStringAsFixed(0)}',
                            style: TextStyle(fontSize: 12,
                                color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),

          // ── Subtotal + notes ─────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Row(
              children: [
                Text('Subtotal: $currency${ro.subtotal.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                if (ro.notes != null && ro.notes!.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Note: ${ro.notes}',
                        style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic,
                            color: Theme.of(context).colorScheme.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis),
                  ),
                ],
              ],
            ),
          ),

          // ── Action buttons ───────────────────────────────────────────────
          if (ro.status != 'cancelled' && ro.status != 'ready')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
              child: _updating
                  ? const Center(child: Padding(
                      padding: EdgeInsets.all(8),
                      child: CircularProgressIndicator(strokeWidth: 2)))
                  : Wrap(
                      spacing: 8, runSpacing: 6,
                      children: [
                        if (ro.status == 'pending')
                          ElevatedButton.icon(
                            onPressed: () async {
                              final m = await showPrepTimePicker(context);
                              if (m == null) return;
                              await _updateStatus('accepted', prepMinutes: m);
                            },
                            icon: const Icon(Icons.check_circle_outline, size: 15),
                            label: const Text('Accept'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF3B82F6),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        if (ro.status == 'accepted')
                          ElevatedButton.icon(
                            onPressed: () => _updateStatus('preparing'),
                            icon: const Icon(Icons.restaurant_menu, size: 15),
                            label: const Text('Preparing'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF59E0B),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        if (ro.status == 'preparing')
                          ElevatedButton.icon(
                            onPressed: () => _updateStatus('ready'),
                            icon: const Icon(Icons.done_all, size: 15),
                            label: const Text('Ready for Pickup'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF528BFF),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        if (ro.status == 'pending' || ro.status == 'accepted')
                          OutlinedButton.icon(
                            onPressed: () => _confirmCancel(context),
                            icon: const Icon(Icons.cancel_outlined, size: 15),
                            label: const Text('Cancel'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              side: const BorderSide(color: Colors.red),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                      ],
                    ),
            )
          else if (ro.status == 'ready')
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF528BFF)),
                  const SizedBox(width: 6),
                  const Text('Ready for pickup',
                      style: TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13,
                        color: Color(0xFF528BFF),
                      )),
                ],
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    );
  }

  void _confirmCancel(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this restaurant\'s order?'),
        content: const Text(
          'This will cancel only your restaurant\'s portion. '
          'Other restaurants in this group order are not affected.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('No')),
          TextButton(
            onPressed: () { Navigator.pop(ctx); _updateStatus('cancelled'); },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
  }
}

/// Small "N/M picked" badge on a grocery order card, from a light progress
/// query. Hidden until there's at least one item.
class _PickProgressChip extends ConsumerWidget {
  final String orderId;
  const _PickProgressChip({required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(orderPickProgressProvider(orderId));
    return async.maybeWhen(
      data: (p) {
        if (!p.hasItems) return const SizedBox.shrink();
        final done = p.allPicked;
        final color = done
            ? const Color(0xFF067647)
            : (p.started ? const Color(0xFF0E7490) : Colors.grey);
        return Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                done ? Icons.check_circle : Icons.shopping_basket_outlined,
                size: 13,
                color: color,
              ),
              const SizedBox(width: 4),
              Text(
                done ? 'Picked' : '${p.pickedLines}/${p.totalLines} picked',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
