import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/app_constants.dart';
import '../../models/catalog/restaurant_model.dart';
import '../../providers/auth_user/user_provider.dart';
import '../../utils/app_feedback_widgets.dart';
import '../../utils/friendly_error.dart';

class WebLandingPage extends ConsumerWidget {
  final VoidCallback onBrowseFood;
  final VoidCallback onSignIn;
  final VoidCallback onSignUp;
  final void Function(Restaurant) onRestaurantTapped;

  const WebLandingPage({
    super.key,
    required this.onBrowseFood,
    required this.onSignIn,
    required this.onSignUp,
    required this.onRestaurantTapped,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topAsync = ref.watch(topRatedRestaurantsProvider);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroSection(onBrowseFood: onBrowseFood, onSignUp: onSignUp),
          _PortalCardsSection(onOrderFood: onBrowseFood, onSignIn: onSignIn),
          _FeaturedSection(topAsync: topAsync, onRestaurantTapped: onRestaurantTapped),
          const _HowItWorksSection(),
          const _StatsBanner(),
          const _FooterSection(),
        ],
      ),
    );
  }
}

// ── HERO ──────────────────────────────────────────────────────────────────────

class _HeroSection extends StatelessWidget {
  final VoidCallback onBrowseFood;
  final VoidCallback onSignUp;
  const _HeroSection({required this.onBrowseFood, required this.onSignUp});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 700;
      final hPad = isMobile ? 20.0 : 80.0;
      final vPad = isMobile ? 40.0 : 64.0;
      return Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: isMobile ? 380 : 500),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0D1B2A), Color(0xFF0F2D47)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            if (!isMobile) ...[
              Positioned(right: -60, top: -60, child: _Bubble(260, Colors.white, 0.025)),
              Positioned(right: 180, bottom: -80, child: _Bubble(180, const Color(0xFFFF6B35), 0.07)),
              Positioned(left: -40, bottom: 30, child: _Bubble(130, Colors.white, 0.03)),
            ],
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, vPad),
              child: isMobile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HeroLeft(onBrowseFood: onBrowseFood, onSignUp: onSignUp, isMobile: true),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 55, child: _HeroLeft(onBrowseFood: onBrowseFood, onSignUp: onSignUp, isMobile: false)),
                        const SizedBox(width: 60),
                        const Expanded(flex: 45, child: _HeroVisual()),
                      ],
                    ),
            ),
          ],
        ),
      );
    });
  }
}

class _Bubble extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;
  const _Bubble(this.size, this.color, this.opacity);
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: opacity)),
  );
}

class _HeroLeft extends StatelessWidget {
  final VoidCallback onBrowseFood;
  final VoidCallback onSignUp;
  final bool isMobile;
  const _HeroLeft({required this.onBrowseFood, required this.onSignUp, required this.isMobile});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFFF6B35).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFFF6B35).withValues(alpha: 0.3)),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.bolt, size: 13, color: Color(0xFFFF6B35)),
            SizedBox(width: 5),
            Text('Fast Delivery · Cayman Islands',
                style: TextStyle(color: Color(0xFFFF6B35), fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
        SizedBox(height: isMobile ? 14 : 22),
        Text(
          'Food, Groceries\n& More — Delivered.',
          style: TextStyle(
            color: Colors.white,
            fontSize: isMobile ? 32 : 52,
            fontWeight: FontWeight.w900,
            height: 1.1,
            letterSpacing: isMobile ? -0.5 : -1.5,
          ),
        ),
        SizedBox(height: isMobile ? 12 : 16),
        Text(
          isMobile
              ? 'Hundreds of restaurants, fast doorstep delivery.'
              : 'Browse hundreds of restaurants, track your order live,\nand enjoy fast doorstep delivery.',
          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 15, height: 1.6),
        ),
        SizedBox(height: isMobile ? 24 : 32),
        if (isMobile)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: onBrowseFood,
                icon: const Icon(Icons.restaurant_rounded, size: 18),
                label: const Text('Browse Restaurants', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF6B35),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onSignUp,
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: const Text('Create Account', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          )
        else
          Row(children: [
            ElevatedButton.icon(
              onPressed: onBrowseFood,
              icon: const Icon(Icons.restaurant_rounded, size: 18),
              label: const Text('Browse Restaurants', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF6B35),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: onSignUp,
              icon: const Icon(Icons.person_add_outlined, size: 18),
              label: const Text('Create Account', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ]),
        SizedBox(height: isMobile ? 20 : 28),
        Wrap(spacing: 16, runSpacing: 8, children: const [
          _TrustBadge(Icons.star_rounded, '4.8★ Rating'),
          _TrustBadge(Icons.storefront_rounded, '200+ Restaurants'),
          _TrustBadge(Icons.timer_rounded, '30 min avg'),
        ]),
      ],
    );
  }
}

