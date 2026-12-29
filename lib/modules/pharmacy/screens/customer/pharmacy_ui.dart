import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../../../config/app_constants.dart';

/// Formats pharmacy money (cents) using the app currency symbol, e.g. "J$410".
String pharmMoney(int cents) =>
    '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(0)}';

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

  // NOTE: headings carry an explicit line `height` so the glyph box always
  // reserves room for ascenders/descenders. Without it (or with a value < ~1.2)
  // the heavy w900 glyphs paint outside their layout box and overlap the next
  // widget — e.g. "Your prescriptions" sitting under the Insurance card.
  // A small palette of awning colours assigned deterministically per pharmacy,
  // matching the mockups (forest green, royal blue, maroon, olive, …).
  static const awnings = <Color>[
    Color(0xFF0F4C39), // green
    Color(0xFF2544B0), // blue
    Color(0xFF8E2C56), // maroon
    Color(0xFF7A6A1C), // olive
    Color(0xFFB5531C), // rust-orange
    Color(0xFF2B6E6A), // teal
  ];

  /// Stable awning colour for a pharmacy id (so York is always green, etc.).
  static Color awningFor(String id) {
    if (id.isEmpty) return awnings.first;
    var h = 0;
    for (final c in id.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return awnings[h % awnings.length];
  }

  /// First-letter(s) for the awning avatar: initials of up to two words.
  static String initials(String name) {
    final words =
        name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first[0].toUpperCase();
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  /// ETA range label from a pharmacy's response target (e.g. 25 → "25 to 35 min").
  static String etaRange(int targetMins) {
    final m = targetMins <= 0 ? 25 : targetMins;
    return '$m to ${m + 10} min';
  }

  static const h1 = TextStyle(
      fontSize: 30, fontWeight: FontWeight.w900, color: ink, letterSpacing: -0.6, height: 1.2);
  static const h2 = TextStyle(
      fontSize: 22, fontWeight: FontWeight.w900, color: ink, letterSpacing: -0.4, height: 1.25);
  static const title = TextStyle(
      fontSize: 18, fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.2, height: 1.25);
  static const body = TextStyle(fontSize: 14.5, color: ink, height: 1.35);
  static const sub = TextStyle(fontSize: 13.5, color: muted, height: 1.35);
}

/// Full-bleed cream scaffold used by every customer pharmacy screen.
class PharmScaffold extends StatelessWidget {
  const PharmScaffold(
      {super.key, required this.body, this.bottomBar, this.fab});
  final Widget body;
  final Widget? bottomBar;
  final Widget? fab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pharm.cream,
      body: body,
      bottomNavigationBar: bottomBar,
      floatingActionButton: fab,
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

/// Paints a striped awning with a scalloped bottom edge, as on the pharmacy
/// storefront avatars. Alternating stripes: the base colour and a lighter tint.
class _AwningPainter extends CustomPainter {
  _AwningPainter(this.color, {this.stripes = 5});
  final Color color;
  final int stripes;

  @override
  void paint(Canvas canvas, Size size) {
    final sw = size.width / stripes;
    final r = sw / 2;
    final light = Color.lerp(color, Colors.white, 0.42)!;
    for (var i = 0; i < stripes; i++) {
      final x = i * sw;
      final paint = Paint()..color = i.isEven ? color : light;
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x + sw, 0)
        ..lineTo(x + sw, size.height - r)
        // Scallop: a half-circle bulging downward.
        ..arcToPoint(Offset(x, size.height - r),
            radius: Radius.circular(r), clockwise: false)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_AwningPainter old) =>
      old.color != color || old.stripes != stripes;
}

/// Square pharmacy avatar: a scalloped striped awning over a cream panel with
/// the pharmacy's initials, matching the storefront mockups.
class PharmAwning extends StatelessWidget {
  const PharmAwning({
    super.key,
    required this.name,
    required this.color,
    this.size = 72,
  });
  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bandH = size * 0.5;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.18),
      child: Container(
        width: size,
        height: size,
        color: Pharm.cream,
        child: Stack(
          children: [
            SizedBox(
              width: size,
              height: bandH,
              child: CustomPaint(painter: _AwningPainter(color)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: size - bandH,
              child: Center(
                child: Text(
                  Pharm.initials(name),
                  style: TextStyle(
                    fontSize: size * 0.3,
                    fontWeight: FontWeight.w900,
                    color: Pharm.ink,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wide awning band used across the top of the home "choose a pharmacy" rail
/// cards. No initials — the name sits below it in the card body.
class PharmAwningBand extends StatelessWidget {
  const PharmAwningBand({super.key, required this.color, this.height = 54});
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _AwningPainter(color, stripes: 5)),
    );
  }
}

/// A selectable pharmacy row (All-pharmacies list, Send-a-prescription picker).
/// Shows the awning avatar, name, address + distance, and an ETA / closed line;
/// the selected row gets a dark outline and a filled check.
class PharmacyTile extends StatelessWidget {
  const PharmacyTile({
    super.key,
    required this.name,
    required this.subtitle,
    required this.statusLine,
    required this.color,
    required this.selected,
    required this.onTap,
    this.closed = false,
  });
  final String name;
  final String subtitle;
  final String statusLine;
  final Color color;
  final bool selected;
  final bool closed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pharm.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? Pharm.ink : Colors.transparent,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              PharmAwning(name: name, color: color, size: 72),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Pharm.title),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Pharm.sub),
                    const SizedBox(height: 3),
                    Text(
                      statusLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: closed ? const Color(0xFF9B2C2C) : Pharm.green,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (selected)
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                      color: Pharm.ink, shape: BoxShape.circle),
                  child: const Icon(Icons.check_rounded,
                      color: Colors.white, size: 18),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill filter/segment chip (All · Open now, category chips) with a selected
/// dark-fill state.
class PharmPill extends StatelessWidget {
  const PharmPill(
      {super.key,
      required this.label,
      required this.selected,
      required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Pharm.ink : Pharm.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? Pharm.ink : Pharm.field),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : Pharm.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Rust rounded-square "+" button used on OTC product cards.
class PharmAddSquare extends StatelessWidget {
  const PharmAddSquare({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pharm.rust,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(Icons.add_rounded, color: Colors.white, size: 24),
        ),
      ),
    );
  }
}

/// White OTC product card (storefront grid + home preview): image/glyph tile,
/// name, pack-size line, price and an add / quantity stepper in rust.
class PharmOtcProductCard extends StatelessWidget {
  const PharmOtcProductCard({
    super.key,
    required this.product,
    required this.qty,
    required this.onAdd,
    required this.onRemove,
  });
  final Map<String, dynamic> product;
  final int qty;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final price = (product['price_cents'] as num?)?.toInt() ?? 0;
    final img = product['image_url']?.toString();
    final desc = (product['description'] ?? '').toString().trim();
    return Container(
      decoration: BoxDecoration(
        color: Pharm.card,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                color: const Color(0xFFF7E7D6),
                child: img != null && img.isNotEmpty
                    ? Image.network(img,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _glyph())
                    : _glyph(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text((product['name'] ?? '').toString(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 15, color: Pharm.ink)),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(desc,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Pharm.sub),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(pharmMoney(price),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16.5,
                        color: Pharm.ink)),
              ),
              if (qty == 0)
                PharmAddSquare(onTap: onAdd)
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: onRemove,
                      child: const Icon(Icons.remove_circle_rounded,
                          color: Pharm.rust, size: 28),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text('$qty',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                    InkWell(
                      onTap: onAdd,
                      child: const Icon(Icons.add_circle_rounded,
                          color: Pharm.rust, size: 28),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _glyph() => const Center(
        child: Icon(Icons.medication_rounded, size: 34, color: Pharm.orange),
      );
}

/// Great-circle distance in km between two lat/lng points (haversine), for the
/// pharmacy distance labels. Returns null if either point is missing.
double? pharmDistanceKm(
    double? lat1, double? lng1, double? lat2, double? lng2) {
  if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) return null;
  const earth = 6371.0;
  double rad(double d) => d * math.pi / 180.0;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return earth * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
