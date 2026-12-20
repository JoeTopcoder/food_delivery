import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import '../../../providers/admin/delivery_discount_provider.dart';

/// Admin screen to waive the delivery fee by percent (100% = free), with an
/// on/off switch and an optional end time. Takes effect for all customers
/// immediately (enforced server-side at order placement).
class AdminDeliveryDiscountScreen extends ConsumerStatefulWidget {
  const AdminDeliveryDiscountScreen({super.key});

  @override
  ConsumerState<AdminDeliveryDiscountScreen> createState() =>
      _AdminDeliveryDiscountScreenState();
}

class _AdminDeliveryDiscountScreenState
    extends ConsumerState<AdminDeliveryDiscountScreen> {
  bool _enabled = false;
  DateTime? _until;
  bool _loaded = false;
  bool _saving = false;

  final _percentCtrl = TextEditingController();

  @override
  void dispose() {
    _percentCtrl.dispose();
    super.dispose();
  }

  void _hydrate(DeliveryDiscount d) {
    if (_loaded) return;
    _loaded = true;
    _enabled = d.enabled;
    _until = d.until?.toLocal();
    _percentCtrl.text = d.percent == d.percent.roundToDouble()
        ? d.percent.toStringAsFixed(0)
        : d.percent.toString();
  }

  String _fmt(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final ap = t.hour < 12 ? 'AM' : 'PM';
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} '
        '$h:${t.minute.toString().padLeft(2, '0')} $ap';
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(deliveryDiscountProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Delivery Fee Waiver',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (d) {
          _hydrate(d);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (d.activeNow
                          ? const Color(0xFF16A34A)
                          : cs.onSurfaceVariant)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                        d.activeNow
                            ? Icons.check_circle_rounded
                            : Icons.pause_circle_filled_rounded,
                        color: d.activeNow
                            ? const Color(0xFF16A34A)
                            : cs.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        d.activeNow
                            ? 'Live now: ${d.percent.toStringAsFixed(0)}% off delivery'
                                '${d.until != null ? ' until ${_fmt(d.until!.toLocal())}' : ''}'
                            : 'Not active',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable delivery fee waiver',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Applies to food, grocery and multi-store'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _percentCtrl,
                enabled: _enabled,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Waiver percent (0–100)',
                  helperText: '100 = fully free · 50 = half off',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_rounded),
                title: const Text('End time (optional)'),
                subtitle: Text(_until == null
                    ? 'No expiry — runs until turned off'
                    : _fmt(_until!)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_until != null)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: _enabled
                            ? () => setState(() => _until = null)
                            : null,
                      ),
                    TextButton(
                      onPressed: _enabled ? _pickUntil : null,
                      child: const Text('Set'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('Save',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _pickUntil() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _until ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_until ?? now),
    );
    if (time == null || !mounted) return;
    setState(() => _until =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _save() async {
    final pct = (double.tryParse(_percentCtrl.text.trim()) ?? 0).clamp(0, 100);
    if (_enabled && pct <= 0) {
      AppSnackbar.error(context, 'Enter a percent between 1 and 100');
      return;
    }
    setState(() => _saving = true);
    try {
      await AdminDeliveryDiscountService.save(
        enabled: _enabled,
        percent: pct.toDouble(),
        until: _until,
      );
      ref.invalidate(deliveryDiscountProvider);
      if (mounted) AppSnackbar.success(context, 'Saved');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
