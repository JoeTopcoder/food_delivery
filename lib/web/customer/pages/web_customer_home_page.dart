import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_constants.dart';
import '../../../widgets/common/smart_home_widgets.dart' show appClosureProvider;
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/catalog/search_provider.dart';
import '../../../providers/catalog/hotbite_now_provider.dart';
import '../../../providers/catalog/hotbite_picks_provider.dart';
import '../../../providers/ordering/order_again_provider.dart';
import '../../../providers/catalog/recommendation_provider.dart';
import '../../../models/catalog/recommendation_model.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import '../../../models/catalog/restaurant_model.dart';

class WebCustomerHomePage extends ConsumerStatefulWidget {
  final void Function(Restaurant) onRestaurantTapped;
  const WebCustomerHomePage({super.key, required this.onRestaurantTapped});

  @override
  ConsumerState<WebCustomerHomePage> createState() => _WebCustomerHomePageState();
}

class _WebCustomerHomePageState extends ConsumerState<WebCustomerHomePage> {
  final _searchCtrl = TextEditingController();
  String _selectedCategory = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static const _categories = [
    (emoji: '🍳', label: 'Breakfast'),
    (emoji: '🍔', label: 'Fast Food'),
    (emoji: '🍕', label: 'Pizza'),
    (emoji: '🍗', label: 'Chicken'),
    (emoji: '🌮', label: 'Mexican'),
    (emoji: '🍜', label: 'Chinese'),
    (emoji: '🍱', label: 'Sushi'),
    (emoji: '🥗', label: 'Healthy'),
    (emoji: '🍰', label: 'Dessert'),
    (emoji: '☕', label: 'Coffee'),
    (emoji: '🥤', label: 'Drinks'),
    (emoji: '🥦', label: 'Vegan'),
  ];

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final allAsync = ref.watch(allRestaurantsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header + Search
          Row(children: [
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Find Food', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
                Text('Order from hundreds of restaurants nearby', style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
              ]),
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748B)),
              onPressed: () {
                ref.invalidate(allRestaurantsProvider);
                ref.invalidate(topRatedRestaurantsProvider);
              },
            ),
          ]),
          const SizedBox(height: 16),

          // Search bar
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => ref.read(searchQueryProvider.notifier).update(v),
            decoration: InputDecoration(
              hintText: 'Search restaurants or dishes...',
              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94A3B8)),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, color: Color(0xFF94A3B8)),
                      onPressed: () {
                        _searchCtrl.clear();
                        ref.read(searchQueryProvider.notifier).update('');
                        setState(() {});
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF155EEF), width: 1.5)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 16),

          // Categories
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = _categories[i];
                final selected = _selectedCategory == cat.label;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = selected ? '' : cat.label),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? const Color(0xFF155EEF) : Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: selected ? const Color(0xFF155EEF) : const Color(0xFFE2E8F0)),
                    ),
                    child: Row(children: [
                      Text(cat.emoji, style: const TextStyle(fontSize: 16)),
                      const SizedBox(width: 6),
                      Text(cat.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? Colors.white : const Color(0xFF475569))),
                    ]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Restaurant content (whole page scrolls)
          query.isNotEmpty
              ? _SearchResults(query: query, category: _selectedCategory, onTap: widget.onRestaurantTapped)
              : _selectedCategory.isNotEmpty
                  ? _CategoryResults(category: _selectedCategory, allAsync: allAsync, onTap: widget.onRestaurantTapped)
                  : _HomeContent(allAsync: allAsync, onTap: widget.onRestaurantTapped),
        ],
      ),
    );
  }
}

class _SearchResults extends ConsumerWidget {
  final String query;
  final String category;
  final void Function(Restaurant) onTap;
  const _SearchResults({required this.query, required this.category, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(restaurantSearchProvider(query));
    return async.when(
      loading: () => const AppLoadingIndicator(),
      error: (e, _) => AppErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(restaurantSearchProvider(query))),
      data: (list) {
        final filtered = category.isEmpty ? list : list.where((r) => (r.cuisineType ?? '').toLowerCase().contains(category.toLowerCase())).toList();
        if (filtered.isEmpty) return const Center(child: Text('No restaurants found', style: TextStyle(color: Color(0xFF94A3B8))));
        return _RestaurantGrid(restaurants: filtered, onTap: onTap);
      },
    );
  }
}

