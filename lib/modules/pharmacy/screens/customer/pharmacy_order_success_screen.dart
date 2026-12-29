import 'package:material_ui/material_ui.dart';
import 'package:confetti/confetti.dart';
import '../../../../utils/app_theme.dart';
import 'pharmacy_orders_screen.dart' show pharmacyMoney, PharmacyOrdersScreen;

/// Shared "order placed" confirmation for the customer — used after both OTC and
/// prescription pharmacy orders. Confetti, the order reference, what paid, and
/// clear next steps. Mirrors the food OrderSuccess screen.
class PharmacyOrderSuccessScreen extends StatefulWidget {
  const PharmacyOrderSuccessScreen({
    super.key,
    required this.referenceNo,
    required this.totalCents,
    this.message,
    this.secondaryLabel = 'Done',
  });

  final String referenceNo;
  final int totalCents;
  final String? message;

  /// Secondary button label (e.g. "Keep shopping" for OTC).
  final String secondaryLabel;

  @override
  State<PharmacyOrderSuccessScreen> createState() =>
      _PharmacyOrderSuccessScreenState();
}

class _PharmacyOrderSuccessScreenState
    extends State<PharmacyOrderSuccessScreen> {
  late final ConfettiController _confettiCtrl;

  @override
  void initState() {
    super.initState();
    _confettiCtrl = ConfettiController(duration: const Duration(seconds: 3));
    _confettiCtrl.play();
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  void _viewOrder() => Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
            builder: (_) => const PharmacyOrdersScreen(initialTab: 1)),
        (r) => r.isFirst,
      );

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _viewOrder();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check_circle_rounded,
                          size: 64, color: Color(0xFF10B981)),
                    ),
                    const SizedBox(height: 24),
                    Text('Order placed',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: onSurface)),
                    const SizedBox(height: 8),
                    Text('Order #${widget.referenceNo}',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: muted,
                            letterSpacing: 0.5)),
                    const SizedBox(height: 12),
                    Text(
                      widget.message ??
                          'You paid ${pharmacyMoney(widget.totalCents)}. The '
                              'pharmacy will pack and seal your order, then a '
                              'driver brings it with a handover code.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: muted, height: 1.5),
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _viewOrder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        child: const Text('View order',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.of(context).popUntil((r) => r.isFirst),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: muted,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          side: const BorderSide(color: Color(0xFFE5E7EB)),
                        ),
                        child: Text(widget.secondaryLabel,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confettiCtrl,
                blastDirectionality: BlastDirectionality.explosive,
                numberOfParticles: 30,
                maxBlastForce: 30,
                minBlastForce: 10,
                emissionFrequency: 0.06,
                gravity: 0.2,
                shouldLoop: false,
                colors: const [
                  Color(0xFF0E9F6E),
                  Color(0xFF10B981),
                  Color(0xFF6366F1),
                  Color(0xFFF59E0B),
                  Color(0xFFEC4899),
                  Color(0xFF3B82F6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
