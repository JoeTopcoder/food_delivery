import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../services/pharmacy_service.dart';

/// Prescription upload wizard: patient → pharmacy → upload pages → attest & submit.
/// Writes to the live pharmacy_* tables and calls submit_pharmacy_prescription.
/// No medication data is collected here — this is a review request only.
class PharmacyUploadScreen extends ConsumerStatefulWidget {
  const PharmacyUploadScreen({super.key});

  @override
  ConsumerState<PharmacyUploadScreen> createState() => _PharmacyUploadScreenState();
}

class _PharmacyUploadScreenState extends ConsumerState<PharmacyUploadScreen> {
  static const _green = Color(0xFF0E9F6E);

  int _step = 0; // 0 patient, 1 pharmacy, 2 upload, 3 review
  PatientProfile? _patient;
  Pharmacy? _pharmacy;
  Prescription? _draft;
  final List<_Page> _pages = [];
  bool _attested = false;
  bool _busy = false;
  bool _submitted = false;

  final _picker = ImagePicker();

  PharmacyService get _svc => ref.read(pharmacyServiceProvider);

  @override
  void dispose() {
    // Best-effort cleanup of an abandoned, unsubmitted draft.
    if (!_submitted && _draft != null) {
      _svc.discardDraft(_draft!.id);
    }
    super.dispose();
  }

  Future<void> _ensureDraft() async {
    if (_draft != null || _patient == null) return;
    _draft = await _svc.createDraft(
      patientId: _patient!.id,
      pharmacyId: _pharmacy?.id,
    );
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final x = await _picker.pickImage(
          source: source, imageQuality: 85, maxWidth: 2200);
      if (x == null) return;
      setState(() => _busy = true);
      await _ensureDraft();
      final file = File(x.path);
      final path = await _svc.uploadDocument(
        prescriptionId: _draft!.id,
        file: file,
        pageNo: _pages.length + 1,
      );
      setState(() => _pages.add(_Page(file: file, storagePath: path)));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removePage(_Page p) async {
    setState(() => _busy = true);
    try {
      await _svc.removeDocument(_draft!.id, p.storagePath);
      setState(() => _pages.remove(p));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_attested) {
      AppSnackbar.info(context, 'Please confirm the authorization to continue.');
      return;
    }
    setState(() => _busy = true);
    try {
      final rx = await _svc.attestAndSubmit(
        prescriptionId: _draft!.id,
        pharmacyId: _pharmacy?.id,
      );
      _submitted = true;
      if (mounted) _showSuccess(rx);
    } catch (e) {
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: const [
          Icon(Icons.check_circle_rounded, color: _green),
          SizedBox(width: 8),
          Text('Submitted'),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reference ${rx.referenceNo}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
                'Your prescription has been submitted. A registered pharmacist '
                'will review your request and provide a quotation.'),
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: _green, foregroundColor: Colors.white),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context); // leave the wizard
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  bool get _canContinue {
    switch (_step) {
      case 0:
        return _patient != null;
      case 1:
        return _pharmacy != null;
      case 2:
        return _pages.isNotEmpty;
      default:
        return _attested;
    }
  }

  void _next() {
    if (_step < 3) {
      setState(() => _step++);
    } else {
      _submit();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upload Prescription'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_step + 1) / 4,
            backgroundColor: _green.withValues(alpha: 0.12),
            valueColor: const AlwaysStoppedAnimation(_green),
          ),
          Expanded(child: _buildStep()),
          _bottomBar(),
        ],
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return _PatientStep(
          selected: _patient,
          onSelect: (p) => setState(() => _patient = p),
        );
      case 1:
        return _PharmacyStep(
          selected: _pharmacy,
          onSelect: (p) => setState(() => _pharmacy = p),
        );
      case 2:
        return _UploadStep(
          pages: _pages,
          busy: _busy,
          onCamera: () => _pick(ImageSource.camera),
          onGallery: () => _pick(ImageSource.gallery),
          onRemove: _removePage,
        );
      default:
        return _ReviewStep(
          patient: _patient!,
          pharmacy: _pharmacy!,
          pageCount: _pages.length,
          attested: _attested,
          onAttest: (v) => setState(() => _attested = v),
        );
    }
  }

  Widget _bottomBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            if (_step > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => setState(() => _step--),
                  child: const Text('Back'),
                ),
              ),
            if (_step > 0) const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: (!_canContinue || _busy) ? null : _next,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : Text(_step == 3 ? 'Submit request' : 'Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Page {
  final File file;
  final String storagePath;
  const _Page({required this.file, required this.storagePath});
}

