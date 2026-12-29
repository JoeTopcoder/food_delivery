import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../widgets/common/app_cached_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../models/catalog/menu_model.dart';
import '../../../providers/ordering/grocery_provider.dart';
import '../../../providers/rewards/membership_provider.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../core/utils/responsive.dart';
import '../../../widgets/common/full_screen_image.dart';
import '../../../widgets/common/smart_home_widgets.dart' show appClosureProvider;
import '../../../widgets/grocery/grocery_cart_dialogs.dart';
import 'package:food_driver/config/app_constants.dart';

class GroceryStoreDetailScreen extends ConsumerStatefulWidget {
  final Restaurant store;

  const GroceryStoreDetailScreen({super.key, required this.store});

  @override
  ConsumerState<GroceryStoreDetailScreen> createState() =>
      _GroceryStoreDetailScreenState();
}

class _GroceryStoreDetailScreenState
    extends ConsumerState<GroceryStoreDetailScreen> {
  String? _selectedCategory;
  String _searchQuery = '';

  /// Open/closed must match the store card in the list. Some entry points (the
  /// "Stores for You" recommendation rail) construct a partial Restaurant with
  /// no operating hours, whose isCurrentlyOpen wrongly falls back to the raw
  /// is_open flag. So resolve the authoritative store record by id and use its
  /// schedule-aware status; fall back to the passed store only while it loads.
  bool get _storeIsOpen {
    // A platform-wide "closed today" (admin App Closure) overrides store hours.
    final appClosedToday = ref.watch(appClosureProvider).maybeWhen(
          data: (c) => c['closed_today'] == true,
          orElse: () => false,
        );
    if (appClosedToday) return false;
    final authoritative =
        ref.watch(restaurantByIdProvider(widget.store.id)).valueOrNull;
    return (authoritative ?? widget.store).isCurrentlyOpen;
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(groceryProductsProvider(widget.store.id));

    return Scaffold(
      body: productsAsync.when(
        data: (products) => _buildContent(products),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text(friendlyError(err))),
      ),
      bottomNavigationBar: _GroceryCartBar(),
    );
  }

  Widget _buildContent(List<MenuItem> allProducts) {
    // Group by category
    final categories = <String>{};
    for (final p in allProducts) {
      categories.add(p.category);
    }
    final sortedCats = categories.toList()..sort();

    // Filter
    var filtered = allProducts;
    if (_selectedCategory != null) {
      filtered = filtered
          .where((p) => p.category == _selectedCategory)
          .toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered
          .where(
            (p) =>
                p.name.toLowerCase().contains(q) ||
                (p.brand?.toLowerCase().contains(q) ?? false) ||
                (p.description?.toLowerCase().contains(q) ?? false),
          )
          .toList();
    }

    // On the "All" view, mix products across categories (round-robin) so the
    // grid reads as a varied assortment — milk next to bread next to snacks —
    // instead of long clusters of one category (the products arrive grouped by
    // category from the query). Deterministic, so it doesn't reshuffle on every
    // rebuild/scroll. A selected category keeps its natural name order.
    if (_selectedCategory == null) {
      filtered = _mixAcrossCategories(filtered);
    }

    final cartItems = ref.watch(groceryCartProvider);
    cartItems.fold(0, (sum, c) => sum + c.quantity);

    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      slivers: [
        // ── App bar with store image ────────────────────────────────
        SliverAppBar(
          expandedHeight: 200,
          pinned: true,
          leading: IconButton(
            icon: CircleAvatar(
              backgroundColor: Theme.of(context).cardColor,
              child: Icon(
                Icons.arrow_back,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background:
                widget.store.imageUrl != null &&
                    widget.store.imageUrl!.isNotEmpty
                ? AppCachedImage(
                    url: widget.store.imageUrl,
                    width: double.infinity,
                    decodeWidth: 800,
                  )
                : _storePlaceholder(),
          ),
        ),

        // ── Store info ──────────────────────────────────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.store.name,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                // Partner store address is intentionally hidden here to keep the
                // store anonymous while browsing. The real pickup address is
                // revealed only when the customer chooses pickup (at checkout /
                // after the order is placed).
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (widget.store.rating != null) ...[
                      const Icon(Icons.star, color: Colors.amber, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        widget.store.rating!.toStringAsFixed(1),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _storeIsOpen
                            ? const Color(0xFF10B981).withValues(alpha: 0.1)
                            : Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _storeIsOpen ? 'Open' : 'Closed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _storeIsOpen
                              ? const Color(0xFF10B981)
                              : Colors.red,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Search bar ──────────────────────────────────────
                TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search products...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),

        // ── Category chips ──────────────────────────────────────────
        if (sortedCats.length > 1)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: sortedCats.length + 1, // +1 for "All"
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final isAll = index == 0;
                  final label = isAll ? 'All' : sortedCats[index - 1];
                  final isSelected = isAll
                      ? _selectedCategory == null
                      : _selectedCategory == label;

                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedCategory = isAll ? null : label;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primaryColor
                            : Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

        const SliverToBoxAdapter(child: SizedBox(height: 12)),

        // ── Product grid ────────────────────────────────────────────
        filtered.isEmpty
            ? SliverFillRemaining(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 56,
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No products found',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                ).copyWith(bottom: 16),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: Responsive.gridColumns(context),
                    // Responsive height instead of a fixed aspect ratio: the
                    // image scales with the cell width (1.5 ratio) and we add a
                    // fixed content block (brand + 2-line name + size + price +
                    // add button) that also scales a little with text size, so
                    // the card fits any screen without clipping the price.
                    mainAxisExtent: () {
                      final cellW = Responsive.gridItemWidth(context);
                      final imageH = cellW / 1.5;
                      final scale = MediaQuery.of(context).textScaler.scale(1.0);
                      final contentH = 100.0 * scale.clamp(1.0, 1.3);
                      return imageH + contentH;
                    }(),
                    crossAxisSpacing: Responsive.gridSpacing(context),
                    mainAxisSpacing: Responsive.gridSpacing(context),
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => RepaintBoundary(
                      child: _ProductCard(
                        product: filtered[index],
                        store: widget.store,
                      ),
                    ),
                    childCount: filtered.length,
                    addAutomaticKeepAlives: true,
                    addRepaintBoundaries: false,
                  ),
                ),
              ),
      ],
    );
  }

  /// Interleave products across their categories so the "All" view is a mixed
  /// assortment rather than long runs of one category. Round-robin: take one
  /// item from each category in turn until all are placed. Category order (and
  /// the item order within each) comes from the already category→name sorted
  /// input, so the result is stable across rebuilds.
  List<MenuItem> _mixAcrossCategories(List<MenuItem> items) {
    if (items.length < 3) return items;
    final buckets = <String, List<MenuItem>>{};
    for (final p in items) {
      (buckets[p.category] ??= <MenuItem>[]).add(p);
    }
    if (buckets.length < 2) return items;
    final lists = buckets.values.toList();
    final cursors = List<int>.filled(lists.length, 0);
    final result = <MenuItem>[];
    var remaining = items.length;
    while (remaining > 0) {
      for (var i = 0; i < lists.length; i++) {
        final c = cursors[i];
        if (c < lists[i].length) {
          result.add(lists[i][c]);
          cursors[i] = c + 1;
          remaining--;
        }
      }
    }
    return result;
  }

  Widget _storePlaceholder() => Container(
    color: AppTheme.primaryColor.withValues(alpha: 0.1),
    child: Center(
      child: Image.asset(
        'assets/images/app_icon.png',
        width: 96,
        height: 96,
        errorBuilder: (_, __, ___) => Icon(
          Icons.storefront_rounded,
          size: 64,
          color: AppTheme.primaryColor.withValues(alpha: 0.4),
        ),
      ),
    ),
  );
}

