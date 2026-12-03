import 'package:intl/intl.dart';
import 'package:json_annotation/json_annotation.dart';
import '../../utils/est_datetime.dart';

part 'restaurant_model.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake)
class Restaurant {
  final String id;
  final String ownerId;
  final String name;
  final String? description;
  final String? imageUrl;
  final String? phone;
  final String? email;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? cuisineType;
  final double? rating;
  final int? reviewCount;
  final double? deliveryFee;
  final int? estimatedDeliveryTime; // in minutes
  final bool isOpen;
  final String? openingTime;
  final String? closingTime;
  final List<String>? tags;
  final bool isVerified;
  /// Admin master switch. false = hidden from every customer surface.
  final bool isActive;
  final String? bankName;
  final String? bankBranch;
  final String? bankAccountNumber;
  final String? bankAccountHolder;
  final String? bankAccountType;
  final double? commissionRate;
  final double? serviceFee;
  final Map<String, dynamic>? operatingHours;
  final double? totalEarnings;
  final double? totalPaidOut;
  final String storeType; // 'food', 'grocery', or 'both'
  final String restaurantPaymentMethod; // 'CASH_PAYMENT' or 'BANK_PAYMENT'
  final bool hotBiteNowEnabled; // opted into the HotBite Now fast-prep section
  final int hotBiteNowPrepMinutes; // committed prep time (5–60)
  final String status; // 'draft' or 'active'
  final int onboardingStep;
  final String? stripeAccountId;
  final String? menuImageUrl;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Multi-location brand (e.g. "KFC"). When set, several locations share it and
  /// the customer sees the brand; orders route to the closest location.
  @JsonKey(includeToJson: false)
  final String? brand;

  /// Chain grouping (existing schema): chain_id + chain_name. When several
  /// locations share a chain, customers see the chain name and orders route to
  /// the closest location. Preferred over [brand].
  @JsonKey(includeToJson: false)
  final String? chainId;
  @JsonKey(includeToJson: false)
  final String? chainName;

  /// Menu category the restaurant wants shown FIRST on its page (e.g. "Mains").
  /// Null → fall back to the default section ordering.
  @JsonKey(includeToJson: false)
  final String? featuredCategory;

  /// The single name/group a customer should see: the chain/brand if set, else
  /// the restaurant's own name.
  String get displayBrand =>
      (chainName != null && chainName!.trim().isNotEmpty)
          ? chainName!.trim()
          : ((brand != null && brand!.trim().isNotEmpty) ? brand!.trim() : name);

  /// Stable grouping key for collapsing multi-location brands.
  String? get brandKey {
    final c = chainId?.trim();
    if (c != null && c.isNotEmpty) return 'c:$c';
    final b = brand?.trim();
    if (b != null && b.isNotEmpty) return 'b:$b';
    return null;
  }

  Restaurant({
    required this.id,
    required this.ownerId,
    required this.name,
    this.description,
    this.imageUrl,
    this.phone,
    this.email,
    this.address,
    this.latitude,
    this.longitude,
    this.cuisineType,
    this.rating,
    this.reviewCount,
    this.deliveryFee,
    this.estimatedDeliveryTime,
    this.isOpen = true,
    this.openingTime,
    this.closingTime,
    this.tags,
    this.isVerified = false,
    this.isActive = true,
    this.bankName,
    this.bankBranch,
    this.bankAccountNumber,
    this.bankAccountHolder,
    this.bankAccountType,
    this.commissionRate,
    this.serviceFee,
    this.operatingHours,
    this.totalEarnings,
    this.totalPaidOut,
    this.storeType = 'food',
    this.restaurantPaymentMethod = 'CASH_PAYMENT',
    this.hotBiteNowEnabled = false,
    this.hotBiteNowPrepMinutes = 15,
    this.status = 'active',
    this.onboardingStep = 0,
    this.stripeAccountId,
    this.menuImageUrl,
    required this.createdAt,
    this.updatedAt,
    this.brand,
    this.chainId,
    this.chainName,
    this.featuredCategory,
  });

  // The generated .g.dart doesn't know about brand/chain (added without a
  // rebuild), so set them from the raw json after the generated parse.
  factory Restaurant.fromJson(Map<String, dynamic> json) =>
      _$RestaurantFromJson(json).copyWith(
        brand: json['brand'] as String?,
        chainId: json['chain_id'] as String?,
        chainName: json['chain_name'] as String?,
        featuredCategory: json['featured_category'] as String?,
      );
  Map<String, dynamic> toJson() => _$RestaurantToJson(this);

