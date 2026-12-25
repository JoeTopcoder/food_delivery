import 'package:flutter/foundation.dart';

import '../../../core/utils/countries.dart';

/// The fixed copy behind the profile pages — nationalities, help articles, languages, currencies and the legal text.
///
/// Kept apart from the screens so the words can be read and edited as words,
/// and so the screens stay about layout.
class ProfileContent {
  ProfileContent._();

  // ── Nationalities ─────────────────────────────────────────────────────────

  /// Every country — Jamaica first (home market), then the rest alphabetically.
  /// Built from the master [Countries] list so the nationality picker and the
  /// flags stay in step.
  static final List<Nationality> nationalities = () {
    const String home = 'Jamaica';
    final rest = [
      for (final c in Countries.all)
        if (c.name != home) Nationality(c.name, c.iso3),
    ];
    return [
      Nationality(home, Countries.iso3Of(home)),
      ...rest,
    ];
  }();

  /// "JAM" for "Jamaica" — the code a passport's machine-readable zone prints.
  /// Unknown countries read as the ICAO placeholder.
  static String codeFor(String country) => Countries.iso3Of(country);

  // ── Help centre ───────────────────────────────────────────────────────────

  static const List<Faq> faqs = [
    Faq(
      FaqCategory.booking,
      'How do I change my flight?',
      'Chat with us from the Help centre and we’ll move you. Flex fares '
          'change free of charge, Classic fares pay a \$45 fee plus any '
          'difference in fare, and Lite fares can’t be changed. Seats you can '
          'change yourself, free, from the trip in My Flights.',
    ),
    Faq(
      FaqCategory.booking,
      'Can I book for someone else?',
      'Yes. Save them under Saved travellers and pick them at checkout — a '
          'booking doesn’t have to include you.',
    ),
    Faq(
      FaqCategory.booking,
      'Where do I find my booking reference?',
      'It’s the code printed on your boarding pass and in your confirmation '
          'email — two letters, a dash and six characters, like GA-7X4K2Q.',
    ),
    Faq(
      FaqCategory.baggage,
      'How much baggage can I bring?',
      'Every fare includes a 7 kg cabin bag — two in Business. Checked '
          'baggage follows the fare: none on Lite, 20 kg on Classic and 30 kg '
          'on Flex in Economy, and 10 kg more on each in Business.',
    ),
    Faq(
      FaqCategory.baggage,
      'Can I add bags after booking?',
      'Yes, from the trip in My Flights, any time before you fly. A bag '
          'covers every flight of the trip, and costs less than paying at the '
          'airport.',
    ),
    Faq(
      FaqCategory.baggage,
      'What if my bag doesn’t arrive?',
      'Report it at the baggage service desk before you leave the airport. '
          'Keep the file reference they give you — we’ll message you the '
          'moment the bag is found.',
    ),
    Faq(
      FaqCategory.checkIn,
      'When does online check-in open?',
      'Twenty-four hours before departure, and it closes an hour before. '
          'Your boarding pass is ready the moment you finish.',
    ),
    Faq(
      FaqCategory.checkIn,
      'Do I need to print my boarding pass?',
      'No. Show it in the app — the round button in the middle of the tab '
          'bar opens your next pass, barcode up.',
    ),
    Faq(
      FaqCategory.refunds,
      'How do I cancel and get a refund?',
      'Cancel from the trip in My Flights. Flex fares are refunded in full, '
          'and Classic fares less a \$35 fee per traveller, to the card you '
          'paid with within 5–7 working days. Lite fares are non-refundable.',
    ),
    Faq(
      FaqCategory.refunds,
      'The airline cancelled my flight',
      'You can take a full refund or a free move to the next available '
          'flight — whichever suits you. Either is a tap away on the trip.',
    ),
    Faq(
      FaqCategory.account,
      'How do I save someone I travel with?',
      'Open Profile, then Saved travellers, and add their name, date of '
          'birth and passport. They’re offered on every booking after that, '
          'so their details are typed once.',
    ),
    Faq(
      FaqCategory.account,
      'Are my saved cards safe?',
      'Card details are encrypted, and the app only ever shows the last '
          'four digits — enough to tell your cards apart, and no more.',
    ),
    Faq(
      FaqCategory.account,
      'How do I change my password?',
      'Open Profile, then Security & privacy, then Change password. You’ll '
          'need the one you use now to set a new one.',
    ),
  ];

  // ── Language & currency ───────────────────────────────────────────────────

  /// Latin-script languages only — the app's typeface carries them all.
  static const List<AppLanguage> languages = [
    AppLanguage('English', 'English'),
    AppLanguage('Bahasa Indonesia', 'Indonesian'),
    AppLanguage('Bahasa Melayu', 'Malay'),
    AppLanguage('Deutsch', 'German'),
    AppLanguage('Español', 'Spanish'),
    AppLanguage('Français', 'French'),
    AppLanguage('Italiano', 'Italian'),
    AppLanguage('Nederlands', 'Dutch'),
    AppLanguage('Português', 'Portuguese'),
  ];

