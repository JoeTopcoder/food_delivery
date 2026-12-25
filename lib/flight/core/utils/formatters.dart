/// Tiny date/time formatting helpers so the app stays dependency free.
class Fmt {
  Fmt._();

  static const months = [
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

  static const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// 7:25 AM
  static String time(DateTime d) {
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour12:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// 22 Aug
  static String dayMonth(DateTime d) => '${d.day} ${months[d.month - 1]}';

  /// 04 Sep 2026
  static String fullDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';

  /// 22 Aug, 7:25 AM
  static String dayMonthTime(DateTime d) => '${dayMonth(d)}, ${time(d)}';

  /// Wed
  static String weekday(DateTime d) => weekdays[d.weekday - 1];

  /// 3h 10m
  static String duration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h == 0) return '${m}m';
    return '${h}h ${m}m';
  }

  /// $48.00 · $1,500 — the app's currency, grouped in threes so a four-figure
  /// fare does not have to be read digit by digit.
  static String money(num value, {bool decimals = true}) {
    final String text = value.abs().toStringAsFixed(decimals ? 2 : 0);
    final int point = text.indexOf('.');
    final String whole = point < 0 ? text : text.substring(0, point);
    return '${value < 0 ? '-' : ''}\$${_inThrees(whole)}'
        '${point < 0 ? '' : text.substring(point)}';
  }

  /// 1,500 — the same grouping without the currency on the front.
  static String grouped(num value) =>
      '${value < 0 ? '-' : ''}${_inThrees(value.round().abs().toString())}';

  static String _inThrees(String digits) {
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }
}
