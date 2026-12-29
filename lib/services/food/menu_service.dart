import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_constants.dart';
import '../../models/catalog/menu_model.dart';
import '../../utils/app_logger.dart';

class MenuService {
  final SupabaseClient _supabaseClient;

  MenuService(this._supabaseClient);

  static String _sanitizeQuery(String q) =>
      q.replaceAll(RegExp(r'[%_(),.\\]'), '');

  // Get menu items for a restaurant
  Future<List<MenuItem>> getMenuByRestaurant(String restaurantId) async {
    return _fetchMenuByRestaurant(restaurantId, includeUnavailable: false);
  }

  // Get every menu item for a restaurant (including unavailable) — used by the
  // restaurant management screen so owners can still see and edit hidden items.
  Future<List<MenuItem>> getAllMenuByRestaurant(String restaurantId) async {
    return _fetchMenuByRestaurant(restaurantId, includeUnavailable: true);
  }

  Future<List<MenuItem>> _fetchMenuByRestaurant(
    String restaurantId, {
    required bool includeUnavailable,
  }) async {
    try {
      AppLogger.info(
        'Fetching menu for restaurant: $restaurantId (includeUnavailable=$includeUnavailable)',
      );

      // List query is intentionally lightweight: it embeds sides (shown as chips
      // on the card) but NOT option groups/choices, which can be hundreds of rows
      // for a big menu (e.g. KFC ≈ 129 kB → most of it option choices). Those are
      // lazy-loaded per item when the detail sheet is opened
      // (see getMenuItemWithOptions), so the menu list loads fast.
      var query = _supabaseClient
          .from(AppConstants.tableMenus)
          .select(
            '*, ${AppConstants.tableMenuItemSides}(*)',
          )
          .eq('restaurant_id', restaurantId);
      if (!includeUnavailable) {
        query = query.eq('is_available', true);
      }
      final response = await query.order('category');

      final items = (response as List).map((row) {
        final sidesJson = row[AppConstants.tableMenuItemSides] as List? ?? [];
        return MenuItem.fromJson({...row, 'sides': sidesJson});
      }).toList();

      AppLogger.info('Fetched ${items.length} menu items');
      return items;
    } catch (e) {
      AppLogger.error('Error fetching menu: $e');
      rethrow;
    }
  }

  /// Full menu for a restaurant WITH every item's sides AND option groups in a
  /// single query. The web storefront uses this so customizable items (sizes,
  /// add-ons) can be selected inline — the mobile list fetches options lazily
  /// per-tap, which the web has no equivalent sheet-open hook for.
  Future<List<MenuItem>> getMenuByRestaurantFull(String restaurantId) async {
    try {
      final response = await _supabaseClient
          .from(AppConstants.tableMenus)
          .select(
            '*, ${AppConstants.tableMenuItemSides}(*), menu_option_groups(*, menu_option_choices(*))',
          )
          .eq('restaurant_id', restaurantId)
          .eq('is_available', true)
          .order('category');
      final items = (response as List).map((row) {
        final sidesJson = row[AppConstants.tableMenuItemSides] as List? ?? [];
        return MenuItem.fromJson({...row, 'sides': sidesJson});
      }).toList();
      AppLogger.info('Fetched ${items.length} menu items (with options)');
      return items;
    } catch (e) {
      AppLogger.error('Error fetching full menu: $e');
      rethrow;
    }
  }

  // Session cache of items WITH their full options, keyed by item id. Populated
  // either lazily (first tap) or in bulk via [prefetchMenuOptions], so opening
  // the detail sheet is instant instead of a per-tap network round-trip.
  static final Map<String, MenuItem> _optionsCache = {};

  /// Clear the options cache for one restaurant (or all). Call after an edit so
  /// customers don't keep a stale option set in the same session.
  static void clearOptionsCache({String? restaurantId}) {
    if (restaurantId == null) {
      _optionsCache.clear();
    } else {
      _optionsCache
          .removeWhere((_, item) => item.restaurantId == restaurantId);
    }
  }

  // Full menu item WITH its sides + option groups + choices — used when the
  // detail sheet opens, so the menu list query can stay lightweight.
  Future<MenuItem?> getMenuItemWithOptions(String menuItemId) async {
    final cached = _optionsCache[menuItemId];
    if (cached != null) return cached;
    try {
      final res = await _supabaseClient
          .from(AppConstants.tableMenus)
          .select(
            '*, ${AppConstants.tableMenuItemSides}(*), menu_option_groups(*, menu_option_choices(*))',
          )
          .eq('id', menuItemId)
          .maybeSingle();
      if (res == null) return null;
      final sidesJson = res[AppConstants.tableMenuItemSides] as List? ?? [];
      final item = MenuItem.fromJson({...res, 'sides': sidesJson});
      _optionsCache[item.id] = item;
      return item;
    } catch (e) {
      AppLogger.error('Error fetching menu item with options: $e');
      return null;
    }
  }