// ── Step 1: patient ──────────────────────────────────────────────────────────
class _PatientStep extends ConsumerWidget {
  const _PatientStep({required this.selected, required this.onSelect});
  final PatientProfile? selected;
  final ValueChanged<PatientProfile> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patientsAsync = ref.watch(myPatientsProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _StepTitle('Who is this prescription for?',
            'Order for yourself or someone you\'re authorized to represent.'),
        patientsAsync.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text('Could not load patients: $e',
              style: const TextStyle(color: Color(0xFFEF4444))),
          data: (patients) => Column(
            children: [
              for (final p in patients)
                _SelectTile(
                  title: p.fullName,
                  subtitle: p.relationshipLabel,
                  icon: p.isSelf ? Icons.person_rounded : Icons.people_alt_rounded,
                  selected: selected?.id == p.id,
                  onTap: () => onSelect(p),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _addPatient(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a patient'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addPatient(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    String relationship = 'self';
    bool authorized = false;
    final created = await showModalBottomSheet<PatientProfile>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setM) {
        final isSelf = relationship == 'self';
        return Padding(
          padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 16 + MediaQuery.of(ctx).viewInsets.bottom +
                  MediaQuery.of(ctx).padding.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Add a patient',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                    labelText: 'Full name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: relationship,
                decoration: const InputDecoration(
                    labelText: 'Relationship', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'self', child: Text('Myself')),
                  DropdownMenuItem(value: 'child', child: Text('Child')),
                  DropdownMenuItem(value: 'dependent', child: Text('Dependent')),
                  DropdownMenuItem(value: 'parent', child: Text('Parent')),
                  DropdownMenuItem(value: 'spouse', child: Text('Spouse')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => setM(() => relationship = v ?? 'self'),
              ),
              if (!isSelf) ...[
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: authorized,
                  onChanged: (v) => setM(() => authorized = v ?? false),
                  title: const Text(
                      'I am authorized to order on this person\'s behalf',
                      style: TextStyle(fontSize: 13)),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0E9F6E),
                      foregroundColor: Colors.white),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    if (!isSelf && !authorized) {
                      AppSnackbar.info(ctx, 'Please confirm you are authorized.');
                      return;
                    }
                    try {
                      final p = await ref.read(pharmacyServiceProvider).addPatient(
                            fullName: nameCtrl.text,
                            relationship: relationship,
                          );
                      if (ctx.mounted) Navigator.pop(ctx, p);
                    } catch (e) {
                      if (ctx.mounted) AppSnackbar.error(ctx, friendlyError(e));
                    }
                  },
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        );
      }),
    );
    if (created != null) {
      ref.invalidate(myPatientsProvider);
      onSelect(created);
    }
  }
}

// ── Step 2: pharmacy ─────────────────────────────────────────────────────────
class _PharmacyStep extends ConsumerWidget {
  const _PharmacyStep({required this.selected, required this.onSelect});
  final Pharmacy? selected;
  final ValueChanged<Pharmacy> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pharmaciesAsync = ref.watch(livePharmaciesProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _StepTitle('Choose a pharmacy',
            'A registered pharmacist here will review your prescription. Your '
            'request is not sent to any other pharmacy.'),
        pharmaciesAsync.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text('Could not load pharmacies: $e',
              style: const TextStyle(color: Color(0xFFEF4444))),
          data: (pharmacies) {
            if (pharmacies.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No pharmacies are available in your area yet.'),
              );
            }
            return Column(children: [
              for (final p in pharmacies)
                _SelectTile(
                  title: p.businessName,
                  subtitle: p.address ??
                      'Responds in ~${p.responseTargetMins} min',
                  icon: Icons.local_pharmacy_rounded,
                  selected: selected?.id == p.id,
                  onTap: () => onSelect(p),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

// ── Step 3: upload ───────────────────────────────────────────────────────────
class _UploadStep extends StatelessWidget {
  const _UploadStep({
    required this.pages,
    required this.busy,
    required this.onCamera,
    required this.onGallery,
    required this.onRemove,
  });
  final List<_Page> pages;
  final bool busy;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final ValueChanged<_Page> onRemove;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _StepTitle('Upload your prescription',
            'Add clear photos of each page. You can add more than one.'),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: busy ? null : onCamera,
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('Camera'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: busy ? null : onGallery,
              icon: const Icon(Icons.photo_library_rounded),
              label: const Text('Gallery'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        if (pages.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
                child: Text('No pages added yet',
                    style: TextStyle(color: Color(0xFF9CA3AF)))),
          )
        else
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final p in pages)
                Stack(fit: StackFit.expand, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(p.file, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: GestureDetector(
                      onTap: busy ? null : () => onRemove(p),
                      child: const CircleAvatar(
                        radius: 12,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.close_rounded,
                            size: 15, color: Colors.white),
                      ),
                    ),
                  ),
                ]),
            ],
          ),
      ],
    );
  }
}

// ── Step 4: review + attest ──────────────────────────────────────────────────
class _ReviewStep extends StatelessWidget {
  const _ReviewStep({
    required this.patient,
    required this.pharmacy,
    required this.pageCount,
    required this.attested,
    required this.onAttest,
  });
  final PatientProfile patient;
  final Pharmacy pharmacy;
  final int pageCount;
  final bool attested;
  final ValueChanged<bool> onAttest;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _StepTitle('Review & submit', 'Confirm the details below.'),
        _reviewRow('Patient', '${patient.fullName} · ${patient.relationshipLabel}'),
        _reviewRow('Pharmacy', pharmacy.businessName),
        _reviewRow('Pages', '$pageCount'),
        const SizedBox(height: 8),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: attested,
          onChanged: (v) => onAttest(v ?? false),
          title: const Text(
            'I confirm this prescription belongs to the patient above and I am '
            'authorized to submit it.',
            style: TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Submitting does not guarantee medication can be dispensed. A '
          'registered pharmacist reviews every request.',
          style: TextStyle(
              fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _reviewRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          SizedBox(
              width: 90,
              child: Text(k,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13))),
        ]),
      );
}

// ── shared bits ──────────────────────────────────────────────────────────────
class _StepTitle extends StatelessWidget {
  const _StepTitle(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.35)),
        ],
      ),
    );
  }
}

class _SelectTile extends StatelessWidget {
  const _SelectTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  static const _green = Color(0xFF0E9F6E);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(
            color: selected ? _green : scheme.outlineVariant,
            width: selected ? 2 : 1),
        borderRadius: BorderRadius.circular(14),
        color: selected ? _green.withValues(alpha: 0.06) : null,
      ),
      child: ListTile(
        leading: Icon(icon, color: selected ? _green : scheme.onSurfaceVariant),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: selected
            ? const Icon(Icons.check_circle_rounded, color: _green)
            : const Icon(Icons.radio_button_unchecked_rounded),
        onTap: onTap,
      ),
    );
  }
}