  /// Rates against the dollar, for the preview only — fares themselves are
  /// always charged in dollars.
  static const List<AppCurrency> currencies = [
    AppCurrency('USD', 'US dollar', '\$', 1),
    AppCurrency('IDR', 'Indonesian rupiah', 'Rp ', 16250, decimals: false),
    AppCurrency('SGD', 'Singapore dollar', 'S\$', 1.34),
    AppCurrency('MYR', 'Malaysian ringgit', 'RM ', 4.45),
    AppCurrency('AUD', 'Australian dollar', 'A\$', 1.52),
    AppCurrency('EUR', 'Euro', '€', 0.92),
    AppCurrency('GBP', 'British pound', '£', 0.78),
    AppCurrency('JPY', 'Japanese yen', '¥', 147, decimals: false),
  ];

  static AppCurrency currency(String code) => currencies.firstWhere(
    (c) => c.code == code,
    orElse: () => currencies.first,
  );

  // ── Terms & privacy ───────────────────────────────────────────────────────

  static const String legalUpdated = 'Last updated 1 August 2026';

  static const List<DocSection> terms = [
    DocSection(
      'Who we are',
      'Skyward is a booking service. When you book through the app you '
          'enter a contract of carriage with the airline that operates your '
          'flight; we arrange the booking, take payment on the airline’s '
          'behalf and look after you until you land.',
    ),
    DocSection(
      'Fares and payment',
      'Fares are shown in US dollars, per traveller. Taxes and airport '
          'charges are added at checkout, before you pay. A fare is held for '
          'you only once payment is confirmed, and the card you pay with may '
          'be asked for again at the airport.',
    ),
    DocSection(
      'Changes and cancellations',
      'What you can change depends on the fare you chose. Lite fares are '
          'fixed, Classic fares can be changed for a fee and the fare '
          'difference, and Flex fares can be changed or refunded without one. '
          'If the airline cancels, you’re always owed a refund or a free '
          'rebooking.',
    ),
    DocSection(
      'Travel documents',
      'You’re responsible for holding a valid passport, and any visa your '
          'trip needs. Many countries ask for six months’ validity left on '
          'arrival — the app warns you when a saved passport falls short.',
    ),
  ];

  static const List<DocSection> privacy = [
    DocSection(
      'What we collect',
      'Your name, contact details, the travellers and cards you save, your '
          'bookings and the preferences you set. Passport details are stored '
          'encrypted and only shared with the airline you fly.',
    ),
    DocSection(
      'Why we use it',
      'To book and run your trips, to keep you informed about them, and — '
          'only if you say yes — to tell you about fares and offers.',
    ),
    DocSection(
      'Who we share it with',
      'Airlines and airports, to carry you; payment processors, to take '
          'payment; and authorities, where the law requires it for travel. '
          'We never sell your data.',
    ),
    DocSection(
      'Your choices',
      'You can download everything we hold about you, switch off any '
          'message from Notifications, or delete your account from Security & '
          'privacy at any time.',
    ),
  ];
}

/// A country and the three-letter code its passports print.
@immutable
class Nationality {
  const Nationality(this.name, this.code);

  /// "Indonesia"
  final String name;

  /// "IDN"
  final String code;
}

enum FaqCategory {
  booking('Booking'),
  baggage('Baggage'),
  checkIn('Check-in'),
  refunds('Refunds'),
  account('Account');

  const FaqCategory(this.label);

  final String label;
}

/// One help-centre question and its answer.
@immutable
class Faq {
  const Faq(this.category, this.question, this.answer);

  final FaqCategory category;

  /// "How do I change my flight?"
  final String question;
  final String answer;

  bool matches(String needle) =>
      question.toLowerCase().contains(needle) ||
      answer.toLowerCase().contains(needle);
}

@immutable
class AppLanguage {
  const AppLanguage(this.name, this.english);

  /// What the language calls itself — "Bahasa Indonesia".
  final String name;

  /// "Indonesian"
  final String english;
}

@immutable
class AppCurrency {
  const AppCurrency(
    this.code,
    this.name,
    this.symbol,
    this.rate, {
    this.decimals = true,
  });

  /// "IDR"
  final String code;

  /// "Indonesian rupiah"
  final String name;

  /// "Rp "
  final String symbol;

  /// Units to the dollar.
  final double rate;

  /// Rupiah and yen are never written with cents.
  final bool decimals;

  /// "$248.00" → "Rp 4,030,000"
  String format(double dollars) {
    final double value = dollars * rate;
    final String fixed = value.toStringAsFixed(decimals ? 2 : 0);
    final int point = fixed.indexOf('.');
    final String whole = point < 0 ? fixed : fixed.substring(0, point);
    final StringBuffer grouped = StringBuffer();
    for (int i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
      grouped.write(whole[i]);
    }
    return '$symbol$grouped${point < 0 ? '' : fixed.substring(point)}';
  }
}

/// A heading and its paragraph, for the terms page.
@immutable
class DocSection {
  const DocSection(this.heading, this.body);

  final String heading;
  final String body;
}
