import 'package:material_ui/material_ui.dart';
import '../common/app_cached_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../providers/platform/feature_providers.dart';
import '../../../models/catalog/recommendation_model.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../providers/catalog/recommendation_provider.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../utils/app_theme.dart';
import '../../../widgets/menu/restaurant_card.dart';
import '../common/favorite_heart_button.dart';
import '../../utils/rating_format.dart';

// ════════════════════════════════════════════════════════════════
// Smart Offer Banner — shows AI-generated coupon at top of screen
// ════════════════════════════════════════════════════════════════

/// Admin-set home notice (any custom message). Refreshes when app_config changes.
final homeAnnouncementProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(configVersionProvider); // refetch when an admin updates it
  try {
    final res = await Supabase.instance.client.rpc('home_announcement');
    return (res is Map) ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  } catch (_) {
    return <String, dynamic>{};
  }
});

/// App closure status ("we're closed today"). Drives the top banner + checkout.
final appClosureProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(configVersionProvider);
  try {
    final res = await Supabase.instance.client.rpc('app_closure_status');
    return (res is Map) ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  } catch (_) {
    return <String, dynamic>{};
  }
});

class SmartOfferBanner extends ConsumerWidget {
  const SmartOfferBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // App closed for the day takes the very top priority.
    final closure = ref.watch(appClosureProvider).maybeWhen(
          data: (c) => c['closed_today'] == true ? c : null,
          orElse: () => null,
        );
    if (closure != null) {
      return _AnnouncementBanner(
        text: (closure['message'] as String?)?.trim().isNotEmpty == true
            ? (closure['message'] as String).trim()
            : "We're closed today. You can still browse and schedule an order for another day.",
        style: 'warning',
      );
    }

    // Admin-set custom notice takes next priority (e.g. "We're closing early").
    final announcement = ref.watch(homeAnnouncementProvider).maybeWhen(
          data: (a) => (a['active'] == true &&
                  (a['text'] as String?)?.trim().isNotEmpty == true)
              ? a
              : null,
          orElse: () => null,
        );
    if (announcement != null) {
      return _AnnouncementBanner(
        text: (announcement['text'] as String).trim(),
        style: (announcement['style'] as String?) ?? 'notice',
      );
    }

    // Apology coupons (code starts with SORRY) take priority and override
    // every other offer banner — the user just had a bad experience.
    final activeCouponsAsync = ref.watch(activeCouponsProvider);
    final apology = activeCouponsAsync.maybeWhen(
      data: (list) {
        for (final c in list) {
          if (c.code.toUpperCase().startsWith('SORRY')) return c;
        }
        return null;
      },
      orElse: () => null,
    );
    if (apology != null) {
      return _ApologyCouponBanner(coupon: apology);
    }

    // Banner is now just a thin reminder strip — main offer is in popup
    final brainAsync = ref.watch(brainEngineProvider);

    return brainAsync.when(
      data: (brain) {
        final coupon = brain.activeCoupon;
        if (coupon == null) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () => showCouponPopup(context, coupon, brain.userSegment),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            // Slimmer: this sits between the search bar and the banner
            // carousel, so its height pushes everything below it down the page.
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors:
                    brain.userSegment == 'new_user' ||
                        brain.userSegment == 'inactive'
                    ? [const Color(0xFFFF6B35), const Color(0xFFFF8C5A)]
                    : [const Color(0xFF6366F1), const Color(0xFF818CF8)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.local_offer_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${coupon.discountPercent}% OFF — Tap to view your code',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white70,
                  size: 12,
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Coupon Popup Dialog — full-screen overlay with coupon details
// ════════════════════════════════════════════════════════════════

void showCouponPopup(BuildContext context, SmartCoupon coupon, String segment) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss coupon',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (_, __, ___) =>
        _CouponPopupContent(coupon: coupon, segment: segment),
    transitionBuilder: (_, animation, __, child) {
      return ScaleTransition(
        scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: animation, child: child),
      );
    },
  );
}

class _CouponPopupContent extends StatelessWidget {
  final SmartCoupon coupon;
  final String segment;

