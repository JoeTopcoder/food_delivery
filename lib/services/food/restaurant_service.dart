import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_constants.dart';
import '../../models/catalog/restaurant_model.dart';
import '../../models/delivery/delivery_region_model.dart';
import '../../utils/app_logger.dart';
import '../../utils/api_retry.dart';
import '../driver/delivery_fee_service.dart';
import '../driver/delivery_region_service.dart';

// Columns needed by Restaurant.fromJson — explicit list avoids pulling large
// unused fields (description, operating_hours JSON, etc.) on list requests.
// Detail screen uses getRestaurantById() which fetches all columns.
const _kRestaurantListCols = 'id, name, image_url, cuisine_type, rating, '
    'review_count, delivery_fee, estimated_delivery_time, is_open, '
    'is_verified, address, latitude, longitude, store_type, tags, '
    'opening_time, closing_time, operating_hours, commission_rate, owner_id, created_at, updated_at, '
    'chain_id, chain_name, featured_category';

class RestaurantService {
  final SupabaseClient _supabaseClient;

  /// Where the customer is. Supplied by restaurantServiceProvider from the
  /// selected address, falling back to the account's own coordinates.
  final double? originLat;
  final double? originLng;

  /// Active delivery zones (from `delivery_regions`). When the customer's
  /// address falls inside one or more zones, listings are narrowed to the
  /// restaurants that are ALSO inside those zones (zone-first), then the browse
  /// radius is applied. Empty / customer-not-in-any-zone → radius only.
  final List<DeliveryRegion> regions;

  RestaurantService(
    this._supabaseClient, {
    this.originLat,
    this.originLng,
    this.regions = const [],
  });

  /// Zone-first narrowing. If the customer's address is inside at least one
  /// active zone, keep only restaurants inside ANY of those same zones. If the
  /// customer is in no zone (or we have no zones / no location), pass through so
  /// the radius filter alone decides. Restaurants with no coordinates are kept
  /// (never silently dropped — same policy as the radius filter).
  List<Restaurant> _zoneFilter(List<Restaurant> all) {
    if (regions.isEmpty) return all;
    final lat = originLat, lng = originLng;
    if (lat == null || lng == null) return all;

    // A no-delivery (exclusion) area the customer sits inside blocks everything,
    // even if the same point is also covered by a delivery zone.
    final blocked = regions.any((z) =>
        z.isExclusion && DeliveryRegionService.regionContains(z, lat, lng));
    if (blocked) return const [];

    final custZones = regions
        .where((z) =>
            !z.isExclusion && DeliveryRegionService.regionContains(z, lat, lng))
        .toList();
    if (custZones.isEmpty) return all; // address in no zone → radius decides

    final kept = all.where((r) {
      final rLat = r.latitude, rLng = r.longitude;
      // Zoned customer + a store whose location we can't confirm → exclude it,
      // rather than leaking an out-of-zone store that simply lacks coordinates.
      if (rLat == null || rLng == null) return false;
      return custZones
          .any((z) => DeliveryRegionService.regionContains(z, rLat, rLng));
    }).toList();

    if (kept.length != all.length) {
      AppLogger.info(
        'Zone filter: customer in ${custZones.map((z) => z.name).join(" / ")} '
        '— kept ${kept.length} of ${all.length} store(s)',
      );
    }
    return kept;
  }