class _TrustBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  const _TrustBadge(this.icon, this.label);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, size: 13, color: Colors.white30),
    const SizedBox(width: 5),
    Text(label, style: const TextStyle(color: Colors.white38, fontSize: 12)),
  ]);
}

class _HeroVisual extends StatelessWidget {
  const _HeroVisual();

  static const _foods = [
    (emoji: '🍔', color: Color(0xFFFF6B35), dx: -90.0, dy: -50.0),
    (emoji: '🍕', color: Color(0xFF10B981), dx: 90.0, dy: -80.0),
    (emoji: '🍜', color: Color(0xFF6366F1), dx: -110.0, dy: 50.0),
    (emoji: '🍗', color: Color(0xFFF59E0B), dx: 100.0, dy: 60.0),
    (emoji: '🥗', color: Color(0xFF14B8A6), dx: 5.0, dy: 130.0),
    (emoji: '🍰', color: Color(0xFFEC4899), dx: -30.0, dy: -140.0),
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        height: 360,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 150, height: 180,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.fastfood_rounded, color: Color(0xFFFF6B35), size: 48),
                SizedBox(height: 10),
                Text('HotBite', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2)),
                SizedBox(height: 2),
                Text('Order. Track. Enjoy.', style: TextStyle(color: Colors.white30, fontSize: 10)),
              ]),
            ),
            for (final f in _foods)
              Transform.translate(
                offset: Offset(f.dx, f.dy),
                child: Container(
                  width: 58, height: 58,
                  decoration: BoxDecoration(
                    color: f.color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                    border: Border.all(color: f.color.withValues(alpha: 0.4), width: 1.5),
                  ),
                  child: Center(child: Text(f.emoji, style: const TextStyle(fontSize: 26))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── PORTAL CARDS ──────────────────────────────────────────────────────────────

class _PortalCardsSection extends StatelessWidget {
  final VoidCallback onOrderFood;
  final VoidCallback onSignIn;
  const _PortalCardsSection({required this.onOrderFood, required this.onSignIn});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final w = constraints.maxWidth;
      final isMobile = w < 700;
      final isTablet = w < 1050;
      final hPad = isMobile ? 20.0 : 80.0;

      final cards = [
        _PortalCard(
          gradient: const LinearGradient(colors: [Color(0xFFFF6B35), Color(0xFFFF8C5A)]),
          icon: Icons.shopping_bag_rounded,
          badge: 'For Customers',
          title: 'Order Food',
          subtitle: 'Browse restaurants, build your cart, track your delivery in real-time.',
          features: const ['200+ Restaurants', 'Real-time tracking', 'Loyalty rewards'],
          ctaLabel: 'Order Now',
          ctaIcon: Icons.arrow_forward_rounded,
          onTap: onOrderFood,
        ),
        _PortalCard(
          gradient: const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)]),
          icon: Icons.storefront_rounded,
          badge: 'For Restaurants',
          title: 'Restaurant Portal',
          subtitle: 'Manage orders, update your menu, view analytics, and grow your business.',
          features: const ['Order management', 'Menu builder', 'Sales analytics'],
          ctaLabel: 'Log In as Restaurant',
          ctaIcon: Icons.login_rounded,
          onTap: onSignIn,
        ),
        _PortalCard(
          gradient: const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF4F46E5)]),
          icon: Icons.delivery_dining_rounded,
          badge: 'For Drivers',
          title: 'Driver Portal',
          subtitle: 'Accept deliveries, track your earnings, and manage your availability.',
          features: const ['Available orders', 'Earnings dashboard', 'Performance stats'],
          ctaLabel: 'Start Driving',
          ctaIcon: Icons.login_rounded,
          onTap: onSignIn,
        ),
        _PortalCard(
          gradient: const LinearGradient(colors: [Color(0xFF1E293B), Color(0xFF0F172A)]),
          icon: Icons.admin_panel_settings_rounded,
          badge: 'For Admins',
          title: 'Admin Panel',
          subtitle: 'Manage users, restaurants, drivers, orders, and platform settings.',
          features: const ['Full analytics', 'User management', 'Platform controls'],
          ctaLabel: 'Admin Login',
          ctaIcon: Icons.login_rounded,
          onTap: onSignIn,
        ),
      ];

      Widget cardGrid;
      if (isMobile) {
        cardGrid = Column(
          children: cards.map((c) => Padding(padding: const EdgeInsets.only(bottom: 16), child: c)).toList(),
        );
      } else if (isTablet) {
        cardGrid = Column(children: [
          Row(children: [Expanded(child: cards[0]), const SizedBox(width: 20), Expanded(child: cards[1])]),
          const SizedBox(height: 20),
          Row(children: [Expanded(child: cards[2]), const SizedBox(width: 20), Expanded(child: cards[3])]),
        ]);
      } else {
        cardGrid = Row(children: [
          Expanded(child: cards[0]), const SizedBox(width: 20),
          Expanded(child: cards[1]), const SizedBox(width: 20),
          Expanded(child: cards[2]), const SizedBox(width: 20),
          Expanded(child: cards[3]),
        ]);
      }

      return Container(
        color: const Color(0xFFF8FAFC),
        padding: EdgeInsets.fromLTRB(hPad, isMobile ? 48 : 72, hPad, isMobile ? 48 : 72),
        child: Column(children: [
          Text(
            'One Platform. Every Role.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: isMobile ? 24 : 34,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isMobile
                ? 'HotBite has a dedicated portal for everyone.'
                : 'Whether you\'re hungry, a restaurant owner, a driver, or managing the platform —\nHotBite has a dedicated portal for you.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: Color(0xFF64748B), height: 1.6),
          ),
          SizedBox(height: isMobile ? 32 : 52),
          cardGrid,
        ]),
      );
    });
  }
}

