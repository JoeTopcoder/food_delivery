import '../../../core/utils/formatters.dart';
import '../../../data/mock_data.dart';
import '../../../models/models.dart';
import 'profile_content.dart';

/// How fit a passport is to travel on, measured against the app's clock.
enum PassportHealth {
  /// More than a year left.
  valid,

  /// Under a year left — fine to fly, worth renewing.
  renewSoon,

  /// Six months or less. Many countries turn travellers away at this point.
  atRisk,

  expired,
}

/// The passport arithmetic the traveller pages share: how long is left, how
/// to say it, who counts as a child, and the machine-readable zone.
class PassportRules {
  PassportRules._();

  /// Whole months from the app's clock to [date] — negative once it has
  /// passed.
  static int monthsUntil(DateTime date) {
    final DateTime now = MockData.now;
    int months = (date.year - now.year) * 12 + date.month - now.month;
    if (date.day < now.day) months--;
    return months;
  }

  static PassportHealth healthOf(DateTime expiry) {
    if (!expiry.isAfter(MockData.now)) return PassportHealth.expired;
    final int months = monthsUntil(expiry);
    if (months <= 6) return PassportHealth.atRisk;
    if (months < 12) return PassportHealth.renewSoon;
    return PassportHealth.valid;
  }

  /// "Expired" · "Expires in 4 months" · "Expires in 3 weeks" ·
  /// "Valid to May 2031"
  static String describe(DateTime expiry) {
    final PassportHealth health = healthOf(expiry);
    if (health == PassportHealth.expired) return 'Expired';
    if (health == PassportHealth.valid) return 'Valid to ${monthYear(expiry)}';
    final int months = monthsUntil(expiry);
    if (months >= 1) {
      return 'Expires in $months ${months == 1 ? 'month' : 'months'}';
    }
    final int days = expiry.difference(MockData.now).inDays;
    if (days >= 7) {
      final int weeks = days ~/ 7;
      return 'Expires in $weeks ${weeks == 1 ? 'week' : 'weeks'}';
    }
    return 'Expires in $days ${days == 1 ? 'day' : 'days'}';
  }

  /// "May 2031"
  static String monthYear(DateTime d) => '${Fmt.months[d.month - 1]} ${d.year}';

  /// Years old on the app's clock.
  static int ageOn(DateTime birth) {
    final DateTime now = MockData.now;
    int age = now.year - birth.year;
    if (now.month < birth.month ||
        (now.month == birth.month && now.day < birth.day)) {
      age--;
    }
    return age;
  }

  /// "9 yrs" — or "19 mo" under two, where a year is too coarse to price by.
  static String ageLabel(DateTime birth) {
    final int years = ageOn(birth);
    if (years < 2) return '${monthsUntil(birth).abs()} mo';
    return '$years yrs';
  }

  /// Airlines price and seat by age on the day: under two is an infant on a
  /// lap, under twelve a child.
  static TravellerType typeFor(DateTime birth) {
    final int age = ageOn(birth);
    if (age < 2) return TravellerType.infant;
    if (age < 12) return TravellerType.child;
    return TravellerType.adult;
  }

  /// "C4821937" → "C48•••37": enough to recognise, not enough to copy.
  static String mask(String number) {
    if (number.length <= 5) return number;
    return '${number.substring(0, 3)}'
        '${'•' * (number.length - 5)}'
        '${number.substring(number.length - 2)}';
  }

  // ── Machine-readable zone ─────────────────────────────────────────────────

  /// The two 44-character lines printed along the foot of a passport's data
  /// page, built to ICAO 9303 with real check digits — so the card is not a
  /// costume of a passport but one that would read at a gate.
  static (String, String) mrz(Traveller traveller) {
    final String country = ProfileContent.codeFor(traveller.nationality);
    final String names =
        '${_field(traveller.lastName)}<<${_field(traveller.firstName)}';
    final String line1 = _pad('P<$country$names', 44);

    final String number = _pad(
      (traveller.passportNumber ?? '').toUpperCase(),
      9,
    );
    final String birth = _date(traveller.dateOfBirth);
    final String expiry = _date(traveller.passportExpiry);
    final String sex = switch (traveller.title) {
      'Mr' || 'Mstr' => 'M',
      'Ms' || 'Mrs' || 'Miss' => 'F',
      _ => '<',
    };
    final String personal = _pad('', 14);

    final String body =
        '$number${_check(number)}$country'
        '$birth${_check(birth)}$sex'
        '$expiry${_check(expiry)}'
        '$personal${_check(personal)}';
    final String composite =
        '$number${_check(number)}'
        '$birth${_check(birth)}'
        '$expiry${_check(expiry)}'
        '$personal${_check(personal)}';
    return (line1, '$body${_check(composite)}');
  }

  static String _field(String name) => name
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z ]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '<');

  static String _pad(String text, int length) => text.length >= length
      ? text.substring(0, length)
      : text + '<' * (length - text.length);

  static String _date(DateTime? d) {
    if (d == null) return '<<<<<<';
    String two(int n) => (n % 100).toString().padLeft(2, '0');
    return '${two(d.year)}${two(d.month)}${two(d.day)}';
  }

  /// Weights 7-3-1 over digits, letters (A = 10) and fillers (< = 0).
  static String _check(String field) {
    const List<int> weights = [7, 3, 1];
    int sum = 0;
    for (int i = 0; i < field.length; i++) {
      final int c = field.codeUnitAt(i);
      final int value = switch (c) {
        >= 48 && <= 57 => c - 48,
        >= 65 && <= 90 => c - 55,
        _ => 0,
      };
      sum += value * weights[i % 3];
    }
    return '${sum % 10}';
  }
}
