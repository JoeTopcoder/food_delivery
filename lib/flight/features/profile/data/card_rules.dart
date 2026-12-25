import '../../../data/mock_data.dart';
import '../../../models/models.dart';

/// Reading a card number the way a checkout does: which network it belongs
/// to, whether it is a real number at all, and how it is grouped on the card.
///
/// Pure functions on strings, so the add-card form, its live preview and the
/// tests all agree on what a valid card is.
class CardRules {
  CardRules._();

  /// "4242 4242 4242 4242" → "4242424242424242"
  static String digitsOf(String text) => text.replaceAll(RegExp(r'\D'), '');

  /// The network, from the leading digits — known after the first one to
  /// four, so the brand mark can land while the number is still being typed.
  static CardBrand? brandOf(String digits) {
    if (digits.isEmpty) return null;
    if (digits.startsWith('4')) return CardBrand.visa;
    if (RegExp(r'^3[47]').hasMatch(digits)) return CardBrand.amex;
    if (digits.length >= 2) {
      final int two = int.parse(digits.substring(0, 2));
      if (two >= 51 && two <= 55) return CardBrand.mastercard;
    }
    if (digits.length >= 4) {
      final int four = int.parse(digits.substring(0, 4));
      if (four >= 2221 && four <= 2720) return CardBrand.mastercard;
      if (four >= 3528 && four <= 3589) return CardBrand.jcb;
    }
    return null;
  }

  /// Amex cards run to fifteen digits; the rest to sixteen.
  static int lengthFor(CardBrand? brand) => brand == CardBrand.amex ? 15 : 16;

  /// Amex prints a four-digit code on the front; the rest three on the back.
  static int cvvLengthFor(CardBrand? brand) => brand == CardBrand.amex ? 4 : 3;

  /// The Luhn checksum every card number carries in its last digit — what
  /// catches a single mistyped digit before the bank ever sees it.
  static bool passesLuhn(String digits) {
    if (digits.length < 12) return false;
    int sum = 0;
    bool doubled = false;
    for (int i = digits.length - 1; i >= 0; i--) {
      int d = digits.codeUnitAt(i) - 48;
      if (doubled) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
      doubled = !doubled;
    }
    return sum % 10 == 0;
  }

  /// Grouped the way the card itself is embossed: 4·6·5 for Amex, fours for
  /// everything else.
  static String format(String digits, CardBrand? brand) {
    final List<int> groups = brand == CardBrand.amex ? [4, 6, 5] : [4, 4, 4, 4];
    final StringBuffer out = StringBuffer();
    int at = 0;
    for (final int size in groups) {
      if (at >= digits.length) break;
      if (out.isNotEmpty) out.write(' ');
      final int end = (at + size).clamp(0, digits.length);
      out.write(digits.substring(at, end));
      at = end;
    }
    return out.toString();
  }

  /// "0829" → "08/29". The slash arrives as soon as the month is complete.
  static String formatExpiry(String text) {
    String digits = digitsOf(text);
    if (digits.length > 4) digits = digits.substring(0, 4);
    if (digits.length <= 2) return digits;
    return '${digits.substring(0, 2)}/${digits.substring(2)}';
  }

  /// Why an "MM/YY" expiry is refused, or null if it is fine. Measured
  /// against the app's clock — a card is good through the last day of the
  /// month printed on it.
  static String? expiryError(String text) {
    final String digits = digitsOf(text);
    if (digits.isEmpty) return 'Add the expiry';
    if (digits.length < 4) return 'Use MM/YY';
    final int month = int.parse(digits.substring(0, 2));
    final int year = 2000 + int.parse(digits.substring(2));
    if (month < 1 || month > 12) return 'That month doesn’t exist';
    final DateTime lastDay = DateTime(year, month + 1, 0, 23, 59);
    if (lastDay.isBefore(MockData.now)) return 'This card has expired';
    return null;
  }

  /// Why a card number is refused, or null if it is fine.
  static String? numberError(String text) {
    final String digits = digitsOf(text);
    if (digits.isEmpty) return 'Enter the card number';
    final CardBrand? brand = brandOf(digits);
    if (brand == null) return 'We take Visa, Mastercard, Amex and JCB';
    if (digits.length != lengthFor(brand)) {
      return '${brand.label} numbers are ${lengthFor(brand)} digits';
    }
    if (!passesLuhn(digits)) return 'Check the card number — a digit is off';
    return null;
  }
}