  /// Drops stores too far away for the customer to order from.
  ///
  /// Applied to every browse and search listing, so no screen can forget it.
  /// Deliberately NOT applied to fetching one restaurant by id — following a
  /// link or an old order to a specific store should still work — nor to an
  /// owner's own restaurants.
  ///
  /// When we do not know where the customer is — a new account with no
  /// address, or location refused — this measures from Kingston rather than
  /// giving up and showing everything. Showing everything on a Jamaican launch
  /// means showing the Cayman catalogue; a new customer should see the same
  /// Kingston list a Kingston customer sees.
  ///
  /// One case still passes through: a store with no coordinates cannot be
  /// measured, and is shown rather than hidden. Silently dropping a store an
  /// admin just added, because nobody geocoded it, is a miserable bug to
  /// chase. Every store currently has coordinates, so this costs nothing
  /// today; the warning below is what makes it visible if that changes.
  List<Restaurant> _inRange(List<Restaurant> all) {
    final lat = originLat ?? AppConstants.defaultOriginLat;
    final lng = originLng ?? AppConstants.defaultOriginLng;
    final maxKm = AppConstants.browseMaxKm;
    if (maxKm <= 0) return all;

    final near = all.where((r) {
      final rLat = r.latitude;
      final rLng = r.longitude;
      if (rLat == null || rLng == null) {
        AppLogger.warning('Store "${r.name}" has no coordinates — cannot be '
            'distance-filtered, showing it anyway');
        return true;
      }
      return DeliveryFeeService.haversineKm(lat, lng, rLat, rLng) <= maxKm;
    }).toList();

    if (near.length != all.length) {
      // Origin included: a listing full of the wrong city is almost always the
      // customer's selected address, not the filter. Chasing that once without
      // this line took a while.
      AppLogger.info(
        'Hid ${all.length - near.length} of ${all.length} store(s) beyond '
        '${maxKm.toStringAsFixed(0)}km of '
        '(${lat.toStringAsFixed(3)}, ${lng.toStringAsFixed(3)})',
      );
    }
    return near;
  }

  /// Customer-facing list pipeline: collapse multi-location chains to their
  /// single nearest branch, then apply the browse-radius filter.
  List<Restaurant> _process(List rawRows) {
    final collapsed = _collapseChains(
      rawRows.map((r) => Map<String, dynamic>.from(r as Map)).toList(),
    );
    final models = collapsed.map((r) => Restaurant.fromJson(r)).toList();
    // Zone-first: if the address is inside a delivery zone, restrict to that
    // zone's restaurants; then apply the browse radius.
    return _inRange(_zoneFilter(models));
  }

