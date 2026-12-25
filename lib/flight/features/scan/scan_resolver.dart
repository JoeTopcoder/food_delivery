import '../../data/mock_data.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../flight_status/flight_board.dart';

/// What a scanned (or typed) code turned out to be.
sealed class ScanMatch {
  const ScanMatch(this.raw);

  /// The code exactly as read.
  final String raw;
}

/// One of the traveller's bookings — a confirmation or e-ticket QR, or a
/// boarding pass, which carries the reference and the flight.
final class BookingMatch extends ScanMatch {
  const BookingMatch(super.raw, this.booking);

  final Booking booking;
}

/// A flight number on the status board — off a departures screen, a gate
/// sign, a friend's itinerary.
final class FlightMatch extends ScanMatch {
  const FlightMatch(super.raw, this.flight);

  final Flight flight;
}

/// A web address.
final class LinkMatch extends ScanMatch {
  const LinkMatch(super.raw, this.uri);

  final Uri uri;
}

/// Anything else — shown as it was read, to copy.
final class TextMatch extends ScanMatch {
  const TextMatch(super.raw);
}

/// Reads a code the way the app understands codes: a booking reference
/// first (on its own, or as the first part of a pass's "REF|flight"), then
/// a flight number on the board's days, then a link, and otherwise plain
/// text.
abstract final class ScanResolver {
  static ScanMatch resolve(String raw) {
    final String text = raw.trim();

    // The pieces a code might carry: "GA-4F7CMH|GA159-…", "GA 159",
    // "Booking GA-4F7CMH".
    final List<String> pieces = [
      text,
      ...text.split(RegExp(r'[|\s,;/]+')).where((p) => p.isNotEmpty),
    ];

    for (final String piece in pieces) {
      final Booking? booking = _booking(piece);
      if (booking != null) return BookingMatch(raw, booking);
    }

    for (final String piece in pieces) {
      final Flight? flight = _flight(piece);
      if (flight != null) return FlightMatch(raw, flight);
    }

    final Uri? uri = Uri.tryParse(text);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return LinkMatch(raw, uri);
    }

    return TextMatch(raw);
  }

  /// "GA-4F7CMH", "ga4f7cmh" — a reference however it was printed.
  static Booking? _booking(String piece) {
    final String wanted = _bare(piece);
    if (wanted.length < 6) return null;
    return TripStore.instance.bookings
        .where((b) => _bare(b.reference) == wanted)
        .firstOrNull;
  }

  /// A flight number on the status board — today first, then tomorrow and
  /// yesterday — the traveller's own flight ahead of anyone else's.
  static Flight? _flight(String piece) {
    if (!FlightBoard.isFlightNumber(piece)) return null;
    final DateTime today = DateTime(
      MockData.now.year,
      MockData.now.month,
      MockData.now.day,
    );
    final List<DateTime> days = [...FlightBoard.days]
      ..sort(
        (a, b) => a
            .difference(today)
            .inDays
            .abs()
            .compareTo(b.difference(today).inDays.abs()),
      );
    for (final DateTime day in days) {
      final List<Flight> found = FlightBoard.byNumber(piece, day);
      if (found.isNotEmpty) return found.first;
    }
    return null;
  }

  static String _bare(String s) =>
      s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
}
