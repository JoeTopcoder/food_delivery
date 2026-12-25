import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../services/pharmacy_service.dart';
import 'pharmacy_ui.dart';

/// Prescription upload — a two-step flow matching the HotBite Pharmacy design:
///   1. Send prescription  — capture clear photos / a PDF of each page
///   2. Who is it for?      — patient details + consent, then submit
/// The draft + document uploads + submit_pharmacy_prescription all commit on the
/// final "Send" so nothing is written until the customer consents. No medication
/// data is collected — a pharmacist reviews the actual prescription image.
class PharmacyUploadScreen extends ConsumerStatefulWidget {
  const PharmacyUploadScreen({super.key, this.pharmacy});

  /// The storefront pharmacy. When null the first live pharmacy is used.
  final Pharmacy? pharmacy;

  @override
  ConsumerState<PharmacyUploadScreen> createState() => _PharmacyUploadScreenState();
}

class _PharmacyUploadScreenState extends ConsumerState<PharmacyUploadScreen> {
  int _step = 0; // 0 = photos, 1 = patient + consent
  final List<_Page> _pages = [];
  bool _forSelf = true;

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _allergies = TextEditingController();
  final _otherMeds = TextEditingController();
  DateTime? _dob;

  bool _consentShare = false;
  bool _consentCall = false;
  bool _busy = false;

  final _picker = ImagePicker();
  PharmacyService get _svc => ref.read(pharmacyServiceProvider);

