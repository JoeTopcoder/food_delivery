import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import 'pharmacy_upload_screen.dart';
import 'pharmacy_orders_screen.dart';
import 'pharmacy_refill_screen.dart';
import 'pharmacy_otc_screen.dart';

/// HotBite Health & Pharmacy — customer landing.
///
/// Entry hub for prescription ordering, OTC products and pharmacist support.
/// Reached from the home service launcher (gated by `serviceEnabledProvider
/// ('pharmacy')`). Every live pharmacy feature is additionally gated on the
/// backend `pharmacy_*` flags (all OFF until compliance), so actions whose flow
/// is not yet enabled surface a clear "coming soon" message rather than a
/// half-built screen. No medical data is shown here.
class PharmacyLandingScreen extends ConsumerWidget {
  const PharmacyLandingScreen({super.key, this.embedded = false});

  final bool embedded;

  static const _green = Color(0xFF0E9F6E);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = <_PharmacyAction>[
      _PharmacyAction('Upload Prescription', Icons.upload_file_rounded,
          'Send a prescription for a pharmacist to review', _green),
      _PharmacyAction('Find a Pharmacy', Icons.local_pharmacy_rounded,
          'Licensed pharmacies near you', const Color(0xFF3B82F6)),
      _PharmacyAction('Request a Refill', Icons.refresh_rounded,
          'Reorder from your prescription history', const Color(0xFF8B5CF6)),
      _PharmacyAction('Order for Family', Icons.people_alt_rounded,
          'Order for a dependent you\'re authorized for', const Color(0xFFEC4899)),
      _PharmacyAction('Health & Wellness', Icons.favorite_rounded,
          'Vitamins, supplements & wellness', const Color(0xFF14B8A6)),
      _PharmacyAction('Over-the-Counter', Icons.healing_rounded,
          'Products you can buy directly', const Color(0xFFF59E0B)),
      _PharmacyAction('Speak to a Pharmacist', Icons.chat_bubble_rounded,
          'Secure questions to a registered pharmacist', const Color(0xFF06B6D4)),
      _PharmacyAction('My Pharmacy Orders', Icons.receipt_long_rounded,
          'Track your current & past orders', const Color(0xFF6366F1)),
      _PharmacyAction('Prescription History', Icons.history_rounded,
          'Your past prescriptions', const Color(0xFF64748B)),
    ];

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const _HeroCard(),
        const SizedBox(height: 18),
        const Text('How can we help?',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.06,
          children: [
            for (final a in actions)
              _ActionCard(action: a, onTap: () => _onAction(context, a.label)),
          ],
        ),
        const SizedBox(height: 18),
        const _SafetyNote(),
      ],
    );

    if (embedded) return SafeArea(bottom: false, child: body);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Health & Pharmacy'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: body,
    );
  }

  void _onAction(BuildContext context, String label) {
    if (label == 'Upload Prescription') {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const PharmacyUploadScreen()));
      return;
    }
    if (label == 'My Pharmacy Orders') {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const PharmacyOrdersScreen(initialTab: 1)));
      return;
    }
    if (label == 'Prescription History') {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const PharmacyOrdersScreen()));
      return;
    }
    if (label == 'Request a Refill') {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const PharmacyRefillScreen()));
      return;
    }
    if (label == 'Over-the-Counter') {
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => const PharmacyOtcScreen()));
      return;
    }
    if (label == 'Health & Wellness') {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  const PharmacyOtcScreen(title: 'Health & Wellness')));
      return;
    }
    // Remaining flows land in later phases; until each is enabled, be honest.
    AppSnackbar.info(context,
        '$label is coming soon — HotBite Pharmacy is being set up with licensed partners.');
  }
}

class _PharmacyAction {
  final String label;
  final IconData icon;
  final String subtitle;
  final Color color;
  const _PharmacyAction(this.label, this.icon, this.subtitle, this.color);
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.action, required this.onTap});
  final _PharmacyAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: action.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(action.icon, color: action.color, size: 24),
              ),
              const Spacer(),
              Text(action.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
              const SizedBox(height: 3),
              Text(action.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0E9F6E), Color(0xFF0B7A54)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Row(children: [
            Icon(Icons.medical_services_rounded, color: Colors.white, size: 26),
            SizedBox(width: 8),
            Text('HotBite Pharmacy',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          ]),
          SizedBox(height: 8),
          Text(
            'Upload a prescription, get a pharmacist-reviewed quote, pay securely, '
            'and have your medication delivered — all in one app.',
            style: TextStyle(color: Colors.white, fontSize: 13, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _SafetyNote extends StatelessWidget {
  const _SafetyNote();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_rounded, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Uploading a prescription is a review request, not a guarantee that '
              'medication can be dispensed. A registered pharmacist reviews every '
              'request. Your health information is kept private and secure.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
