import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../providers/pharmacy_providers.dart';

const _green = Color(0xFF0E9F6E);

/// Customer insurance & benefits capture (NHF / Sagicor / Guardian …).
/// A customer saves a membership number against a patient profile. Rows are
/// their own (RLS `account_user_id = auth.uid()`); providers are read-only.
/// No medical data — just the benefit card details to speed up claims.
class PharmacyInsuranceScreen extends ConsumerWidget {
  const PharmacyInsuranceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myInsuranceProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Insurance & Benefits'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
        onPressed: () => _openAdd(context, ref),
      ),
      body: mine.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(friendlyError(e), textAlign: TextAlign.center),
          ),
        ),
        data: (list) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(myInsuranceProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const _InfoNote(),
              const SizedBox(height: 14),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: Center(
                      child: Text('No insurance saved yet.',
                          textAlign: TextAlign.center)),
                )
              else
                for (final r in list) _InsuranceCard(record: r),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAdd(BuildContext context, WidgetRef ref) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _AddInsuranceSheet(),
    );
    if (saved == true) ref.invalidate(myInsuranceProvider);
  }
}

class _InsuranceCard extends ConsumerWidget {
  const _InsuranceCard({required this.record});
  final Map<String, dynamic> record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider =
        (record['pharmacy_insurance_providers'] as Map?)?['name']?.toString() ??
            'Provider';
    final kind =
        (record['pharmacy_insurance_providers'] as Map?)?['kind']?.toString() ??
            '';
    final patient =
        (record['pharmacy_patient_profiles'] as Map?)?['full_name']?.toString();
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _green.withValues(alpha: 0.12),
          child: const Icon(Icons.verified_user_rounded, color: _green),
        ),
        title: Text(provider,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([
          if (kind.isNotEmpty) kind.toUpperCase(),
          'Member: ${record['member_no'] ?? ''}',
          if (patient != null) 'For: $patient',
        ].join('  ·  ')),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Remove insurance?'),
                content: Text('$provider will be removed.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      style:
                          FilledButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Remove')),
                ],
              ),
            );
            if (ok != true) return;
            try {
              await ref
                  .read(pharmacyServiceProvider)
                  .deleteInsurance(record['id']);
              ref.invalidate(myInsuranceProvider);
            } catch (e) {
              if (context.mounted) {
                AppSnackbar.error(context, friendlyError(e));
              }
            }
          },
        ),
      ),
    );
  }
}

class _AddInsuranceSheet extends ConsumerStatefulWidget {
  const _AddInsuranceSheet();
  @override
  ConsumerState<_AddInsuranceSheet> createState() => _AddInsuranceSheetState();
}

class _AddInsuranceSheetState extends ConsumerState<_AddInsuranceSheet> {
  final _member = TextEditingController();
  String? _patientId;
  String? _providerId;
  bool _busy = false;

  @override
  void dispose() {
    _member.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_patientId == null || _providerId == null || _member.text.trim().isEmpty) {
      AppSnackbar.error(context, 'Pick a patient, a provider and enter a member number');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).addInsurance(
            patientId: _patientId!,
            providerId: _providerId!,
            memberNo: _member.text,
          );
      if (mounted) {
        AppSnackbar.success(context, 'Insurance saved');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final patients = ref.watch(myPatientsProvider);
    final providers = ref.watch(insuranceProvidersProvider);
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final navBar = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + navBar),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Add insurance',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),
            patients.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(friendlyError(e)),
              data: (list) {
                if (list.isEmpty) {
                  return const Text(
                      'Add a patient profile first (Upload Prescription → patient step).');
                }
                return DropdownButtonFormField<String>(
                  initialValue: _patientId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Patient', border: OutlineInputBorder()),
                  items: [
                    for (final p in list)
                      DropdownMenuItem(value: p.id, child: Text(p.fullName)),
                  ],
                  onChanged: (v) => setState(() => _patientId = v),
                );
              },
            ),
            const SizedBox(height: 12),
            providers.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(friendlyError(e)),
              data: (list) {
                if (list.isEmpty) {
                  return const Text('No insurance providers available yet.');
                }
                return DropdownButtonFormField<String>(
                  initialValue: _providerId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Provider', border: OutlineInputBorder()),
                  items: [
                    for (final p in list)
                      DropdownMenuItem(
                          value: p['id'] as String,
                          child: Text('${p['name']}')),
                  ],
                  onChanged: (v) => setState(() => _providerId = v),
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _member,
              decoration: const InputDecoration(
                  labelText: 'Member / policy number',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Save insurance'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  const _InfoNote();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _green.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: _green, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Save your benefit details once and the pharmacy can apply them to '
              'eligible orders. Your details are private to your account.',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }
}
