import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'account_store.dart';
import 'mock_data.dart';

/// Every booking the traveller holds, and the one place they change.
///
/// The booking flow adds to it, My Flights reads it, check-in and
/// cancellation write back to it — so a trip booked a minute ago is already
/// waiting under Upcoming, and a cancelled one leaves every list at once.
/// Upcoming and past are decided against [MockData.now], the app's clock —
/// each flight's own local times read on that clock first, so a flight
/// landing in Jakarta at 7 PM has landed by 8 PM in Bali, not 7.
class TripStore extends ChangeNotifier {
  TripStore._();

  static final TripStore instance = TripStore._();

  List<Booking> _bookings = _seed();

  /// Online check-in opens this long before departure…
  static const Duration checkInOpens = Duration(hours: 24);

  /// …and closes this long before it.
  static const Duration checkInCloses = Duration(hours: 1);

  // ── Reading ───────────────────────────────────────────────────────────────

  List<Booking> get bookings => List.unmodifiable(_bookings);

  /// Not cancelled and not yet landed, soonest first.
  List<Booking> get upcoming =>
      _bookings
          .where(
            (b) =>
                b.status != BookingStatus.cancelled &&
                b.arrivalOnClock.isAfter(MockData.now),
          )
          .toList()
        ..sort((a, b) => a.departureOnClock.compareTo(b.departureOnClock));

  /// Flown, most recent first.
  List<Booking> get past =>
      _bookings
          .where(
            (b) =>
                b.status != BookingStatus.cancelled &&
                !b.arrivalOnClock.isAfter(MockData.now),
          )
          .toList()
        ..sort((a, b) => b.departureOnClock.compareTo(a.departureOnClock));

  List<Booking> get cancelled =>
      _bookings.where((b) => b.status == BookingStatus.cancelled).toList()
        ..sort((a, b) => b.departureOnClock.compareTo(a.departureOnClock));

  /// The next trip to fly, if there is one.
  Booking? get next {
    final List<Booking> ahead = upcoming;
    return ahead.isEmpty ? null : ahead.first;
  }

  Booking? byReference(String reference) {
    for (final Booking booking in _bookings) {
      if (booking.reference == reference) return booking;
    }
    return null;
  }

  /// Whether online check-in is open for the booking's first flight right
  /// now — between [checkInOpens] and [checkInCloses] before departure, and
  /// only for a booking not already checked in or cancelled.
  static bool canCheckIn(Booking booking) {
    if (booking.status != BookingStatus.confirmed) return false;
    final DateTime opens = booking.departureOnClock.subtract(checkInOpens);
    final DateTime closes = booking.departureOnClock.subtract(checkInCloses);
    return !MockData.now.isBefore(opens) && MockData.now.isBefore(closes);
  }

  // ── Writing ───────────────────────────────────────────────────────────────

  /// Files a new booking, and banks its miles — every mile it earns, the
  /// fare family's bonus included, so the balance moves by exactly what the
  /// confirmation, the rewards activity and the inbox all say it earned.
  void add(Booking booking) {
    _bookings = [..._bookings, booking];
    AccountStore.instance.earnMiles(booking.milesEarned.toDouble());
    notifyListeners();
  }

  /// Swaps in a changed copy of a booking — new seats, added bags.
  void replace(Booking booking) {
    final int at = _bookings.indexWhere(
      (b) => b.reference == booking.reference,
    );
    if (at < 0) return;
    _bookings = [..._bookings]..[at] = booking;
    notifyListeners();
  }

  void checkIn(String reference) =>
      _setStatus(reference, BookingStatus.checkedIn);

  /// Calls a booking off. Its miles go back with the money: the balance
  /// only ever holds miles for trips still on the account.
  void cancel(String reference) {
    final Booking? booking = byReference(reference);
    if (booking == null || booking.status == BookingStatus.cancelled) return;
    AccountStore.instance.earnMiles(-booking.milesEarned.toDouble());
    _setStatus(reference, BookingStatus.cancelled);
  }

  void _setStatus(String reference, BookingStatus status) {
    final Booking? booking = byReference(reference);
    if (booking != null) replace(booking.copyWith(status: status));
  }

  /// Back to the trips the app ships with. For tests.
  void reset() {
    _bookings = _seed();
    notifyListeners();
  }

  // ── Seed ──────────────────────────────────────────────────────────────────

  /// The trips the account ships with — priced, seated and dated in
  /// [MockData.seedBookings], whose miles are the account's opening balance.
  static List<Booking> _seed() => List.of(MockData.seedBookings);
}
