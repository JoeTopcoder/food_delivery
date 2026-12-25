import 'package:material_ui/material_ui.dart';

/// Shared visual language for the customer-facing pharmacy screens, matching the
/// HotBite Pharmacy ("York") design: warm cream canvas, forest-green trust
/// surfaces, a vivid orange storefront header and a rust primary action.
class Pharm {
  Pharm._();

  static const cream = Color(0xFFFBEFE3); // page background
  static const card = Color(0xFFFFFFFF); // white cards
  static const green = Color(0xFF0F4C39); // trust / prescription surfaces
  static const greenDeep = Color(0xFF0C3F30);
  static const orange = Color(0xFFF15A22); // storefront header
  static const rust = Color(0xFFC8481C); // primary CTA
  static const ink = Color(0xFF2A1710); // primary text
  static const muted = Color(0xFF6E5C50); // secondary text
  static const successChip = Color(0xFFCFE8D9);
  static const track = Color(0xFFD5E4DB); // progress track
  static const field = Color(0xFFE7D8C9); // input borders / dashed

  static const h1 = TextStyle(
      fontSize: 30, fontWeight: FontWeight.w900, color: ink, letterSpacing: -0.6, height: 1.05);
  static const h2 = TextStyle(
      fontSize: 22, fontWeight: FontWeight.w900, color: ink, letterSpacing: -0.4);
  static const title = TextStyle(
      fontSize: 18, fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.2);
  static const body = TextStyle(fontSize: 14.5, color: ink, height: 1.35);
  static const sub = TextStyle(fontSize: 13.5, color: muted, height: 1.35);
}

/// Full-bleed cream scaffold used by every customer pharmacy screen.
class PharmScaffold extends StatelessWidget {
  const PharmScaffold({super.key, required this.body, this.bottomBar});
  final Widget body;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pharm.cream,
      body: body,
      bottomNavigationBar: bottomBar,
    );
  }
}

/// A circular back button on a cream circle, as in the mockups.
class PharmBackButton extends StatelessWidget {
  const PharmBackButton({super.key, this.onTap, this.color = Pharm.ink});
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap ?? () => Navigator.of(context).maybePop(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: color),
        ),
      ),
    );
  }
}

/// Rounded white card container with soft inset, used throughout.
class PharmCard extends StatelessWidget {
  const PharmCard({super.key, required this.child, this.padding, this.color});
  final Widget child;
  final EdgeInsets? padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color ?? Pharm.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}

/// Full-width rust primary button (disabled state fades to a muted rust).
class PharmPrimaryButton extends StatelessWidget {
  const PharmPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.color = Pharm.rust,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: Material(
        color: enabled ? color : color.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onPressed : null,
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : Text(label,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: enabled ? Colors.white : Colors.white.withValues(alpha: 0.9))),
          ),
        ),
      ),
    );
  }
}

/// Outlined (secondary) pill button on the cream canvas.
class PharmOutlineButton extends StatelessWidget {
  const PharmOutlineButton({super.key, required this.label, required this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Material(
        color: Pharm.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Pharm.field),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[Icon(icon, size: 19, color: Pharm.ink), const SizedBox(width: 8)],
                Text(label,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Pharm.ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small green "Checked by a pharmacist" style chip.
class PharmChip extends StatelessWidget {
  const PharmChip({super.key, required this.label, this.icon = Icons.check_circle_rounded});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Pharm.successChip,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Icon(icon, color: Pharm.green, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pharm.green)),
        ),
      ]),
    );
  }
}
