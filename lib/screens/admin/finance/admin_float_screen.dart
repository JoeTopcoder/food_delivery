import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import '../../../config/app_constants.dart';
import '../../../providers/admin/driver_float_provider.dart';

/// Admin Float Management: drivers carrying a cash float, with the ability to
/// adjust it (logged to driver_float_transactions).
class AdminFloatScreen extends ConsumerWidget {
  const AdminFloatScreen({super.key});

  String _money(double v) =>
      '${AppConstants.currencySymbol}${v.abs().toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final floatsAsync = ref.watch(adminDriverFloatsProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Float Management',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(adminDriverFloatsProvider),
          ),
        ],
      ),
      body: floatsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (floats) {
          final owedToPlatform =
              floats.where((f) => f.cashFloat > 0).fold<double>(0, (s, f) => s + f.cashFloat);
          final owedToDrivers =
              floats.where((f) => f.cashFloat < 0).fold<double>(0, (s, f) => s + f.cashFloat);
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(adminDriverFloatsProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'A positive float is cash the driver is holding for the '
                    'platform (owed back). A negative float means the platform '
                    'owes the driver. Tap a driver to add or deduct float.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _summaryTile(context, 'Drivers hold',
                          _money(owedToPlatform), Colors.green),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _summaryTile(context, 'Platform owes',
                          _money(owedToDrivers), Colors.red),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Drivers with float (${floats.length})',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface)),
                const SizedBox(height: 8),
                if (floats.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text('No drivers currently carry a float.',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    ),
                  ),
                ...floats.map((f) => _floatCard(context, ref, f)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summaryTile(
      BuildContext context, String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  Widget _floatCard(BuildContext context, WidgetRef ref, DriverFloat f) {
    final positive = f.cashFloat >= 0;
    final color = f.cashFloat == 0
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : (positive ? Colors.green.shade700 : Colors.red.shade700);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: () => _openAdjust(context, ref, f),
        leading: CircleAvatar(
          backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.15),
          child: Text(
            f.name.isNotEmpty ? f.name[0].toUpperCase() : '?',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(f.name,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(f.phone ?? f.email ?? '—',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${positive ? '' : '-'}${AppConstants.currencySymbol}${f.cashFloat.abs().toStringAsFixed(2)}',
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 15, color: color),
            ),
            Text(positive ? 'holds' : 'owed',
                style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  void _openAdjust(BuildContext context, WidgetRef ref, DriverFloat f) {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    bool deduct = false;
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          final media = MediaQuery.of(ctx);
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: media.viewInsets.bottom + media.padding.bottom + 20,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: media.size.height * 0.8),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Adjust float — ${f.name}',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                      'Current: ${f.cashFloat < 0 ? '-' : ''}${AppConstants.currencySymbol}${f.cashFloat.abs().toStringAsFixed(2)}',
                      style: TextStyle(
                          color:
                              Theme.of(ctx).colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Add')),
                        ButtonSegment(value: true, label: Text('Deduct')),
                      ],
                      selected: {deduct},
                      onSelectionChanged: (s) =>
                          setSheet(() => deduct = s.first),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        prefixText: AppConstants.currencySymbol,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryColor),
                        onPressed: saving
                            ? null
                            : () async {
                                final raw =
                                    double.tryParse(amountCtrl.text.trim());
                                if (raw == null || raw <= 0) {
                                  AppSnackbar.error(
                                      context, 'Enter a valid amount');
                                  return;
                                }
                                setSheet(() => saving = true);
                                final delta = deduct ? -raw : raw;
                                try {
                                  await AdminFloatService.adjust(
                                    driverId: f.driverId,
                                    amount: delta,
                                    note: noteCtrl.text.trim().isEmpty
                                        ? null
                                        : noteCtrl.text.trim(),
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  ref.invalidate(adminDriverFloatsProvider);
                                  if (context.mounted) {
                                    AppSnackbar.success(
                                        context, 'Float updated');
                                  }
                                } catch (e) {
                                  setSheet(() => saving = false);
                                  if (context.mounted) {
                                    AppSnackbar.error(
                                        context, friendlyError(e));
                                  }
                                }
                              },
                        child: saving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : Text(deduct ? 'Deduct float' : 'Add float'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }
}
