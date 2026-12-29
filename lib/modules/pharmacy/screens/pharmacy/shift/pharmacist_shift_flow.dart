import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../../utils/app_feedback_widgets.dart';
import '../../../../../utils/friendly_error.dart';
import '../../../../../screens/restaurant/orders/barcode_scan_screen.dart';
import '../../../models/pharmacy_models.dart';
import '../../../models/shift_models.dart';
import '../../../domain/id_document_parser.dart';
import '../../../providers/pharmacy_providers.dart';

// York Pharmacy staff palette (per spec).
class _S {
  static const green = Color(0xFF0F5C4A);
  static const ink = Color(0xFF12251E);
  static const bg = Color(0xFFF1F5F2);
  static const orange = Color(0xFFFF5A1F);
  static const muted = Color(0xFF6B7B73);
  static const line = Color(0xFFE2E8E4);
}

const _statementVersion = 'v1';

/// Wraps the pharmacy console. When shift enforcement is on for this pharmacy and
/// there is no active shift, the console is replaced by the Start-shift flow.
/// The server is still the source of truth — this is only the UX gate.
class PharmacistShiftGate extends ConsumerWidget {
  const PharmacistShiftGate({super.key, required this.pharmacy, required this.child});
  final Pharmacy pharmacy;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!pharmacy.shiftEnforcementEnabled) return child;
    final shift = ref.watch(activeShiftProvider);
    return shift.when(
      loading: () => const Scaffold(
          backgroundColor: _S.bg, body: Center(child: CircularProgressIndicator())),
      error: (_, __) => StartShiftScreen(pharmacy: pharmacy),
      data: (s) {
        if (s == null || !s.isLive || s.pharmacyId != pharmacy.id) {
          return StartShiftScreen(pharmacy: pharmacy);
        }
        return Scaffold(
          backgroundColor: _S.bg,
          body: Column(children: [
            _OnDutyBar(shift: s),
            Expanded(child: child),
          ]),
        );
      },
    );
  }
}

