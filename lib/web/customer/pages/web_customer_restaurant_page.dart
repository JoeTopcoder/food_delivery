import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_constants.dart';
import '../../../widgets/common/smart_home_widgets.dart' show appClosureProvider;
import '../../../models/catalog/menu_model.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';

class WebCustomerRestaurantPage extends ConsumerStatefulWidget {
  final Restaurant restaurant;
  final VoidCallback onBack;

  const WebCustomerRestaurantPage({
    super.key,
    required this.restaurant,
    required this.onBack,
  });

  @override
  ConsumerState<WebCustomerRestaurantPage> createState() => _WebCustomerRestaurantPageState();
}

class _WebCustomerRestaurantPageState extends ConsumerState<WebCustomerRestaurantPage> {
  String _selectedCategory = '';

  @override
  Widget build(BuildContext context) {
    final menuAsync = ref.watch(restaurantMenuWithOptionsProvider(widget.restaurant.id));
    final r = widget.restaurant;

    return Column(
      children: [
        // Hero header
        _RestaurantHero(restaurant: r, onBack: widget.onBack),

        // Body
        Expanded(
          child: menuAsync.when(
            loading: () => const AppLoadingIndicator(),
            error: (e, _) => AppErrorState(
              message: friendlyError(e),
              onRetry: () => ref.invalidate(restaurantMenuWithOptionsProvider(r.id)),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.restaurant_menu_rounded, size: 64, color: Color(0xFFE2E8F0)),
                    SizedBox(height: 12),
                    Text('No menu items yet', style: TextStyle(fontSize: 16, color: Color(0xFF94A3B8))),
                  ]),
                );
              }

              // Group by category
              final categories = items.map((i) => i.category).toSet().toList()..sort();
              if (_selectedCategory.isEmpty) {
                _selectedCategory = categories.first;
              }

              final filtered = items.where((i) => i.category == _selectedCategory).toList();

              final isMobile = MediaQuery.of(context).size.width < 760;

              if (isMobile) {
                // Phone layout: horizontal category chips on top, single/double
                // column grid below — avoids the squeezed-sliver cards.
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CategoryChips(
                      categories: categories,
                      selected: _selectedCategory,
                      onSelect: (c) => setState(() => _selectedCategory = c),
                    ),
                    Expanded(child: _MenuGrid(items: filtered, restaurant: r)),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Category sidebar
                  _CategorySidebar(
                    categories: categories,
                    selected: _selectedCategory,
                    onSelect: (c) => setState(() => _selectedCategory = c),
                  ),
                  // Menu items grid
                  Expanded(
                    child: _MenuGrid(items: filtered, restaurant: r),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// ── Hero header ───────────────────────────────────────────────────────────────

class _RestaurantHero extends ConsumerWidget {
  final Restaurant restaurant;
  final VoidCallback onBack;
  const _RestaurantHero({required this.restaurant, required this.onBack});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = restaurant;
    // Platform-wide "closed today" (admin App Closure) overrides store hours.
    final appClosedToday = ref.watch(appClosureProvider).maybeWhen(
          data: (c) => c['closed_today'] == true,
          orElse: () => false,
        );
    final isOpen = r.isCurrentlyOpen && !appClosedToday;
    return Container(
      height: 200,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3ED),
        image: r.imageUrl != null
            ? DecorationImage(image: NetworkImage(r.imageUrl!), fit: BoxFit.cover, colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.35), BlendMode.darken))
            : null,
      ),
      child: Stack(children: [
        // Back button
        Positioned(
          top: 16, left: 16,
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 2,
            child: InkWell(
              onTap: onBack,
              customBorder: const CircleBorder(),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Icon(Icons.arrow_back_rounded, size: 20, color: Color(0xFF1E293B)),
              ),
            ),
          ),
        ),
        // Info overlay
        Positioned(
          left: 24, right: 24, bottom: 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Logo
              Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 12)],
                  image: r.imageUrl != null
                      ? DecorationImage(image: NetworkImage(r.imageUrl!), fit: BoxFit.cover)
                      : null,
                ),
                child: r.imageUrl == null
                    ? const Icon(Icons.storefront_rounded, size: 36, color: Color(0xFF155EEF))
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(r.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Colors.black54, blurRadius: 8)])),
                    const SizedBox(height: 4),
                    Row(children: [
                      if (r.cuisineType != null) ...[
                        Text(r.cuisineType!, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                        const Text('  •  ', style: TextStyle(color: Colors.white54)),
                      ],
                      const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFBBF24)),
                      const SizedBox(width: 3),
                      Text(r.rating?.toStringAsFixed(1) ?? '—', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                      const Text('  •  ', style: TextStyle(color: Colors.white54)),
                      const Icon(Icons.access_time_rounded, size: 13, color: Colors.white70),
                      const SizedBox(width: 3),
                      Text('${r.estimatedDeliveryTime ?? 30} min', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const Text('  •  ', style: TextStyle(color: Colors.white54)),
                      Text('${AppConstants.currencySymbol}${r.deliveryFee?.toStringAsFixed(2) ?? "0.00"} delivery', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    ]),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isOpen ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(isOpen ? 'Open Now' : 'Closed', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ── Category sidebar ──────────────────────────────────────────────────────────

class _CategorySidebar extends StatelessWidget {
  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelect;

  const _CategorySidebar({required this.categories, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 180,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: Color(0xFFF1F5F9), width: 1)),
      ),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: categories.length,
        itemBuilder: (_, i) {
          final cat = categories[i];
          final isSelected = cat == selected;
          return GestureDetector(
            onTap: () => onSelect(cat),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF155EEF).withValues(alpha: 0.1) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: isSelected ? Border.all(color: const Color(0xFF155EEF).withValues(alpha: 0.3)) : null,
              ),
              child: Text(
                cat,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? const Color(0xFF155EEF) : const Color(0xFF64748B),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Menu grid ─────────────────────────────────────────────────────────────────

class _MenuGrid extends ConsumerWidget {
  final List<MenuItem> items;
  final Restaurant restaurant;
  const _MenuGrid({required this.items, required this.restaurant});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.of(context).size.width;
    // Pick a column count that keeps each card wide enough to show text.
    final crossAxisCount = width < 480
        ? 2
        : width < 760
            ? 2
            : width < 1100
                ? 3
                : 4;
    return GridView.builder(
      padding: EdgeInsets.all(width < 760 ? 12 : 20),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: width < 760 ? 0.78 : 1.1,
        crossAxisSpacing: width < 760 ? 12 : 16,
        mainAxisSpacing: width < 760 ? 12 : 16,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => _MenuItemCard(item: items[i]),
    );
  }
}

// ── Category chips (mobile) ────────────────────────────────────────────────────

class _CategoryChips extends StatelessWidget {
  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelect;

  const _CategoryChips({required this.categories, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9), width: 1)),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: categories.length,
        itemBuilder: (_, i) {
          final cat = categories[i];
          final isSelected = cat == selected;
          return GestureDetector(
            onTap: () => onSelect(cat),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFF155EEF) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Text(
                cat,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : const Color(0xFF64748B),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Menu item card ─────────────────────────────────────────────────────────────

class _MenuItemCard extends ConsumerStatefulWidget {
  final MenuItem item;
  const _MenuItemCard({required this.item});

  @override
  ConsumerState<_MenuItemCard> createState() => _MenuItemCardState();
}

class _MenuItemCardState extends ConsumerState<_MenuItemCard> {
  bool _hover = false;
  int _qty = 0;

  bool get _hasOptions =>
      widget.item.optionGroups.isNotEmpty || (widget.item.sides?.isNotEmpty ?? false);

  Future<void> _addCustomized() async {
    final selected = await showDialog<({Map<String, List<OptionChoice>> options, List<MenuItemSide> sides})>(
      context: context,
      builder: (_) => _ItemCustomizeDialog(item: widget.item),
    );
    if (selected == null) return;
    ref.read(cartProvider.notifier).addItem(widget.item, options: selected.options, sides: selected.sides);
    if (!mounted) return;
    setState(() => _qty = _cartQtyForItem());
    AppSnackbar.success(context, '${widget.item.name} added to cart');
  }

  int _cartQtyForItem() => ref.read(cartProvider)
      .where((c) => c.menuItem.id == widget.item.id)
      .fold<int>(0, (s, c) => s + c.quantity);

  void _increment() {
    if (_hasOptions) { _addCustomized(); return; }
    ref.read(cartProvider.notifier).addItem(widget.item);
    setState(() => _qty++);
  }

  void _decrement() {
    if (_qty <= 0) return;
    final newQty = _qty - 1;
    if (newQty == 0) {
      ref.read(cartProvider.notifier).removeItem(widget.item.id);
    } else {
      ref.read(cartProvider.notifier).updateQuantity(widget.item.id, newQty);
    }
    setState(() => _qty = newQty);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sync with actual cart state (sum across all configured lines of this item)
    _qty = _cartQtyForItem();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final hasDiscount = (item.discount ?? 0) > 0;
    final unavailable = !item.isAvailable || !item.inStock;

    return MouseRegion(
      cursor: unavailable ? SystemMouseCursors.forbidden : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: _hover ? 0.1 : 0.04),
            blurRadius: _hover ? 16 : 6,
            offset: const Offset(0, 2),
          )],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            Expanded(
              flex: 3,
              child: Stack(children: [
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3ED),
                    borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                    image: item.imageUrl != null
                        ? DecorationImage(image: NetworkImage(item.imageUrl!), fit: BoxFit.cover,
                            colorFilter: unavailable ? const ColorFilter.mode(Colors.white54, BlendMode.lighten) : null)
                        : null,
                  ),
                  child: item.imageUrl == null
                      ? Center(child: Icon(Icons.fastfood_rounded, size: 36, color: unavailable ? const Color(0xFFCBD5E1) : const Color(0xFF155EEF)))
                      : null,
                ),
                if (unavailable)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.6),
                        borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                      ),
                      child: const Center(child: Text('Unavailable', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8)))),
                    ),
                  ),
                if (hasDiscount)
                  Positioned(
                    top: 8, left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(6)),
                      child: Text('${item.discount!.toInt()}% OFF', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),

            // Info
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(item.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: unavailable ? const Color(0xFFCBD5E1) : const Color(0xFF1E293B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (item.description != null) ...[
                        const SizedBox(height: 2),
                        Text(item.description!, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ]),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${AppConstants.currencySymbol}${item.discountedPrice.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
                          if (hasDiscount)
                            Text('${AppConstants.currencySymbol}${item.price.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1), decoration: TextDecoration.lineThrough)),
                        ]),
                        if (!unavailable)
                          if (_hasOptions)
                            _CustomizeControl(qty: _qty, onTap: _addCustomized)
                          else
                            _QtyControl(qty: _qty, onIncrement: _increment, onDecrement: _decrement),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Qty control ───────────────────────────────────────────────────────────────

class _QtyControl extends StatelessWidget {
  final int qty;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  const _QtyControl({required this.qty, required this.onIncrement, required this.onDecrement});

  @override
  Widget build(BuildContext context) {
    if (qty == 0) {
      return GestureDetector(
        onTap: onIncrement,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF155EEF),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.add_rounded, size: 14, color: Colors.white),
            SizedBox(width: 4),
            Text('Add', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF155EEF).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF155EEF).withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _CircleBtn(icon: Icons.remove_rounded, onTap: onDecrement),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text('$qty', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF155EEF))),
        ),
        _CircleBtn(icon: Icons.add_rounded, onTap: onIncrement),
      ]),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CircleBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28, height: 28,
        decoration: const BoxDecoration(color: Color(0xFF155EEF), shape: BoxShape.circle),
        child: Icon(icon, size: 14, color: Colors.white),
      ),
    );
  }
}

