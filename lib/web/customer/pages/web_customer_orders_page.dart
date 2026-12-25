import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_constants.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../models/ordering/order_model.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';

class WebCustomerOrdersPage extends ConsumerWidget {
  const WebCustomerOrdersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const AppLoadingIndicator();

    // Live updates: refreshes the list instantly on any order status change.
    ref.watch(customerOrderRealtimeProvider(userId));
    final ordersAsync = ref.watch(userOrdersProvider(userId));

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('My Orders', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
              Text('Track and review your order history', style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
            ])),
            IconButton(icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748B)), onPressed: () => ref.invalidate(userOrdersProvider(userId))),
          ]),
          const SizedBox(height: 20),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
              ),
              child: ordersAsync.when(
                loading: () => const AppLoadingIndicator(),
                error: (e, _) => AppErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(userOrdersProvider(userId))),
                data: (orders) {
                  if (orders.isEmpty) {
                    return const Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.receipt_long_rounded, size: 56, color: Color(0xFFE2E8F0)),
                        SizedBox(height: 12),
                        Text('No orders yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF94A3B8))),
                        SizedBox(height: 4),
                        Text('Place your first order from the Home tab', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
                      ]),
                    );
                  }
                  return Column(children: [
                    // Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                      ),
                      child: const Row(children: [
                        Expanded(flex: 2, child: _Th('Order')),
                        SizedBox(width: 90, child: _Th('Status')),
                        SizedBox(width: 100, child: _Th('Total')),
                        SizedBox(width: 130, child: _Th('Date')),
                        SizedBox(width: 48),
                      ]),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    Expanded(
                      child: ListView.separated(
                        itemCount: orders.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        itemBuilder: (_, i) => _OrderRow(order: orders[i], onTap: () => _showDetails(context, orders[i])),
                      ),
                    ),
                  ]);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDetails(BuildContext context, Order order) {
    showDialog(
      context: context,
      builder: (_) => _OrderDetailDialog(order: order),
    );
  }
}

class _OrderRow extends StatelessWidget {
  final Order order;
  final VoidCallback onTap;
  const _OrderRow({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final items = order.items;
    final summary = items.map((i) => '${i.itemName} ×${i.quantity}').take(2).join(', ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(children: [
          Expanded(
            flex: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('#${order.id.substring(0, 8).toUpperCase()}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
              const SizedBox(height: 2),
              Text(summary.isEmpty ? '—' : summary,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)), overflow: TextOverflow.ellipsis),
            ]),
          ),
          SizedBox(width: 90, child: _OrderStatusBadge(status: order.status)),
          SizedBox(
            width: 100,
            child: Text(
              '${AppConstants.currencySymbol}${order.totalAmount.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
            ),
          ),
          SizedBox(
            width: 130,
            child: Text(
              _formatDate(order.orderedAt),
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ),
          const SizedBox(width: 48, child: Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF94A3B8))),
        ]),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }
}