  Restaurant copyWith({
    String? id,
    String? ownerId,
    String? name,
    String? description,
    String? imageUrl,
    String? phone,
    String? email,
    String? address,
    double? latitude,
    double? longitude,
    String? cuisineType,
    double? rating,
    int? reviewCount,
    double? deliveryFee,
    int? estimatedDeliveryTime,
    bool? isOpen,
    String? openingTime,
    String? closingTime,
    List<String>? tags,
    bool? isVerified,
    bool? isActive,
    String? bankName,
    String? bankBranch,
    String? bankAccountNumber,
    String? bankAccountHolder,
    String? bankAccountType,
    double? commissionRate,
    double? serviceFee,
    Map<String, dynamic>? operatingHours,
    double? totalEarnings,
    double? totalPaidOut,
    String? storeType,
    String? restaurantPaymentMethod,
    bool? hotBiteNowEnabled,
    int? hotBiteNowPrepMinutes,
    String? status,
    int? onboardingStep,
    String? stripeAccountId,
    String? menuImageUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? brand,
    String? chainId,
    String? chainName,
    String? featuredCategory,
  }) {
    return Restaurant(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      name: name ?? this.name,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      cuisineType: cuisineType ?? this.cuisineType,
      rating: rating ?? this.rating,
      reviewCount: reviewCount ?? this.reviewCount,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      estimatedDeliveryTime:
          estimatedDeliveryTime ?? this.estimatedDeliveryTime,
      isOpen: isOpen ?? this.isOpen,
      openingTime: openingTime ?? this.openingTime,
      closingTime: closingTime ?? this.closingTime,
      tags: tags ?? this.tags,
      isVerified: isVerified ?? this.isVerified,
      isActive: isActive ?? this.isActive,
      bankName: bankName ?? this.bankName,
      bankBranch: bankBranch ?? this.bankBranch,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      bankAccountHolder: bankAccountHolder ?? this.bankAccountHolder,
      bankAccountType: bankAccountType ?? this.bankAccountType,
      commissionRate: commissionRate ?? this.commissionRate,
      serviceFee: serviceFee ?? this.serviceFee,
      operatingHours: operatingHours ?? this.operatingHours,
      totalEarnings: totalEarnings ?? this.totalEarnings,
      totalPaidOut: totalPaidOut ?? this.totalPaidOut,
      storeType: storeType ?? this.storeType,
      restaurantPaymentMethod:
          restaurantPaymentMethod ?? this.restaurantPaymentMethod,
      hotBiteNowEnabled: hotBiteNowEnabled ?? this.hotBiteNowEnabled,
      hotBiteNowPrepMinutes:
          hotBiteNowPrepMinutes ?? this.hotBiteNowPrepMinutes,
      status: status ?? this.status,
      onboardingStep: onboardingStep ?? this.onboardingStep,
      stripeAccountId: stripeAccountId ?? this.stripeAccountId,
      menuImageUrl: menuImageUrl ?? this.menuImageUrl,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      brand: brand ?? this.brand,
      chainId: chainId ?? this.chainId,
      chainName: chainName ?? this.chainName,
      featuredCategory: featuredCategory ?? this.featuredCategory,
    );
  }

  /// Whether the restaurant is open right now based on its operating hours.
  /// All comparisons use Eastern Standard Time (UTC-5).
  /// Falls back to the manual [isOpen] flag when no schedule is set.
  bool get isCurrentlyOpen {
    if (!isOpen) return false; // manual override always wins

    if (operatingHours == null || operatingHours!.isEmpty) {
      // No schedule — use legacy openingTime / closingTime if available
      if (openingTime != null && closingTime != null) {
        return _isWithinTimeRange(openingTime!, closingTime!);
      }
      return isOpen;
    }

    final todayHours = _todayHours();
    if (todayHours == null) return isOpen;

    final dayIsOpen = todayHours['is_open'] ?? true;
    if (dayIsOpen != true) return false;

    final open = todayHours['open'] as String?;
    final close = todayHours['close'] as String?;
    if (open == null || close == null) return true;

    return _isWithinTimeRange(open, close);
  }

  /// Returns the operating-hours map for the current EST day, or null.
  Map<String, dynamic>? _todayHours() {
    if (operatingHours == null || operatingHours!.isEmpty) return null;
    final now = EstDateTime.now();
    final dayName = DateFormat('EEEE').format(toJamaicaOf(now)).toLowerCase();
    final dayData = operatingHours![dayName];
    return dayData is Map ? Map<String, dynamic>.from(dayData) : null;
  }

