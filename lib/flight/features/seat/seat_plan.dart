import '../../data/mock_data.dart';
import '../../models/models.dart';

/// The cabin of one flight: which seats are sold, which rows have the extra
/// legroom, and where a party goes when nobody picks for them.
///
/// Rows carry on from one section of the cabin to the next — 1 to 16, then
/// 17 to 32 — the way they do on a real aircraft. Without it two seats would
/// both be "12A" and the pass could not say which one was booked.
///
/// Every flight sells a different set of seats. The sold pattern is the same
/// mock shifted by a figure off the flight's id, so the outbound and the
/// return of a trip do not open on an identical cabin — which would read as
/// the same map shown twice.
class SeatPlan {
  SeatPlan(this.flight)
    : _taken = {for (final int zone in flight.cabins) ..._soldIn(flight, zone)};

  final Flight flight;

  /// Every sold seat on the aircraft, across all of its sections.
  final Set<String> _taken;

  static const int rows = MockData.cabinRows;

  /// Seats in one section — 16 rows of four.
  static const int seatsPerZone = rows * 4;

  /// The first row number of [zone].
  int baseRow(int zone) => flight.cabins.indexOf(zone) * rows;

  /// The section a seat sits in — "18C" is in the second.
  int zoneOf(String label) {
    final int index = ((rowOf(label) - 1) ~/ rows).clamp(
      0,
      flight.cabins.length - 1,
    );
    return flight.cabins[index];
  }

  bool isTaken(String label) => _taken.contains(label);

  /// Every seat sold to someone else — what a trip's seat sheet greys out,
  /// so it reads the same cabin the booking flow did.
  Set<String> get taken => Set.unmodifiable(_taken);

  int takenIn(int zone) {
    final int base = baseRow(zone);
    return _taken.where((label) {
      final int row = rowOf(label);
      return row > base && row <= base + rows;
    }).length;
  }

  /// The section's seats, front to back, wall to aisle to wall.
  List<CabinSeat> seatsIn(int zone) {
    final int base = baseRow(zone);
    return [
      for (int i = 1; i <= rows; i++)
        for (final String letter in MockData.seatLetters)
          CabinSeat(
            row: base + i,
            letter: letter,
            status: _taken.contains('${base + i}$letter')
                ? SeatStatus.taken
                : SeatStatus.available,
            extraLegroom: MockData.extraLegroomRows.contains(i),
          ),
    ];
  }

  /// "12A" → 12.
  static int rowOf(String label) =>
      int.tryParse(label.substring(0, label.length - 1)) ?? 1;

  /// The exit rows sit at the same place in every section, so a seat's row
  /// within its section is what decides it.
  static bool isExtraLegroom(String label) =>
      MockData.extraLegroomRows.contains((rowOf(label) - 1) % rows + 1);

  /// Seats for [count] travellers nobody picked for, nearest the front.
  ///
  /// Pairs go side by side on one side of the aisle, so a couple who skipped
  /// the map still sit together. A lone traveller gets the window or the
  /// aisle they said they prefer. The extra-legroom rows are left alone — the
  /// free seat is the standard one — and so is anything in [excluding], the
  /// seats the rest of the party already holds.
  List<String> autoAssign({
    required int count,
    Set<String> excluding = const {},
    SeatPreference preference = SeatPreference.any,
  }) {
    final List<String> picks = [];
    bool free(String label) =>
        !_taken.contains(label) &&
        !excluding.contains(label) &&
        !picks.contains(label);

    final List<String> preferred = switch (preference) {
      SeatPreference.window => const ['A', 'D', 'B', 'C'],
      SeatPreference.aisle => const ['B', 'C', 'A', 'D'],
      SeatPreference.any => const ['A', 'B', 'C', 'D'],
    };

    for (final int zone in flight.cabins) {
      final int base = baseRow(zone);
      for (int i = 1; i <= rows && picks.length < count; i++) {
        if (MockData.extraLegroomRows.contains(i)) continue;
        final int row = base + i;
        final int need = count - picks.length;
        if (need >= 2) {
          // A side of the aisle at a time, so the party lands in pairs.
          final int before = picks.length;
          for (final List<String> side in const [
            ['A', 'B'],
            ['C', 'D'],
          ]) {
            if (count - picks.length < 2) break;
            if (side.every((l) => free('$row$l'))) {
              picks.addAll(side.map((l) => '$row$l'));
            }
          }
          // An odd one out stays in the same row as the pair, across the
          // aisle, rather than a row further back on their own.
          if (picks.length > before && count - picks.length == 1) {
            for (final String letter in const ['C', 'D', 'A', 'B']) {
              if (free('$row$letter')) {
                picks.add('$row$letter');
                break;
              }
            }
          }
        } else {
          for (final String letter in preferred) {
            if (free('$row$letter')) {
              picks.add('$row$letter');
              break;
            }
          }
        }
      }
    }

    // A cabin too full to pair anyone: whatever is left, front to back.
    for (final int zone in flight.cabins) {
      for (final CabinSeat seat in seatsIn(zone)) {
        if (picks.length >= count) break;
        if (seat.status == SeatStatus.available && free(seat.label)) {
          picks.add(seat.label);
        }
      }
    }
    return picks;
  }

  /// The mock's sold seats, moved per section and per flight.
  static Set<String> _soldIn(Flight flight, int zone) {
    final int offset = flight.cabins.indexOf(zone);
    final int base = offset * rows;
    final int shift =
        flight.id.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x3FFFFFFF) %
        5;
    return MockData.takenSeats.map((label) {
      final int row = rowOf(label);
      final String letter = label.substring(label.length - 1);
      final int shifted = ((row + offset * 3 + shift - 1) % rows) + 1;
      return '${base + shifted}$letter';
    }).toSet();
  }
}