class _OrderStatusBadge extends StatelessWidget {
  final String status;
  const _OrderStatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'delivered'        => ('Delivered', const Color(0xFF10B981)),
      'out_for_delivery' => ('On the Way', const Color(0xFF6366F1)),
      'preparing'        => ('Preparing', const Color(0xFFF59E0B)),
      'confirmed'        => ('Confirmed', const Color(0xFF0EA5E9)),
      'cancelled'        => ('Cancelled', const Color(0xFFEF4444)),
      'pending'          => ('Pending', const Color(0xFFF59E0B)),
      _                  => (status, const Color(0xFF94A3B8)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _OrderDetailDialog extends ConsumerStatefulWidget {
  final Order order;
  const _OrderDetailDialog({required this.order});

  @override
  ConsumerState<_OrderDetailDialog> createState() => _OrderDetailDialogState();
}

class _OrderDetailDialogState extends ConsumerState<_OrderDetailDialog> {
  bool _busy = false;

  Order get _order {
    // Prefer the live row (status/driver) when realtime has refreshed it.
    final live = ref.watch(userOrdersProvider(widget.order.userId)).valueOrNull;
    if (live == null) return widget.order;
    for (final o in live) {
      if (o.id == widget.order.id) return o;
    }
    return widget.order;
  }

  bool get _cancellable => const {'pending', 'confirmed', 'preparing'}.contains(_order.status);
  bool get _reviewable => _order.status == 'delivered' && (_order.userRating == null || _order.userRating == 0);

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cancel Order'),
        content: const Text('Are you sure you want to cancel this order? Wallet payments are refunded automatically.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Order')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(orderServiceProvider).cancelOrder(_order.id);
      ref.invalidate(userOrdersProvider(widget.order.userId));
      if (mounted) { AppSnackbar.success(context, 'Order cancelled'); }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reorder() async {
    setState(() => _busy = true);
    try {
      final cart = ref.read(cartProvider.notifier);
      final menuService = ref.read(menuServiceProvider);
      final current = ref.read(cartProvider);
      final conflict = current.isNotEmpty && current.first.menuItem.restaurantId != _order.restaurantId;
      if (conflict) cart.clearCart();
      int added = 0;
      for (final item in _order.items) {
        final live = await menuService.getMenuItemById(item.menuItemId);
        if (live != null && live.isAvailable && live.inStock) {
          for (var q = 0; q < item.quantity; q++) { cart.addItem(live); }
          added++;
        }
      }
      if (!mounted) return;
      if (added == 0) {
        AppSnackbar.warning(context, 'None of these items are available right now.');
      } else {
        Navigator.pop(context);
        AppSnackbar.success(context, 'Items added to your cart — open Cart to check out.');
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review() async {
    final result = await showDialog<({double rating, String review})>(
      context: context,
      builder: (_) => const _ReviewDialog(),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(orderServiceProvider).addReview(
        orderId: _order.id,
        rating: result.rating,
        review: result.review.trim().isEmpty ? null : result.review.trim(),
      );
      ref.invalidate(userOrdersProvider(widget.order.userId));
      if (mounted) AppSnackbar.success(context, 'Thanks for your review!');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the dialog live while open.
    ref.watch(customerOrderRealtimeProvider(widget.order.userId));
    final order = _order;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
              child: Row(children: [
                const Expanded(
                  child: Text('Order Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                ),
                _OrderStatusBadge(status: order.status),
                const SizedBox(width: 8),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ]),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (order.status != 'cancelled') ...[
                    _OrderTimeline(order: order),
                    const SizedBox(height: 16),
                  ],
                  _row('Order #', order.id.substring(0, 8).toUpperCase()),
                  _row('Date', _formatDate(order.orderedAt)),
                  if (order.estimatedDeliveryAt != null && const {'confirmed','preparing','out_for_delivery'}.contains(order.status))
                    _row('Est. Delivery', _formatDate(order.estimatedDeliveryAt!)),
                  _row('Delivery Address', order.deliveryAddress ?? 'N/A'),
                  _row('Payment', order.paymentMethod ?? 'N/A'),
                  const SizedBox(height: 12),
                  const Text('Items', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                  const SizedBox(height: 6),
                  ...order.items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text('${item.itemName} ×${item.quantity}', style: const TextStyle(fontSize: 13, color: Color(0xFF475569)))),
                      Text('${AppConstants.currencySymbol}${item.price.toStringAsFixed(2)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                    ]),
                  )),
                  const Divider(height: 20),
                  _row('Subtotal', '${AppConstants.currencySymbol}${order.subtotal.toStringAsFixed(2)}'),
                  _row('Delivery Fee', '${AppConstants.currencySymbol}${order.deliveryFee.toStringAsFixed(2)}'),
                  // Service fee isn't stored on the order (platform_service_fee is
                  // NULL for food/grocery); it's the residual of the total.
                  Builder(builder: (_) {
                    final tip = order.driverTip ?? 0;
                    final pickupFee = order.pickupFee ?? 0;
                    final serviceFee = (order.totalAmount - order.subtotal - order.deliveryFee -
                        (order.taxAmount ?? 0) + (order.discount ?? 0) - tip - pickupFee);
                    if (serviceFee <= 0.004) return const SizedBox.shrink();
                    return _row('Service Fee', '${AppConstants.currencySymbol}${serviceFee.toStringAsFixed(2)}');
                  }),
                  if (order.discount != null && order.discount! > 0)
                    _row('Discount', '-${AppConstants.currencySymbol}${order.discount!.toStringAsFixed(2)}', valueColor: const Color(0xFF10B981)),
                  if (order.taxAmount != null && order.taxAmount! > 0)
                    _row('Tax', '${AppConstants.currencySymbol}${order.taxAmount!.toStringAsFixed(2)}'),
                  if ((order.driverTip ?? 0) > 0)
                    _row('Driver Tip', '${AppConstants.currencySymbol}${order.driverTip!.toStringAsFixed(2)}'),
                  const Divider(height: 12),
                  Row(children: [
                    const Expanded(child: Text('Total', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)))),
                    Text('${AppConstants.currencySymbol}${order.totalAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF155EEF))),
                  ]),
                  if (order.userRating != null && order.userRating! > 0) ...[
                    const SizedBox(height: 14),
                    Row(children: [
                      ...List.generate(5, (i) => Icon(
                        i < order.userRating!.round() ? Icons.star_rounded : Icons.star_border_rounded,
                        size: 18, color: const Color(0xFFF59E0B))),
                      const SizedBox(width: 8),
                      const Text('Your review', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    ]),
                    if ((order.userReview ?? '').isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 4),
                        child: Text(order.userReview!, style: const TextStyle(fontSize: 13, color: Color(0xFF475569)))),
                  ],
                  const SizedBox(height: 18),
                  if (_busy)
                    const Center(child: Padding(padding: EdgeInsets.all(8), child: SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2))))
                  else
                    Row(children: [
                      if (_reviewable)
                        Expanded(child: OutlinedButton.icon(
                          onPressed: _review,
                          icon: const Icon(Icons.star_rounded, size: 18),
                          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFF59E0B), side: const BorderSide(color: Color(0xFFF59E0B)), padding: const EdgeInsets.symmetric(vertical: 12)),
                          label: const Text('Rate'))),
                      if (_reviewable) const SizedBox(width: 10),
                      if (_cancellable)
                        Expanded(child: OutlinedButton.icon(
                          onPressed: _cancel,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFEF4444), side: const BorderSide(color: Color(0xFFEF4444)), padding: const EdgeInsets.symmetric(vertical: 12)),
                          label: const Text('Cancel'))),
                      if (_cancellable) const SizedBox(width: 10),
                      Expanded(child: ElevatedButton.icon(
                        onPressed: _reorder,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF155EEF), foregroundColor: Colors.white, elevation: 0, padding: const EdgeInsets.symmetric(vertical: 12)),
                        label: const Text('Reorder'))),
                    ]),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(width: 120, child: Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)))),
        Expanded(child: Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: valueColor ?? const Color(0xFF1E293B)), textAlign: TextAlign.end)),
      ]),
    );
  }

  String _formatDate(DateTime dt) {
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class _Th extends StatelessWidget {
  final String text;
  const _Th(this.text);
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8), letterSpacing: 0.5));
}