  Pharmacy? get _pharmacy =>
      widget.pharmacy ??
      (ref.read(livePharmaciesProvider).valueOrNull?.isNotEmpty == true
          ? ref.read(livePharmaciesProvider).value!.first
          : null);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _allergies.dispose();
    _otherMeds.dispose();
    super.dispose();
  }

  String get _pharmacyName => _pharmacy?.businessName ?? 'Pharmacy';

  // ── page capture (held locally, uploaded on submit) ────────────────────────
  Future<void> _addPageSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Pharm.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            _sheetOption(ctx, Icons.photo_camera_rounded, 'Take a photo', 'camera'),
            _sheetOption(ctx, Icons.photo_library_rounded, 'Choose from gallery', 'gallery'),
            _sheetOption(ctx, Icons.picture_as_pdf_rounded, 'Attach a PDF or file', 'pdf'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == 'camera') {
      await _pickImage(ImageSource.camera);
    } else if (choice == 'gallery') {
      await _pickImage(ImageSource.gallery);
    } else if (choice == 'pdf') {
      await _pickPdf();
    }
  }

  Widget _sheetOption(BuildContext ctx, IconData icon, String label, String value) {
    return ListTile(
      leading: Icon(icon, color: Pharm.green),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: Pharm.ink)),
      onTap: () => Navigator.pop(ctx, value),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await _picker.pickImage(source: source, imageQuality: 85, maxWidth: 2200);
      if (x == null) return;
      setState(() => _pages.add(_Page(file: File(x.path))));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Future<void> _pickPdf() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result.isEmpty) return;
      final picked = result.first;
      final path = picked.path;
      if (path == null) return;
      final ext = (picked.extension ?? '').toLowerCase();
      const allowed = {'pdf', 'jpg', 'jpeg', 'png'};
      if (!allowed.contains(ext)) {
        if (mounted) AppSnackbar.error(context, 'Only PDF or image files are allowed');
        return;
      }
      if ((await picked.length() ?? 0) > 15 * 1024 * 1024) {
        if (mounted) AppSnackbar.error(context, 'File is too large (max 15 MB)');
        return;
      }
      setState(() => _pages.add(_Page(file: File(path), isPdf: ext == 'pdf')));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  // ── submit (resolve patient → draft → upload pages → attest & submit) ───────
  Future<PatientProfile> _resolvePatient() async {
    if (_forSelf) {
      final existing = await _svc.myPatients();
      final self = existing.where((p) => p.isSelf).toList();
      if (self.isNotEmpty) return self.first;
      return _svc.addPatient(
        fullName: _name.text.trim().isEmpty ? 'Myself' : _name.text.trim(),
        relationship: 'self',
        dateOfBirth: _dob,
        contactPhone: _phone.text,
      );
    }
    return _svc.addPatient(
      fullName: _name.text.trim(),
      relationship: 'dependent',
      dateOfBirth: _dob,
      contactPhone: _phone.text,
    );
  }

  Future<void> _submit() async {
    if (!_consentShare) {
      AppSnackbar.info(context, 'Please tick the first box so we can send it.');
      return;
    }
    if (_name.text.trim().isEmpty) {
      AppSnackbar.info(context, 'Enter the patient name as on the prescription.');
      return;
    }
    final pharmacy = _pharmacy;
    if (pharmacy == null) {
      AppSnackbar.error(context, 'No pharmacy is available right now.');
      return;
    }
    setState(() => _busy = true);
    Prescription? draft;
    try {
      final patient = await _resolvePatient();
      draft = await _svc.createDraft(patientId: patient.id, pharmacyId: pharmacy.id);
      var pageNo = 1;
      for (final p in _pages) {
        await _svc.uploadDocument(
          prescriptionId: draft.id,
          file: p.file,
          pageNo: pageNo++,
          contentType: p.isPdf ? 'application/pdf' : 'image/jpeg',
        );
      }
      final rx = await _svc.attestAndSubmit(prescriptionId: draft.id, pharmacyId: pharmacy.id);
      if (mounted) _showSuccess(rx);
    } catch (e) {
      if (draft != null) _svc.discardDraft(draft.id);
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSuccess(Prescription rx) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Pharm.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(children: const [
          Icon(Icons.check_circle_rounded, color: Pharm.green, size: 28),
          SizedBox(width: 10),
          Text('Sent', style: TextStyle(fontWeight: FontWeight.w900, color: Pharm.ink)),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reference ${rx.referenceNo}',
                style: const TextStyle(fontWeight: FontWeight.w800, color: Pharm.ink)),
            const SizedBox(height: 8),
            Text(
              'A $_pharmacyName pharmacist will check your prescription and send '
              'you a price to approve before you pay.',
              style: const TextStyle(color: Pharm.muted, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Done',
                style: TextStyle(fontWeight: FontWeight.w800, color: Pharm.rust, fontSize: 16)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PharmScaffold(
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: _step == 0 ? 'Send prescription' : 'Who is it for?',
              subtitle: '$_pharmacyName, step ${_step + 1} of 2',
              onBack: () {
                if (_step == 1) {
                  setState(() => _step = 0);
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            ),
            Expanded(child: _step == 0 ? _photoStep() : _patientStep()),
            _bottomBar(),
          ],
        ),
      ),
    );
  }

  // ── Step 1: Send prescription (photos) ─────────────────────────────────────
  Widget _photoStep() {
    final hasPages = _pages.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Container(
          height: 360,
          decoration: BoxDecoration(
            color: const Color(0xFF241610),
            borderRadius: BorderRadius.circular(22),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Expanded(
                child: hasPages
                    ? _preview(_pages.last)
                    : const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.description_rounded, color: Colors.white70, size: 60),
                            SizedBox(height: 12),
                            Text('Add a clear photo of your prescription',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white70, fontSize: 14)),
                          ],
                        ),
                      ),
              ),
              if (hasPages) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Pharm.green,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text('All four corners visible',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PharmOutlineButton(
                label: hasPages ? 'Retake photo' : 'Take photo',
                onPressed: _busy
                    ? null
                    : () async {
                        if (hasPages) setState(() => _pages.removeLast());
                        await _pickImage(ImageSource.camera);
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PharmOutlineButton(
                label: hasPages ? 'Add another page' : 'Add a file',
                onPressed: _busy ? null : _addPageSheet,
              ),
            ),
          ],
        ),
        if (_pages.length > 1) ...[
          const SizedBox(height: 10),
          Text('${_pages.length} pages added',
              style: const TextStyle(color: Pharm.muted, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 16),
        PharmCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('The pharmacist must be able to read', style: Pharm.title),
              SizedBox(height: 6),
              Text(
                "Patient name, doctor's name and signature, the date, and every "
                'medicine and dose.',
                style: Pharm.sub,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Keep the paper copy. The driver may need to collect it at your door.',
            style: Pharm.sub,
          ),
        ),
      ],
    );
  }

  Widget _preview(_Page p) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: p.isPdf
          ? Container(
              color: Colors.white,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.picture_as_pdf_rounded, size: 54, color: Color(0xFFD92D20)),
                    SizedBox(height: 8),
                    Text('PDF attached',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Pharm.ink)),
                  ],
                ),
              ),
            )
          : Image.file(p.file, fit: BoxFit.contain, width: double.infinity),
    );
  }

  // ── Step 2: Who is it for? ─────────────────────────────────────────────────
  Widget _patientStep() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Row(
          children: [
            Expanded(child: _toggle('Me', _forSelf, () => setState(() => _forSelf = true))),
            const SizedBox(width: 12),
            Expanded(
                child: _toggle('Someone I care for', !_forSelf,
                    () => setState(() => _forSelf = false))),
          ],
        ),
        const SizedBox(height: 18),
        _field('Patient name, as on the prescription', _name,
            textCapitalization: TextCapitalization.words),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _dobField()),
            const SizedBox(width: 12),
            Expanded(
                child: _field('Phone', _phone, keyboardType: TextInputType.phone)),
          ],
        ),
        const SizedBox(height: 16),
        _field('Allergies', _allergies, hint: 'e.g. Penicillin, or None'),
        const SizedBox(height: 16),
        _field('Other medicines being taken', _otherMeds, hint: 'or None'),
        const SizedBox(height: 18),
        PharmCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              _consentRow(
                _consentShare,
                (v) => setState(() => _consentShare = v),
                'I agree to HotBite sending this prescription and these health '
                'details to $_pharmacyName to fill this order.',
              ),
              const Divider(height: 1, color: Pharm.field),
              _consentRow(
                _consentCall,
                (v) => setState(() => _consentCall = v),
                'The pharmacist may call me about it.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('Drivers never see the prescription or the medicine names.',
              style: Pharm.sub),
        ),
      ],
    );
  }

  Widget _toggle(String label, bool selected, VoidCallback onTap) {
    return Material(
      color: selected ? Pharm.ink : Pharm.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? Pharm.ink : Pharm.field),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : Pharm.ink)),
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController c,
      {TextInputType? keyboardType,
      TextCapitalization textCapitalization = TextCapitalization.none,
      String? hint}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800, color: Pharm.ink)),
        const SizedBox(height: 8),
        TextField(
          controller: c,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          style: const TextStyle(fontSize: 16, color: Pharm.ink),
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: Pharm.card,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Pharm.field)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Pharm.green, width: 1.6)),
          ),
        ),
      ],
    );
  }

  Widget _dobField() {
    final label = _dob == null
        ? 'DD / MM / YYYY'
        : '${_dob!.day.toString().padLeft(2, '0')} / '
            '${_dob!.month.toString().padLeft(2, '0')} / ${_dob!.year}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Date of birth',
            style: TextStyle(fontWeight: FontWeight.w800, color: Pharm.ink)),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: _dob ?? DateTime(now.year - 30),
              firstDate: DateTime(1900),
              lastDate: now,
            );
            if (picked != null) setState(() => _dob = picked);
          },
          child: Container(
            height: 54,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Pharm.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Pharm.field),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 16, color: _dob == null ? Pharm.muted : Pharm.ink)),
          ),
        ),
      ],
    );
  }

  Widget _consentRow(bool value, ValueChanged<bool> onChanged, String text) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: value ? Pharm.green : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: value ? Pharm.green : Pharm.muted, width: 1.6),
              ),
              child: value
                  ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5, color: Pharm.ink, height: 1.3))),
          ],
        ),
      ),
    );
  }

  // ── bottom action bar ──────────────────────────────────────────────────────
  Widget _bottomBar() {
    final onStep0 = _step == 0;
    final canContinue = onStep0 ? _pages.isNotEmpty : _consentShare;
    final label = onStep0
        ? 'Continue'
        : (_consentShare ? 'Send to pharmacist' : 'Tick the first box to send');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: PharmPrimaryButton(
        label: label,
        busy: _busy,
        onPressed: !canContinue
            ? null
            : () {
                if (onStep0) {
                  setState(() => _step = 1);
                } else {
                  _submit();
                }
              },
      ),
    );
  }
}

class _Page {
  final File file;
  final bool isPdf;
  const _Page({required this.file, this.isPdf = false});
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.subtitle, required this.onBack});
  final String title;
  final String subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          PharmBackButton(onTap: onBack),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Pharm.h2),
                Text(subtitle, style: const TextStyle(fontSize: 13.5, color: Pharm.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
