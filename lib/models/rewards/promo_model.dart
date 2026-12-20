class PromoCode {
  final String id;
  final String code;
  final String discountType; // 'percentage' | 'fixed'
  final double discountValue;
  /// What the discount is computed against: 'subtotal' (meal/food items,
  /// the default), 'delivery_fee', or 'total' (subtotal + delivery + tax).
  final String appliesTo;
  final double? minOrderAmount;
  final int? maxUses;
  /// How many times EACH customer may redeem this code (null = unlimited).
  final int? perUserLimit;
  final int usedCount;
  final DateTime? expiresAt;
  final bool isActive;
  final DateTime createdAt;

  const PromoCode({
    required this.id,
    required this.code,
    required this.discountType,
    required this.discountValue,
    this.appliesTo = 'subtotal',
    this.minOrderAmount,
    this.maxUses,
    this.perUserLimit,
    required this.usedCount,
    this.expiresAt,
    required this.isActive,
    required this.createdAt,
  });

  factory PromoCode.fromJson(Map<String, dynamic> json) => PromoCode(
    id: json['id'] as String,
    code: json['code'] as String,
    discountType: json['discount_type'] as String,
    discountValue: (json['discount_value'] as num).toDouble(),
    appliesTo: json['applies_to'] as String? ?? 'subtotal',
    minOrderAmount: (json['min_order_amount'] as num?)?.toDouble(),
    maxUses: json['max_uses'] as int?,
    perUserLimit: json['per_user_limit'] as int?,
    usedCount: (json['usage_count'] as num? ?? 0).toInt(),
    expiresAt: json['expires_at'] != null
        ? DateTime.parse(json['expires_at'] as String)
        : null,
    isActive: json['is_active'] as bool? ?? true,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'code': code,
    'discount_type': discountType,
    'discount_value': discountValue,
    'applies_to': appliesTo,
    if (minOrderAmount != null) 'min_order_amount': minOrderAmount,
    if (maxUses != null) 'max_uses': maxUses,
    if (perUserLimit != null) 'per_user_limit': perUserLimit,
    'usage_count': usedCount,
    if (expiresAt != null) 'expires_at': expiresAt!.toIso8601String(),
    'is_active': isActive,
    'created_at': createdAt.toIso8601String(),
  };

  /// Compute the discount amount for a given subtotal — pass deliveryFee/
  /// taxAmount too when known so 'delivery_fee'/'total'-scoped codes are
  /// computed against the right base; they default to 0, which only matters
  /// for those two scopes (a 'subtotal'-scoped code ignores them entirely).
  double computeDiscount(double subtotal, {double deliveryFee = 0, double taxAmount = 0}) {
    if (!isValid(subtotal)) return 0;
    final base = switch (appliesTo) {
      'delivery_fee' => deliveryFee,
      'total' => subtotal + deliveryFee + taxAmount,
      _ => subtotal,
    };
    if (discountType == 'percentage') return base * discountValue / 100;
    return discountValue > base ? base : discountValue;
  }

  bool isValid(double subtotal) {
    if (!isActive) return false;
    if (expiresAt != null && DateTime.now().isAfter(expiresAt!)) return false;
    if (maxUses != null && usedCount >= maxUses!) return false;
    if (minOrderAmount != null && subtotal < minOrderAmount!) return false;
    return true;
  }
}