  /// Returns the opening time (HH:mm) for a given EST [day] name,
  /// or falls back to the legacy [openingTime].
  String? _openTimeForDay(String day) {
    final dayData = operatingHours?[day];
    if (dayData is Map) return dayData['open'] as String?;
    return openingTime;
  }

  /// The earliest DateTime (EST) the customer can schedule an order when
  /// the restaurant is currently closed.
  /// Rule: the restaurant's opening time. Starts with TODAY — so a customer can
  /// still place a same-day order in the morning before the restaurant opens —
  /// and only rolls forward to the next open day once today's opening has passed.
  DateTime? get nextSchedulableTime {
    final now = EstDateTime.now();
    // Compare in the same (Jamaica wall-clock) frame as the candidates below.
    final nowNaive =
        DateTime(now.year, now.month, now.day, now.hour, now.minute);
    final days = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ];
    final todayIdx = now.weekday - 1; // DateTime.weekday: 1=Mon

    // Look from today up to 7 days ahead for the next open day whose slot is
    // still in the future.
    for (int offset = 0; offset <= 7; offset++) {
      final idx = (todayIdx + offset) % 7;
      final dayName = days[idx];

      // Check if this day is marked open
      if (operatingHours != null && operatingHours!.isNotEmpty) {
        final dayData = operatingHours![dayName];
        if (dayData is Map && dayData['is_open'] == false) continue;
      }

      final openStr = _openTimeForDay(dayName);
      if (openStr == null) continue;

      final parts = openStr.split(':');
      if (parts.length < 2) continue;

      final openHour = int.parse(parts[0]);
      final openMinute = int.parse(parts[1]);

      // Build the date for that day at the opening time.
      final targetDate = now.add(Duration(days: offset));
      final candidate = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        openHour,
        openMinute,
      );

      // Only offer a slot that's still ahead of now. For today this means the
      // restaurant hasn't opened yet; once today's opening is past we fall
      // through to the next open day.
      if (candidate.isAfter(nowNaive)) return candidate;
    }
    return null;
  }

  /// Formatted string describing when the restaurant next opens (EST).
  /// Uses "today"/"tomorrow" for the near days so a same-day opening doesn't
  /// read as a weekday a week away.
  String get nextOpenLabel {
    final t = nextSchedulableTime; // already the opening time
    if (t == null) return 'Unavailable';
    final now = EstDateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final openDay = DateTime(t.year, t.month, t.day);
    final diffDays = openDay.difference(today).inDays;
    final String when;
    if (diffDays == 0) {
      when = 'today';
    } else if (diffDays == 1) {
      when = 'tomorrow';
    } else {
      when = DateFormat('EEEE').format(t);
    }
    return 'Opens $when at ${DateFormat('h:mm a').format(t)}';
  }

  /// Today's hours formatted as "8:00 AM - 10:00 PM" or null.
  String? get formattedTodayHours {
    final hours = _todayHours();
    if (hours != null) {
      final open = hours['open'] as String?;
      final close = hours['close'] as String?;
      if (open != null && close != null) {
        return '${_formatTime(open)} - ${_formatTime(close)}';
      }
    }
    // Fall back to legacy fields
    if (openingTime != null && closingTime != null) {
      return '${_formatTime(openingTime!)} - ${_formatTime(closingTime!)}';
    }
    return null;
  }

  /// Convert "HH:mm" (24-hour) to "h:mm AM/PM".
  static String _formatTime(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return hhmm;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    final dt = DateTime(2000, 1, 1, h, m);
    return DateFormat('h:mm a').format(toJamaicaOf(dt));
  }

  bool _isWithinTimeRange(String openStr, String closeStr) {
    final now = EstDateTime.now();
    final parts1 = openStr.split(':');
    final parts2 = closeStr.split(':');
    if (parts1.length < 2 || parts2.length < 2) return true;

    final openMin = int.parse(parts1[0]) * 60 + int.parse(parts1[1]);
    final closeMin = int.parse(parts2[0]) * 60 + int.parse(parts2[1]);
    final nowMin = now.hour * 60 + now.minute;

    if (closeMin > openMin) {
      return nowMin >= openMin && nowMin < closeMin;
    } else {
      // Wraps past midnight (e.g. 18:00 – 02:00)
      return nowMin >= openMin || nowMin < closeMin;
    }
  }
}