  /// Prefetch every available item (with full options) for a restaurant in ONE
  /// request and cache them by id, so tapping any item opens the detail sheet
  /// instantly. Fire-and-forget: call it when the menu screen opens. Safe to
  /// call repeatedly — it's a no-op cost once cached (cheap vs. per-tap waits).
  Future<void> prefetchMenuOptions(String restaurantId) async {
    try {
      final rows = await _supabaseClient
          .from(AppConstants.tableMenus)
          .select(
            '*, ${AppConstants.tableMenuItemSides}(*), menu_option_groups(*, menu_option_choices(*))',
          )
          .eq('restaurant_id', restaurantId)
          .eq('is_available', true);
      for (final row in (rows as List)) {
        final sidesJson =
            (row as Map)[AppConstants.tableMenuItemSides] as List? ?? [];
        final item = MenuItem.fromJson({...row, 'sides': sidesJson});
        _optionsCache[item.id] = item;
      }
      AppLogger.info('Prefetched options for ${(rows).length} items');
    } catch (e) {
      AppLogger.error('Error prefetching menu options: $e');
    }
  }

  // Get menu item by ID
  Future<MenuItem?> getMenuItemById(String menuItemId) async {
    try {
      AppLogger.info('Fetching menu item: $menuItemId');

      final response = await _supabaseClient
          .from(AppConstants.tableMenus)
          .select()
          .eq('id', menuItemId)
          .single();

      final item = MenuItem.fromJson(response);
      AppLogger.info('Menu item fetched successfully');
      return item;
    } catch (e) {
      AppLogger.error('Error fetching menu item: $e');
      return null;
    }
  }

  // Search menu items
  Future<List<MenuItem>> searchMenuItems(String query) async {
    try {
      AppLogger.info('Searching menu items: $query');

      // Inner-join restaurants so items from a closed/unverified restaurant are
      // excluded at the DB layer — a customer must never see an item they can't
      // actually order. Grocery stores and grocery-typed products are also
      // excluded: this is food/restaurant search, and grocery has its own
      // browse surface (matches search_menu_items / get_recommendations RPCs).
      final response = await _supabaseClient
          .from(AppConstants.tableMenus)
          .select('*, restaurants!inner(is_open, is_verified, store_type)')
          .or(
            'name.ilike.%${_sanitizeQuery(query)}%,'
            'description.ilike.%${_sanitizeQuery(query)}%,'
            'category.ilike.%${_sanitizeQuery(query)}%',
          )
          .eq('is_available', true)
          .eq('restaurants.is_open', true)
          .eq('restaurants.is_verified', true)
          .neq('restaurants.store_type', 'grocery')
          .neq('restaurants.store_type', 'pharmacy')
          .or('product_type.is.null,product_type.neq.grocery');

      final items = (response as List)
          .map((item) => MenuItem.fromJson(item))
          .toList();

      AppLogger.info('Found ${items.length} menu items');
      return items;
    } catch (e) {
      AppLogger.error('Error searching menu items: $e');
      rethrow;
    }
  }

  // Get menu items by category
  Future<List<MenuItem>> getMenuItemsByCategory(
    String restaurantId,
    String category,
  ) async {
    try {
      AppLogger.info('Fetching menu items by category: $category');

      final response = await _supabaseClient
          .from(AppConstants.tableMenus)
          .select()
          .eq('restaurant_id', restaurantId)
          .eq('category', category)
          .eq('is_available', true);

      final items = (response as List)
          .map((item) => MenuItem.fromJson(item))
          .toList();

      AppLogger.info('Fetched ${items.length} items in category: $category');
      return items;
    } catch (e) {
      AppLogger.error('Error fetching menu items by category: $e');
      rethrow;
    }
  }

  // Current weekday in Jamaica (UTC-5, no DST) as Postgres DOW: Sun=0..Sat=6.
  int _jamaicaDow() {
    final jam = DateTime.now().toUtc().subtract(const Duration(hours: 5));
    return jam.weekday % 7; // Dart: Mon=1..Sun=7 -> Sun=0..Sat=6
  }

