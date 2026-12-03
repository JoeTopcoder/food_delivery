import 'package:latlong2/latlong.dart';

class DeliveryRegion {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double radiusKm;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Ordered list of points forming a drawn polygon.
  /// When non-null this is used for geo-checks instead of the circle.
  final List<LatLng>? polygon;

  /// Whether tax is applied to orders in this zone.
  final bool taxEnabled;

  /// Zone-specific tax rate (0–1). Null = use global app_config rate.
  final double? taxRate;

  const DeliveryRegion({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    required this.isActive,
    required this.createdAt,
    this.updatedAt,
    this.polygon,
    this.taxEnabled = false,
    this.taxRate,
    this.isExclusion = false,
  });

  /// A "no-delivery" spot: when true, addresses inside this region cannot be
  /// delivered to, even if they also fall within a coverage region.
  final bool isExclusion;

  bool get hasPolygon => polygon != null && polygon!.length >= 3;

  factory DeliveryRegion.fromJson(Map<String, dynamic> json) {
    List<LatLng>? polygon;
    final raw = json['polygon'];
    if (raw is List && raw.isNotEmpty) {
      polygon = raw
          .map(
            (p) => LatLng(
              (p['lat'] as num).toDouble(),
              (p['lng'] as num).toDouble(),
            ),
          )
          .toList();
    }
    return DeliveryRegion(
      id: json['id'] as String,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      radiusKm: (json['radius_km'] as num?)?.toDouble() ?? 10.0,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      polygon: polygon,
      taxEnabled: json['tax_enabled'] as bool? ?? false,
      taxRate: (json['tax_rate'] as num?)?.toDouble(),
      isExclusion: json['is_exclusion'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'radius_km': radiusKm,
    'is_active': isActive,
    'tax_enabled': taxEnabled,
    'is_exclusion': isExclusion,
    if (taxRate != null) 'tax_rate': taxRate,
    if (polygon != null)
      'polygon': polygon!
          .map((p) => {'lat': p.latitude, 'lng': p.longitude})
          .toList(),
  };
}