class _CategoryResults extends StatelessWidget {
  final String category;
  final AsyncValue<List<Restaurant>> allAsync;
  final void Function(Restaurant) onTap;
  const _CategoryResults({required this.category, required this.allAsync, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return allAsync.when(
      loading: () => const AppLoadingIndicator(),
      error: (e, _) => AppErrorState(message: friendlyError(e)),
      data: (list) {
        final filtered = list.where((r) => (r.cuisineType ?? '').toLowerCase().contains(category.toLowerCase())).toList();
        if (filtered.isEmpty) return Center(child: Text('No "$category" restaurants found', style: const TextStyle(color: Color(0xFF94A3B8))));
        return _RestaurantGrid(restaurants: filtered, onTap: onTap);
      },
    );
  }
}

/// Resolve a lightweight pick/now/order-again entry (which only carries an id)
/// to its full [Restaurant] and hand it to the shared tap handler, so these
/// rails navigate exactly like the main restaurant cards.
Future<void> _openById(WidgetRef ref, String id, void Function(Restaurant) onTap) async {
  final r = await ref.read(restaurantByIdProvider(id).future);
  if (r != null) onTap(r);
}

class _HomeContent extends StatelessWidget {
  final AsyncValue<List<Restaurant>> allAsync;
  final void Function(Restaurant) onTap;
  const _HomeContent({required this.allAsync, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Same section order the mobile home uses.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _HotBiteNowRail(onTap: onTap),
        _OrderAgainRail(onTap: onTap),
        _BrainRails(onTap: onTap),
        _PickRail(title: '🔥 Most Ordered', provider: mostOrderedProvider, onTap: onTap),
        _PickRail(title: '⭐ HotBite Picks', provider: curatedPicksProvider, onTap: onTap),
        _RestaurantRail(title: 'You might love these ❤️', provider: topRatedRestaurantsProvider, onTap: onTap),
        _RestaurantRail(title: 'Newly Added 🆕', provider: newlyAddedRestaurantsProvider, onTap: onTap),
        _RestaurantRail(title: 'Breakfast 🍳', provider: breakfastRestaurantsProvider, onTap: onTap),
        _RestaurantRail(title: 'Must Try 🔥', provider: mustTryRestaurantsProvider, onTap: onTap),
        const _SectionHeader('🍽️ All Restaurants'),
        allAsync.when(
          loading: () => const AppLoadingIndicator(),
          error: (e, _) => AppErrorState(message: friendlyError(e)),
          data: (list) => _RestaurantGrid(restaurants: list, onTap: onTap),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12, top: 4),
        child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
      );
}

/// A horizontal rail backed by a `List<Restaurant>` provider (Top Rated, Newly
/// Added, Breakfast, Must Try). Hidden entirely when the list is empty.
class _RestaurantRail extends ConsumerWidget {
  final String title;
  final ProviderListenable<AsyncValue<List<Restaurant>>> provider;
  final void Function(Restaurant) onTap;
  const _RestaurantRail({required this.title, required this.provider, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(provider);
    return async.when(
      loading: () => const SizedBox(height: 160, child: AppLoadingIndicator()),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _SectionHeader(title),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _RestaurantCard(restaurant: list[i], compact: true, onTap: onTap),
            ),
          ),
          const SizedBox(height: 24),
        ]);
      },
    );
  }
}

/// A horizontal rail backed by a `List<PickRestaurant>` RPC provider (Most
/// Ordered, HotBite Picks). Resolves the full restaurant on tap.
class _PickRail extends ConsumerWidget {
  final String title;
  final ProviderListenable<AsyncValue<List<PickRestaurant>>> provider;
  final void Function(Restaurant) onTap;
  const _PickRail({required this.title, required this.provider, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(provider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _SectionHeader(title),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final p = list[i];
                return _MiniCard(
                  name: p.name,
                  imageUrl: p.imageUrl,
                  subtitle: p.cuisineType,
                  rating: p.rating,
                  onTap: () => _openById(ref, p.id, onTap),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ]);
      },
    );
  }
}