  const _CouponPopupContent({required this.coupon, required this.segment});

  @override
  Widget build(BuildContext context) {
    final isWelcome = segment == 'new_user';
    final primaryColor = isWelcome
        ? const Color(0xFFFF6B35)
        : const Color(0xFF6366F1);
    final secondaryColor = isWelcome
        ? const Color(0xFFFF8C5A)
        : const Color(0xFF818CF8);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Material(
          color: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 360),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: primaryColor.withValues(alpha: 0.3),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Gradient header
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [primaryColor, secondaryColor],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        isWelcome ? '\u{1F389}' : '\u{1F381}',
                        style: const TextStyle(fontSize: 30),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${coupon.discountPercent}% OFF',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          coupon.reason,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Code section
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  child: Column(
                    children: [
                      Text(
                        'Your promo code',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: primaryColor.withValues(alpha: 0.3),
                            width: 1.5,
                            strokeAlign: BorderSide.strokeAlignInside,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          color: primaryColor.withValues(alpha: 0.05),
                        ),
                        child: Center(
                          child: Text(
                            coupon.code,
                            style: TextStyle(
                              color: primaryColor,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (coupon.minOrder > 0)
                        Text(
                          'Min. order: \$${coupon.minOrder.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 11,
                          ),
                        ),
                      Text(
                        'Expires in ${coupon.expiresInHours ~/ 24} days',
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                // Copy + Close buttons
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: coupon.code));
                            HapticFeedback.mediumImpact();
                            Navigator.of(context).pop();
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              final messenger = ScaffoldMessenger.maybeOf(
                                context,
                              );
                              messenger?.showSnackBar(
                                SnackBar(
                                  content: Text('Code ${coupon.code} copied!'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            });
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copy Code & Start Ordering'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          'Maybe later',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Smart Recommendation Section — horizontal scrolling row
// ════════════════════════════════════════════════════════════════

class SmartRecommendationSection extends StatelessWidget {
  final String title;
  final String emoji;
  final List<SmartRecommendation> recommendations;
  final VoidCallback? onSeeAll;
  final void Function(SmartRecommendation rec)? onTap;
  final Color? accentColor;

  const SmartRecommendationSection({
    super.key,
    required this.title,
    this.emoji = '',
    required this.recommendations,
    this.onSeeAll,
    this.onTap,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    if (recommendations.isEmpty) return const SizedBox.shrink();

    final accent = accentColor ?? AppTheme.primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Vibrant section header ──────────────────────────
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                accent.withValues(alpha: 0.12),
                accent.withValues(alpha: 0.04),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.15)),
          ),
          child: Row(
            children: [
              if (emoji.isNotEmpty) ...[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(emoji, style: const TextStyle(fontSize: 20)),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: accent.computeLuminance() > 0.5
                        ? const Color(0xFF1F2937)
                        : accent,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (onSeeAll != null)
                GestureDetector(
                  onTap: onSeeAll,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'See all',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, _) {
            final cardW = (MediaQuery.of(context).size.width * 0.46).clamp(
              155.0,
              195.0,
            );
            final listH = (cardW * 1.38).clamp(210.0, 265.0);
            return SizedBox(
              height: listH,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: recommendations.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final rec = recommendations[index];
                  return RepaintBoundary(
                    child: _SmartRestaurantCard(
                      rec: rec,
                      cardWidth: cardW,
                      onTap: () => onTap?.call(rec),
                    ),
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _SmartRestaurantCard extends StatelessWidget {
  final SmartRecommendation rec;
  final VoidCallback? onTap;
  final double cardWidth;

  const _SmartRestaurantCard({
    required this.rec,
    required this.cardWidth,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: cardWidth,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 0.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: 0.06),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                  child: rec.imageUrl != null && rec.imageUrl!.isNotEmpty
                      ? AppCachedImage(
                          url: rec.imageUrl,
                          height: cardWidth * 0.61,
                          width: cardWidth,
                          decodeWidth: 360,
                        )
                      : _imagePlaceholder(),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: FavoriteHeartButton(
                    restaurantId: rec.restaurantId,
                    size: 30,
                  ),
                ),
              ],
            ),
            // Info
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rec.restaurantName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: Colors.amber.shade600,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        formatRating(rec.rating),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      if (rec.cuisineType != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '·',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            rec.cuisineType!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Reason badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.primaryColor.withValues(alpha: 0.15),
                          AppTheme.primaryColor.withValues(alpha: 0.06),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Text(
                      rec.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  if (rec.estimatedDeliveryTime != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 12,
                          color: Colors.grey.shade700,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${rec.estimatedDeliveryTime} min',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static final _placeholderColors = [
    AppTheme.primaryColor.withValues(alpha: 0.15),
    AppTheme.primaryColor.withValues(alpha: 0.05),
  ];
  static final _placeholderIconColor = AppTheme.primaryColor.withValues(
    alpha: 0.4,
  );

  Widget _imagePlaceholder() => Container(
    height: cardWidth * 0.61,
    width: cardWidth,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _placeholderColors,
      ),
    ),
    child: Icon(
      Icons.restaurant_rounded,
      size: 36,
      color: _placeholderIconColor,
    ),
  );
}

// ════════════════════════════════════════════════════════════════
// Smart Home Sections — Assembles all AI-powered sections
// ════════════════════════════════════════════════════════════════

class SmartHomeSections extends ConsumerWidget {
  final void Function(SmartRecommendation rec)? onRestaurantTap;

  const SmartHomeSections({super.key, this.onRestaurantTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brainAsync = ref.watch(brainEngineProvider);

    return brainAsync.when(
      data: (brain) {
        if (!brain.hasPersonalizedContent && brain.activeCoupon == null) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // "Made for You" — AI-driven
            SmartRecommendationSection(
              title: 'Made for You',
              emoji: '\u{1F9E0}',
              accentColor: const Color(0xFF6366F1),
              recommendations: brain.forYou,
              onTap: onRestaurantTap,
              onSeeAll: brain.forYou.isEmpty
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SmartSectionViewAllScreen(
                          title: 'Made for You',
                          recommendations: brain.forYou,
                        ),
                      ),
                    ),
            ),

            // "Because you love [cuisine]" — behavior-based
            if (brain.becauseYouLove.isNotEmpty && brain.topCuisine != null)
              SmartRecommendationSection(
                title: 'Because you love ${brain.topCuisine}',
                emoji: '\u{1F355}',
                accentColor: const Color(0xFFE11D48),
                recommendations: brain.becauseYouLove,
                onTap: onRestaurantTap,
                onSeeAll: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SmartSectionViewAllScreen(
                      title: 'Because you love ${brain.topCuisine}',
                      recommendations: brain.becauseYouLove,
                    ),
                  ),
                ),
              ),

            // "Deals you'll like" — for deal-sensitive users
            if (brain.dealsForYou.isNotEmpty)
              SmartRecommendationSection(
                title: 'Deals you\'ll like',
                emoji: '\u{1F381}',
                accentColor: const Color(0xFF10B981),
                recommendations: brain.dealsForYou,
                onTap: onRestaurantTap,
                onSeeAll: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SmartSectionViewAllScreen(
                      title: 'Deals you\'ll like',
                      recommendations: brain.dealsForYou,
                    ),
                  ),
                ),
              ),

            // "Quick delivery" — for time-sensitive users
            if (brain.quickDelivery.isNotEmpty)
              SmartRecommendationSection(
                title: 'Quick delivery',
                emoji: '\u{26A1}',
                accentColor: const Color(0xFFF59E0B),
                recommendations: brain.quickDelivery,
                onTap: onRestaurantTap,
                onSeeAll: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SmartSectionViewAllScreen(
                      title: 'Quick delivery',
                      recommendations: brain.quickDelivery,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => const _SmartSectionsLoading(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _SmartSectionsLoading extends StatelessWidget {
  const _SmartSectionsLoading();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Container(
            height: 20,
            width: 160,
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, _) {
            final cardW = (MediaQuery.of(context).size.width * 0.46).clamp(
              155.0,
              195.0,
            );
            return SizedBox(
              height: (cardW * 1.38).clamp(210.0, 265.0),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: 3,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, _) => Container(
                  width: cardW,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Grocery Smart Sections — AI-powered grocery recommendations
// ════════════════════════════════════════════════════════════════

class GrocerySmartSections extends ConsumerWidget {
  final void Function(SmartRecommendation rec)? onStoreTap;

  const GrocerySmartSections({super.key, this.onStoreTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brainAsync = ref.watch(groceryBrainEngineProvider);

    return brainAsync.when(
      data: (brain) {
        if (!brain.hasPersonalizedContent && brain.activeCoupon == null) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SmartRecommendationSection(
              title: 'Stores for You',
              emoji: '\u{1F6D2}',
              accentColor: const Color(0xFF6366F1),
              recommendations: brain.forYou,
              onTap: onStoreTap,
            ),

            if (brain.becauseYouLove.isNotEmpty)
              SmartRecommendationSection(
                title: 'Top Rated Stores',
                emoji: '\u{2B50}',
                accentColor: const Color(0xFFE11D48),
                recommendations: brain.becauseYouLove,
                onTap: onStoreTap,
              ),

            if (brain.dealsForYou.isNotEmpty)
              SmartRecommendationSection(
                title: 'Great Delivery Deals',
                emoji: '\u{1F4B0}',
                accentColor: const Color(0xFF10B981),
                recommendations: brain.dealsForYou,
                onTap: onStoreTap,
              ),

            if (brain.quickDelivery.isNotEmpty)
              SmartRecommendationSection(
                title: 'Quick Delivery',
                emoji: '\u{26A1}',
                accentColor: const Color(0xFFF59E0B),
                recommendations: brain.quickDelivery,
                onTap: onStoreTap,
              ),
          ],
        );
      },
      loading: () => const _SmartSectionsLoading(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Apology Coupon Banner — overrides every other home offer when
// the user just had a bad experience (low review or cancellation).
// ════════════════════════════════════════════════════════════════

/// Scrolling ticker-notification banner shown when the customer has an
/// Admin-set custom notice banner (any message). Shows the FULL wording
/// (wraps up to a few lines) — used for things like closures or announcements.
class _AnnouncementBanner extends StatelessWidget {
  const _AnnouncementBanner({required this.text, required this.style});
  final String text;
  final String style;

  @override
  Widget build(BuildContext context) {
    final palette = switch (style) {
      'warning' => (const [Color(0xFFDC2626), Color(0xFFB91C1C)], 'NOTICE', Icons.warning_amber_rounded),
      'info' => (const [Color(0xFF2563EB), Color(0xFF1D4ED8)], 'INFO', Icons.info_rounded),
      _ => (const [Color(0xFFFF6B35), Color(0xFFEA580C)], 'NOTICE', Icons.campaign_rounded),
    };
    final colors = palette.$1;
    final badge = palette.$2;
    final icon = palette.$3;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      // IntrinsicHeight gives the stretch Row a bounded height. Without it,
      // this banner sits in a SliverToBoxAdapter (unbounded height), so
      // CrossAxisAlignment.stretch forces the colored badge to infinite height
      // and the whole home layout collapses to a blank screen.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              color: Colors.white.withValues(alpha: 0.18),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(height: 3),
              Text(badge, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1)),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: _Marquee(
                text: text,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, height: 1.3),
              ),
            ),
          ),
          ],
        ),
      ),
    );
  }
}

/// A continuous horizontal marquee — scrolls its text right-to-left and loops,
/// so a long message runs fully across the banner.
class _Marquee extends StatefulWidget {
  const _Marquee({required this.text, required this.style});
  final String text;
  final TextStyle style;
  static const double gap = 64;
  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> {
  final _sc = ScrollController();
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (_running) return;
    _running = true;
    while (mounted && _sc.hasClients) {
      final max = _sc.position.maxScrollExtent;
      if (max <= 0) {
        await Future.delayed(const Duration(seconds: 1));
        continue;
      }
      await _sc.animateTo(max,
          duration: Duration(milliseconds: (max * 22).round().clamp(4000, 60000)),
          curve: Curves.linear);
      if (!mounted || !_sc.hasClients) break;
      _sc.jumpTo(0);
      await Future.delayed(const Duration(milliseconds: 600));
    }
    _running = false;
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Two copies with a gap so the text keeps flowing seamlessly.
    return SingleChildScrollView(
      controller: _sc,
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(children: [
        Text(widget.text, maxLines: 1, softWrap: false, style: widget.style),
        const SizedBox(width: _Marquee.gap),
        Text(widget.text, maxLines: 1, softWrap: false, style: widget.style),
      ]),
    );
  }
}

/// apology coupon (code starts with SORRY). Runs the full message as a marquee.
class _ApologyCouponBanner extends ConsumerStatefulWidget {
  const _ApologyCouponBanner({required this.coupon});
  final SmartCoupon coupon;

  @override
  ConsumerState<_ApologyCouponBanner> createState() =>
      _ApologyCouponBannerState();
}

class _ApologyCouponBannerState extends ConsumerState<_ApologyCouponBanner> {
  void _onTap() {
    Clipboard.setData(ClipboardData(text: widget.coupon.code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Code ${widget.coupon.code} copied — apply at checkout'),
        backgroundColor: const Color(0xFFB91C1C),
        duration: const Duration(seconds: 3),
      ),
    );
    showCouponPopup(context, widget.coupon, 'apology');
  }

  @override
  Widget build(BuildContext context) {
    final message =
        "🎁  We're sorry — ${widget.coupon.discountPercent}% OFF your next order  •  Use code: ${widget.coupon.code}  •  Tap to copy  🎁";

    return GestureDetector(
      onTap: _onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFDC2626).withValues(alpha: 0.28),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // ── Left badge ─────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              color: Colors.white.withValues(alpha: 0.18),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_active_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'OFFER',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ),

            // ── Running message (marquee — the full wording scrolls across) ──
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: _Marquee(
                  text: message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),

            // ── Right tap hint ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              color: Colors.white.withValues(alpha: 0.18),
              child: const Icon(
                Icons.touch_app_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// SmartSectionViewAllScreen — full vertical list for a smart section
// ════════════════════════════════════════════════════════════════

class SmartSectionViewAllScreen extends ConsumerStatefulWidget {
  final String title;
  final List<SmartRecommendation> recommendations;

  const SmartSectionViewAllScreen({
    super.key,
    required this.title,
    required this.recommendations,
  });

  @override
  ConsumerState<SmartSectionViewAllScreen> createState() =>
      _SmartSectionViewAllScreenState();
}

class _SmartSectionViewAllScreenState
    extends ConsumerState<SmartSectionViewAllScreen> {
  List<Restaurant>? _restaurants;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(restaurantServiceProvider);
    final results = await Future.wait(
      widget.recommendations.map(
        (r) => service.getRestaurantById(r.restaurantId),
      ),
    );
    if (mounted) {
      setState(() {
        _restaurants = results.whereType<Restaurant>().toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        elevation: 0,
      ),
      body: _restaurants == null
          ? const Center(child: CircularProgressIndicator())
          : _restaurants!.isEmpty
          ? const Center(child: Text('Nothing to show right now.'))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: _restaurants!.length,
              itemBuilder: (context, i) {
                final r = _restaurants![i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RestaurantCard(
                    restaurant: r,
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/restaurant-detail',
                      arguments: r,
                    ),
                  ),
                );
              },
            ),
    );
  }
}
