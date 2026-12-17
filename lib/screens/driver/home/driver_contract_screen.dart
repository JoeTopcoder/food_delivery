import 'dart:convert';
import 'package:material_ui/material_ui.dart';

import '../../../models/driver/driver_model.dart';
import '../../../services/driver/driver_contract_service.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import '../../../utils/app_theme.dart';
import '../../../widgets/driver/signature_pad.dart';

/// Shows the driver agreement, personalised for [driver]. In [readOnly] mode
/// (admin) it displays the contract and any existing signature. Otherwise the
/// driver can draw and submit their signature.
class DriverContractScreen extends StatefulWidget {
  final Driver driver;
  final bool readOnly;

  const DriverContractScreen({
    super.key,
    required this.driver,
    this.readOnly = false,
  });

  @override
  State<DriverContractScreen> createState() => _DriverContractScreenState();
}

class _DriverContractScreenState extends State<DriverContractScreen> {
  final _service = DriverContractService();
  final _sigController = SignaturePadController();
  late final TextEditingController _nameController =
      TextEditingController(text: widget.driver.fullName ?? '');

  bool _loading = true;
  String? _error;
  String _contractText = '';
  Map<String, dynamic>? _signature;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sigController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final template = await _service.fetchTemplate();
      final sig = await _service.fetchSignature(widget.driver.id);
      if (!mounted) return;
      setState(() {
        _contractText = _service.personalise(template, widget.driver);
        _signature = sig;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      AppSnackbar.error(context, 'Please type your full name');
      return;
    }
    if (_sigController.isEmpty) {
      AppSnackbar.error(context, 'Please draw your signature');
      return;
    }
    setState(() => _submitting = true);
    try {
      final png = await _sigController.toPngBytes();
      if (png == null) throw Exception('Could not capture signature');
      await _service.submitSignature(
        driverId: widget.driver.id,
        signedName: name,
        pngBytes: png,
        contractText: _contractText,
      );
      final sig = await _service.fetchSignature(widget.driver.id);
      if (!mounted) return;
      setState(() {
        _signature = sig;
        _submitting = false;
      });
      AppSnackbar.success(context, 'Contract signed — thank you');
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      AppSnackbar.error(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.readOnly ? 'Driver Contract' : 'My Contract'),
      ),
      body: _loading
          ? const AppLoadingIndicator(message: 'Loading contract…')
          : _error != null
              ? AppErrorState(message: _error!, onRetry: _load)
              : _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final signed = _signature != null;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        // Status banner at the top so signed/unsigned is visible at a glance
        _buildStatusBanner(context, signed),
        const SizedBox(height: 16),

        // Contract text
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: SelectableText(
            _contractText,
            style: const TextStyle(fontSize: 13.5, height: 1.5),
          ),
        ),
        const SizedBox(height: 20),

        if (signed) _buildSignedBlock(context) else _buildSignArea(context),
      ],
    );
  }

  Widget _buildStatusBanner(BuildContext context, bool signed) {
    final color =
        signed ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    String subtitle;
    if (signed) {
      final whenStr = _signature!['signed_at'] as String?;
      final when =
          whenStr == null ? null : DateTime.tryParse(whenStr)?.toLocal();
      final dateStr = when == null
          ? ''
          : ' on ${when.day}/${when.month}/${when.year}';
      subtitle = 'Signed by ${_signature!['signed_name'] ?? ''}$dateStr';
    } else {
      subtitle = widget.readOnly
          ? 'This driver has not signed the contract yet'
          : 'You have not signed this contract yet';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
              signed
                  ? Icons.check_circle_rounded
                  : Icons.pending_actions_rounded,
              color: color,
              size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(signed ? 'Signed' : 'Not signed',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: color)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                        fontSize: 12.5,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignedBlock(BuildContext context) {
    final sig = _signature!;
    final name = (sig['signed_name'] as String?) ?? '';
    final whenStr = sig['signed_at'] as String?;
    final when = whenStr == null ? null : DateTime.tryParse(whenStr)?.toLocal();
    final dateStr = when == null
        ? ''
        : '${when.day}/${when.month}/${when.year} '
            '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    final b64 = sig['signature_png'] as String?;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF10B981).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_rounded,
                  color: Color(0xFF059669), size: 20),
              const SizedBox(width: 8),
              const Text('Signed',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Color(0xFF059669))),
            ],
          ),
          const SizedBox(height: 12),
          if (b64 != null && b64.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.memory(
                base64Decode(b64),
                height: 140,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox(
                    height: 60, child: Center(child: Text('Signature'))),
              ),
            ),
          const SizedBox(height: 10),
          Text('Signed by: $name',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          if (dateStr.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('On: $dateStr',
                  style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }

  Widget _buildSignArea(BuildContext context) {
    if (widget.readOnly) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
        ),
        child: const Row(
          children: [
            Icon(Icons.hourglass_empty_rounded, color: Color(0xFFB45309)),
            SizedBox(width: 10),
            Expanded(
              child: Text('This driver has not signed the contract yet.',
                  style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Your signature',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: _nameController,
          decoration: InputDecoration(
            labelText: 'Full legal name',
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SignaturePad(controller: _sigController),
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _submitting ? null : () => _sigController.clear(),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Clear'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.draw_rounded),
            label: Text(_submitting ? 'Submitting…' : 'Agree & Sign'),
          ),
        ),
      ],
    );
  }
}