// ── Live status timeline ────────────────────────────────────────────────────

class _OrderTimeline extends StatelessWidget {
  final Order order;
  const _OrderTimeline({required this.order});

  static const _steps = [
    (status: 'pending',          label: 'Order Placed',  icon: Icons.receipt_long_rounded),
    (status: 'confirmed',        label: 'Confirmed',     icon: Icons.check_circle_outline_rounded),
    (status: 'preparing',        label: 'Preparing',     icon: Icons.restaurant_rounded),
    (status: 'out_for_delivery', label: 'On the Way',    icon: Icons.delivery_dining_rounded),
    (status: 'delivered',        label: 'Delivered',     icon: Icons.home_rounded),
  ];

  int get _currentIndex {
    final i = _steps.indexWhere((s) => s.status == order.status);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentIndex;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: List.generate(_steps.length * 2 - 1, (i) {
          if (i.isOdd) {
            final done = (i ~/ 2) < current;
            return Expanded(child: Container(height: 2, color: done ? const Color(0xFF155EEF) : const Color(0xFFE2E8F0)));
          }
          final idx = i ~/ 2;
          final step = _steps[idx];
          final done = idx <= current;
          final active = idx == current;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                color: done ? const Color(0xFF155EEF) : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: done ? const Color(0xFF155EEF) : const Color(0xFFCBD5E1), width: 2),
                boxShadow: active ? [BoxShadow(color: const Color(0xFF155EEF).withValues(alpha: 0.3), blurRadius: 8)] : null,
              ),
              child: Icon(step.icon, size: 17, color: done ? Colors.white : const Color(0xFFCBD5E1)),
            ),
            const SizedBox(height: 5),
            SizedBox(
              width: 58,
              child: Text(step.label, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9.5, height: 1.1,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: done ? const Color(0xFF1E293B) : const Color(0xFF94A3B8))),
            ),
          ]);
        }),
      ),
    );
  }
}

// ── Review dialog ───────────────────────────────────────────────────────────

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog();
  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  int _rating = 5;
  final _ctrl = TextEditingController();

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 380,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Rate your order', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
            const SizedBox(height: 16),
            Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: List.generate(5, (i) => IconButton(
                onPressed: () => setState(() => _rating = i + 1),
                icon: Icon(i < _rating ? Icons.star_rounded : Icons.star_border_rounded, size: 34, color: const Color(0xFFF59E0B)),
              ))),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Tell us about your experience (optional)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(child: ElevatedButton(
                onPressed: () => Navigator.pop(context, (rating: _rating.toDouble(), review: _ctrl.text)),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF155EEF), foregroundColor: Colors.white, elevation: 0),
                child: const Text('Submit'))),
            ]),
          ]),
        ),
      ),
    );
  }
}