  // Add menu item (for restaurant owners)
  Future<MenuItem?> addMenuItem({
    required String restaurantId,
    required String name,
    required double price,
    required String category,
    String? description,
    String? imageUrl,
    double? discount,
    double? hotBitePlusPrice,
    List<String>? tags,
    int? preparationTime,
    List<int>? availableWeekdays,
    // The restaurant's own price (driver pays this). When set, a DB trigger
    // derives the customer `price` = cost × (1 + markup%).
    double? costPrice,
  }) async {
    try {
      AppLogger.info('Adding menu item: $name');

      final days = (availableWeekdays == null || availableWeekdays.isEmpty)
          ? null
          : availableWeekdays;

      final response = await _supabaseClient
          .from(AppConstants.tableMenus)
          .insert({
            'restaurant_id': restaurantId,
            'name': name,
            'price': price,
            if (costPrice != null) 'cost_price': costPrice,
            'category': category,
            'description': description,
            'image_url': imageUrl,
            // When scheduled, reflect today's availability right away; the daily
            // cron keeps it in sync afterwards.
            'is_available': days == null ? true : days.contains(_jamaicaDow()),
            'discount': discount,
            'hotbite_plus_price': hotBitePlusPrice,
            'tags': tags,
            'preparation_time': preparationTime,
            'available_weekdays': days,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      final item = MenuItem.fromJson(response);
      AppLogger.info('Menu item added successfully');
      return item;
    } catch (e) {
      AppLogger.error('Error adding menu item: $e');
      rethrow;
    }
  }

  // Update menu item
  Future<MenuItem?> updateMenuItem({
    required String menuItemId,
    String? name,
    double? price,
    String? description,
    String? imageUrl,
    bool? isAvailable,
    double? discount,
    int? preparationTime,
    double? hotBitePlusPrice,
    bool clearHotBitePlusPrice = false,
    List<int>? availableWeekdays,
    bool updateWeekdays = false,
    // Restaurant's own price (driver pays). A DB trigger re-derives the
    // customer price = cost × (1 + markup%).
    double? costPrice,
  }) async {
    try {
      AppLogger.info('Updating menu item: $menuItemId');

      final updateData = <String, dynamic>{
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (updateWeekdays) {
        final days = (availableWeekdays == null || availableWeekdays.isEmpty)
            ? null
            : availableWeekdays;
        updateData['available_weekdays'] = days;
        // Reflect today's availability immediately; cron maintains it daily.
        updateData['is_available'] =
            days == null ? true : days.contains(_jamaicaDow());
      }

      if (name != null) updateData['name'] = name;
      if (price != null) updateData['price'] = price;
      if (costPrice != null) updateData['cost_price'] = costPrice;
      if (description != null) updateData['description'] = description;
      if (imageUrl != null) updateData['image_url'] = imageUrl;
      if (isAvailable != null) updateData['is_available'] = isAvailable;
      if (discount != null) updateData['discount'] = discount;
      if (clearHotBitePlusPrice) {
        updateData['hotbite_plus_price'] = null;
      } else if (hotBitePlusPrice != null) {
        updateData['hotbite_plus_price'] = hotBitePlusPrice;
      }
      if (preparationTime != null) {
        updateData['preparation_time'] = preparationTime;
      }

      final response = await _supabaseClient
          .from(AppConstants.tableMenus)
          .update(updateData)
          .eq('id', menuItemId)
          .select()
          .single();

      final item = MenuItem.fromJson(response);
      AppLogger.info('Menu item updated successfully');
      return item;
    } catch (e) {
      AppLogger.error('Error updating menu item: $e');
      rethrow;
    }
  }

  // Delete menu item
  Future<void> deleteMenuItem(String menuItemId) async {
    try {
      AppLogger.info('Deleting menu item: $menuItemId');

      await _supabaseClient
          .from(AppConstants.tableMenus)
          .delete()
          .eq('id', menuItemId);

      AppLogger.info('Menu item deleted successfully');
    } catch (e) {
      AppLogger.error('Error deleting menu item: $e');
      rethrow;
    }
  }

  // --- Side / Add-on management ---

  // Get sides for a menu item
  Future<List<MenuItemSide>> getSidesForMenuItem(String menuItemId) async {
    try {
      final response = await _supabaseClient
          .from(AppConstants.tableMenuItemSides)
          .select()
          .eq('menu_item_id', menuItemId)
          .order('name');
      return (response as List).map((s) => MenuItemSide.fromJson(s)).toList();
    } catch (e) {
      AppLogger.error('Error fetching sides: $e');
      rethrow;
    }
  }

  // Add a side to a menu item
  Future<MenuItemSide> addSide({
    required String menuItemId,
    required String name,
    required double price,
    String sideType = 'side',
  }) async {
    try {
      final response = await _supabaseClient
          .from(AppConstants.tableMenuItemSides)
          .insert({
            'menu_item_id': menuItemId,
            'name': name,
            'price': price,
            'is_available': true,
            'side_type': sideType,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();
      return MenuItemSide.fromJson(response);
    } catch (e) {
      AppLogger.error('Error adding side: $e');
      rethrow;
    }
  }

  // Delete a side
  Future<void> deleteSide(String sideId) async {
    try {
      await _supabaseClient
          .from(AppConstants.tableMenuItemSides)
          .delete()
          .eq('id', sideId);
    } catch (e) {
      AppLogger.error('Error deleting side: $e');
      rethrow;
    }
  }

  // Update an existing side (name, price, availability, type)
  Future<MenuItemSide> updateSide({
    required String sideId,
    String? name,
    double? price,
    bool? isAvailable,
    String? sideType,
  }) async {
    try {
      final updates = <String, dynamic>{};
      if (name != null) updates['name'] = name;
      if (price != null) updates['price'] = price;
      if (isAvailable != null) updates['is_available'] = isAvailable;
      if (sideType != null) updates['side_type'] = sideType;
      if (updates.isEmpty) {
        throw ArgumentError('updateSide called with no fields to update');
      }
      final response = await _supabaseClient
          .from(AppConstants.tableMenuItemSides)
          .update(updates)
          .eq('id', sideId)
          .select()
          .single();
      return MenuItemSide.fromJson(response);
    } catch (e) {
      AppLogger.error('Error updating side: $e');
      rethrow;
    }
  }
}