class _OnDutyBar extends ConsumerWidget {
  const _OnDutyBar({required this.shift});
  final ActiveShift shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = TimeOfDay.fromDateTime(shift.startedAt).format(context);
    return Material(
      color: _S.green,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: Row(children: [
            const Icon(Icons.verified_user_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text('On duty · since $t',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
            ),
            TextButton(
              onPressed: () => _confirmEnd(context, ref, shift),
              child: const Text('End shift',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _confirmEnd(BuildContext context, WidgetRef ref, ActiveShift s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('End your shift?'),
        content: const Text(
            'Any unfinished prescriptions stay in the queue for the next pharmacist. '
            'When the last pharmacist ends their shift, new prescription orders pause.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay on duty')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _S.green),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('End shift')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      final res = await ref.read(pharmacyServiceProvider).endShift(s.id);
      ref.invalidate(activeShiftProvider);
      if (context.mounted) AppSnackbar.success(context, res.message);
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }
}

// ── Start shift ──────────────────────────────────────────────────────────────
class StartShiftScreen extends ConsumerWidget {
  const StartShiftScreen({super.key, required this.pharmacy});
  final Pharmacy pharmacy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: _S.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              const Icon(Icons.local_pharmacy_rounded, color: _S.green, size: 44),
              const SizedBox(height: 16),
              Text('Start your shift',
                  style: const TextStyle(
                      fontSize: 30, fontWeight: FontWeight.w900, color: _S.ink)),
              const SizedBox(height: 8),
              Text(pharmacy.businessName,
                  style: const TextStyle(fontSize: 16, color: _S.muted)),
              const SizedBox(height: 8),
              const Text(
                  'Prove who you are before working on prescriptions. Scan your '
                  'Pharmacy Council registration card, or type your registration number.',
                  style: TextStyle(fontSize: 15, color: _S.ink, height: 1.4)),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: _S.green,
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                  onPressed: () => _scan(context, ref),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan my ID',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: _S.green,
                      side: const BorderSide(color: _S.green),
                      padding: const EdgeInsets.symmetric(vertical: 16)),
                  onPressed: () => _manual(context),
                  child: const Text('Type it instead',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const SetPinScreen())),
                  child: const Text('First time? Set your PIN',
                      style: TextStyle(color: _S.green, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                  'We read your card on this device and do not keep the image. '
                  'A shift cannot start offline.',
                  style: TextStyle(fontSize: 12.5, color: _S.muted)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _scan(BuildContext context, WidgetRef ref) async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(
          builder: (_) => const BarcodeScanScreen(
              title: 'Scan registration card',
              subtitle: 'Point at the barcode / QR on your Pharmacy Council card')),
    );
    if (code == null || !context.mounted) return;
    final parsed = const PharmacyCouncilParser().parseCode(code);
    _open(context, parsed, entryMethod: 'scan');
  }

  void _manual(BuildContext context) => _open(context, null, entryMethod: 'manual');

  void _open(BuildContext context, ParsedId? parsed, {required String entryMethod}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConfirmDetailsScreen(
            pharmacy: pharmacy, parsed: parsed, entryMethod: entryMethod),
      ),
    );
  }
}

// ── Confirm details ──────────────────────────────────────────────────────────
class ConfirmDetailsScreen extends ConsumerStatefulWidget {
  const ConfirmDetailsScreen(
      {super.key, required this.pharmacy, required this.parsed, required this.entryMethod});
  final Pharmacy pharmacy;
  final ParsedId? parsed;
  final String entryMethod;
  @override
  ConsumerState<ConfirmDetailsScreen> createState() => _ConfirmDetailsScreenState();
}

class _ConfirmDetailsScreenState extends ConsumerState<ConfirmDetailsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _reg;
  late final TextEditingController _expiry;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.parsed?.fullName.value ?? '');
    _reg = TextEditingController(text: widget.parsed?.registrationNumber.value ?? '');
    _expiry = TextEditingController(text: widget.parsed?.expiresOn.value ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _reg.dispose();
    _expiry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final regUncertain = widget.parsed?.registrationNumber.uncertain ?? true;
    final nameUncertain = widget.parsed?.fullName.uncertain ?? true;
    return Scaffold(
      backgroundColor: _S.bg,
      appBar: AppBar(
          backgroundColor: _S.bg,
          foregroundColor: _S.ink,
          elevation: 0,
          title: const Text('Confirm your details')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _field('Registration number', _reg, uncertain: regUncertain,
                hint: 'From your Pharmacy Council card'),
            _field('Full name', _name, uncertain: nameUncertain),
            _field('Expiry date (if printed)', _expiry, uncertain: false,
                hint: 'yyyy-mm-dd'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _S.line)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Checkbox(
                  value: _confirmed,
                  activeColor: _S.green,
                  onChanged: (v) => setState(() => _confirmed = v ?? false),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                        'I confirm these details are mine and I am the pharmacist on '
                        'duty at ${widget.pharmacy.businessName}.',
                        style: const TextStyle(color: _S.ink, height: 1.4)),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _S.green,
                    padding: const EdgeInsets.symmetric(vertical: 16)),
                onPressed: (_confirmed && _reg.text.trim().isNotEmpty)
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EnterPinScreen(
                              pharmacy: widget.pharmacy,
                              registrationNumber: _reg.text.trim(),
                              entryMethod: widget.entryMethod,
                            ),
                          ),
                        )
                    : null,
                child: const Text('Continue',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Scan again', style: TextStyle(color: _S.green)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController c,
      {required bool uncertain, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: _S.ink, fontSize: 14)),
            if (uncertain) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                    color: _S.orange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8)),
                child: const Text('check this',
                    style: TextStyle(
                        color: _S.orange, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: uncertain ? _S.orange : _S.line,
                      width: uncertain ? 1.4 : 1)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _S.green, width: 1.6)),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Enter PIN ────────────────────────────────────────────────────────────────
class EnterPinScreen extends ConsumerStatefulWidget {
  const EnterPinScreen(
      {super.key,
      required this.pharmacy,
      required this.registrationNumber,
      required this.entryMethod});
  final Pharmacy pharmacy;
  final String registrationNumber;
  final String entryMethod;
  @override
  ConsumerState<EnterPinScreen> createState() => _EnterPinScreenState();
}

