import 'countries.dart';

/// The ISO code behind a country's flag.
///
/// The airport picker leads each row with its country's flag, drawn from the
/// `country_flags` package's bundled vector images — not emoji, which lean
/// on the platform's emoji font and come out as empty boxes where it is
/// missing. Codes come from the master [Countries] list so every nationality
/// has a flag; a couple of aliases cover names the airports use.
abstract final class CountryIso {
  /// Alternate country names some airport data uses, mapped to a canonical name
  /// in [Countries].
  static const Map<String, String> _aliases = {
    'UAE': 'United Arab Emirates',
    'USA': 'United States',
    'UK': 'United Kingdom',
    'Russian Federation': 'Russia',
    'Viet Nam': 'Vietnam',
  };

  /// The alpha-2 code for [country] (for its flag), or null if unknown.
  static String? of(String country) =>
      Countries.iso2Of(country) ?? Countries.iso2Of(_aliases[country] ?? '');
}
