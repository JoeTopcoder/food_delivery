import '../../../utils/est_datetime.dart';
import 'package:material_ui/material_ui.dart';
import '../../../utils/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../models/rewards/promo_model.dart';
import '../../../providers/rewards/promo_provider.dart';
import '../../../utils/friendly_error.dart';
import '../../../utils/app_feedback_widgets.dart';
import 'package:food_driver/config/app_constants.dart';
import '../../../config/supabase_config.dart';
import '../marketing/admin_broadcast_sheet.dart';

class AdminPromosScreen extends ConsumerWidget {
  const AdminPromosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promosAsync = ref.watch(allPromosProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Promo Codes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Send cart nudge now',
            icon: const Icon(Icons.shopping_cart_checkout_rounded),
            onPressed: () => _sendCartNudgeNow(context),
          ),
          IconButton(
            tooltip: 'Broadcast to customers',
            icon: const Icon(Icons.campaign_rounded),
            onPressed: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => const AdminBroadcastSheet(),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(allPromosProvider),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppTheme.primaryColor,
        onPressed: () => _showCreateSheet(context, ref),
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
      body: promosAsync.when(
        loading: () => const AppLoadingIndicator(),
        error: (e, _) => AppErrorState(message: friendlyError(e)),
        data: (promos) => promos.isEmpty
            ? const AppEmptyState(
                icon: Icons.discount_rounded,
                title: 'No promo codes yet',
                subtitle: 'Tap + to create one',
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                itemCount: promos.length,
                itemBuilder: (_, i) => _PromoCard(
                  promo: promos[i],
                  onRefresh: () => ref.invalidate(allPromosProvider),
                ),
              ),
      ),
    );
  }

  void _showCreateSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _CreatePromoSheet(onSaved: () => ref.invalidate(allPromosProvider)),
    );
  }

  /// One-click "Your cart's ready for you 🛒" push. Previews the exact message
  /// and audience (via the function's dry-run), asks to confirm, then fires the
  /// live send immediately. The promo code is chosen live by the function — the
  /// newest active, public code — so this always goes out with a current offer.
  Future<void> _sendCartNudgeNow(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);

    // 1) Preview (no send).
    Map<String, dynamic> preview;
    try {
      final resp = await SupabaseConfig.client.functions.invoke(
        'daily-cart-nudge',
        body: {'dry_run': true},
      );
      preview = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      if (preview['error'] != null) throw Exception(preview['error']);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not prepare the nudge: ${friendlyError(e)}')),
      );
      return;
    }

    if (preview['skipped'] != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(
          preview['skipped'] == 'no_active_public_promo'
              ? 'No active public promo code to send. Create or activate one first.'
              : 'Cart nudge is currently disabled (daily_cart_nudge_enabled=false).',
        )),
      );
      return;
    }

    if (!context.mounted) return;
    final title = (preview['title'] ?? "Your cart's ready for you 🛒").toString();
    final message = (preview['message'] ?? '').toString();
    final promo = (preview['promo_code'] ?? '—').toString();
    final recipients = preview['recipients'] ?? 0;

    // 2) Confirm.
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send cart nudge now?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(message, style: const TextStyle(fontSize: 13, height: 1.4)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Code $promo  ·  to $recipients customer(s) now',
                  style: TextStyle(fontSize: 12, color: Colors.grey[800])),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send now'),
          ),
        ],
      ),
    );
    if (go != true) return;

    // 3) Live send.
    messenger.showSnackBar(const SnackBar(content: Text('Sending cart nudge…')));
    try {
      final resp = await SupabaseConfig.client.functions.invoke(
        'daily-cart-nudge',
        body: const {},
      );
      final data = resp.data is Map
          ? Map<String, dynamic>.from(resp.data as Map)
          : <String, dynamic>{};
      if (data['error'] != null) throw Exception(data['error']);
      messenger.showSnackBar(SnackBar(
        content: Text('Cart nudge sent — ${data['push_sent'] ?? 0} push(es) · code ${data['promo_code'] ?? promo}'),
      ));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Send failed: ${friendlyError(e)}')),
      );
    }
  }
}

// ─── Promo Card ────────────────────────────────────────────────────────────────

class _PromoCard extends ConsumerWidget {
  final PromoCode promo;
  final VoidCallback onRefresh;
  const _PromoCard({required this.promo, required this.onRefresh});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.read(promoServiceProvider);
    final isExpired =
        promo.expiresAt != null && DateTime.now().isAfter(promo.expiresAt!);
    final isFull = promo.maxUses != null && promo.usedCount >= promo.maxUses!;
    final active = promo.isActive && !isExpired && !isFull;