// ── Customize control (for items with option groups) ───────────────────────────

class _CustomizeControl extends StatelessWidget {
  final int qty;
  final VoidCallback onTap;
  const _CustomizeControl({required this.qty, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF155EEF),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.tune_rounded, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(qty > 0 ? 'Add ($qty)' : 'Customize', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

// ── Item customize dialog (option groups) ───────────────────────────────────────

class _ItemCustomizeDialog extends StatefulWidget {
  final MenuItem item;
  const _ItemCustomizeDialog({required this.item});

  @override
  State<_ItemCustomizeDialog> createState() => _ItemCustomizeDialogState();
}

class _ItemCustomizeDialogState extends State<_ItemCustomizeDialog> {
  // groupId -> selected choices
  final Map<String, List<OptionChoice>> _selected = {};
  // selected add-on sides (extras / drinks)
  final List<MenuItemSide> _selectedSides = [];

  @override
  void initState() {
    super.initState();
    // Default-select the first available choice of each required single-select
    // group (e.g. "Select Size → Regular"), matching the mobile sheet.
    for (final g in widget.item.optionGroups) {
      if (g.isRequired && g.isSingleSelect) {
        final avail = g.choices.where((c) => c.isAvailable).toList();
        if (avail.isNotEmpty) _selected[g.id] = [avail.first];
      }
    }
  }

  void _toggleSide(MenuItemSide s) {
    setState(() {
      if (_selectedSides.any((x) => x.id == s.id)) {
        _selectedSides.removeWhere((x) => x.id == s.id);
      } else {
        _selectedSides.add(s);
      }
    });
  }

  void _toggle(OptionGroup g, OptionChoice c) {
    setState(() {
      final cur = _selected[g.id] ?? [];
      if (g.isSingleSelect) {
        _selected[g.id] = [c];
      } else {
        if (cur.any((x) => x.id == c.id)) {
          _selected[g.id] = cur.where((x) => x.id != c.id).toList();
        } else if (cur.length < g.maxSelections) {
          _selected[g.id] = [...cur, c];
        }
      }
    });
  }

  bool _isChosen(OptionGroup g, OptionChoice c) =>
      (_selected[g.id] ?? []).any((x) => x.id == c.id);

  double get _addOnTotal =>
      _selected.values.expand((l) => l).fold(0.0, (s, c) => s + c.price) +
      _selectedSides.fold(0.0, (s, x) => s + x.price);

  String? get _missingRequired {
    for (final g in widget.item.optionGroups) {
      if (g.isRequired && (_selected[g.id] ?? []).isEmpty) return g.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final groups = [...item.optionGroups]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final total = item.discountedPrice + _addOnTotal;
    final missing = _missingRequired;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 440,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
            child: Row(children: [
              Expanded(child: Text(item.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)))),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final g in groups) ...[
                  Row(children: [
                    Text(g.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: g.isRequired ? const Color(0xFFFEE2E2) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        g.isRequired ? 'Required' : (g.isSingleSelect ? 'Pick 1' : 'Up to ${g.maxSelections}'),
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: g.isRequired ? const Color(0xFFDC2626) : const Color(0xFF64748B)),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  ...g.choices.where((c) => c.isAvailable).map((c) {
                    final chosen = _isChosen(g, c);
                    return InkWell(
                      onTap: () => _toggle(g, c),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Row(children: [
                          Icon(
                            g.isSingleSelect
                                ? (chosen ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded)
                                : (chosen ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded),
                            size: 20, color: chosen ? const Color(0xFF155EEF) : const Color(0xFFCBD5E1),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(c.name, style: const TextStyle(fontSize: 14, color: Color(0xFF334155)))),
                          if (c.price > 0)
                            Text('+${AppConstants.currencySymbol}${c.price.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
                        ]),
                      ),
                    );
                  }),
                  const SizedBox(height: 14),
                ],
                // Add-on sides (extras / drinks)
                if ((item.sides ?? []).where((s) => s.isAvailable).isNotEmpty) ...[
                  const Text('Add-ons', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                  const SizedBox(height: 6),
                  ...item.sides!.where((s) => s.isAvailable).map((s) {
                    final chosen = _selectedSides.any((x) => x.id == s.id);
                    return InkWell(
                      onTap: () => _toggleSide(s),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Row(children: [
                          Icon(chosen ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                              size: 20, color: chosen ? const Color(0xFF155EEF) : const Color(0xFFCBD5E1)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(s.name, style: const TextStyle(fontSize: 14, color: Color(0xFF334155)))),
                          if (s.price > 0)
                            Text('+${AppConstants.currencySymbol}${s.price.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
                        ]),
                      ),
                    );
                  }),
                  const SizedBox(height: 14),
                ],
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: missing != null ? null : () => Navigator.pop(context, (options: _selected, sides: _selectedSides)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF155EEF),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFCBD5E1),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: Text(
                  missing != null ? 'Select $missing' : 'Add to Cart  •  ${AppConstants.currencySymbol}${total.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