class _PortalCard extends StatefulWidget {
  final LinearGradient gradient;
  final IconData icon;
  final String badge;
  final String title;
  final String subtitle;
  final List<String> features;
  final String ctaLabel;
  final IconData ctaIcon;
  final VoidCallback onTap;

  const _PortalCard({
    required this.gradient,
    required this.icon,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.features,
    required this.ctaLabel,
    required this.ctaIcon,
    required this.onTap,
  });

  @override
  State<_PortalCard> createState() => _PortalCardState();
}

class _PortalCardState extends State<_PortalCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: _hover ? 0.12 : 0.05),
                blurRadius: _hover ? 28 : 10,
                offset: Offset(0, _hover ? 10 : 4),
              ),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 54, height: 54,
                decoration: BoxDecoration(gradient: widget.gradient, borderRadius: BorderRadius.circular(14)),
                child: Icon(widget.icon, color: Colors.white, size: 28),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.gradient.colors.first.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(widget.badge,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: widget.gradient.colors.first)),
              ),
            ]),
            const SizedBox(height: 16),
            Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
            const SizedBox(height: 8),
            Text(widget.subtitle, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5)),
            const SizedBox(height: 16),
            ...widget.features.map((f) => Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(children: [
                Container(width: 5, height: 5, decoration: BoxDecoration(color: widget.gradient.colors.first, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(f, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
              ]),
            )),
            const SizedBox(height: 20),
            Row(children: [
              Text(widget.ctaLabel,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: widget.gradient.colors.first)),
              const SizedBox(width: 4),
              Icon(widget.ctaIcon, size: 14, color: widget.gradient.colors.first),
            ]),
          ]),
        ),
      ),
    );
  }
}

// ── FEATURED RESTAURANTS ──────────────────────────────────────────────────────

class _FeaturedSection extends StatelessWidget {
  final AsyncValue<List<Restaurant>> topAsync;
  final void Function(Restaurant) onRestaurantTapped;
  const _FeaturedSection({required this.topAsync, required this.onRestaurantTapped});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 700;
      final hPad = isMobile ? 20.0 : 80.0;
      return Container(
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(hPad, 52, hPad, 52),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            '🔥 Popular Right Now',
            style: TextStyle(
              fontSize: isMobile ? 22 : 28,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text('Top-rated restaurants ordered by customers like you',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
          const SizedBox(height: 24),
          topAsync.when(
            loading: () => const SizedBox(height: 170, child: AppLoadingIndicator()),
            error: (e, _) => SizedBox(height: 80, child: AppErrorState(message: friendlyError(e))),
            data: (list) => SizedBox(
              height: 210,
              child: list.isEmpty
                  ? const Center(child: Text('No restaurants available', style: TextStyle(color: Color(0xFF94A3B8))))
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: list.length > 10 ? 10 : list.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 16),
                      itemBuilder: (_, i) => _RestCard(restaurant: list[i], onTap: onRestaurantTapped),
                    ),
            ),
          ),
        ]),
      );
    });
  }
}

