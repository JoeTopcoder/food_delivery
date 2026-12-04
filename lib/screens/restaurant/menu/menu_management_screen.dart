import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/catalog/menu_model.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../services/food/menu_service.dart';
import '../../../utils/friendly_error.dart';
import '../../../utils/app_feedback_widgets.dart';
import 'package:food_driver/config/app_constants.dart';
import '../../../core/utils/responsive.dart';

class MenuManagementScreen extends ConsumerStatefulWidget {
  /// When set, the screen manages this restaurant directly instead of the
  /// logged-in owner's restaurant. Used by admins to edit any restaurant's
  /// menu prices and HotBite+ prices (menus RLS already permits admin writes).
  final String? adminRestaurantId;

  const MenuManagementScreen({super.key, this.adminRestaurantId});

  @override
  ConsumerState<MenuManagementScreen> createState() =>
      _MenuManagementScreenState();
}

/// Live "Shared Member Savings" preview shown under the member-price field.
/// Mirrors the DB `hotbite_member_split()` function exactly (integer JMD:
/// customer keeps floor(saving/2), HotBite keeps the remainder).
Widget _memberSplitPreview(String priceRaw, String discountRaw, String memberRaw) {
  final price = double.tryParse(priceRaw.trim());
    final storeMember = double.tryParse(memberRaw.trim());
    if (price == null || price <= 0 || storeMember == null || storeMember <= 0) {
      return const SizedBox.shrink();
    }
    // Regular = discounted price if a discount % is set (what a non-member pays).
    final discount = double.tryParse(discountRaw.trim());
    final regular = (discount != null && discount > 0 && discount <= 100)
        ? price * (1 - discount / 100)
        : price;
    final regJ = regular.round();
    final memJ = storeMember.round();
    final availJ = regJ - memJ;
    if (availJ <= 0) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          'Member price must be below the regular price to share savings.',
          style: TextStyle(color: Colors.red.shade700, fontSize: 12),
        ),
      );
    }
    final custSaveJ = availJ ~/ 2; // floor
    final hbShareJ = availJ - custSaveJ;
    final custPriceJ = regJ - custSaveJ;
    final sym = AppConstants.currencySymbol;
    String m(int v) => '$sym$v';

    Widget row(String label, String value, {bool strong = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(fontSize: 12.5, color: color ?? Colors.grey.shade700)),
              Text(value,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: color ?? Colors.black87,
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        );

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3EC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFFD3BE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Shared Member Savings preview',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFFF5A1F))),
          const SizedBox(height: 6),
          row('Regular price', m(regJ)),
          row('Store payout (what you receive)', m(memJ), color: Colors.green.shade800),
          const Divider(height: 14),
          row('Customer member price', m(custPriceJ), strong: true),
          row('Customer saving', m(custSaveJ)),
          row('HotBite share', m(hbShareJ)),
        ],
      ),
    );
}

class _MenuManagementScreenState extends ConsumerState<MenuManagementScreen> {
  @override
  Widget build(BuildContext context) {
    final adminId = widget.adminRestaurantId;

    // Admin mode: resolve the restaurant by id, not by owner.
    if (adminId != null) {
      final restaurantAsync = ref.watch(restaurantByIdProvider(adminId));
      return restaurantAsync.when(
        loading: () => const Scaffold(
          body: AppLoadingIndicator(message: 'Loading restaurant...'),
        ),
        error: (error, _) => Scaffold(
          appBar: AppBar(title: const Text('Menu Management')),
          body: AppErrorState(
            message: friendlyError(error),
            onRetry: () => ref.invalidate(restaurantByIdProvider(adminId)),
          ),
        ),
        data: (restaurant) => _buildForRestaurant(context, restaurant),
      );
    }

    final currentUserId = ref.watch(currentUserIdProvider);

    if (currentUserId == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to manage menu.')),
      );
    }

    final restaurantAsync = ref.watch(restaurantByOwnerProvider(currentUserId));