// ── Product Card ──────────────────────────────────────────────────────────────

class _ProductCard extends ConsumerWidget {
  final MenuItem product;
  final Restaurant store;

  const _ProductCard({required this.product, required this.store});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inStock = product.inStock;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image flexes to fill the space left after the text block, so the
          // card adapts to any tile height / screen size. Tap = full screen.
          Expanded(
            child: GestureDetector(
              onTap: (product.imageUrl != null && product.imageUrl!.isNotEmpty)
                  ? () => FullScreenImage.show(
                      context,
                      imageUrl: product.imageUrl!,
                      title: product.name,
                    )
                  : null,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(14),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // White tile so product shots (usually on white) sit
                    // cleanly and uniformly; contain shows the whole product.
                    Container(color: Colors.white),
                    product.imageUrl != null && product.imageUrl!.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(10),
                            child: CachedNetworkImage(
                              imageUrl: product.imageUrl!,
                              fit: BoxFit.contain,
                              memCacheWidth: (MediaQuery.of(context)
                                          .devicePixelRatio *
                                      220)
                                  .round(),
                              errorWidget: (_, __, ___) => _productPlaceholder(),
                              placeholder: (_, __) => _productPlaceholder(),
                            ),
                          )
                        : _productPlaceholder(),
                    if (product.imageUrl != null &&
                        product.imageUrl!.isNotEmpty)
                      const Positioned(
                        right: 6,
                        bottom: 6,
                        child: _ZoomBadge(),
                      ),
                  if (!inStock)
                    Container(
                      color: Colors.black54,
                      child: const Center(
                        child: Text(
                          'Out of Stock',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  if (product.discount != null && product.discount! > 0)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '-${product.discount!.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
                ),
              ),
            ),
          ),

