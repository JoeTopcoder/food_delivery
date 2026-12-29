// IdDocumentParser — one parser per ID layout, behind an interface so a new
// layout (or an on-device text-recognition parser) drops in without touching the
// rest of the shift flow. A scan NEVER proves identity: it only pre-fills fields
// the pharmacist then confirms, and the SERVER matches the registration number
// against the admin-approved credential. Reading is on-device only.

/// One parsed field with a confidence flag. `uncertain` fields are highlighted so
/// the pharmacist checks them before confirming.
class ParsedField {
  final String? value;
  final bool uncertain;
  const ParsedField(this.value, {this.uncertain = false});
  const ParsedField.empty()
      : value = null,
        uncertain = true;
}

/// Only the minimum needed to start a shift. No address, TRN or date of birth.
class ParsedId {
  final ParsedField fullName;
  final ParsedField registrationNumber;
  final ParsedField expiresOn; // ISO yyyy-MM-dd if read
  final String idType;
  const ParsedId({
    required this.fullName,
    required this.registrationNumber,
    required this.expiresOn,
    required this.idType,
  });

  bool get hasAnything =>
      (fullName.value?.isNotEmpty ?? false) ||
      (registrationNumber.value?.isNotEmpty ?? false);
}

abstract class IdDocumentParser {
  /// Identifier stored on the shift/credential (e.g. 'pharmacy_council_card').
  String get idType;

  /// Parse a machine-readable payload (barcode/QR raw value). Returns null if
  /// this parser does not recognise the payload shape.
  ParsedId? parseCode(String rawValue);
}

/// Pharmacy Council of Jamaica registration card.
///
/// NOTE: the exact field layout must be calibrated against a real (redacted)
/// sample before text parsing is enabled. Until then this parser reads a
/// machine-readable code when present and extracts a registration-number-shaped
/// token; everything it is unsure about is flagged for the pharmacist to confirm,
/// and manual entry of the registration number is always available upstream.
class PharmacyCouncilParser implements IdDocumentParser {
  const PharmacyCouncilParser();

  @override
  String get idType => 'pharmacy_council_card';

  @override
  ParsedId? parseCode(String rawValue) {
    final raw = rawValue.trim();
    if (raw.isEmpty) return null;

    // Structured payloads (e.g. "RPN:12345|NAME:JANE DOE|EXP:2027-03-31" or JSON-ish
    // key=value) are read field by field; a bare token is treated as the reg number.
    String? reg;
    String? name;
    String? exp;

    final pairs = RegExp(r'([A-Za-z ]+)\s*[:=]\s*([^|;,\n]+)');
    final matches = pairs.allMatches(raw).toList();
    if (matches.isNotEmpty) {
      for (final m in matches) {
        final key = m.group(1)!.trim().toLowerCase();
        final val = m.group(2)!.trim();
        if (key.contains('reg') || key.contains('rpn') || key.contains('number')) {
          reg = val;
        } else if (key.contains('name')) {
          name = val;
        } else if (key.contains('exp') || key.contains('valid')) {
          exp = _asIsoDate(val);
        }
      }
    }

    // Fallback: find a registration-number-shaped token (letters+digits, 4-12 chars).
    reg ??= RegExp(r'\b[A-Z]{0,4}-?\d{3,8}\b').firstMatch(raw.toUpperCase())?.group(0);

    if (reg == null && name == null) {
      // Unrecognised shape — let the caller fall back to manual entry.
      return null;
    }

    return ParsedId(
      registrationNumber: ParsedField(reg, uncertain: reg == null),
      fullName: ParsedField(name, uncertain: name == null),
      expiresOn: ParsedField(exp, uncertain: exp == null),
      idType: idType,
    );
  }

  String? _asIsoDate(String v) {
    final s = v.trim();
    // yyyy-MM-dd
    final iso = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    if (iso.hasMatch(s)) return s;
    // dd/MM/yyyy or dd-MM-yyyy
    final dmy = RegExp(r'^(\d{2})[/-](\d{2})[/-](\d{4})$').firstMatch(s);
    if (dmy != null) return '${dmy.group(3)}-${dmy.group(2)}-${dmy.group(1)}';
    return null;
  }
}