class _RestCard extends StatefulWidget {
  final Restaurant restaurant;
  final void Function(Restaurant) onTap;
  const _RestCard({required this.restaurant, required this.onTap});
  @override
  State<_RestCard> createState() => _RestCardState();
}

class _RestCardState extends State<_RestCard> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => widget.onTap(r),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 200,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: _hover ? 0.10 : 0.05), blurRadius: _hover ? 16 : 8)],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              height: 116,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3ED),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                image: r.imageUrl != null ? DecorationImage(image: NetworkImage(r.imageUrl!), fit: BoxFit.cover) : null,
              ),
              child: r.imageUrl == null
                  ? const Center(child: Icon(Icons.storefront_rounded, size: 40, color: Color(0xFFFF6B35)))
                  : Stack(children: [
                      if (!r.isOpen)
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                          ),
                          child: const Center(child: Text('Closed', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                        ),
                    ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.name,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Row(children: [
                  const Icon(Icons.star_rounded, size: 12, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 3),
                  Text(r.rating?.toStringAsFixed(1) ?? '—',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                  const Spacer(),
                  const Icon(Icons.access_time_rounded, size: 11, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 3),
                  Text('${r.estimatedDeliveryTime ?? 30} min', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                ]),
                if (r.deliveryFee != null) ...[
                  const SizedBox(height: 2),
                  Text('${AppConstants.currencySymbol}${r.deliveryFee!.toStringAsFixed(2)} delivery',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── HOW IT WORKS ──────────────────────────────────────────────────────────────

class _HowItWorksSection extends StatelessWidget {
  const _HowItWorksSection();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 700;
      final hPad = isMobile ? 20.0 : 80.0;

      final steps = [
        _Step('01', Icons.search_rounded, 'Browse & Choose',
            'Search restaurants, explore menus, and add items to your cart with a tap.'),
        _Step('02', Icons.credit_card_rounded, 'Place Your Order',
            'Checkout securely with your wallet, card, or cash on delivery.'),
        _Step('03', Icons.delivery_dining_rounded, 'Track & Enjoy',
            'Follow your driver in real-time on the map and enjoy your meal.'),
      ];

      return Container(
        color: const Color(0xFFF8FAFC),
        padding: EdgeInsets.fromLTRB(hPad, isMobile ? 48 : 64, hPad, isMobile ? 48 : 64),
        child: Column(children: [
          Text(
            'How It Works',
            style: TextStyle(fontSize: isMobile ? 24 : 30, fontWeight: FontWeight.w800, color: const Color(0xFF1E293B), letterSpacing: -0.5),
          ),
          const SizedBox(height: 8),
          const Text('Get your favourite food in three easy steps',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: Color(0xFF64748B))),
          SizedBox(height: isMobile ? 32 : 52),
          if (isMobile)
            Column(
              children: steps.asMap().entries.map((e) => Padding(
                padding: EdgeInsets.only(bottom: e.key < 2 ? 32 : 0),
                child: e.value,
              )).toList(),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: steps[0]),
                _Connector(),
                Expanded(child: steps[1]),
                _Connector(),
                Expanded(child: steps[2]),
              ],
            ),
        ]),
      );
    });
  }
}

class _Step extends StatelessWidget {
  final String num;
  final IconData icon;
  final String title;
  final String desc;
  const _Step(this.num, this.icon, this.title, this.desc);

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Stack(alignment: Alignment.topRight, children: [
        Container(
          width: 76, height: 76,
          decoration: BoxDecoration(
            color: const Color(0xFFFF6B35).withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: const Color(0xFFFF6B35), size: 34),
        ),
        Container(
          width: 24, height: 24,
          decoration: const BoxDecoration(color: Color(0xFFFF6B35), shape: BoxShape.circle),
          child: Center(child: Text(num, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800))),
        ),
      ]),
      const SizedBox(height: 16),
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      const SizedBox(height: 8),
      Text(desc, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5)),
    ]);
  }
}