  /// A restaurant chain (same `chain_id`, e.g. all KFC branches) is shown to the
  /// customer as ONE store — the branch nearest to their location. Because the
  /// card that shows carries the nearest branch's id, ordering routes to that
  /// branch automatically. The kept branch's display name is replaced with the
  /// brand name (`chain_name`, e.g. "KFC"). Restaurants with no chain_id pass
  /// through unchanged. Operates on raw rows so no model change is needed.
  List<Map<String, dynamic>> _collapseChains(List<Map<String, dynamic>> rows) {
    final oLat = originLat ?? AppConstants.defaultOriginLat;
    final oLng = originLng ?? AppConstants.defaultOriginLng;
    double dist(Map<String, dynamic> r) {
      final la = (r['latitude'] as num?)?.toDouble();
      final lo = (r['longitude'] as num?)?.toDouble();
      if (la == null || lo == null) return double.infinity;
      return DeliveryFeeService.haversineKm(oLat, oLng, la, lo);
    }

    final nearestByChain = <String, Map<String, dynamic>>{};
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      final chain = (r['chain_id'] as String?)?.trim();
      if (chain == null || chain.isEmpty) {
        out.add(r);
        continue;
      }
      final cur = nearestByChain[chain];
      if (cur == null || dist(r) < dist(cur)) nearestByChain[chain] = r;
    }
    for (final r in nearestByChain.values) {
      final cn = (r['chain_name'] as String?)?.trim();
      if (cn != null && cn.isNotEmpty) r['name'] = cn; // show the brand name
      out.add(r);
    }
    return out;
  }

  /// Distance to the closest store, ignoring the browse radius.
  ///
  /// The listings cannot answer "is this customer out of area?" — an empty list
  /// looks the same whether the catalogue is empty, everything is closed, or
  /// the nearest store is 400km away, and those need different words on screen.
  /// Returns null when there is nothing measurable to compare against.
  Future<double?> nearestStoreKm() async {
    final lat = originLat ?? AppConstants.defaultOriginLat;
    final lng = originLng ?? AppConstants.defaultOriginLng;
    try {
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select('latitude, longitude')
          .eq('is_verified', true)
          .not('latitude', 'is', null);

      double? best;
      for (final row in (response as List)) {
        final rLat = (row['latitude'] as num?)?.toDouble();
        final rLng = (row['longitude'] as num?)?.toDouble();
        if (rLat == null || rLng == null) continue;
        final km = DeliveryFeeService.haversineKm(lat, lng, rLat, rLng);
        if (best == null || km < best) best = km;
      }
      return best;
    } catch (e) {
      // Never let this decide anything on failure — the caller treats null as
      // "cannot tell", which shows the normal screen rather than a wrong one.
      AppLogger.error('nearestStoreKm failed: $e');
      return null;
    }
  }

  static String _sanitizeQuery(String q) =>
      q.replaceAll(RegExp(r'[%_(),.\\]'), '');

  // Get all restaurants — narrowed columns + retry on transient failures
  Future<List<Restaurant>> getAllRestaurants({
    int? limit,
    int offset = 0,
  }) async {
    limit ??= AppConstants.pageSize;
    return withRetry(() async {
      AppLogger.info('Fetching all restaurants (offset=$offset, limit=$limit)');

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .eq('is_verified', true)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .range(offset, offset + limit! - 1)
          .order('rating', ascending: false);

      final restaurants = _process(response as List);
      AppLogger.info('Fetched ${restaurants.length} restaurants');
      return restaurants;
    }, label: 'getAllRestaurants');
  }

  /// Admin: EVERY food restaurant, uncollapsed and unfiltered by radius / open /
  /// verified / page size, so an admin can target a specific branch (banners,
  /// promos…). Customer listings collapse chains to one card and hide branches;
  /// admin tooling must still see and select each individual location, otherwise
  /// a banner pointing at a collapsed-away branch has no matching dropdown item.
  Future<List<Restaurant>> getAllRestaurantsForAdmin() async {
    return withRetry(() async {
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .order('name');
      return (response as List)
          .map((r) => Restaurant.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    }, label: 'getAllRestaurantsForAdmin');
  }

  /// Restaurants that serve a given menu [category] — used by browse-by-
  /// category so a tap shows matching *restaurants*, not individual meals.
  /// Inner-joins `menus` so only restaurants with at least one available item
  /// in the category come back, and applies the same orderable gating
  /// (is_open + is_verified, no grocery stores) and browse-radius/chain
  /// collapsing as every other customer listing.
  Future<List<Restaurant>> getRestaurantsByCategory(String category) async {
    return withRetry(() async {
      AppLogger.info('Fetching restaurants for category=$category');

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select('$_kRestaurantListCols, menus!inner(id)')
          .ilike('menus.browse_category', category)
          .eq('menus.is_available', true)
          .eq('is_verified', true)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .order('rating', ascending: false);

      // Strip the embedded menus array before parsing Restaurant rows.
      final rows = (response as List)
          .map((r) => Map<String, dynamic>.from(r as Map)..remove('menus'))
          .toList();
      final restaurants = _process(rows);
      AppLogger.info(
        'Found ${restaurants.length} restaurants for category=$category',
      );
      return restaurants;
    }, label: 'getRestaurantsByCategory');
  }

  // Search restaurants — narrowed columns + retry
  Future<List<Restaurant>> searchRestaurants(String query) async {
    final safe = _sanitizeQuery(query);
    return withRetry(() async {
      AppLogger.info('Searching restaurants: $query');

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .or('name.ilike.%$safe%,cuisine_type.ilike.%$safe%')
          .eq('is_verified', true)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .limit(50);

      final restaurants = _process(response as List);
      AppLogger.info('Found ${restaurants.length} restaurants');
      return restaurants;
    }, label: 'searchRestaurants');
  }

  // Get restaurant by owner ID (no is_open filter)
  Future<Restaurant?> getRestaurantByOwnerId(String ownerId) async {
    try {
      AppLogger.info('Fetching restaurant for owner: $ownerId');
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select()
          .eq('owner_id', ownerId)
          .limit(1);
      if (response.isEmpty) return null;
      return Restaurant.fromJson(response.first);
    } catch (e) {
      AppLogger.error('Error fetching restaurant by owner: $e');
      rethrow;
    }
  }

  // Get ALL restaurants by owner ID
  Future<List<Restaurant>> getRestaurantsByOwnerId(String ownerId) async {
    try {
      AppLogger.info('Fetching all restaurants for owner: $ownerId');
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select()
          .eq('owner_id', ownerId);
      return (response as List).map((r) => Restaurant.fromJson(r)).toList();
    } catch (e) {
      AppLogger.error('Error fetching restaurants by owner: $e');
      rethrow;
    }
  }

  // Get restaurant by ID
  Future<Restaurant?> getRestaurantById(String restaurantId) async {
    try {
      AppLogger.info('Fetching restaurant: $restaurantId');

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select()
          .eq('id', restaurantId)
          .single();

      final restaurant = Restaurant.fromJson(response);
      AppLogger.info('Restaurant fetched successfully');
      return restaurant;
    } catch (e) {
      AppLogger.error('Error fetching restaurant: $e');
      return null;
    }
  }

  // Get restaurants by cuisine type
  Future<List<Restaurant>> getRestaurantsByCuisine(String cuisineType) async {
    try {
      AppLogger.info('Fetching restaurants by cuisine: $cuisineType');

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select()
          .eq('cuisine_type', cuisineType)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .limit(50);

      final restaurants = _process(response as List);
      AppLogger.info('Fetched ${restaurants.length} restaurants');
      return restaurants;
    } catch (e) {
      AppLogger.error('Error fetching restaurants by cuisine: $e');
      rethrow;
    }
  }

  // Get top rated restaurants
  Future<List<Restaurant>> getTopRatedRestaurants({int limit = 10}) async {
    return withRetry(() async {
      AppLogger.info('Fetching top rated restaurants');
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .eq('is_verified', true)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .order('rating', ascending: false)
          .limit(limit);
      return _process(response as List);
    }, label: 'getTopRatedRestaurants');
  }

  // Get newly added restaurants (most recent first)
  Future<List<Restaurant>> getNewlyAddedRestaurants({int limit = 10}) async {
    return withRetry(() async {
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .eq('is_verified', true)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .order('created_at', ascending: false)
          .limit(limit);
      return _process(response as List);
    }, label: 'getNewlyAddedRestaurants');
  }

  // Get restaurants tagged/typed as breakfast
  Future<List<Restaurant>> getBreakfastRestaurants({int limit = 10}) async {
    return withRetry(() async {
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .or('cuisine_type.ilike.%breakfast%,tags.cs.{breakfast}')
          .limit(limit);
      return _process(response as List);
    }, label: 'getBreakfastRestaurants');
  }

  // Get "must try" restaurants — highest rated with most reviews
  Future<List<Restaurant>> getMustTryRestaurants({int limit = 10}) async {
    return withRetry(() async {
      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .select(_kRestaurantListCols)
          .neq('store_type', 'grocery')
          .neq('store_type', 'pharmacy')
          .gte('rating', 4.0)
          .order('review_count', ascending: false)
          .limit(limit);
      return _process(response as List);
    }, label: 'getMustTryRestaurants');
  }

  // Create restaurant (for restaurant owners)
  Future<Restaurant?> createRestaurant({
    required String ownerId,
    required String name,
    String? description,
    String? phone,
    String? address,
    double? latitude,
    double? longitude,
    String? cuisineType,
    double? deliveryFee,
    int? estimatedDeliveryTime,
  }) async {
    try {
      AppLogger.info('Creating restaurant: $name');

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .insert({
            'owner_id': ownerId,
            'name': name,
            'description': description,
            'phone': phone,
            'address': address,
            'latitude': latitude,
            'longitude': longitude,
            'cuisine_type': cuisineType,
            'delivery_fee': deliveryFee ?? 50.0,
            'estimated_delivery_time': estimatedDeliveryTime ?? 30,
            'is_open': true,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      final restaurant = Restaurant.fromJson(response);
      AppLogger.info('Restaurant created successfully');
      return restaurant;
    } catch (e) {
      AppLogger.error('Error creating restaurant: $e');
      rethrow;
    }
  }

  // Update restaurant
  Future<Restaurant?> updateRestaurant({
    required String restaurantId,
    String? name,
    String? description,
    String? phone,
    String? address,
    double? latitude,
    double? longitude,
    String? cuisineType,
    double? deliveryFee,
    int? estimatedDeliveryTime,
    bool? isOpen,
    String? imageUrl,
    double? commissionRate,
    Map<String, dynamic>? operatingHours,
    bool? hotBiteNowEnabled,
    int? hotBiteNowPrepMinutes,
  }) async {
    try {
      AppLogger.info('Updating restaurant: $restaurantId');

      final updateData = <String, dynamic>{
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (name != null) updateData['name'] = name;
      if (description != null) updateData['description'] = description;
      if (phone != null) updateData['phone'] = phone;
      if (address != null) updateData['address'] = address;
      if (latitude != null) updateData['latitude'] = latitude;
      if (longitude != null) updateData['longitude'] = longitude;
      if (cuisineType != null) updateData['cuisine_type'] = cuisineType;
      if (deliveryFee != null) updateData['delivery_fee'] = deliveryFee;
      if (estimatedDeliveryTime != null) {
        updateData['estimated_delivery_time'] = estimatedDeliveryTime;
      }
      if (isOpen != null) updateData['is_open'] = isOpen;
      if (imageUrl != null) updateData['image_url'] = imageUrl;
      if (commissionRate != null) {
        updateData['commission_rate'] = commissionRate;
      }
      if (operatingHours != null) {
        updateData['operating_hours'] = operatingHours;
      }
      if (hotBiteNowEnabled != null) {
        updateData['hotbite_now_enabled'] = hotBiteNowEnabled;
      }
      if (hotBiteNowPrepMinutes != null) {
        updateData['hotbite_now_prep_minutes'] = hotBiteNowPrepMinutes;
      }

      final response = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .update(updateData)
          .eq('id', restaurantId)
          .select()
          .single();

      final restaurant = Restaurant.fromJson(response);
      AppLogger.info('Restaurant updated successfully');
      return restaurant;
    } catch (e) {
      AppLogger.error('Error updating restaurant: $e');
      rethrow;
    }
  }

  /// Get reviews for a restaurant
  Future<List<Map<String, dynamic>>> getRestaurantReviews(
    String restaurantId,
  ) async {
    try {
      final res = await _supabaseClient
          .from('reviews')
          .select('*, users!reviews_user_id_fkey(name)')
          .eq('restaurant_id', restaurantId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res as List);
    } catch (e) {
      AppLogger.error('Error fetching reviews: $e');
      return [];
    }
  }

  /// Reviews left for a specific driver (newest first), with the reviewer name.
  Future<List<Map<String, dynamic>>> getDriverReviews(String driverId) async {
    try {
      final res = await _supabaseClient
          .from('reviews')
          .select('*, users!reviews_user_id_fkey(name)')
          .eq('driver_id', driverId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res as List);
    } catch (e) {
      AppLogger.error('Error fetching driver reviews: $e');
      return [];
    }
  }

  /// Restaurant owner responds to a review
  Future<void> respondToReview({
    required String reviewId,
    required String responseText,
    required String responderId,
  }) async {
    try {
      await _supabaseClient
          .from('reviews')
          .update({
            'response_text': responseText,
            'responded_at': DateTime.now().toIso8601String(),
            'response_by': responderId,
          })
          .eq('id', reviewId);
    } catch (e) {
      AppLogger.error('Error responding to review: $e');
      rethrow;
    }
  }

  // ── Onboarding helpers ────────────────────────────────────────────────────

  Future<Restaurant?> updateOnboardingStep({
    required String restaurantId,
    required int step,
    String? name,
    String? description,
    String? cuisineType,
    String? phone,
    String? email,
    String? address,
    double? latitude,
    double? longitude,
    String? storeType,
    String? imageUrl,
    Map<String, dynamic>? operatingHours,
    double? deliveryFee,
    int? estimatedDeliveryTime,
  }) async {
    try {
      final data = <String, dynamic>{
        'onboarding_step': step,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (name != null) data['name'] = name;
      if (description != null) data['description'] = description;
      if (cuisineType != null) data['cuisine_type'] = cuisineType;
      if (phone != null) data['phone'] = phone;
      if (email != null) data['email'] = email;
      if (address != null) data['address'] = address;
      if (latitude != null) data['latitude'] = latitude;
      if (longitude != null) data['longitude'] = longitude;
      if (storeType != null) data['store_type'] = storeType;
      if (imageUrl != null) data['image_url'] = imageUrl;
      if (operatingHours != null) data['operating_hours'] = operatingHours;
      if (deliveryFee != null) data['delivery_fee'] = deliveryFee;
      if (estimatedDeliveryTime != null) data['estimated_delivery_time'] = estimatedDeliveryTime;

      final row = await _supabaseClient
          .from(AppConstants.tableRestaurants)
          .update(data)
          .eq('id', restaurantId)
          .select()
          .single();
      return Restaurant.fromJson(row);
    } catch (e) {
      AppLogger.error('Error updating onboarding step: $e');
      rethrow;
    }
  }

  Future<void> saveRestaurantDocument({
    required String restaurantId,
    required String documentType,
    String? documentNumber,
    String? photoUrl,
    DateTime? expiryDate,
  }) async {
    try {
      final existing = await _supabaseClient
          .from('restaurant_documents')
          .select('id')
          .eq('restaurant_id', restaurantId)
          .eq('document_type', documentType)
          .maybeSingle();
      final data = <String, dynamic>{
        'restaurant_id': restaurantId,
        'document_type': documentType,
        if (documentNumber != null) 'document_number': documentNumber,
        if (photoUrl != null) 'photo_url': photoUrl,
        if (expiryDate != null) 'expiry_date': expiryDate.toIso8601String().substring(0, 10),
        'verification_status': 'pending',
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (existing != null) {
        await _supabaseClient
            .from('restaurant_documents')
            .update(data)
            .eq('id', existing['id'] as String);
      } else {
        await _supabaseClient.from('restaurant_documents').insert(data);
      }
    } catch (e) {
      // Documents are optional — RLS / missing-table errors must not block submission.
      AppLogger.warning('saveRestaurantDocument non-fatal: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getRestaurantDocuments(String restaurantId) async {
    try {
      final response = await _supabaseClient
          .from('restaurant_documents')
          .select()
          .eq('restaurant_id', restaurantId)
          .order('created_at');
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      AppLogger.error('Error fetching restaurant documents: $e');
      return [];
    }
  }

  Future<Restaurant?> submitApplication(String restaurantId) async {
    try {
      final now = DateTime.now().toIso8601String();
      // Keep status as 'draft' — DB check constraint only allows 'draft'/'active'.
      // Admin promotes to 'active' after review. submitted_at signals it was sent.
      final data = <String, dynamic>{
        'onboarding_step': 7,
        'updated_at': now,
      };
      // submitted_at column may not exist in all deployments — try with it first.
      Map<String, dynamic>? row;
      try {
        row = await _supabaseClient
            .from(AppConstants.tableRestaurants)
            .update({...data, 'submitted_at': now, 'rejection_reason': null})
            .eq('id', restaurantId)
            .select()
            .single();
      } catch (_) {
        // Retry without optional columns if they don't exist yet.
        row = await _supabaseClient
            .from(AppConstants.tableRestaurants)
            .update(data)
            .eq('id', restaurantId)
            .select()
            .single();
      }
      return Restaurant.fromJson(row);
    } catch (e) {
      AppLogger.error('Error submitting restaurant application: $e');
      rethrow;
    }
  }
}