/// The premium HotBite Now fast-prep rail (shows committed prep minutes).
class _HotBiteNowRail extends ConsumerWidget {
  final void Function(Restaurant) onTap;
  const _HotBiteNowRail({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(hotBiteNowRestaurantsProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _SectionHeader('⚡ HotBite Now — ready fast'),
          SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final n = list[i];
                return _MiniCard(
                  name: n.name,
                  imageUrl: n.imageUrl,
                  subtitle: n.cuisineType,
                  rating: n.rating,
                  badge: '${n.prepMinutes} min prep',
                  onTap: () => _openById(ref, n.id, onTap),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ]);
      },
    );
  }
}

/// "Order Again" rail from the customer's own completed-order history. Tapping
/// opens the restaurant so they can rebuild the order.
class _OrderAgainRail extends ConsumerWidget {
  final void Function(Restaurant) onTap;
  const _OrderAgainRail({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(orderAgainProvider);
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _SectionHeader('⭐ Order Again'),
      SizedBox(
        height: 160,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: entries.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final e = entries[i];
            final storeAsync = ref.watch(orderAgainStoreProvider(e.restaurantId));
            final name = storeAsync.valueOrNull?.name ?? 'Restaurant';
            return _MiniCard(
              name: name,
              imageUrl: storeAsync.valueOrNull?.imageUrl,
              subtitle: e.summary,
              onTap: () => _openById(ref, e.restaurantId, onTap),
            );
          },
        ),
      ),
      const SizedBox(height: 24),
    ]);
  }
}

/// AI personalization rails from the recommendation brain engine:
/// "Made for You" and "Because you love [cuisine]" — the same source the mobile
/// home uses. Each rail hides when the engine has nothing personalized.
class _BrainRails extends ConsumerWidget {
  final void Function(Restaurant) onTap;
  const _BrainRails({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brainAsync = ref.watch(brainEngineProvider);
    return brainAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (brain) {
        if (!brain.hasPersonalizedContent) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (brain.forYou.isNotEmpty) _SmartRail(title: '🧠 Made for You', recs: brain.forYou, onTap: onTap),
          if (brain.becauseYouLove.isNotEmpty && brain.topCuisine != null)
            _SmartRail(title: '🍕 Because you love ${brain.topCuisine}', recs: brain.becauseYouLove, onTap: onTap),
        ]);
      },
    );
  }
}

/// A horizontal rail of [SmartRecommendation]s. The recommendation already
/// carries display fields; a tap resolves the full restaurant to navigate.
class _SmartRail extends ConsumerWidget {
  final String title;
  final List<SmartRecommendation> recs;
  final void Function(Restaurant) onTap;
  const _SmartRail({required this.title, required this.recs, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _SectionHeader(title),
      SizedBox(
        height: 160,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: recs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final r = recs[i];
            return _MiniCard(
              name: r.restaurantName,
              imageUrl: r.imageUrl,
              subtitle: r.cuisineType,
              rating: r.rating,
              onTap: () => _openById(ref, r.restaurantId, onTap),
            );
          },
        ),
      ),
      const SizedBox(height: 24),
    ]);
  }
}

/// Compact card for the id-only rails (picks / now / order again).
class _MiniCard extends StatefulWidget {
  final String name;
  final String? imageUrl;
  final String? subtitle;
  final double? rating;
  final String? badge;
  final VoidCallback onTap;
  const _MiniCard({required this.name, required this.onTap, this.imageUrl, this.subtitle, this.rating, this.badge});

  @override
  State<_MiniCard> createState() => _MiniCardState();
}