class _EnterPinScreenState extends ConsumerState<EnterPinScreen> {
  final _pin = TextEditingController();
  final _requestKey = const Uuid().v4();
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await ref.read(pharmacyServiceProvider).startShift(
            pharmacyId: widget.pharmacy.id,
            registrationNumber: widget.registrationNumber,
            pin: _pin.text.trim(),
            entryMethod: widget.entryMethod,
            statementVersion: _statementVersion,
            requestKey: _requestKey,
          );
      if (!mounted) return;
      if (res.ok) {
        ref.invalidate(activeShiftProvider);
        // pop back to the console; the gate now shows it.
        Navigator.of(context).popUntil((r) => r.isFirst);
        AppSnackbar.success(context, res.message);
      } else {
        AppSnackbar.error(context, res.message);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _S.bg,
      appBar: AppBar(
          backgroundColor: _S.bg,
          foregroundColor: _S.ink,
          elevation: 0,
          title: const Text('Enter your PIN')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Your personal 6-digit PIN',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _S.ink)),
              const SizedBox(height: 6),
              const Text('Checked on the server. This is your sign-off.',
                  style: TextStyle(color: _S.muted)),
              const SizedBox(height: 24),
              TextField(
                controller: _pin,
                autofocus: true,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 14),
                onChanged: (v) {
                  if (v.length == 6) _start();
                },
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: Colors.white,
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _S.line)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _S.green, width: 1.6)),
                ),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _S.green,
                    padding: const EdgeInsets.symmetric(vertical: 16)),
                onPressed: (_busy || _pin.text.trim().length != 6) ? null : _start,
                child: Text(_busy ? 'Checking…' : 'Start shift',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Set / change PIN (one-time enrollment) ──────────────────────────────────
class SetPinScreen extends ConsumerStatefulWidget {
  const SetPinScreen({super.key});
  @override
  ConsumerState<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends ConsumerState<SetPinScreen> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid =>
      _pin.text.trim().length == 6 && _pin.text.trim() == _confirm.text.trim();

  Future<void> _save() async {
    if (_busy || !_valid) return;
    setState(() => _busy = true);
    try {
      final res = await ref.read(pharmacyServiceProvider).setShiftPin(_pin.text.trim());
      if (!mounted) return;
      if (res.ok) {
        AppSnackbar.success(context, res.message);
        Navigator.of(context).pop();
      } else {
        AppSnackbar.error(context, res.message);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _S.bg,
      appBar: AppBar(
          backgroundColor: _S.bg,
          foregroundColor: _S.ink,
          elevation: 0,
          title: const Text('Set your PIN')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              24, 16, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Choose a personal 6-digit PIN',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _S.ink)),
              const SizedBox(height: 6),
              const Text(
                  'You will enter this every time you start a shift. Do not share it. '
                  'Avoid simple PINs like 123456 or 000000.',
                  style: TextStyle(color: _S.muted)),
              const SizedBox(height: 24),
              _pinField('New PIN', _pin),
              const SizedBox(height: 16),
              _pinField('Confirm PIN', _confirm),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _S.green,
                    padding: const EdgeInsets.symmetric(vertical: 16)),
                onPressed: (_busy || !_valid) ? null : _save,
                child: Text(_busy ? 'Saving…' : 'Save PIN',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pinField(String label, TextEditingController c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: _S.ink, fontSize: 14)),
        const SizedBox(height: 6),
        TextField(
          controller: c,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          textAlign: TextAlign.center,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(
              fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 12),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _S.line)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _S.green, width: 1.6)),
          ),
        ),
      ],
    );
  }
}

// ── PIN sign-off for a clinical action ───────────────────────────────────────
/// Require the on-duty pharmacist to re-enter their PIN before a clinical action
/// (approving a price, authorising a release). Returns true only when the server
/// confirms the PIN. When no shift is active (enforcement off for this pharmacy),
/// returns true immediately — the gate is not in force, so nothing to sign off.
Future<bool> requirePinSignOff(
  BuildContext context,
  WidgetRef ref, {
  String title = 'Confirm with your PIN',
  String subtitle = 'This is your sign-off for this action.',
}) async {
  ActiveShift? shift;
  try {
    shift = await ref.read(activeShiftProvider.future);
  } catch (_) {
    shift = ref.read(activeShiftProvider).asData?.value;
  }
  if (shift == null || !shift.isLive) return true;
  if (!context.mounted) return false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _PinSignOffSheet(title: title, subtitle: subtitle),
  );
  return ok == true;
}

class _PinSignOffSheet extends ConsumerStatefulWidget {
  const _PinSignOffSheet({required this.title, required this.subtitle});
  final String title;
  final String subtitle;
  @override
  ConsumerState<_PinSignOffSheet> createState() => _PinSignOffSheetState();
}

class _PinSignOffSheetState extends ConsumerState<_PinSignOffSheet> {
  final _pin = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy || _pin.text.trim().length != 6) return;
    setState(() => _busy = true);
    try {
      final res = await ref.read(pharmacyServiceProvider).verifyShiftPin(_pin.text.trim());
      if (!mounted) return;
      if (res.ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _busy = false);
        _pin.clear();
        AppSnackbar.error(context, res.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final nav = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 20 + insets + nav),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: _S.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),
          Text(widget.title,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: _S.ink)),
          const SizedBox(height: 6),
          Text(widget.subtitle, style: const TextStyle(color: _S.muted)),
          const SizedBox(height: 20),
          TextField(
            controller: _pin,
            autofocus: true,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 6,
            textAlign: TextAlign.center,
            enabled: !_busy,
            style: const TextStyle(
                fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 14),
            onChanged: (v) {
              if (v.length == 6) _confirm();
            },
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: _S.bg,
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _S.line)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _S.green, width: 1.6)),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: _S.green,
                padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: (_busy || _pin.text.trim().length != 6) ? null : _confirm,
            child: Text(_busy ? 'Checking…' : 'Confirm',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: _S.muted)),
            ),
          ),
        ],
      ),
    );
  }
}