    return restaurantAsync.when(
      loading: () => const Scaffold(
        body: AppLoadingIndicator(message: 'Loading restaurant...'),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Menu Management')),
        body: AppErrorState(
          message: friendlyError(error),
          onRetry: () =>
              ref.invalidate(restaurantByOwnerProvider(currentUserId)),
        ),
      ),
      data: (restaurant) => _buildForRestaurant(context, restaurant),
    );
  }

  Widget _buildForRestaurant(BuildContext context, dynamic restaurant) {
    {
        if (restaurant == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Menu Management')),
            body: const AppEmptyState(
              icon: Icons.storefront_rounded,
              title: 'No Restaurant Found',
              subtitle: 'No restaurant found for your account.',
            ),
          );
        }

        final menuAsync = ref.watch(
          restaurantMenuManagementProvider(restaurant.id),
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Menu Management'),
            actions: [
              IconButton(
                tooltip: 'Category shown first',
                icon: const Icon(Icons.star_outline_rounded),
                onPressed: () => _showLeadCategoryPicker(context, restaurant),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(
                  restaurantMenuManagementProvider(restaurant.id),
                ),
              ),
            ],
          ),
          body: menuAsync.when(
            loading: () => const Center(
              child: AppLoadingIndicator(message: 'Loading menu...'),
            ),
            error: (error, _) => AppErrorState(
              message: friendlyError(error),
              onRetry: () => ref.invalidate(
                restaurantMenuManagementProvider(restaurant.id),
              ),
            ),
            data: (menuItems) {
              if (menuItems.isEmpty) {
                return AppEmptyState(
                  icon: Icons.restaurant_menu,
                  title: 'No menu items yet',
                  subtitle: 'Add your first menu item to get started.',
                  actionLabel: 'Add Menu Item',
                  onAction: () =>
                      _showAddMenuItemDialog(context, restaurant.id),
                );
              }

              // Group items by category
              final grouped = <String, List<MenuItem>>{};
              for (final item in menuItems) {
                grouped.putIfAbsent(item.category, () => []).add(item);
              }
              final categories = grouped.keys.toList();

              return ListView.builder(
                padding: EdgeInsets.all(Responsive.cardPadding(context)),
                itemCount: categories.length,
                itemBuilder: (context, catIndex) {
                  final category = categories[catIndex];
                  final items = grouped[category]!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (catIndex > 0) const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey[200],
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          category,
                          style: TextStyle(
                            fontSize: Responsive.headingSmall(context),
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...items.map(
                        (item) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: () =>
                                _showSidesDialog(context, item, restaurant.id),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                4,
                                10,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    backgroundColor: item.isAvailable
                                        ? Colors.green.withValues(alpha: 0.2)
                                        : Colors.grey.withValues(alpha: 0.2),
                                    child: Icon(
                                      Icons.fastfood,
                                      color: item.isAvailable
                                          ? Colors.green
                                          : Colors.grey,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${AppConstants.currencySymbol}${item.price.toStringAsFixed(2)}',
                                        ),
                                        if (item.discount != null &&
                                            item.discount! > 0)
                                          Text(
                                            '${item.discount!.toStringAsFixed(0)}% off',
                                            style: const TextStyle(
                                              color: Colors.green,
                                              fontSize: 12,
                                            ),
                                          ),
                                        if (item.hotBitePlusPrice != null &&
                                            item.hotBitePlusPrice! > 0)
                                          Text(
                                            '⭐ HotBite+ ${AppConstants.currencySymbol}${item.hotBitePlusPrice!.toStringAsFixed(2)}',
                                            style: const TextStyle(
                                              color: Color(0xFFFF6B35),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        Text(
                                          item.isAvailable
                                              ? 'Available'
                                              : 'Unavailable',
                                          style: TextStyle(
                                            color: item.isAvailable
                                                ? Colors.green
                                                : Colors.red,
                                            fontSize: 12,
                                          ),
                                        ),
                                        if (item.sides != null &&
                                            item.sides!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          _SidesDrinksChips(sides: item.sides!),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: Icon(
                                          item.isAvailable
                                              ? Icons.toggle_on
                                              : Icons.toggle_off,
                                          size: 26,
                                          color: item.isAvailable
                                              ? Colors.green
                                              : Colors.grey,
                                        ),
                                        tooltip: item.isAvailable
                                            ? 'Turn off (sold out)'
                                            : 'Turn on (available)',
                                        onPressed: () =>
                                            _toggleItemAvailability(
                                              context,
                                              item,
                                              restaurant.id,
                                            ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.edit_rounded,
                                          size: 20,
                                          color: Color(0xFFFF6B35),
                                        ),
                                        tooltip: 'Edit Prices',
                                        onPressed: () => _showEditPriceDialog(
                                          context,
                                          item,
                                          restaurant.id,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.add_circle_outline,
                                          size: 20,
                                          color: Colors.blue,
                                        ),
                                        tooltip: 'Manage Sides',
                                        onPressed: () => _showSidesDialog(
                                          context,
                                          item,
                                          restaurant.id,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 34,
                                          minHeight: 34,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.delete,
                                          size: 20,
                                          color: Colors.red,
                                        ),
                                        onPressed: () => _confirmDelete(
                                          context,
                                          item.id,
                                          item.name,
                                          restaurant.id,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showAddMenuPicker(context, restaurant.id),
            icon: const Icon(Icons.add),
            label: const Text('Add'),
          ),
        );
    }
  }

  void _showSidesDialog(
    BuildContext context,
    MenuItem item,
    String restaurantId,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => _ManageSidesDialog(
        menuItem: item,
        menuService: ref.read(menuServiceProvider),
        onChanged: () =>
            ref.invalidate(restaurantMenuManagementProvider(restaurantId)),
      ),
    );
  }

  /// Let the restaurant pick which category shows FIRST on its customer page.
  Future<void> _showLeadCategoryPicker(
    BuildContext context,
    Restaurant restaurant,
  ) async {
    final menu =
        ref.read(restaurantMenuManagementProvider(restaurant.id)).valueOrNull ??
            const <MenuItem>[];
    final cats = (<String>{for (final m in menu) m.category}.toList())..sort();
    if (cats.isEmpty) {
      AppSnackbar.info(context, 'Add menu items first.');
      return;
    }
    String? selected = restaurant.featuredCategory;
    const sentinelDefault = '__default__';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Show first on your page'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                RadioListTile<String?>(
                  title: const Text('Default order'),
                  value: null,
                  groupValue: selected,
                  onChanged: (v) => setLocal(() => selected = v),
                ),
                ...cats.map(
                  (c) => RadioListTile<String?>(
                    title: Text(c),
                    value: c,
                    groupValue: selected,
                    onChanged: (v) => setLocal(() => selected = v),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(ctx, selected ?? sentinelDefault),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return; // cancelled
    final value = result == sentinelDefault ? null : result;
    try {
      await Supabase.instance.client
          .from('restaurants')
          .update({'featured_category': value}).eq('id', restaurant.id);
      if (widget.adminRestaurantId != null) {
        ref.invalidate(restaurantByIdProvider(restaurant.id));
      } else {
        final uid = ref.read(currentUserIdProvider);
        if (uid != null) ref.invalidate(restaurantByOwnerProvider(uid));
      }
      if (context.mounted) {
        AppSnackbar.success(
          context,
          value == null ? 'Using the default order' : 'Showing "$value" first',
        );
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  void _showAddMenuItemDialog(
    BuildContext context,
    String restaurantId, {
    String? presetCategory,
    String dialogTitle = 'Add Menu Item',
  }) {
    // Collect existing categories from current menu
    final menuAsync = ref.read(restaurantMenuManagementProvider(restaurantId));
    final existingCategories = <String>{};
    menuAsync.whenData((items) {
      for (final item in items) {
        existingCategories.add(item.category);
      }
    });

    showDialog(
      context: context,
      builder: (dialogContext) => _AddMenuItemDialog(
        restaurantId: restaurantId,
        existingCategories: existingCategories.toList()..sort(),
        presetCategory: presetCategory,
        dialogTitle: dialogTitle,
        onItemAdded: () {
          ref.invalidate(restaurantMenuManagementProvider(restaurantId));
        },
        menuService: ref.read(menuServiceProvider),
      ),
    );
  }

  void _showAddMenuPicker(BuildContext context, String restaurantId) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'What would you like to add?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.fastfood, color: Colors.deepPurple),
              title: const Text('Menu item'),
              subtitle: const Text('A main dish, combo, or anything else'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showAddMenuItemDialog(context, restaurantId);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.lunch_dining_outlined,
                color: Colors.orange,
              ),
              title: const Text('Side'),
              subtitle: const Text('Attach a side to one of your menu items'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showAttachSideOrDrinkPicker(
                  context,
                  restaurantId,
                  sideType: 'side',
                );
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.local_drink_outlined,
                color: Colors.blue,
              ),
              title: const Text('Drink'),
              subtitle: const Text('Attach a drink to one of your menu items'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showAttachSideOrDrinkPicker(
                  context,
                  restaurantId,
                  sideType: 'drink',
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _showAttachSideOrDrinkPicker(
    BuildContext context,
    String restaurantId, {
    required String sideType,
  }) async {
    final menuAsync = ref.read(restaurantMenuManagementProvider(restaurantId));
    final items = menuAsync.maybeWhen(
      data: (data) => data,
      orElse: () => const <MenuItem>[],
    );
    if (items.isEmpty) {
      AppSnackbar.error(
        context,
        'Add a menu item first — sides and drinks attach to a menu item.',
      );
      return;
    }

    final label = sideType == 'drink' ? 'drink' : 'side';
    final selected = await showDialog<MenuItem>(
      context: context,
      builder: (dialogCtx) => _PickMenuItemDialog(
        title: 'Attach $label to which menu item?',
        items: items,
      ),
    );
    if (selected == null) return;
    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (dialogContext) => _ManageSidesDialog(
        menuItem: selected,
        menuService: ref.read(menuServiceProvider),
        onChanged: () =>
            ref.invalidate(restaurantMenuManagementProvider(restaurantId)),
        initialSideType: sideType,
      ),
    );
  }

  /// Quickly flip an item between Available and Unavailable (e.g. sold out)
  /// without opening any dialog. Updates the live row and refreshes the list.
  Future<void> _toggleItemAvailability(
    BuildContext context,
    MenuItem item,
    String restaurantId,
  ) async {
    final newValue = !item.isAvailable;
    try {
      final menuService = ref.read(menuServiceProvider);
      await menuService.updateMenuItem(
        menuItemId: item.id,
        isAvailable: newValue,
      );
      ref.invalidate(restaurantMenuManagementProvider(restaurantId));
      if (context.mounted) {
        AppSnackbar.success(
          context,
          newValue
              ? '"${item.name}" is now available'
              : '"${item.name}" turned off (unavailable)',
        );
      }
    } catch (e) {
      if (context.mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String menuItemId,
    String itemName,
    String restaurantId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Menu Item'),
        content: Text('Are you sure you want to delete "$itemName"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final menuService = ref.read(menuServiceProvider);
        await menuService.deleteMenuItem(menuItemId);
        ref.invalidate(restaurantMenuManagementProvider(restaurantId));

        if (context.mounted) {
          AppSnackbar.success(context, '"$itemName" deleted.');
        }
      } catch (e) {
        if (context.mounted) {
          AppSnackbar.error(context, friendlyError(e));
        }
      }
    }
  }

  /// Edit an existing item's regular price, discount and HotBite+ member price.
  /// Available to restaurant owners and (via the admin entry) to admins — menus
  /// RLS permits both. Enforces the same ≥3.5%-below member-price rule as Add.
  Future<void> _showEditPriceDialog(
    BuildContext context,
    MenuItem item,
    String restaurantId,
  ) async {
    // Edit the restaurant's OWN price (= the cost the driver pays). The
    // customer price is derived = cost × (1 + markup%) by a DB trigger. Fall
    // back to the customer price for legacy items that have no cost yet.
    final priceCtl = TextEditingController(
        text: (item.costPrice ?? item.price).toStringAsFixed(2));
    final discountCtl = TextEditingController(
      text: (item.discount ?? 0) > 0
          ? item.discount!.toStringAsFixed(0)
          : '',
    );
    final memberCtl = TextEditingController(
      text: item.hotBitePlusPrice != null && item.hotBitePlusPrice! > 0
          ? item.hotBitePlusPrice!.toStringAsFixed(2)
          : '',
    );
    final formKey = GlobalKey<FormState>();
    final days = {...item.availableWeekdays};

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit — ${item.name}'),
        content: StatefulBuilder(builder: (ctx, setD) => SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: priceCtl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setD(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Regular price',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter price';
                    if (double.tryParse(v.trim()) == null) {
                      return 'Enter a valid price';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: discountCtl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setD(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Discount % (optional)',
                    prefixIcon: Icon(Icons.percent),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final d = double.tryParse(v.trim());
                    if (d == null || d < 0 || d > 100) {
                      return 'Enter 0–100';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: memberCtl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setD(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Store member price (what you receive)',
                    prefixIcon: Icon(Icons.workspace_premium_rounded,
                        color: Color(0xFFFF5A1F)),
                    helperText:
                        'The amount you agree to receive for a member sale. Must be at least 3.5% below the regular price. HotBite splits the saving with the member.',
                    helperMaxLines: 3,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final m = double.tryParse(v.trim());
                    if (m == null) return 'Enter a valid amount';
                    final regular = double.tryParse(priceCtl.text.trim()) ?? 0;
                    if (regular > 0 && m > regular * 0.965) {
                      return 'Member price must be at least 3.5% below the regular price';
                    }
                    return null;
                  },
                ),
                _memberSplitPreview(priceCtl.text, discountCtl.text, memberCtl.text),
                const SizedBox(height: 12),
                const Divider(),
                _WeekdaySelector(
                  selected: days,
                  onChanged: (s) => setD(() {
                    days
                      ..clear()
                      ..addAll(s);
                  }),
                ),
              ],
            ),
          ),
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved != true) return;

    try {
      final menuService = ref.read(menuServiceProvider);
      final memberText = memberCtl.text.trim();
      await menuService.updateMenuItem(
        menuItemId: item.id,
        // Entered value is the restaurant's cost; trigger derives customer price.
        costPrice: double.parse(priceCtl.text.trim()),
        discount: discountCtl.text.trim().isNotEmpty
            ? double.parse(discountCtl.text.trim())
            : 0,
        hotBitePlusPrice:
            memberText.isNotEmpty ? double.tryParse(memberText) : null,
        clearHotBitePlusPrice: memberText.isEmpty,
        availableWeekdays: days.toList()..sort(),
        updateWeekdays: true,
      );
      ref.invalidate(restaurantMenuManagementProvider(restaurantId));
      if (context.mounted) {
        AppSnackbar.success(context, 'Prices updated.');
      }
    } catch (e) {
      if (context.mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }
}

class _AddMenuItemDialog extends StatefulWidget {
  final String restaurantId;
  final VoidCallback onItemAdded;
  final MenuService menuService;
  final List<String> existingCategories;
  final String? presetCategory;
  final String dialogTitle;

  const _AddMenuItemDialog({
    required this.restaurantId,
    required this.onItemAdded,
    required this.menuService,
    this.existingCategories = const [],
    this.presetCategory,
    this.dialogTitle = 'Add Menu Item',
  });

  @override
  State<_AddMenuItemDialog> createState() => _AddMenuItemDialogState();
}

class _AddMenuItemDialogState extends State<_AddMenuItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _memberPriceController = TextEditingController();
  final _categoryController = TextEditingController();
  String? _selectedCategory;
  bool _isNewCategory = false;
  double _discount = 0;
  bool _isAdding = false;
  File? _pickedImage;
  final Set<int> _availableWeekdays = {};

  @override
  void initState() {
    super.initState();
    final preset = widget.presetCategory;
    if (preset != null && preset.isNotEmpty) {
      if (widget.existingCategories.contains(preset)) {
        _selectedCategory = preset;
        _isNewCategory = false;
      } else {
        _isNewCategory = true;
        _categoryController.text = preset;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _memberPriceController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    if (picked != null) {
      setState(() => _pickedImage = File(picked.path));
    }
  }

  Future<String?> _uploadImage() async {
    if (_pickedImage == null) return null;
    final bytes = await _pickedImage!.readAsBytes();
    final fileName =
        'menu-items/${widget.restaurantId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await Supabase.instance.client.storage
        .from('profile-photos')
        .uploadBinary(
          fileName,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );
    return Supabase.instance.client.storage
        .from('profile-photos')
        .getPublicUrl(fileName);
  }

  Future<void> _addMenuItem() async {
    if (!_formKey.currentState!.validate()) return;

    final category = _isNewCategory
        ? _categoryController.text.trim()
        : _selectedCategory;
    if (category == null || category.isEmpty) return;

    setState(() => _isAdding = true);

    try {
      // Upload image if selected (non-blocking — item still saves without image)
      String? imageUrl;
      if (_pickedImage != null) {
        try {
          imageUrl = await _uploadImage();
        } catch (_) {
          // Image upload failed — continue without image
          if (kDebugMode)
            debugPrint('Image upload failed, saving item without image');
        }
      }

      await widget.menuService.addMenuItem(
        restaurantId: widget.restaurantId,
        name: _nameController.text.trim(),
        // The entered price is the restaurant's cost (what the driver pays);
        // a DB trigger derives the customer price = cost × (1 + markup%).
        price: double.parse(_priceController.text.trim()),
        costPrice: double.parse(_priceController.text.trim()),
        category: category,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        discount: _discount > 0 ? _discount : null,
        hotBitePlusPrice: _memberPriceController.text.trim().isNotEmpty
            ? double.tryParse(_memberPriceController.text.trim())
            : null,
        imageUrl: imageUrl,
        availableWeekdays: _availableWeekdays.toList()..sort(),
      );

      widget.onItemAdded();

      if (mounted) {
        Navigator.of(context).pop();
        AppSnackbar.success(context, 'Menu item added!');
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isAdding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.dialogTitle),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Item Name',
                    prefixIcon: Icon(Icons.fastfood),
                  ),
                  validator: (value) {
                    if (value?.isEmpty ?? true) {
                      return 'Please enter item name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    prefixIcon: Icon(Icons.description),
                  ),
                  minLines: 2,
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _priceController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Price',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  validator: (value) {
                    if (value?.isEmpty ?? true) {
                      return 'Please enter price';
                    }
                    if (double.tryParse(value!) == null) {
                      return 'Please enter valid price';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                // Optional HotBite+ member price. This is the amount the store
                // agrees to RECEIVE for a member sale (store payout). HotBite
                // splits the difference from the regular price with the member.
                TextFormField(
                  controller: _memberPriceController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Store member price (what you receive)',
                    prefixIcon: Icon(Icons.workspace_premium_rounded,
                        color: Color(0xFFFF5A1F)),
                    helperText:
                        'The amount you agree to receive for a member sale. Must be at least 3.5% below the regular price. HotBite splits the saving with the member.',
                    helperMaxLines: 3,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final v = double.tryParse(value.trim());
                    if (v == null) return 'Enter a valid amount';
                    final regular =
                        double.tryParse(_priceController.text.trim()) ?? 0;
                    if (regular > 0 && v > regular * 0.965) {
                      return 'Member price must be at least 3.5% below the regular price';
                    }
                    return null;
                  },
                ),
                _memberSplitPreview(
                  _priceController.text,
                  _discount > 0 ? _discount.toStringAsFixed(0) : '',
                  _memberPriceController.text,
                ),
                const SizedBox(height: 12),
                if (!_isNewCategory)
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      prefixIcon: Icon(Icons.category),
                      helperText:
                          'Pick a standard category so customers find this dish on the home screen.',
                      helperMaxLines: 2,
                    ),
                    items: [
                      // Merge restaurant's existing categories with the
                      // canonical home-screen categories so meals get tagged
                      // with names customers can browse to.
                      ...{
                        ...widget.existingCategories,
                        ...AppConstants.homeFoodCategoryNames,
                      }.map(
                        (cat) => DropdownMenuItem(value: cat, child: Text(cat)),
                      ),
                      const DropdownMenuItem(
                        value: '__new__',
                        child: Text('+ New Category'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == '__new__') {
                        setState(() {
                          _isNewCategory = true;
                          _selectedCategory = null;
                        });
                      } else {
                        setState(() => _selectedCategory = value);
                      }
                    },
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please select a category';
                      }
                      return null;
                    },
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _categoryController,
                          decoration: const InputDecoration(
                            labelText: 'New Category',
                            prefixIcon: Icon(Icons.category),
                          ),
                          validator: (value) {
                            if (_isNewCategory) {
                              if (value?.isEmpty ?? true) {
                                return 'Please enter category';
                              }
                            }
                            return null;
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Pick existing category',
                        onPressed: () {
                          setState(() {
                            _isNewCategory = false;
                            _categoryController.clear();
                          });
                        },
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                // Image picker
                GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    height: 140,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: _pickedImage != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              _pickedImage!,
                              height: 140,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_a_photo_rounded,
                                size: 36,
                                color: Colors.grey[700],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tap to add photo',
                                style: TextStyle(
                                  color: Colors.grey[700],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        label: '${_discount.toStringAsFixed(0)}%',
                        value: _discount,
                        onChanged: (value) {
                          setState(() {
                            _discount = value;
                          });
                        },
                        min: 0,
                        max: 50,
                      ),
                    ),
                    Text('${_discount.toStringAsFixed(0)}%'),
                  ],
                ),
                const SizedBox(height: 8),
                _WeekdaySelector(
                  selected: _availableWeekdays,
                  onChanged: (s) => setState(() {
                    _availableWeekdays
                      ..clear()
                      ..addAll(s);
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isAdding ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _isAdding ? null : _addMenuItem,
          child: _isAdding
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Add'),
        ),
      ],
    );
  }
}

/// Day-of-week availability selector. Postgres DOW: Sun=0..Sat=6.
/// No days selected = available every day.
class _WeekdaySelector extends StatelessWidget {
  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  const _WeekdaySelector({required this.selected, required this.onChanged});

  static const _labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Available days',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                selected.isEmpty ? '(every day)' : '',
                style: TextStyle(color: Colors.grey[600], fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: List.generate(7, (i) {
            final on = selected.contains(i);
            return FilterChip(
              label: Text(_labels[i]),
              selected: on,
              onSelected: (v) {
                final next = {...selected};
                if (v) {
                  next.add(i);
                } else {
                  next.remove(i);
                }
                onChanged(next);
              },
            );
          }),
        ),
        if (selected.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Only shown to customers on the selected days.',
              style: TextStyle(color: Colors.grey[600], fontSize: 11),
            ),
          ),
      ],
    );
  }
}

class _ManageSidesDialog extends StatefulWidget {
  final MenuItem menuItem;
  final MenuService menuService;
  final VoidCallback onChanged;
  final String initialSideType;

  const _ManageSidesDialog({
    required this.menuItem,
    required this.menuService,
    required this.onChanged,
    this.initialSideType = 'side',
  });

  @override
  State<_ManageSidesDialog> createState() => _ManageSidesDialogState();
}

class _ManageSidesDialogState extends State<_ManageSidesDialog> {
  late List<MenuItemSide> _sides;
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  late String _newSideType;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _sides = List.from(widget.menuItem.sides ?? []);
    _newSideType = widget.initialSideType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _addSide() async {
    final name = _nameController.text.trim();
    final priceText = _priceController.text.trim();
    if (name.isEmpty) {
      AppSnackbar.error(context, 'Enter a name for the side.');
      return;
    }
    if (priceText.isEmpty) {
      AppSnackbar.error(context, 'Enter a price (use 0 for free).');
      return;
    }
    final price = double.tryParse(priceText);
    if (price == null) {
      AppSnackbar.error(context, 'Price must be a number.');
      return;
    }

    setState(() => _adding = true);
    try {
      final side = await widget.menuService.addSide(
        menuItemId: widget.menuItem.id,
        name: name,
        price: price,
        sideType: _newSideType,
      );
      setState(() {
        _sides.add(side);
        _nameController.clear();
        _priceController.clear();
        // Keep _newSideType so the user can quickly add another of the same type.
      });
      widget.onChanged();
      if (mounted) AppSnackbar.success(context, 'Side added.');
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _deleteSide(MenuItemSide side) async {
    try {
      await widget.menuService.deleteSide(side.id);
      setState(() => _sides.removeWhere((s) => s.id == side.id));
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  Future<void> _toggleAvailability(MenuItemSide side) async {
    try {
      final updated = await widget.menuService.updateSide(
        sideId: side.id,
        isAvailable: !side.isAvailable,
      );
      setState(() {
        final i = _sides.indexWhere((s) => s.id == side.id);
        if (i != -1) _sides[i] = updated;
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Future<void> _editSide(MenuItemSide side) async {
    final nameCtl = TextEditingController(text: side.name);
    final priceCtl = TextEditingController(text: side.price.toStringAsFixed(2));
    String editType = side.sideType;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Edit Side'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtl,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: priceCtl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Price'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'side',
                    label: Text('Side'),
                    icon: Icon(Icons.lunch_dining_outlined),
                  ),
                  ButtonSegment(
                    value: 'drink',
                    label: Text('Drink'),
                    icon: Icon(Icons.local_drink_outlined),
                  ),
                ],
                selected: {editType},
                onSelectionChanged: (s) => setLocal(() => editType = s.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != true) return;

    final newName = nameCtl.text.trim();
    final newPrice = double.tryParse(priceCtl.text.trim());
    if (newName.isEmpty || newPrice == null) {
      if (mounted) AppSnackbar.error(context, 'Invalid name or price');
      return;
    }
    try {
      final updated = await widget.menuService.updateSide(
        sideId: side.id,
        name: newName,
        price: newPrice,
        sideType: editType,
      );
      setState(() {
        final i = _sides.indexWhere((s) => s.id == side.id);
        if (i != -1) _sides[i] = updated;
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Sides for ${widget.menuItem.name}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_sides.isNotEmpty)
                ..._sides.map(
                  (side) => Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            side.sideType == 'drink'
                                ? Icons.local_drink_outlined
                                : Icons.lunch_dining_outlined,
                            color: side.sideType == 'drink'
                                ? Colors.blue
                                : Colors.orange,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  side.name,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    decoration: side.isAvailable
                                        ? null
                                        : TextDecoration.lineThrough,
                                    color: side.isAvailable
                                        ? null
                                        : Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${side.sideType == 'drink' ? 'Drink' : 'Side'} • '
                                  '${AppConstants.currencySymbol}${side.price.toStringAsFixed(2)}'
                                  '${side.isAvailable ? '' : ' • Unavailable'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Transform.scale(
                            scale: 0.8,
                            child: Switch(
                              value: side.isAvailable,
                              onChanged: (_) => _toggleAvailability(side),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.edit, size: 18),
                            tooltip: 'Edit',
                            onPressed: () => _editSide(side),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.delete,
                              size: 18,
                              color: Colors.red,
                            ),
                            tooltip: 'Delete',
                            onPressed: () => _deleteSide(side),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No sides yet'),
                ),
              const Divider(),
              const Text(
                'Add a new side',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Side name',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _priceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Price',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text(
                    'Type:',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'side',
                          label: Text('Side'),
                          icon: Icon(Icons.lunch_dining_outlined),
                        ),
                        ButtonSegment(
                          value: 'drink',
                          label: Text('Drink'),
                          icon: Icon(Icons.local_drink_outlined),
                        ),
                      ],
                      selected: {_newSideType},
                      onSelectionChanged: (s) =>
                          setState(() => _newSideType = s.first),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Sides are optional add-ons customers can choose at checkout.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _adding ? null : _addSide,
                  icon: _adding
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add),
                  label: const Text('Add Side'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _PickMenuItemDialog extends StatelessWidget {
  final String title;
  final List<MenuItem> items;

  const _PickMenuItemDialog({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    // Group items by category for a clearer dropdown / list.
    final grouped = <String, List<MenuItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }
    final categories = grouped.keys.toList()..sort();

    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final cat in categories) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                  child: Text(
                    cat,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.black54,
                      fontSize: 12,
                    ),
                  ),
                ),
                ...grouped[cat]!.map(
                  (item) => ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.fastfood,
                      color: Colors.deepPurple,
                    ),
                    title: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${AppConstants.currencySymbol}${item.price.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () => Navigator.of(context).pop(item),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _SidesDrinksChips extends StatelessWidget {
  final List<MenuItemSide> sides;
  const _SidesDrinksChips({required this.sides});

  @override
  Widget build(BuildContext context) {
    final sideItems = sides.where((s) => s.sideType != 'drink').toList();
    final drinkItems = sides.where((s) => s.sideType == 'drink').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Summary chip row
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            if (sideItems.isNotEmpty)
              _summaryChip(
                icon: Icons.lunch_dining_outlined,
                label:
                    '${sideItems.length} side${sideItems.length == 1 ? '' : 's'}',
                bg: Colors.orange.withValues(alpha: 0.12),
                fg: Colors.orange.shade800,
              ),
            if (drinkItems.isNotEmpty)
              _summaryChip(
                icon: Icons.local_drink_outlined,
                label:
                    '${drinkItems.length} drink${drinkItems.length == 1 ? '' : 's'}',
                bg: Colors.blue.withValues(alpha: 0.12),
                fg: Colors.blue.shade800,
              ),
          ],
        ),
        const SizedBox(height: 4),
        // Detailed name + price chips for each attached side / drink
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            ...sideItems.map(
              (s) => _itemChip(
                icon: Icons.lunch_dining_outlined,
                side: s,
                bg: Colors.orange.withValues(alpha: 0.08),
                fg: Colors.orange.shade900,
              ),
            ),
            ...drinkItems.map(
              (s) => _itemChip(
                icon: Icons.local_drink_outlined,
                side: s,
                bg: Colors.blue.withValues(alpha: 0.08),
                fg: Colors.blue.shade900,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _summaryChip({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemChip({
    required IconData icon,
    required MenuItemSide side,
    required Color bg,
    required Color fg,
  }) {
    final priceText = side.price > 0
        ? ' +${AppConstants.currencySymbol}${side.price.toStringAsFixed(2)}'
        : '';
    final hidden = !side.isAvailable;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: hidden ? Colors.grey.withValues(alpha: 0.15) : bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hidden ? Colors.grey.shade400 : fg.withValues(alpha: 0.25),
          width: 0.6,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: hidden ? Colors.grey.shade700 : fg),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              '${side.name}$priceText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: hidden ? Colors.grey.shade700 : fg,
                decoration: hidden ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