    Color statusColor = active
        ? const Color(0xFF10B981)
        : isExpired || isFull
        ? Colors.red
        : const Color(0xFF9CA3AF);
    String statusLabel = active
        ? 'Active'
        : isExpired
        ? 'Expired'
        : isFull
        ? 'Used Up'
        : 'Inactive';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Code chip
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2937),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  promo.code,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: Color(0xFF9CA3AF),
                ),
                onSelected: (v) async {
                  if (v == 'edit') {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => _CreatePromoSheet(
                        existing: promo,
                        onSaved: onRefresh,
                      ),
                    );
                  } else if (v == 'toggle') {
                    await service.toggleActive(promo.id, !promo.isActive);
                    onRefresh();
                  } else if (v == 'delete') {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('Delete Promo?'),
                        content: Text('Delete promo code "${promo.code}"?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(context, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await service.deletePromo(promo.id);
                      onRefresh();
                    }
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit'),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(promo.isActive ? 'Deactivate' : 'Activate'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Details
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _InfoPill(
                label: promo.discountType == 'percentage'
                    ? '${promo.discountValue.toStringAsFixed(0)}% off'
                    : '${AppConstants.currencySymbol}${promo.discountValue.toStringAsFixed(0)} off',
                icon: Icons.discount_rounded,
                color: const Color(0xFF6366F1),
              ),
              _InfoPill(
                label: switch (promo.appliesTo) {
                  'delivery_fee' => 'Delivery fee',
                  'total' => 'Order total',
                  _ => 'Subtotal',
                },
                icon: Icons.sell_rounded,
                color: const Color(0xFF0EA5E9),
              ),
              if (promo.minOrderAmount != null)
                _InfoPill(
                  label: 'Min ${AppConstants.currencySymbol}${promo.minOrderAmount!.toStringAsFixed(0)}',
                  icon: Icons.shopping_cart_rounded,
                  color: const Color(0xFFF59E0B),
                ),
              if (promo.maxUses != null)
                _InfoPill(
                  label: '${promo.usedCount}/${promo.maxUses} used',
                  icon: Icons.people_rounded,
                  color: const Color(0xFF10B981),
                ),
              if (promo.perUserLimit != null)
                _InfoPill(
                  label: promo.perUserLimit == 1
                      ? '1 per customer'
                      : '${promo.perUserLimit} per customer',
                  icon: Icons.repeat_rounded,
                  color: const Color(0xFF8B5CF6),
                ),
              if (promo.expiresAt != null)
                _InfoPill(
                  label: 'Exp ${DateFormat('MMM d').format(toJamaicaOf(promo.expiresAt!))}',
                  icon: Icons.schedule_rounded,
                  color: isExpired ? Colors.red : const Color(0xFF9CA3AF),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  const _InfoPill({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ─── Create Promo Sheet ────────────────────────────────────────────────────────

class _CreatePromoSheet extends ConsumerStatefulWidget {
  final VoidCallback onSaved;

  /// When set, the sheet edits this existing promo instead of creating one.
  final PromoCode? existing;
  const _CreatePromoSheet({required this.onSaved, this.existing});

  @override
  ConsumerState<_CreatePromoSheet> createState() => _CreatePromoSheetState();
}

class _CreatePromoSheetState extends ConsumerState<_CreatePromoSheet> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  final _minCtrl = TextEditingController();
  final _maxUsesCtrl = TextEditingController();
  final _perUserCtrl = TextEditingController();
  final _customerEmailCtrl = TextEditingController();
  String _type = 'percentage';
  String _appliesTo = 'subtotal'; // subtotal | delivery_fee | total
  DateTime? _expiresAt;
  bool _loading = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _codeCtrl.text = e.code;
      _valueCtrl.text = e.discountValue
          .toStringAsFixed(e.discountValue.truncateToDouble() == e.discountValue ? 0 : 2);
      if (e.minOrderAmount != null) {
        _minCtrl.text = e.minOrderAmount!.toStringAsFixed(0);
      }
      if (e.maxUses != null) _maxUsesCtrl.text = e.maxUses.toString();
      if (e.perUserLimit != null) _perUserCtrl.text = e.perUserLimit.toString();
      _type = e.discountType;
      _appliesTo = e.appliesTo;
      _expiresAt = e.expiresAt;
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _valueCtrl.dispose();
    _minCtrl.dispose();
    _maxUsesCtrl.dispose();
    _perUserCtrl.dispose();
    _customerEmailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).dividerColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _isEdit ? 'Edit Promo Code' : 'Create Promo Code',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Code (e.g. SAVE20)',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                // Optional: lock this code to one customer (by email). Leave
                // blank for a code anyone can use. Only when creating — the
                // assigned customer isn't changed on edit.
                if (!_isEdit) ...[
                  TextFormField(
                    controller: _customerEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Assign to customer email (optional)',
                      helperText: 'Leave blank for everyone',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // Type + Value row
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _type,
                        items: [
                          const DropdownMenuItem(
                            value: 'percentage',
                            child: Text('Percentage'),
                          ),
                          DropdownMenuItem(
                            value: 'fixed',
                            child: Text('Fixed ${AppConstants.currencySymbol}'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _type = v!),
                        decoration: const InputDecoration(
                          labelText: 'Type',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _valueCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: _type == 'percentage'
                              ? '% Value'
                              : '${AppConstants.currencySymbol} Value',
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            (v == null || double.tryParse(v) == null)
                            ? 'Invalid'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // What the discount applies to.
                DropdownButtonFormField<String>(
                  initialValue: _appliesTo,
                  items: const [
                    DropdownMenuItem(
                      value: 'subtotal',
                      child: Text('Food subtotal'),
                    ),
                    DropdownMenuItem(
                      value: 'delivery_fee',
                      child: Text('Delivery fee'),
                    ),
                    DropdownMenuItem(
                      value: 'total',
                      child: Text('Order total (subtotal + delivery + tax)'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _appliesTo = v ?? 'subtotal'),
                  decoration: const InputDecoration(
                    labelText: 'Discount applies to',
                    helperText: 'What the code takes off',
                    prefixIcon: Icon(Icons.sell_rounded),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Min Order ${AppConstants.currencySymbol} (optional)',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _maxUsesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max Uses (optional)',
                          helperText: 'Total, all customers',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Per-customer usage cap: how many times EACH customer may
                // redeem this code. Blank = unlimited per customer.
                TextFormField(
                  controller: _perUserCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Uses per customer (optional)',
                    helperText: 'How many times each customer can use it. '
                        'Blank = unlimited. Enter 1 for one-per-customer.',
                    prefixIcon: Icon(Icons.repeat_rounded),
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = int.tryParse(v.trim());
                    if (n == null || n <= 0) return 'Enter a positive number';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                // Expires at
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setState(() => _expiresAt = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFD1D5DB)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 18,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _expiresAt == null
                              ? 'No expiry date'
                              : 'Expires: ${DateFormat('MMM d, y').format(toJamaicaOf(_expiresAt!))}',
                          style: TextStyle(
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        if (_expiresAt != null)
                          GestureDetector(
                            onTap: () => setState(() => _expiresAt = null),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _loading
                        ? const CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          )
                        : Text(
                            _isEdit ? 'Save Changes' : 'Create Promo',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final service = ref.read(promoServiceProvider);
      final minOrder =
          _minCtrl.text.isNotEmpty ? double.tryParse(_minCtrl.text) : null;
      final maxUses =
          _maxUsesCtrl.text.isNotEmpty ? int.tryParse(_maxUsesCtrl.text) : null;
      final perUser = _perUserCtrl.text.trim().isEmpty
          ? null
          : int.tryParse(_perUserCtrl.text.trim());
      if (_isEdit) {
        await service.updatePromo(
          promoId: widget.existing!.id,
          code: _codeCtrl.text.trim(),
          discountType: _type,
          discountValue: double.parse(_valueCtrl.text),
          minOrderAmount: minOrder,
          maxUses: maxUses,
          expiresAt: _expiresAt,
          perUserLimit: perUser,
          appliesTo: _appliesTo,
        );
      } else {
        await service.createPromo(
          code: _codeCtrl.text.trim(),
          discountType: _type,
          discountValue: double.parse(_valueCtrl.text),
          minOrderAmount: minOrder,
          maxUses: maxUses,
          expiresAt: _expiresAt,
          targetUserEmail: _customerEmailCtrl.text.trim().isEmpty
              ? null
              : _customerEmailCtrl.text.trim(),
          perUserLimit: perUser,
          appliesTo: _appliesTo,
        );
      }
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}
