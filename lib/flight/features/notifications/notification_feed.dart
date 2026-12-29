import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../data/account_store.dart';
import '../../data/flight_bookings_service.dart';
import '../../models/models.dart';

/// What a notification is about — and so the mark it wears and where a tap
/// on it goes.
enum NotificationKind {
  checkIn,
  gate,
  delay,
  boarding,
  landed,
  priceDrop,
  booking,
  offer,
}

/// One message in the inbox.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.topic,
    this.flight,
    this.bookingReference,
    this.route,
  });

  final String id;
  final NotificationKind kind;
  final String title;
  final String body;
  final DateTime at;

  /// The setting that governs it. Null for account messages — a booking
  /// confirmation — which are always delivered.
  final NotificationTopic? topic;

  /// The flight it is about; a tap opens its live status. (Unused by the
  /// real-booking feed, kept for the tile's tag/API.)
  final Flight? flight;

  /// The booking it is about; a tap opens the trip.
  final String? bookingReference;

  /// The watched route of a price alert; a tap searches it.
  final TripQuery? route;
}

/// The traveller's inbox, built from their REAL flight bookings.
///
/// The notifications screen streams the customer's bookings from Supabase and
/// hands them here via [setBookings]; this turns each booking into the alerts
/// that are actually true for it — confirmed, departing soon, arrived, or
/// cancelled. Only read/dismissed state is stored locally.
class NotificationFeed extends ChangeNotifier {
  NotificationFeed._();

  static final NotificationFeed instance = NotificationFeed._();

  Set<String> _read = {};
  Set<String> _dismissed = {};
  List<AppNotification> _items = const [];

  /// Replace the inbox with notifications derived from the given real bookings.
  void setBookings(List<FlightBooking> bookings) {
    final next = _buildFromBookings(bookings);
    // Cheap identity check so an unchanged stream event doesn't thrash the UI.
    final sameLength = next.length == _items.length;
    final same = sameLength &&
        [for (final n in next) n.id].join(',') ==
            [for (final n in _items) n.id].join(',');
    if (same) return;
    _items = next;
    notifyListeners();
  }

  // ── Reading ───────────────────────────────────────────────────────────────

  List<AppNotification> get all => [
        for (final AppNotification n in _items)
          if (!_dismissed.contains(n.id)) n,
      ]..sort((a, b) => b.at.compareTo(a.at));

  /// What the inbox shows: [all], less the topics switched off in Profile.
  List<AppNotification> get visible => [
        for (final AppNotification n in all)
          if (_delivered(n)) n,
      ];

  /// Messages held back by a switched-off topic.
  List<AppNotification> get hidden => [
        for (final AppNotification n in all)
          if (!_delivered(n)) n,
      ];

  int get unreadCount => visible.where((n) => !isRead(n)).length;

  bool isRead(AppNotification n) => _read.contains(n.id);

  bool _delivered(AppNotification n) =>
      n.topic == null || AccountStore.instance.notificationOn(n.topic!);

  // ── Writing ───────────────────────────────────────────────────────────────

  void markRead(AppNotification n) {
    if (isRead(n)) return;
    _read = {..._read, n.id};
    notifyListeners();
  }

  void markAllRead() {
    _read = {..._read, for (final n in visible) n.id};
    notifyListeners();
  }

  void dismiss(AppNotification n) {
    _dismissed = {..._dismissed, n.id};
    notifyListeners();
  }

  void restore(AppNotification n) {
    _dismissed = {..._dismissed}..remove(n.id);
    notifyListeners();
  }

  void reset() {
    _read = {};
    _dismissed = {};
    _items = const [];
    notifyListeners();
  }

  // ── Building real notifications from bookings ────────────────────────────────

  static String _route(FlightBooking b) {
    final from = b.origin ?? b.originCity ?? '—';
    final to = b.destination ?? b.destinationCity ?? '—';
    return '$from → $to';
  }

  static String _city(FlightBooking b) =>
      b.destinationCity ?? b.destination ?? 'your destination';

  List<AppNotification> _buildFromBookings(List<FlightBooking> bookings) {
    final now = DateTime.now();
    final out = <AppNotification>[];

    for (final b in bookings) {
      final ref = b.bookingReference ?? b.id;
      final made = b.createdAt ?? b.departingAt ?? now;

      if (b.isCancelled) {
        final refund = (b.refundAmount != null && b.refundCurrency != null)
            ? ' A refund of ${b.refundCurrency} ${b.refundAmount} is on its way.'
            : '';
        out.add(AppNotification(
          id: 'cancelled-${b.id}',
          kind: NotificationKind.delay,
          bookingReference: ref,
          at: b.createdAt ?? now,
          title: 'Booking cancelled',
          body: '${_route(b)} has been cancelled.$refund',
        ));
        continue;
      }

      // Confirmation — always delivered.
      out.add(AppNotification(
        id: 'booking-${b.id}',
        kind: NotificationKind.booking,
        bookingReference: ref,
        at: made,
        title: 'Booking confirmed',
        body: '${_route(b)}'
            '${b.departingAt != null ? ' on ${Fmt.weekday(b.departingAt!)}, ${Fmt.dayMonth(b.departingAt!)}' : ''}'
            '${b.cabin != null ? ' · ${b.cabin}' : ''}. '
            'Your e-ticket is in My Flights.',
      ));

      final dep = b.departingAt;
      if (dep != null && dep.isAfter(now)) {
        final hrs = dep.difference(now).inHours;
        if (hrs <= 48) {
          final when = hrs <= 24
              ? 'today at ${Fmt.time(dep)}'
              : 'tomorrow at ${Fmt.time(dep)}';
          out.add(AppNotification(
            id: 'depart-${b.id}',
            kind: NotificationKind.checkIn,
            topic: NotificationTopic.checkIn,
            bookingReference: ref,
            at: now.subtract(const Duration(minutes: 5)),
            title: 'Your flight is $when',
            body:
                '${b.carrier ?? 'Your flight'}${b.flightNumber != null ? ' ${b.flightNumber}' : ''} '
                'to ${_city(b)} leaves $when. Check in and have your '
                'documents ready.',
          ));
        }
      } else if (dep != null && b.isPast) {
        final arr = b.arrivingAt ?? dep;
        out.add(AppNotification(
          id: 'landed-${b.id}',
          kind: NotificationKind.landed,
          topic: NotificationTopic.flightUpdates,
          bookingReference: ref,
          at: arr,
          title: 'Arrived in ${_city(b)}',
          body: '${_route(b)} is complete. '
              'Thanks for flying with us — rate your trip in My Flights.',
        ));
      }
    }

    return out..sort((a, b) => b.at.compareTo(a.at));
  }
}
