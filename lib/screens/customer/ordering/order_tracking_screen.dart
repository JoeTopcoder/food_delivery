import '../../../utils/est_datetime.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import '../../../core/utils/responsive.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_logger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import '../../../modules/rides/services/routing_service.dart';
import '../../../models/ordering/order_model.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/delivery/location_provider.dart';
import '../../../providers/comms/chat_provider.dart';
import '../../../widgets/common/sos_button.dart';
import '../../../widgets/orders/order_countdown_timer.dart';
import '../../../utils/friendly_error.dart';
import '../../../providers/driver/driver_provider.dart';
import '../../../providers/money/wallet_provider.dart';
import '../../../utils/app_feedback_widgets.dart';
import 'package:food_driver/config/app_constants.dart';
import '../../../config/supabase_config.dart';
import '../../../utils/context_extensions.dart';
import '../../../widgets/common/app_map_tiles.dart';

class OrderTrackingScreen extends ConsumerStatefulWidget {
  final String? orderId;
  const OrderTrackingScreen({super.key, this.orderId});

  @override
  ConsumerState<OrderTrackingScreen> createState() =>
      _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends ConsumerState<OrderTrackingScreen> {
  final MapController _mapController = MapController();

  int _getStatusIndex(String status) {
    switch (status) {
      case 'pending':
        return 0;
      case 'confirmed':
        return 1;
      case 'preparing':
        return 2;
      case 'ready':
        return 3;
      case 'picked_up':
      case 'out_for_delivery':
        return 4;
      case 'delivered':
        return 5;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderId = widget.orderId;

    if (orderId == null || orderId.isEmpty) {
      final currentUserId = ref.watch(currentUserIdProvider);
      if (currentUserId == null) {
        return const Scaffold(body: Center(child: Text('Not logged in')));
      }
      final ordersAsync = ref.watch(userOrdersProvider(currentUserId));
      return ordersAsync.when(
        data: (orders) {
          if (orders.isEmpty) {
            return Scaffold(
              appBar: AppBar(title: const Text('Order Tracking')),
              body: const AppEmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'No Orders Found',
                subtitle: 'Your order history will appear here',
              ),
            );
          }
          return _buildContent(orders.first);
        },
        loading: () => const Scaffold(
          body: AppLoadingIndicator(message: 'Loading orders...'),
        ),
        error: (err, _) =>
            Scaffold(body: AppErrorState(message: friendlyError(err))),
      );
    }

    final orderAsync = ref.watch(orderByIdOrGroupIdProvider(orderId));
    return orderAsync.when(
      data: (order) {
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Order Tracking')),
            body: const AppEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Order Not Found',
              subtitle: 'This order may have been removed',
            ),
          );
        }
        return _buildContent(order);
      },
      loading: () => const Scaffold(
        body: AppLoadingIndicator(message: 'Loading order...'),
      ),
      error: (err, _) =>
          Scaffold(body: AppErrorState(message: friendlyError(err))),
    );
  }

  Widget _buildContent(Order order) {
    // Watch real-time order updates
    final realtimeAsync = ref.watch(orderRealtimeStreamProvider(order.id));
    final liveOrder = realtimeAsync.when(
      data: (data) {
        if (data == null) return order;
        return order.copyWith(
          status: data['status'] as String? ?? order.status,
          driverId: data['driver_id'] as String? ?? order.driverId,
          estimatedDeliveryAt: data['estimated_delivery_at'] != null
              ? DateTime.tryParse(data['estimated_delivery_at'] as String)
              : order.estimatedDeliveryAt,
          deliveryOtp: data['delivery_otp'] as String? ?? order.deliveryOtp,
          pickupCode: data['pickup_code'] as String? ?? order.pickupCode,
          deliveryOtpVerified:
              data['delivery_otp_verified'] as bool? ??
              order.deliveryOtpVerified,
        );
      },
      loading: () => order,
      error: (_, _) => order,
    );

    final statusIndex = _getStatusIndex(liveOrder.status);
    final driverId = liveOrder.driverId;

    // Watch live driver location if a driver is assigned
    Map<String, dynamic>? driverLocation;
    if (driverId != null && driverId.isNotEmpty) {
      final locationAsync = ref.watch(driverLocationStreamProvider(driverId));
      driverLocation = locationAsync.asData?.value;
    }

    final hasMap =
        !order.isPickup &&
        driverId != null &&
        driverId.isNotEmpty &&
        statusIndex >= 4 &&
        liveOrder.status != 'delivered' &&
        driverLocation != null &&
        driverLocation['latitude'] != null &&
        driverLocation['longitude'] != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Order #${order.id.substring(0, 8).toUpperCase()}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        actions: [const SosButton()],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Status banner
            _StatusBanner(status: liveOrder.status, statusIndex: statusIndex),

            // Countdown timer (active orders only)
            if (liveOrder.status != 'delivered' &&
                liveOrder.status != 'cancelled')
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: OrderCountdownTimer(
                  orderedAt: order.orderedAt,
                  estimatedMinutes: order.estimatedPrepMinutes,
                  scheduledFor: order.scheduledFor,
                ),
              ),

            // Live map (only during delivery)
            if (hasMap)
              _LiveMap(
                driverLocation: driverLocation,
                deliveryLat: order.deliveryLatitude,
                deliveryLng: order.deliveryLongitude,
                mapController: _mapController,
              ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Delivery PIN card (contactless, not yet delivered)
                  if (!order.isPickup &&
                      order.contactlessDelivery &&
                      order.deliveryOtp != null &&
                      liveOrder.status != 'delivered' &&
                      liveOrder.status != 'cancelled')
                    _DeliveryPinCard(otp: order.deliveryOtp!),

                  if (!order.isPickup &&
                      order.contactlessDelivery &&
                      order.deliveryOtp != null &&
                      liveOrder.status != 'delivered' &&
                      liveOrder.status != 'cancelled')
                    const SizedBox(height: 12),

                  // Pickup code card (pickup orders)
                  if (order.isPickup &&
                      liveOrder.status != 'delivered' &&
                      liveOrder.status != 'cancelled')
                    _PickupCodeCard(pickupCode: order.pickupCode),

                  if (order.isPickup &&
                      liveOrder.status != 'delivered' &&
                      liveOrder.status != 'cancelled')
                    const SizedBox(height: 12),

                  // ETA display
                  if (liveOrder.estimatedDeliveryAt != null &&
                      liveOrder.status != 'delivered' &&
                      liveOrder.status != 'cancelled')
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.schedule,
                            color: Color(0xFF10B981),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Estimated delivery: ${DateFormat.jm().format(toJamaicaOf(liveOrder.estimatedDeliveryAt!))}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF10B981),
                              fontSize: 14,
                            ),
                          ),
                          if (liveOrder.estimatedDeliveryAt!.isAfter(
                            DateTime.now(),
                          )) ...[
                            const SizedBox(width: 6),
                            Text(
                              '(${liveOrder.estimatedDeliveryAt!.difference(DateTime.now()).inMinutes} min)',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                  // Driver info card (shown once a driver is assigned)
                  if (driverId != null &&
                      driverId.isNotEmpty &&
                      liveOrder.status != 'cancelled') ...[
                    _DriverInfoCard(driverId: driverId),
                    const SizedBox(height: 12),
                  ],

                  // Timeline card
                  _TimelineCard(order: liveOrder, statusIndex: statusIndex),
                  const SizedBox(height: 12),

                  // Order items card
                  _OrderDetailsCard(order: liveOrder),

                  const SizedBox(height: 12),

                  // Delivery address
                  if (order.deliveryAddress != null)
                    _AddressCard(address: order.deliveryAddress!),

                  const SizedBox(height: 12),

                  // Rate order button (delivered only, not yet rated)
                  if (liveOrder.status == 'delivered' &&
                      liveOrder.userRating == null)
                    _RateButton(order: liveOrder),

                  // Cancel order
                  if (const {
                    'draft',
                    'pending',
                    'confirmed',
                    'accepted',
                    'preparing',
                  }.contains(liveOrder.status)) ...[
                    const SizedBox(height: 8),
                    _CancelOrderButton(
                      orderId: order.id,
                      paymentMethod: liveOrder.paymentMethod,
                    ),
                  ],

                  // Chat with driver (active orders with driver assigned)
                  if (driverId != null &&
                      driverId.isNotEmpty &&
                      liveOrder.status != 'delivered' &&
                      liveOrder.status != 'cancelled') ...[
                    const SizedBox(height: 8),
                    _ChatButton(orderId: order.id, driverId: driverId),
                  ],

                  // Contact Support (all non-cancelled orders)
                  if (liveOrder.status != 'cancelled') ...[
                    const SizedBox(height: 8),
                    _SupportChatButton(orderId: order.id),
                  ],

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Driver Info Card ─────────────────────────────────────────────────────────

class _DriverInfoCard extends ConsumerWidget {
  final String driverId;
  const _DriverInfoCard({required this.driverId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final infoAsync = ref.watch(driverPublicInfoProvider(driverId));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6),
        ],
      ),
      child: Row(
        children: [
          infoAsync.when(
            data: (info) {
              final imageUrl = info['profileImageUrl'];
              return CircleAvatar(
                radius: 24,
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
                backgroundImage: imageUrl != null
                    ? NetworkImage(imageUrl)
                    : null,
                child: imageUrl == null
                    ? Icon(
                        Icons.person_rounded,
                        color: AppTheme.primaryColor,
                        size: 26,
                      )
                    : null,
              );
            },
            loading: () => CircleAvatar(
              radius: 24,
              backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
              child: Icon(
                Icons.person_rounded,
                color: AppTheme.primaryColor,
                size: 26,
              ),
            ),
            error: (_, __) => CircleAvatar(
              radius: 24,
              backgroundColor: Colors.grey.withValues(alpha: 0.12),
              child: const Icon(Icons.person_rounded, color: Colors.grey),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your Driver',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                infoAsync.when(
                  data: (info) => Text(
                    info['name'] ?? 'Driver',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  loading: () => Container(
                    height: 14,
                    width: 100,
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  error: (_, __) => const Text('Driver'),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF6366F1).withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF22C55E),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                const Text(
                  'On the way',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6366F1),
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

// ─── Status Banner ────────────────────────────────────────────────────────────

class _StatusBanner extends StatelessWidget {
  final String status;
  final int statusIndex;
  const _StatusBanner({required this.status, required this.statusIndex});

  Color get _color {
    switch (status) {
      case 'delivered':
        return const Color(0xFF10B981);
      case 'out_for_delivery':
      case 'picked_up':
        return const Color(0xFF6366F1);
      case 'preparing':
        return const Color(0xFFF59E0B);
      case 'cancelled':
        return Colors.red;
      default:
        return AppTheme.primaryColor;
    }
  }

  IconData get _icon {
    switch (status) {
      case 'delivered':
        return Icons.check_circle_rounded;
      case 'out_for_delivery':
      case 'picked_up':
        return Icons.directions_bike_rounded;
      case 'preparing':
        return Icons.restaurant_rounded;
      case 'cancelled':
        return Icons.cancel_rounded;
      default:
        return Icons.receipt_long_rounded;
    }
  }

  String get _label {
    switch (status) {
      case 'pending':
        return 'Order Placed';
      case 'confirmed':
        return 'Order Confirmed';
      case 'preparing':
        return 'Preparing Your Food';
      case 'ready':
        return 'Ready for Pickup';
      case 'out_for_delivery':
      case 'picked_up':
        return 'Out for Delivery';
      case 'delivered':
        return 'Order Delivered!';
      case 'cancelled':
        return 'Order Cancelled';
      default:
        return status.replaceAll('_', ' ').toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      color: _color,
      child: Column(
        children: [
          Icon(_icon, color: Colors.white, size: 40),
          const SizedBox(height: 8),
          Text(
            _label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Live Map ─────────────────────────────────────────────────────────────────

class _LiveMap extends StatefulWidget {
  final Map<String, dynamic>? driverLocation;
  final double? deliveryLat;
  final double? deliveryLng;
  final MapController mapController;

  const _LiveMap({
    required this.driverLocation,
    required this.deliveryLat,
    required this.deliveryLng,
    required this.mapController,
  });

  @override
  State<_LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<_LiveMap> {
  final _routing = RoutingService();
  List<LatLng> _routePoints = [];
  String? _eta;
  LatLng? _lastDriverPos;
  bool _fetching = false;

  @override
  void didUpdateWidget(_LiveMap old) {
    super.didUpdateWidget(old);
    final lat = (widget.driverLocation?['latitude'] as num?)?.toDouble();
    final lng = (widget.driverLocation?['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final newPos = LatLng(lat, lng);

    // Only refetch route when driver moves >30 m
    if (_lastDriverPos != null) {
      final moved = const Distance().as(
        LengthUnit.Meter,
        _lastDriverPos!,
        newPos,
      );
      if (moved < 30 && _routePoints.isNotEmpty) {
        // Still pan the map to follow driver
        widget.mapController.move(newPos, widget.mapController.camera.zoom);
        return;
      }
    }
    _lastDriverPos = newPos;
    _fetchRoute(newPos);
  }

  Future<void> _fetchRoute(LatLng driver) async {
    final dLat = widget.deliveryLat;
    final dLng = widget.deliveryLng;
    if (dLat == null || dLng == null || _fetching) return;
    _fetching = true;
    try {
      final result = await _routing.getDrivingRoute(
        start: driver,
        end: LatLng(dLat, dLng),
      );
      if (!mounted) return;
      setState(() {
        _routePoints = result.routePoints;
        _eta = result.estimatedTimeText;
      });
      _fitBounds(driver, LatLng(dLat, dLng));
    } catch (_) {
      // Route unavailable — map still shows markers
    } finally {
      _fetching = false;
    }
  }

  void _fitBounds(LatLng a, LatLng b) {
    final bounds = LatLngBounds.fromPoints([a, b]);
    widget.mapController.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(48)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driverLat =
        (widget.driverLocation?['latitude'] as num?)?.toDouble() ?? 19.2869;
    final driverLng =
        (widget.driverLocation?['longitude'] as num?)?.toDouble() ?? -81.3812;
    final driverPos = LatLng(driverLat, driverLng);

    final markers = <Marker>[
      Marker(
        point: driverPos,
        width: 44,
        height: 44,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF6366F1),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                blurRadius: 8,
                spreadRadius: 2,
              ),
            ],
          ),
          child: const Icon(
            Icons.directions_bike_rounded,
            color: Colors.white,
            size: 22,
          ),
        ),
      ),
    ];

    if (widget.deliveryLat != null && widget.deliveryLng != null) {
      markers.add(
        Marker(
          point: LatLng(widget.deliveryLat!, widget.deliveryLng!),
          width: 44,
          height: 44,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.primaryColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Icon(
              Icons.home_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      );
    }

    return Container(
      height: 220,
      margin: const EdgeInsets.only(bottom: 4),
      child: Stack(
        children: [
          FlutterMap(
            mapController: widget.mapController,
            options: MapOptions(initialCenter: driverPos, initialZoom: 14),
            children: [
              appMapTileLayer(),
              if (_routePoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _routePoints,
                      strokeWidth: 4,
                      color: const Color(0xFF6366F1),
                    ),
                  ],
                ),
              MarkerLayer(markers: markers),
            ],
          ),
          // Live badge
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Live',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ETA badge
          if (_eta != null)
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: Color(0xFF6366F1),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _eta!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Timeline Card ─────────────────────────────────────────────────────────────

class _TimelineCard extends StatelessWidget {
  final Order order;
  final int statusIndex;
  const _TimelineCard({required this.order, required this.statusIndex});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('h:mm a');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Timeline',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 14),
          _TimelineRow(
            title: 'Order Placed',
            subtitle: fmt.format(toJamaicaOf(order.orderedAt)),
            isCompleted: true,
            isCurrent: statusIndex == 0,
          ),
          _TimelineRow(
            title: 'Confirmed',
            subtitle: order.confirmedAt != null
                ? fmt.format(order.confirmedAt!)
                : 'Pending',
            isCompleted: statusIndex >= 1,
            isCurrent: statusIndex == 1,
          ),
          _TimelineRow(
            title: 'Preparing',
            subtitle: statusIndex >= 2 ? 'In progress' : 'Waiting',
            isCompleted: statusIndex >= 2,
            isCurrent: statusIndex == 2,
          ),
          _TimelineRow(
            title: 'Out for Delivery',
            subtitle: statusIndex >= 4 ? 'On the way' : 'Waiting',
            isCompleted: statusIndex >= 4,
            isCurrent: statusIndex == 3 || statusIndex == 4,
          ),
          _TimelineRow(
            title: 'Delivered',
            subtitle: order.completedAt != null
                ? fmt.format(order.completedAt!)
                : 'Estimated',
            isCompleted: statusIndex >= 5,
            isCurrent: statusIndex == 5,
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isCompleted;
  final bool isCurrent;
  final bool isLast;

  const _TimelineRow({
    required this.title,
    required this.subtitle,
    required this.isCompleted,
    required this.isCurrent,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    final orange = AppTheme.primaryColor;
    final outline = Theme.of(context).colorScheme.outlineVariant;
    final dotColor = isCompleted || isCurrent ? orange : outline;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
              child: isCompleted
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : null,
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 36,
                color: isCompleted ? orange : outline,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                    fontSize: 13,
                    color: isCompleted || isCurrent
                        ? Theme.of(context).colorScheme.onSurface
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Order Details Card ────────────────────────────────────────────────────────

class _OrderDetailsCard extends StatelessWidget {
  final Order order;
  const _OrderDetailsCard({required this.order});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Summary',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          ...order.items.map(
            (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.itemName} ×${item.quantity}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${AppConstants.currencySymbol}${item.subtotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(
            color: Theme.of(context).colorScheme.outlineVariant,
            height: 20,
          ),
          _Row(
            context.l10n.subtotal,
            '${AppConstants.currencySymbol}${order.subtotal.toStringAsFixed(2)}',
          ),
          _Row(
            'Delivery Fee',
            _effectiveDeliveryFee(order) == 0
                ? 'FREE'
                : '${AppConstants.currencySymbol}${order.deliveryFee.toStringAsFixed(2)}',
          ),
          Builder(
            builder: (context) {
              // Service fee = total - subtotal - delivery - tax - tip + discount
              final serviceFee =
                  (order.totalAmount -
                          order.subtotal -
                          order.deliveryFee -
                          (order.taxAmount ?? 0) -
                          (order.driverTip ?? 0) +
                          (order.discount ?? 0))
                      .clamp(0.0, double.infinity);
              if (serviceFee > 0.01) {
                return _Row(
                  'Service Fee',
                  '${AppConstants.currencySymbol}${serviceFee.toStringAsFixed(2)}',
                );
              }
              return const SizedBox.shrink();
            },
          ),
          if (order.taxAmount != null && order.taxAmount! > 0)
            _Row(
              context.l10n.tax,
              '${AppConstants.currencySymbol}${order.taxAmount!.toStringAsFixed(2)}',
            ),
          if (order.driverTip != null && order.driverTip! > 0)
            _Row(
              'Driver Tip',
              '${AppConstants.currencySymbol}${order.driverTip!.toStringAsFixed(2)}',
            ),
          if ((order.discount ?? 0) > 0)
            _Row(
              'Discount',
              '−${AppConstants.currencySymbol}${order.discount!.toStringAsFixed(2)}',
            ),
          if (order.outstandingDebtCharged > 0)
            _Row(
              'Outstanding Balance',
              '+${AppConstants.currencySymbol}${order.outstandingDebtCharged.toStringAsFixed(2)}',
              valueColor: const Color(0xFFEA580C),
            ),
          const SizedBox(height: 4),
          _Row(
            'Total Charged',
            '${AppConstants.currencySymbol}${(order.totalAmount + order.outstandingDebtCharged).toStringAsFixed(2)}',
            bold: true,
          ),
        ],
      ),
    );
  }
}

/// Returns 0 if delivery was actually free (subscription waiver) even if the
/// raw delivery_fee field is non-zero (can happen when the fee wasn't zeroed
/// in the DB but the total was already calculated without it).
double _effectiveDeliveryFee(Order order) {
  if (order.deliveryFee <= 0) return 0;
  final taxAmount = order.taxAmount ?? 0;
  final discount = order.discount ?? 0;
  // If total == subtotal + tax - discount (delivery not included in total),
  // the fee was waived.
  final expectedWithFee =
      order.subtotal + taxAmount - discount + order.deliveryFee;
  if (order.totalAmount < expectedWithFee - 0.01) return 0;
  return order.deliveryFee;
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;
  const _Row(this.label, this.value, {this.bold = false, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.bold : FontWeight.w400,
                color: bold
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.bold : FontWeight.w500,
              color: valueColor ?? Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Address Card ─────────────────────────────────────────────────────────────

class _AddressCard extends StatelessWidget {
  final String address;
  const _AddressCard({required this.address});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.location_on_rounded,
              color: AppTheme.primaryColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delivering to',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  address,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface,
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

// ─── Rate Button ───────────────────────────────────────────────────────────────

class _RateButton extends StatelessWidget {
  final Order order;
  const _RateButton({required this.order});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: () =>
            Navigator.pushNamed(context, '/review', arguments: order),
        icon: const Icon(Icons.star_rounded),
        label: const Text(
          'Rate Your Order',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).cardColor,
          surfaceTintColor: Theme.of(context).cardColor,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
        ),
      ),
    );
  }
}

// ─── Chat Button ──────────────────────────────────────────────────────────────

class _ChatButton extends StatelessWidget {
  final String orderId;
  final String? driverId;
  const _ChatButton({required this.orderId, this.driverId});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: () => Navigator.pushNamed(
          context,
          '/chat',
          arguments: {
            'orderId': orderId,
            'otherPartyName': 'Driver',
            'receiverId': driverId,
          },
        ),
        icon: const Icon(Icons.chat_bubble_outline_rounded),
        label: const Text(
          'Chat with Driver',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF6366F1),
          side: const BorderSide(color: Color(0xFF6366F1)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ─── Support Chat Button ──────────────────────────────────────────────────────

class _SupportChatButton extends ConsumerStatefulWidget {
  final String orderId;
  const _SupportChatButton({required this.orderId});

  @override
  ConsumerState<_SupportChatButton> createState() => _SupportChatButtonState();
}

class _SupportChatButtonState extends ConsumerState<_SupportChatButton> {
  bool _loading = false;

  Future<void> _openSupport() async {
    setState(() => _loading = true);
    try {
      final adminId = await ref.read(chatServiceProvider).getAnAdminUserId();
      if (!mounted) return;
      Navigator.pushNamed(
        context,
        '/chat',
        arguments: {
          'orderId': widget.orderId,
          'otherPartyName': 'Support',
          'receiverId': adminId,
        },
      );
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: _loading ? null : _openSupport,
        icon: _loading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.primaryColor,
                ),
              )
            : const Icon(Icons.headset_mic_rounded),
        label: const Text(
          'Contact Support',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.primaryColor,
          side: BorderSide(color: AppTheme.primaryColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ─── Cancel Order Button ──────────────────────────────────────────────────────

class _CancelOrderButton extends ConsumerWidget {
  final String orderId;
  final String? paymentMethod;
  const _CancelOrderButton({required this.orderId, this.paymentMethod});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: () => _confirmCancel(context, ref),
        icon: const Icon(Icons.cancel_outlined),
        label: const Text(
          'Cancel Order',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.red,
          side: const BorderSide(color: Colors.red),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  void _confirmCancel(BuildContext context, WidgetRef ref) {
    final isCardPayment = paymentMethod == 'card';
    final isCashPayment = paymentMethod == 'cash';
    final isWalletPayment = paymentMethod == 'wallet';
    String selectedRefundMethod = isWalletPayment ? 'wallet' : 'original';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Cancel Order?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cancellation within 5 minutes is free.\n\n'
                'After 5 minutes, a \$1.00 cancellation fee applies.\n'
                'If the restaurant is already preparing, a 15% fee may be charged.',
              ),
              if (isCardPayment) ...[
                const SizedBox(height: 12),
                const Text(
                  'Where should your refund go?',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                RadioGroup<String>(
                  groupValue: selectedRefundMethod,
                  onChanged: (v) => setDialogState(
                    () => selectedRefundMethod = v ?? 'original',
                  ),
                  child: Column(
                    children: const [
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'original',
                        title: Text('Back to card'),
                      ),
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'wallet',
                        title: Text('To wallet balance'),
                      ),
                    ],
                  ),
                ),
              ] else if (isWalletPayment) ...[
                const SizedBox(height: 12),
                const Text(
                  'Your refund will be returned to your wallet balance.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ] else if (isCashPayment) ...[
                const SizedBox(height: 12),
                const Text(
                  'Cash order: no payment refund transfer is needed.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('No, Keep Order'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final result = await ref
                      .read(walletNotifierProvider.notifier)
                      .cancelOrder(
                        orderId,
                        refundMethod: isCardPayment
                            ? selectedRefundMethod
                            : isWalletPayment
                            ? 'wallet'
                            : null,
                      );
                  ref.invalidate(userOrdersProvider);

                  final refund = (result['refund'] as num?)?.toDouble() ?? 0;
                  final penalty = (result['penalty'] as num?)?.toDouble() ?? 0;
                  final refundMethod =
                      (result['refund_method'] as String?) ??
                      selectedRefundMethod;

                  // Only run Stripe refund when user chose card return.
                  if (isCardPayment && refundMethod != 'wallet' && refund > 0) {
                    try {
                      await SupabaseConfig.client.functions.invoke(
                        AppConstants.stripePaymentFunction,
                        body: {
                          'action': 'refund',
                          'orderId': orderId,
                          'penalty': penalty,
                        },
                      );
                    } catch (e) {
                      AppLogger.error('Card refund failed: $e');
                    }
                  }

                  if (context.mounted) {
                    String message;
                    if (isCashPayment) {
                      message =
                          'Order cancelled. Cash payment has no refund transfer.';
                    } else if (refund > 0 &&
                        (refundMethod == 'wallet' || isWalletPayment)) {
                      message =
                          'Order cancelled. \$${refund.toStringAsFixed(2)} refunded to your wallet.';
                    } else if (isCardPayment && refund > 0) {
                      message =
                          'Order cancelled. Refund of \$${refund.toStringAsFixed(2)} sent to your card.';
                    } else if (penalty > 0) {
                      message =
                          'Order cancelled. \$${penalty.toStringAsFixed(2)} cancellation fee applied.';
                    } else {
                      message = 'Order cancelled';
                    }

                    AppSnackbar.success(context, message);
                    Navigator.pop(context);
                  }
                } catch (e) {
                  if (context.mounted) {
                    final raw = e.toString().replaceFirst(
                      RegExp(r'^Exception:\s*'),
                      '',
                    );
                    AppSnackbar.error(
                      context,
                      raw.toLowerCase() ==
                              'something went wrong. please try again.'
                          ? friendlyError(e)
                          : raw,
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
      ),
    );
  }
}

// ─── Report Issue Button ──────────────────────────────────────────────────────

// ignore: unused_element
class _ReportIssueButton extends StatelessWidget {
  final String orderId;
  const _ReportIssueButton({required this.orderId});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _ReportIssueSheet(orderId: orderId),
        ),
        icon: const Icon(Icons.flag_outlined),
        label: const Text(
          'Report an Issue',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.red,
          side: const BorderSide(color: Colors.red),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ─── Report Issue Sheet ───────────────────────────────────────────────────────

class _ReportIssueSheet extends ConsumerStatefulWidget {
  final String orderId;
  const _ReportIssueSheet({required this.orderId});

  @override
  ConsumerState<_ReportIssueSheet> createState() => _ReportIssueSheetState();
}

class _ReportIssueSheetState extends ConsumerState<_ReportIssueSheet> {
  final _descCtrl = TextEditingController();
  String _type = 'missing_item';
  bool _loading = false;

  static const _types = [
    ('missing_item', 'Missing Item'),
    ('wrong_order', 'Wrong Order'),
    ('late_delivery', 'Late Delivery'),
    ('quality_issue', 'Quality Issue'),
    ('other', 'Other'),
  ];

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_descCtrl.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      final userId = ref.read(currentUserIdProvider) ?? '';
      final chatService = ref.read(chatServiceProvider);
      await chatService.reportIssue(
        orderId: widget.orderId,
        userId: userId,
        issueType: _type,
        description: _descCtrl.text.trim(),
      );

      // Auto-send first chat message with the issue details
      final typeLabel = _types
          .firstWhere((t) => t.$1 == _type, orElse: () => ('other', 'Other'))
          .$2;
      await chatService.sendMessage(
        orderId: widget.orderId,
        senderId: userId,
        senderRole: 'user',
        message: '⚠️ Issue Reported: $typeLabel\n${_descCtrl.text.trim()}',
      );

      if (mounted) {
        Navigator.pop(context); // close sheet
        // Navigate to chat with restaurant
        Navigator.pushNamed(
          context,
          '/chat',
          arguments: {
            'orderId': widget.orderId,
            'otherPartyName': 'Restaurant Support',
          },
        );
        AppSnackbar.success(
          context,
          'Issue reported — chat started with restaurant.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Report an Issue',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: Responsive.headingSmall(context),
              ),
            ),
            const SizedBox(height: 14),
            // Issue type chips
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _types.map((t) {
                final selected = _type == t.$1;
                return ChoiceChip(
                  label: Text(t.$2),
                  selected: selected,
                  onSelected: (_) => setState(() => _type = t.$1),
                  selectedColor: Colors.red.withValues(alpha: 0.12),
                  labelStyle: TextStyle(
                    color: selected ? Colors.red : const Color(0xFF6B7280),
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Describe the issue...',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _loading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _loading
                    ? const CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      )
                    : const Text(
                        'Submit Report',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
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

// ─── Delivery PIN Card ────────────────────────────────────────────────────────

class _DeliveryPinCard extends StatelessWidget {
  final String otp;
  const _DeliveryPinCard({required this.otp});

  @override
  Widget build(BuildContext context) {
    final digits = otp.split('');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.contactless_rounded,
                color: Color(0xFF6366F1),
                size: 20,
              ),
              SizedBox(width: 6),
              Text(
                'Contactless Delivery PIN',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF6366F1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: digits
                .map(
                  (d) => Container(
                    width: 48,
                    height: 56,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      d,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 10),
          const Text(
            'Share this PIN with the driver to confirm delivery',
            style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─── Pickup Code Card ─────────────────────────────────────────────────────────

class _PickupCodeCard extends StatelessWidget {
  final String? pickupCode;
  const _PickupCodeCard({this.pickupCode});

  @override
  Widget build(BuildContext context) {
    if (pickupCode == null || pickupCode!.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFF6366F1).withValues(alpha: 0.3),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: const Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.shopping_bag_rounded,
                  color: Color(0xFF6366F1),
                  size: 20,
                ),
                SizedBox(width: 6),
                Text(
                  'Pickup Order',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF6366F1),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'The restaurant will provide a pickup code\nonce your order is ready.',
              style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final digits = pickupCode!.split('');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.shopping_bag_rounded,
                color: Color(0xFF10B981),
                size: 20,
              ),
              SizedBox(width: 6),
              Text(
                'Your Pickup Code',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF10B981),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: digits
                .map(
                  (d) => Container(
                    width: 48,
                    height: 56,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      d,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 10),
          const Text(
            'Show this code at the restaurant to collect your order',
            style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