class _MiniCardState extends State<_MiniCard> {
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
          duration: const Duration(milliseconds: 150),
          width: 200,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: _hover ? 0.12 : 0.05), blurRadius: _hover ? 16 : 8, offset: const Offset(0, 2)),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              Container(
                height: 90,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3ED),
                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                  image: widget.imageUrl != null ? DecorationImage(image: NetworkImage(widget.imageUrl!), fit: BoxFit.cover) : null,
                ),
                child: widget.imageUrl == null ? const Center(child: Icon(Icons.storefront_rounded, size: 36, color: Color(0xFF155EEF))) : null,
              ),
              if (widget.badge != null)
                Positioned(
                  top: 8, left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xFFFF6B5A), borderRadius: BorderRadius.circular(8)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.flash_on_rounded, size: 11, color: Colors.white),
                      const SizedBox(width: 2),
                      Text(widget.badge!, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                    ]),
                  ),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)), overflow: TextOverflow.ellipsis, maxLines: 1),
                const SizedBox(height: 2),
                Row(children: [
                  Expanded(child: Text(widget.subtitle ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)), overflow: TextOverflow.ellipsis, maxLines: 1)),
                  if (widget.rating != null && widget.rating! > 0) ...[
                    const Icon(Icons.star_rounded, size: 13, color: Color(0xFFF59E0B)),
                    const SizedBox(width: 2),
                    Text(widget.rating!.toStringAsFixed(1), style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RestaurantGrid extends StatelessWidget {
  final List<Restaurant> restaurants;
  final void Function(Restaurant) onTap;
  const _RestaurantGrid({required this.restaurants, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Responsive: columns adapt to width (~320px tiles). A fixed card height
      // (mainAxisExtent) prevents the stretched cards + big empty space that a
      // fixed aspect ratio produced on narrow windows.
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 340,
        mainAxisExtent: 248,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: restaurants.length,
      itemBuilder: (_, i) => _RestaurantCard(restaurant: restaurants[i], onTap: onTap),
    );
  }
}

class _RestaurantCard extends ConsumerStatefulWidget {
  final Restaurant restaurant;
  final bool compact;
  final void Function(Restaurant) onTap;
  const _RestaurantCard({required this.restaurant, required this.onTap, this.compact = false});

  @override
  ConsumerState<_RestaurantCard> createState() => _RestaurantCardState();
}

class _RestaurantCardState extends ConsumerState<_RestaurantCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant;
    // Platform-wide "closed today" (admin App Closure) overrides store hours.
    final appClosedToday = ref.watch(appClosureProvider).maybeWhen(
          data: (c) => c['closed_today'] == true,
          orElse: () => false,
        );
    final isOpen = r.isCurrentlyOpen && !appClosedToday;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => widget.onTap(r),
        child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: widget.compact ? 200 : null,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: _hover ? 0.12 : 0.05),
              blurRadius: _hover ? 16 : 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Banner
            Container(
              height: widget.compact ? 90 : 100,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3ED),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                image: r.imageUrl != null
                    ? DecorationImage(image: NetworkImage(r.imageUrl!), fit: BoxFit.cover)
                    : null,
              ),
              child: r.imageUrl == null
                  ? const Center(child: Icon(Icons.storefront_rounded, size: 40, color: Color(0xFF155EEF)))
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)), overflow: TextOverflow.ellipsis, maxLines: 1),
                const SizedBox(height: 2),
                Row(children: [
                  Text(r.cuisineType ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                  const Spacer(),
                  const Icon(Icons.star_rounded, size: 13, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 2),
                  Text(r.rating?.toStringAsFixed(1) ?? '—', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                ]),
                if (!widget.compact) ...[
                  const SizedBox(height: 4),
                  Row(children: [
                    const Icon(Icons.access_time_rounded, size: 12, color: Color(0xFF94A3B8)),
                    const SizedBox(width: 3),
                    Text('${r.estimatedDeliveryTime ?? 30} min', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    const SizedBox(width: 10),
                    const Icon(Icons.delivery_dining_rounded, size: 12, color: Color(0xFF94A3B8)),
                    const SizedBox(width: 3),
                    Text('${AppConstants.currencySymbol}${r.deliveryFee?.toStringAsFixed(2) ?? "0.00"}', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isOpen ? const Color(0xFF10B981).withValues(alpha: 0.1) : const Color(0xFFEF4444).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(isOpen ? 'Open' : 'Closed', style: TextStyle(fontSize: 10, color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444), fontWeight: FontWeight.w600)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => widget.onTap(r),
                      icon: const Icon(Icons.restaurant_menu_rounded, size: 16),
                      label: const Text('View Menu', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF155EEF),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
