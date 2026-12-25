import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../utils/app_theme.dart';
import '../../../config/supabase_config.dart';

/// Admin view of the travel verticals booked through Duffel: Flights, Stays and
/// Cars. One tab per product. Each row shows who booked, the key trip details,
/// amount paid and status. Statuses are kept current by the `duffel-webhook`
/// edge function. Admin-only (RoleGuard + is_admin() RLS read policies).
class AdminTravelBookingsScreen extends ConsumerStatefulWidget {
  const AdminTravelBookingsScreen({super.key});

  @override
  ConsumerState<AdminTravelBookingsScreen> createState() =>
      _AdminTravelBookingsScreenState();
}

class _AdminTravelBookingsScreenState
    extends ConsumerState<AdminTravelBookingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Travel Bookings'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.flight_rounded), text: 'Flights'),
            Tab(icon: Icon(Icons.hotel_rounded), text: 'Stays'),
            Tab(icon: Icon(Icons.directions_car_rounded), text: 'Cars'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _BookingList(kind: _Kind.flight),
          _BookingList(kind: _Kind.stay),
          _BookingList(kind: _Kind.car),
        ],
      ),
    );
  }
}

enum _Kind { flight, stay, car }

/// Each tab loads its own table. A FutureProvider.family keyed by kind so pull
/// to refresh re-fetches just that tab.
final _bookingsProvider = FutureProvider.family
    .autoDispose<List<Map<String, dynamic>>, _Kind>((ref, kind) async {
  final client = SupabaseConfig.client;
  final table = switch (kind) {
    _Kind.flight => 'flight_bookings',
    _Kind.stay => 'stay_bookings',
    _Kind.car => 'car_bookings',
  };
  final rows = await client
      .from(table)
      .select()
      .order('created_at', ascending: false)
      .limit(300);
  return (rows as List).cast<Map<String, dynamic>>();
});

class _BookingList extends ConsumerWidget {
  const _BookingList({required this.kind});
  final _Kind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_bookingsProvider(kind));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _ErrorState(
        message: '$e',
        onRetry: () => ref.invalidate(_bookingsProvider(kind)),
      ),
      data: (rows) {
        if (rows.isEmpty) return const _EmptyState();
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(_bookingsProvider(kind)),
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _BookingCard(kind: kind, row: rows[i]),
          ),
        );
      },
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.kind, required this.row});
  final _Kind kind;
  final Map<String, dynamic> row;

  String _money(dynamic amount, dynamic currency) {
    if (amount == null) return '—';
    final n = (amount as num).toDouble();
    final cur = (currency as String?)?.toUpperCase() ?? '';
    final s = NumberFormat('#,##0.00').format(n);
    return cur.isEmpty ? s : '$cur $s';
  }

  String _date(dynamic iso) {
    if (iso == null) return '';
    final d = DateTime.tryParse('$iso');
    if (d == null) return '$iso';
    return DateFormat('d MMM yyyy').format(d.toLocal());
  }

  String _dateTime(dynamic iso) {
    if (iso == null) return '';
    final d = DateTime.tryParse('$iso');
    if (d == null) return '$iso';
    return DateFormat('d MMM, h:mm a').format(d.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (kind) {
      _Kind.flight =>
        '${row['origin'] ?? row['origin_city'] ?? '?'} → ${row['destination'] ?? row['destination_city'] ?? '?'}',
      _Kind.stay => '${row['accommodation_name'] ?? 'Stay'}',
      _Kind.car => '${row['vehicle_name'] ?? 'Car rental'}',
    };

    final subtitleLines = switch (kind) {
      _Kind.flight => <String>[
          if (row['passenger_name'] != null) 'Passenger: ${row['passenger_name']}',
          if (row['carrier'] != null || row['flight_number'] != null)
            '${row['carrier'] ?? ''} ${row['flight_number'] ?? ''}'.trim(),
          if (row['departing_at'] != null) 'Departs ${_dateTime(row['departing_at'])}',
          if (row['booking_reference'] != null) 'Ref ${row['booking_reference']}',
        ],
      _Kind.stay => <String>[
          if (row['guest_name'] != null) 'Guest: ${row['guest_name']}',
          if (row['city'] != null) '${row['city']}',
          if (row['check_in_date'] != null)
            '${_date(row['check_in_date'])} → ${_date(row['check_out_date'])}',
          if (row['reference'] != null) 'Ref ${row['reference']}',
        ],
      _Kind.car => <String>[
          if (row['driver_name'] != null) 'Driver: ${row['driver_name']}',
          if (row['pickup_location'] != null) 'Pickup: ${row['pickup_location']}',
          if (row['pickup_date'] != null)
            '${_date(row['pickup_date'])} → ${_date(row['dropoff_date'])}',
          if (row['payment_type'] != null) 'Pay: ${row['payment_type']}',
          if (row['reference'] != null) 'Ref ${row['reference']}',
        ],
    };

    final paid = row['amount_paid'] ?? row['total_amount'];
    final cur = row['total_currency'];

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                _StatusChip(status: '${row['status'] ?? 'pending'}'),
              ],
            ),
            const SizedBox(height: 6),
            ...subtitleLines.where((l) => l.isNotEmpty).map(
                  (l) => Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      l,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.payments_rounded,
                    size: 16, color: AppTheme.priceColor),
                const SizedBox(width: 4),
                Text(
                  _money(paid, cur),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.priceColor,
                  ),
                ),
                const Spacer(),
                Text(
                  'Booked ${_date(row['created_at'])}',
                  style: TextStyle(fontSize: 11, color: AppTheme.textLight),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final s = status.toLowerCase();
    final (Color bg, Color fg) = switch (s) {
      'confirmed' || 'booked' || 'ticketed' => (
          AppTheme.successColor.withValues(alpha: 0.12),
          AppTheme.successColor,
        ),
      'cancelled' || 'canceled' || 'failed' => (
          AppTheme.errorColor.withValues(alpha: 0.12),
          AppTheme.errorColor,
        ),
      _ => (
          AppTheme.warningColor.withValues(alpha: 0.14),
          AppTheme.warningColor,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const SizedBox(height: 120),
        Icon(Icons.luggage_rounded, size: 64, color: AppTheme.textLight),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'No bookings yet',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 16),
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 48, color: AppTheme.errorColor),
            const SizedBox(height: 12),
            Text(
              'Could not load bookings',
              style: TextStyle(
                  fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style:
                  FilledButton.styleFrom(backgroundColor: AppTheme.primaryColor),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