          // Info — content-sized so the flexible image above absorbs the rest.
          Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (product.brand != null)
                    Text(
                      product.brand!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  Flexible(
                    child: Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (product.weight != null)
                    Text(
                      product.weight!,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                      children: [
                        // Price — HotBite+ members see the member price.
                        Expanded(
                          child: Builder(builder: (context) {
                            final isMember =
                                ref.watch(isHotBitePlusMemberProvider);
                            if (isMember && product.hasMemberPrice) {
                              return Row(
                                children: [
                                  const Icon(Icons.workspace_premium_rounded,
                                      size: 13, color: Color(0xFFFF5A1F)),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${AppConstants.currencySymbol}${product.memberPrice.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFFF5A1F)),
                                  ),
                                ],
                              );
                            }
                            if (product.discount != null &&
                                product.discount! > 0) {
                              return Row(
                                children: [
                                  Text(
                                    '${AppConstants.currencySymbol}${product.discountedPrice.toStringAsFixed(2)}',
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryColor),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${AppConstants.currencySymbol}${product.price.toStringAsFixed(2)}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        decoration:
                                            TextDecoration.lineThrough),
                                  ),
                                ],
                              );
                            }
                            return Text(
                              '${AppConstants.currencySymbol}${product.price.toStringAsFixed(2)}',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryColor),
                            );
                          }),
                        ),
                        // Add button / quantity badge
                        Builder(
                          builder: (context) {
                            final cartItems = ref.watch(groceryCartProvider);
                            final inCartItem = cartItems.where(
                              (c) => c.menuItem.id == product.id,
                            );
                            final inCartQty = inCartItem.isNotEmpty
                                ? inCartItem.first.quantity
                                : 0;
                            final atMax = inCartQty >= product.maxQuantity;

                            if (inCartQty > 0) {
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GestureDetector(
                                    onTap: () => ref
                                        .read(groceryCartProvider.notifier)
                                        .updateQuantity(
                                          product.id,
                                          inCartQty - 1,
                                        ),
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Icon(
                                        Icons.remove,
                                        size: 14,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Text(
                                      '$inCartQty',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: atMax
                                        ? null
                                        : () => _addToCart(ref, context),
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: atMax
                                            ? Theme.of(
                                                context,
                                              ).colorScheme.outlineVariant
                                            : AppTheme.primaryColor,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Icon(
                                        Icons.add,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }

                            return GestureDetector(
                              onTap: inStock
                                  ? () => _addToCart(ref, context)
                                  : null,
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: inStock
                                      ? AppTheme.primaryColor
                                      : Theme.of(
                                          context,
                                        ).colorScheme.outlineVariant,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.add,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addToCart(WidgetRef ref, BuildContext context) async {
    final cartNotifier = ref.read(groceryCartProvider.notifier);

    // One grocery store per order: if the cart holds a different store, ask to
    // start a new cart before adding.
    final currentStore = cartNotifier.currentStoreId;
    if (currentStore != null && currentStore != product.restaurantId) {
      final replace = await confirmNewGroceryCart(context);
      if (replace != true || !context.mounted) return;
      cartNotifier.clearCart();
    }

    // Enforce stock / max quantity
    final cartItems = ref.read(groceryCartProvider);
    final existing = cartItems.where((c) => c.menuItem.id == product.id);
    final currentQty = existing.isNotEmpty ? existing.first.quantity : 0;
    if (currentQty >= product.maxQuantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Maximum of ${product.maxQuantity} ${product.name} allowed',
          ),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    cartNotifier.addItem(memberPricedItem(product, ref.read(isHotBitePlusMemberProvider)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product.name} added to grocery cart'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Widget _productPlaceholder() => Container(
    color: Colors.grey[100],
    child: const Center(
      child: Icon(Icons.shopping_bag_outlined, size: 36, color: Colors.grey),
    ),
  );
}

// ── Floating Grocery Cart Bar ─────────────────────────────────────────────────

class _GroceryCartBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartItems = ref.watch(groceryCartProvider);
    final cartCount = cartItems.fold(0, (sum, c) => sum + c.quantity);
    final subtotal = ref.watch(groceryCartSubtotalProvider);

    if (cartCount == 0) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        child: GestureDetector(
          onTap: () => Navigator.pushNamed(context, '/grocery-cart'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$cartCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'View Grocery Cart',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Text(
                  '${AppConstants.currencySymbol}${subtotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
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

/// Small "tap to enlarge" affordance shown over a product image.
class _ZoomBadge extends StatelessWidget {
  const _ZoomBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: Colors.black38,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.zoom_out_map, size: 14, color: Colors.white),
    );
  }
}
