// Models for pharmacist shift control. Hand-written (no .g.dart), snake_case keys
// matching the shift RPCs. The server is the only source of truth for a shift.

/// Result of a shift RPC — always typed (never a raw DB error).
class ShiftActionResult {
  final bool ok;
  final String code; // SHIFT_STARTED, SHIFT_REQUIRED, PIN_LOCKED, WEAK_PIN, …
  final String? shiftId;
  final bool idempotent;

  const ShiftActionResult({
    required this.ok,
    required this.code,
    this.shiftId,
    this.idempotent = false,
  });

  factory ShiftActionResult.fromJson(Map<String, dynamic> j) => ShiftActionResult(
        ok: j['ok'] == true,
        code: (j['code'] ?? 'UNKNOWN').toString(),
        shiftId: j['shift_id']?.toString(),
        idempotent: j['idempotent'] == true,
      );

  /// Human-facing message. The exact reason stays in the server audit log; the
  /// app only ever shows a general message for a refusal.
  String get message {
    switch (code) {
      case 'SHIFT_STARTED':
      case 'SHIFT_ACTIVE':
        return 'You are on duty.';
      case 'SHIFT_ENDED':
        return 'Shift ended.';
      case 'PIN_SET':
        return 'PIN saved.';
      case 'VERIFIED':
        return 'Confirmed.';
      case 'WEAK_PIN':
        return 'Choose a less predictable 6-digit PIN.';
      case 'PIN_LOCKED':
        return 'Too many wrong PINs. Try again in 15 minutes.';
      case 'PIN_WRONG':
        return 'That PIN is not right.';
      case 'CREDENTIAL_PENDING':
        return 'Your credential is still awaiting HotBite approval.';
      case 'REGISTRATION_EXPIRED':
        return 'Your registration has expired. It must be renewed and re-approved.';
      case 'NOT_ASSIGNED':
        return 'You are not an active pharmacist at this pharmacy.';
      case 'SHIFT_ALREADY_ACTIVE':
        return 'You already have an open shift.';
      case 'REAUTH_REQUIRED':
        return 'Please sign in again, then set your PIN.';
      case 'NOT_VERIFIED':
      default:
        return 'We could not verify those details.';
    }
  }
}

/// An open pharmacist shift (from get_my_active_shift).
class ActiveShift {
  final String id;
  final String pharmacyId;
  final String pharmacyName;
  final DateTime startedAt;
  final DateTime expiresAt;
  final String entryMethod;

  const ActiveShift({
    required this.id,
    required this.pharmacyId,
    required this.pharmacyName,
    required this.startedAt,
    required this.expiresAt,
    required this.entryMethod,
  });

  static ActiveShift? fromJson(Map<String, dynamic>? j) {
    if (j == null || j['id'] == null) return null;
    return ActiveShift(
      id: j['id'].toString(),
      pharmacyId: (j['pharmacy_id'] ?? '').toString(),
      pharmacyName: (j['pharmacy_name'] ?? 'the pharmacy').toString(),
      startedAt: DateTime.tryParse((j['started_at'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
      expiresAt: DateTime.tryParse((j['expires_at'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
      entryMethod: (j['entry_method'] ?? 'scan').toString(),
    );
  }

  bool get isLive => expiresAt.isAfter(DateTime.now());
}