class _Connector extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 56),
      child: SizedBox(
        width: 48,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(height: 2, color: const Color(0xFFE2E8F0), margin: const EdgeInsets.symmetric(horizontal: 4)),
        ]),
      ),
    );
  }
}

// ── STATS BANNER ──────────────────────────────────────────────────────────────

class _StatsBanner extends StatelessWidget {
  const _StatsBanner();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 600;
      return Container(
        padding: EdgeInsets.symmetric(horizontal: isMobile ? 24 : 80, vertical: isMobile ? 36 : 52),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFFFF6B35), Color(0xFFFF8C5A)]),
        ),
        child: isMobile
            ? Wrap(
                spacing: 0,
                runSpacing: 24,
                children: [
                  SizedBox(width: constraints.maxWidth / 2, child: const _Stat('200+', 'Restaurants')),
                  SizedBox(width: constraints.maxWidth / 2, child: const _Stat('1,000+', 'Drivers')),
                  SizedBox(width: constraints.maxWidth / 2, child: const _Stat('50K+', 'Orders')),
                  SizedBox(width: constraints.maxWidth / 2, child: const _Stat('4.8 ★', 'Avg Rating')),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  const _Stat('200+', 'Restaurants'),
                  _StatDivider(),
                  const _Stat('1,000+', 'Active Drivers'),
                  _StatDivider(),
                  const _Stat('50K+', 'Orders Delivered'),
                  _StatDivider(),
                  const _Stat('4.8 ★', 'Average Rating'),
                ],
              ),
      );
    });
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat(this.value, this.label);
  @override
  Widget build(BuildContext context) => Column(children: [
    Text(value, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
    const SizedBox(height: 4),
    Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
  ]);
}

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 56, color: Colors.white24);
}

// ── FOOTER ────────────────────────────────────────────────────────────────────

class _FooterSection extends StatelessWidget {
  const _FooterSection();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 700;
      final hPad = isMobile ? 24.0 : 80.0;

      final logo = Row(children: [
        Container(
          width: 38, height: 38,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFF6B35), Color(0xFFFF8C5A)]),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.fastfood_rounded, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 10),
        const Text('HotBite', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1)),
      ]);

      final tagline = const Text(
        'Fast, reliable food delivery\nacross the Cayman Islands.',
        style: TextStyle(color: Colors.white38, fontSize: 13, height: 1.7),
      );

      return Container(
        color: const Color(0xFF0D1B2A),
        padding: EdgeInsets.fromLTRB(hPad, 48, hPad, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (isMobile) ...[
            logo,
            const SizedBox(height: 12),
            tagline,
            const SizedBox(height: 32),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _FooterCol('Customers', ['Browse', 'My Orders', 'Loyalty', 'Track'])),
                Expanded(child: _FooterCol('Partners', ['Restaurant', 'Driver Sign Up', 'Benefits', 'Sales'])),
                Expanded(child: _FooterCol('Company', ['About', 'Privacy', 'Terms', 'Support'])),
              ],
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  logo,
                  const SizedBox(height: 14),
                  tagline,
                ])),
                const SizedBox(width: 40),
                Expanded(child: _FooterCol('For Customers', ['Browse Restaurants', 'My Orders', 'Loyalty Rewards', 'Track Delivery'])),
                const SizedBox(width: 24),
                Expanded(child: _FooterCol('For Partners', ['Restaurant Portal', 'Driver Sign Up', 'Partner Benefits', 'Contact Sales'])),
                const SizedBox(width: 24),
                Expanded(child: _FooterCol('Company', ['About HotBite', 'Privacy Policy', 'Terms of Service', 'Support'])),
              ],
            ),
          ],
          const SizedBox(height: 40),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 18),
          const Text('© 2026 HotBite · All rights reserved · Cayman Islands',
              style: TextStyle(color: Colors.white24, fontSize: 12)),
        ]),
      );
    });
  }
}

class _FooterCol extends StatelessWidget {
  final String title;
  final List<String> links;
  const _FooterCol(this.title, this.links);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        ...links.map((l) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(l, style: const TextStyle(color: Colors.white38, fontSize: 12)),
        )),
      ],
    );
  }
}
