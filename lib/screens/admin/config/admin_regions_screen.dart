import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../models/delivery/delivery_region_model.dart';
import '../../../providers/delivery/delivery_region_provider.dart';
import '../../../services/driver/delivery_region_service.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../widgets/common/app_map_tiles.dart';

class AdminRegionsScreen extends ConsumerStatefulWidget {
  const AdminRegionsScreen({super.key});

  @override
  ConsumerState<AdminRegionsScreen> createState() => _AdminRegionsScreenState();
}

class _AdminRegionsScreenState extends ConsumerState<AdminRegionsScreen> {
  static const _defaultLat = 18.1096;
  static const _defaultLng = -77.2975;

  final MapController _mapController = MapController();
  String? _selectedRegionId;

  /// Dark red used everywhere a no-delivery (exclusion) area is shown.
  static const _noDeliveryRed = Color(0xFF8B0000);

  /// Coverage zone (non-exclusion polygon/circle) that geographically contains
  /// [excl]'s centre — i.e. the delivery region a no-delivery area is tagged to.
  DeliveryRegion? _parentZoneOf(
    DeliveryRegion excl,
    List<DeliveryRegion> all,
  ) {
    final c = excl.hasPolygon
        ? _centroid(excl.polygon!)
        : LatLng(excl.latitude, excl.longitude);
    for (final z in all) {
      if (z.isExclusion || z.id == excl.id) continue;
      if (DeliveryRegionService.regionContains(z, c.latitude, c.longitude)) {
        return z;
      }
    }
    return null;
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  static LatLng _centroid(List<LatLng> pts) {
    double lat = 0, lng = 0;
    for (final p in pts) {
      lat += p.latitude;
      lng += p.longitude;
    }
    return LatLng(lat / pts.length, lng / pts.length);
  }

  Widget _buildMap(List<DeliveryRegion> regions) {
    LatLng center = const LatLng(_defaultLat, _defaultLng);
    if (regions.isNotEmpty) {
      final first = regions.first;
      center = first.hasPolygon
          ? _centroid(first.polygon!)
          : LatLng(first.latitude, first.longitude);
    }

    final polygonRegions = regions.where((r) => r.hasPolygon).toList();
    final circleRegions = regions.where((r) => !r.hasPolygon).toList();

    return ClipRRect(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(16),
        bottomRight: Radius.circular(16),
      ),
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(initialCenter: center, initialZoom: 10),
        children: [
          appMapTileLayer(),
          PolygonLayer(
            polygons: polygonRegions.map((r) {
              final isSelected = r.id == _selectedRegionId;
              final color = r.isExclusion
                  ? _noDeliveryRed
                  : r.isActive
                      ? const Color(0xFF10B981)
                      : const Color(0xFF9CA3AF);
              return Polygon(
                points: r.polygon!,
                color: color.withValues(
                    alpha: r.isExclusion
                        ? (isSelected ? 0.55 : 0.40)
                        : (isSelected ? 0.35 : 0.18)),
                borderColor: color.withValues(alpha: isSelected ? 1.0 : 0.7),
                borderStrokeWidth: isSelected ? 3 : 2,
              );
            }).toList(),
          ),
          CircleLayer(
            circles: circleRegions.map((r) {
              final isSelected = r.id == _selectedRegionId;
              final color = r.isExclusion
                  ? _noDeliveryRed
                  : r.isActive
                      ? const Color(0xFF10B981)
                      : const Color(0xFF9CA3AF);
              return CircleMarker(
                point: LatLng(r.latitude, r.longitude),
                radius: r.radiusKm * 1000,
                useRadiusInMeter: true,
                color: color.withValues(
                    alpha: r.isExclusion
                        ? (isSelected ? 0.55 : 0.40)
                        : (isSelected ? 0.35 : 0.18)),
                borderColor: color.withValues(alpha: isSelected ? 1.0 : 0.7),
                borderStrokeWidth: isSelected ? 3 : 2,
              );
            }).toList(),
          ),
          MarkerLayer(
            markers: regions.map((r) {
              final point = r.hasPolygon
                  ? _centroid(r.polygon!)
                  : LatLng(r.latitude, r.longitude);
              return Marker(
                point: point,
                width: 32,
                height: 32,
                child: GestureDetector(
                  onTap: () {
                    setState(() => _selectedRegionId = r.id);
                    _mapController.move(point, 12);
                  },
                  child: Icon(
                    r.isExclusion
                        ? Icons.block
                        : (r.hasPolygon
                            ? Icons.pentagon_outlined
                            : Icons.location_on),
                    color: r.isExclusion
                        ? _noDeliveryRed
                        : r.isActive
                            ? const Color(0xFF10B981)
                            : const Color(0xFF9CA3AF),
                    size: 28,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildRegionCard(DeliveryRegion region, {bool nested = false}) {
    final isSelected = region.id == _selectedRegionId;
    final excl = region.isExclusion;
    final accent = excl ? _noDeliveryRed : const Color(0xFF10B981);
    final center = region.hasPolygon
        ? _centroid(region.polygon!)
        : LatLng(region.latitude, region.longitude);

    return Card(
      margin: EdgeInsets.only(bottom: 10, left: nested ? 24 : 0),
      color: excl ? const Color(0xFFFBECEC) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isSelected
            ? BorderSide(color: accent, width: 2)
            : excl
                ? BorderSide(color: _noDeliveryRed.withValues(alpha: 0.35))
                : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() => _selectedRegionId = region.id);
          _mapController.move(center, nested ? 14 : 12);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    excl
                        ? Icons.block
                        : (region.hasPolygon
                            ? Icons.pentagon_outlined
                            : Icons.map_rounded),
                    color: excl
                        ? _noDeliveryRed
                        : region.isActive
                            ? const Color(0xFF10B981)
                            : const Color(0xFF9CA3AF),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      region.name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: excl ? _noDeliveryRed : null,
                      ),
                    ),
                  ),
                  Switch(
                    value: region.isActive,
                    activeThumbColor: const Color(0xFF10B981),
                    onChanged: (_) => _toggleRegion(region),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _infoChip(
                    context,
                    region.hasPolygon
                        ? Icons.draw_outlined
                        : Icons.circle_outlined,
                    region.hasPolygon
                        ? '${region.polygon!.length}-point polygon'
                        : '${region.radiusKm.toStringAsFixed(1)} km radius',
                  ),
                  const SizedBox(width: 8),
                  _infoChip(
                    context,
                    Icons.gps_fixed,
                    '${center.latitude.toStringAsFixed(4)}, ${center.longitude.toStringAsFixed(4)}',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // ── No-delivery (blackout) toggle ─────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: region.isExclusion
                      ? const Color(0xFFFEE2E2)
                      : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: region.isExclusion
                        ? const Color(0xFFEF4444)
                        : Colors.grey.shade200,
                  ),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: region.isExclusion,
                  activeThumbColor: const Color(0xFFEF4444),
                  title: Text(
                    region.isExclusion ? 'No-delivery area' : 'Delivery allowed',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Block delivery to any address inside this area',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  onChanged: (_) => _toggleNoDelivery(region),
                ),
              ),
              const SizedBox(height: 8),
              // ── Tax settings ──────────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: region.taxEnabled
                      ? const Color(0xFFFEF3C7)
                      : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: region.taxEnabled
                        ? const Color(0xFFF59E0B)
                        : Colors.grey.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.receipt_long_rounded,
                      size: 15,
                      color: region.taxEnabled
                          ? const Color(0xFFF59E0B)
                          : Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        region.taxEnabled
                            ? 'Tax: ${((region.taxRate ?? 0) * 100).toStringAsFixed(1)}%'
                            : 'No tax in this zone',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: region.taxEnabled
                              ? const Color(0xFFB45309)
                              : Colors.grey.shade600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _editTax(region),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Edit tax', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Carve a no-delivery hole inside this coverage zone.
                  if (!region.isExclusion)
                    TextButton.icon(
                      icon: const Icon(
                        Icons.block,
                        size: 16,
                        color: Color(0xFFEF4444),
                      ),
                      label: const Text(
                        'Add no-delivery area inside',
                        style: TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 12,
                        ),
                      ),
                      onPressed: () => _addNoDeliveryInside(region),
                    )
                  else
                    const SizedBox.shrink(),
                  TextButton.icon(
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: Colors.red,
                    ),
                    label: const Text(
                      'Delete',
                      style: TextStyle(color: Colors.red, fontSize: 12),
                    ),
                    onPressed: () => _deleteRegion(region),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _infoChip(BuildContext context, IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF6B7280).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  Future<void> _toggleRegion(DeliveryRegion region) async {
    final service = ref.read(deliveryRegionServiceProvider);
    await service.update(region.id, {'is_active': !region.isActive});
    ref.invalidate(allRegionsProvider);
  }

  Future<void> _toggleNoDelivery(DeliveryRegion region) async {
    final next = !region.isExclusion;
    try {
      final service = ref.read(deliveryRegionServiceProvider);
      await service.update(region.id, {'is_exclusion': next});
      ref.invalidate(allRegionsProvider);
      if (mounted) {
        AppSnackbar.success(
          context,
          next
              ? '"${region.name}" is now a no-delivery area'
              : '"${region.name}" now allows delivery',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Future<void> _deleteRegion(DeliveryRegion region) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Region'),
        content: Text('Delete "${region.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final service = ref.read(deliveryRegionServiceProvider);
      await service.delete(region.id);
      if (_selectedRegionId == region.id)
        setState(() => _selectedRegionId = null);
      ref.invalidate(allRegionsProvider);
    }
  }

  Future<void> _editTax(DeliveryRegion region) async {
    bool taxEnabled = region.taxEnabled;
    final rateCtrl = TextEditingController(
      text: region.taxRate != null
          ? (region.taxRate! * 100).toStringAsFixed(1)
          : '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Tax — ${region.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Apply tax in this zone'),
                value: taxEnabled,
                activeThumbColor: const Color(0xFFF59E0B),
                onChanged: (v) => setDlg(() => taxEnabled = v),
              ),
              if (taxEnabled) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: rateCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Tax rate (%)',
                    hintText: 'e.g. 10',
                    suffixText: '%',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Leave blank to use the global tax rate from App Config.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    final rateText = rateCtrl.text.trim();
    final parsedPct = double.tryParse(rateText);
    final taxRate = (taxEnabled && parsedPct != null) ? parsedPct / 100 : null;

    final service = ref.read(deliveryRegionServiceProvider);
    await service.update(region.id, {
      'tax_enabled': taxEnabled,
      'tax_rate': taxRate,
    });
    ref.invalidate(allRegionsProvider);

    if (mounted) {
      AppSnackbar.success(
        context,
        taxEnabled
            ? 'Tax set to ${rateText.isNotEmpty ? '$rateText%' : 'global rate'} for ${region.name}'
            : 'Tax disabled for ${region.name}',
      );
    }
  }

  /// Opens the polygon picker focused on [parent], with the no-delivery toggle
  /// already on, so admin can carve a no-delivery area inside an existing zone.
  Future<void> _addNoDeliveryInside(DeliveryRegion parent) async {
    final existing = ref.read(allRegionsProvider).valueOrNull ?? const [];
    final center = parent.hasPolygon
        ? _centroid(parent.polygon!)
        : LatLng(parent.latitude, parent.longitude);
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => _RegionPolygonPicker(
          existing: existing,
          focus: center,
          initialNoDelivery: true,
          parentZoneName: parent.name,
        ),
      ),
    );
    if (result != null && mounted) await _saveFromPicker(result);
  }

  Future<void> _openMapPicker(BuildContext ctx) async {
    final existing = ref.read(allRegionsProvider).valueOrNull ?? const [];
    final result = await Navigator.of(ctx).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => _RegionPolygonPicker(existing: existing),
      ),
    );
    if (result != null && ctx.mounted) await _saveFromPicker(result);
  }

  /// Persists a region/no-delivery area returned by [_RegionPolygonPicker].
  Future<void> _saveFromPicker(Map<String, dynamic> result) async {
    try {
      final service = ref.read(deliveryRegionServiceProvider);
      final isExclusion = result['isExclusion'] as bool? ?? false;
      await service.create(
        name: result['name'] as String,
        latitude: result['latitude'] as double,
        longitude: result['longitude'] as double,
        radiusKm: result['radiusKm'] as double,
        polygon: result['polygon'] as List<LatLng>?,
        isExclusion: isExclusion,
      );
      ref.invalidate(allRegionsProvider);
      if (mounted) {
        AppSnackbar.success(
          context,
          isExclusion
              ? 'No-delivery area "${result['name']}" added'
              : 'Region "${result['name']}" saved',
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final regionsAsync = ref.watch(allRegionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Delivery Regions',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF004E89),
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openMapPicker(context),
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.draw, color: Colors.white),
        label: const Text('Draw Region', style: TextStyle(color: Colors.white)),
      ),
      body: regionsAsync.when(
        loading: () => const AppLoadingIndicator(message: 'Loading regions...'),
        error: (e, _) => AppErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(allRegionsProvider),
        ),
        data: (regions) {
          if (regions.isEmpty) {
            return Column(
              children: [
                Expanded(flex: 2, child: _buildMap(regions)),
                const Expanded(
                  child: AppEmptyState(
                    icon: Icons.map_rounded,
                    title: 'No delivery regions configured',
                    subtitle: 'Tap "Draw Region" to draw a polygon on the map',
                  ),
                ),
              ],
            );
          }
          // Group no-delivery areas under the coverage zone they sit inside.
          final coverage = regions.where((r) => !r.isExclusion).toList();
          final exclusions = regions.where((r) => r.isExclusion).toList();
          final Map<String, List<DeliveryRegion>> childrenOf = {};
          final orphans = <DeliveryRegion>[];
          for (final e in exclusions) {
            final parent = _parentZoneOf(e, regions);
            if (parent == null) {
              orphans.add(e);
            } else {
              (childrenOf[parent.id] ??= []).add(e);
            }
          }

          final items = <Widget>[];
          for (final zone in coverage) {
            items.add(_buildRegionCard(zone));
            for (final child in (childrenOf[zone.id] ?? const [])) {
              items.add(_buildRegionCard(child, nested: true));
            }
          }
          if (orphans.isNotEmpty) {
            items.add(const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Text(
                'No-delivery areas (outside any zone)',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8B0000)),
              ),
            ));
            items.addAll(orphans.map((e) => _buildRegionCard(e)));
          }

          return Column(
            children: [
              Expanded(flex: 2, child: _buildMap(regions)),
              Expanded(
                flex: 3,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: items,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// _____________________________________________________________________________
// Polygon drawing picker
// _____________________________________________________________________________

class _RegionPolygonPicker extends StatefulWidget {
  final List<DeliveryRegion> existing;

  /// When set, the picker opens centered on this point (used to zoom straight
  /// to the parent zone when adding a no-delivery area inside it).
  final LatLng? focus;

  /// Starting value of the "No-delivery area" toggle.
  final bool initialNoDelivery;

  /// Name of the zone a no-delivery area is being drawn inside — shown as a hint.
  final String? parentZoneName;

  const _RegionPolygonPicker({
    this.existing = const [],
    this.focus,
    this.initialNoDelivery = false,
    this.parentZoneName,
  });

  @override
  State<_RegionPolygonPicker> createState() => _RegionPolygonPickerState();
}

class _RegionPolygonPickerState extends State<_RegionPolygonPicker> {
  static const _defaultLat = 18.1096;
  static const _defaultLng = -77.2975;

  final MapController _mapController = MapController();
  final List<LatLng> _points = [];
  final _nameCtrl = TextEditingController();
  late bool _noDelivery = widget.initialNoDelivery;

  /// Green while drawing a coverage region, dark red for a no-delivery area.
  Color get _drawColor =>
      _noDelivery ? const Color(0xFF8B0000) : const Color(0xFF10B981);

  @override
  void dispose() {
    _mapController.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  LatLng get _centroid {
    if (_points.isEmpty) return const LatLng(_defaultLat, _defaultLng);
    double lat = 0, lng = 0;
    for (final p in _points) {
      lat += p.latitude;
      lng += p.longitude;
    }
    return LatLng(lat / _points.length, lng / _points.length);
  }

  void _addPoint(LatLng pt) => setState(() => _points.add(pt));
  void _undoLast() {
    if (_points.isNotEmpty) setState(() => _points.removeLast());
  }

  void _clearAll() => setState(() => _points.clear());

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      AppSnackbar.warning(context, 'Enter a region name');
      return;
    }
    if (_points.length < 3) {
      AppSnackbar.warning(
        context,
        'Tap at least 3 points on the map to draw the region',
      );
      return;
    }
    final c = _centroid;
    Navigator.pop(context, {
      'name': name,
      'latitude': c.latitude,
      'longitude': c.longitude,
      'radiusKm': 10.0,
      'polygon': List<LatLng>.from(_points),
      'isExclusion': _noDelivery,
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasPolygon = _points.length >= 3;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.parentZoneName != null
              ? 'No-delivery area in ${widget.parentZoneName}'
              : 'Draw Region',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF004E89),
        foregroundColor: Colors.white,
        actions: [
          if (_points.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.undo),
              tooltip: 'Undo last point',
              onPressed: _undoLast,
            ),
          if (_points.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_all),
              tooltip: 'Clear all',
              onPressed: _clearAll,
            ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: widget.focus ??
                  (widget.existing.isNotEmpty
                      ? LatLng(widget.existing.first.latitude,
                          widget.existing.first.longitude)
                      : const LatLng(_defaultLat, _defaultLng)),
              initialZoom: widget.focus != null
                  ? 14
                  : (widget.existing.isNotEmpty ? 12.5 : 11),
              onTap: (_, point) => _addPoint(point),
            ),
            children: [
              appMapTileLayer(),
              // Existing regions as a faint backdrop so a small no-delivery area
              // can be drawn precisely inside them. Green = coverage, red = no-delivery.
              PolygonLayer(
                polygons: widget.existing
                    .where((r) => r.hasPolygon)
                    .map((r) {
                  final c = r.isExclusion
                      ? const Color(0xFF8B0000)
                      : const Color(0xFF10B981);
                  return Polygon(
                    points: r.polygon!,
                    color: c.withValues(alpha: 0.08),
                    borderColor: c.withValues(alpha: 0.5),
                    borderStrokeWidth: 1.5,
                  );
                }).toList(),
              ),
              CircleLayer(
                circles: widget.existing
                    .where((r) => !r.hasPolygon)
                    .map((r) {
                  final c = r.isExclusion
                      ? const Color(0xFF8B0000)
                      : const Color(0xFF10B981);
                  return CircleMarker(
                    point: LatLng(r.latitude, r.longitude),
                    radius: r.radiusKm * 1000,
                    useRadiusInMeter: true,
                    color: c.withValues(alpha: 0.08),
                    borderColor: c.withValues(alpha: 0.5),
                    borderStrokeWidth: 1.5,
                  );
                }).toList(),
              ),
              if (hasPolygon)
                PolygonLayer(
                  polygons: [
                    Polygon(
                      points: _points,
                      color: _drawColor.withValues(alpha: 0.25),
                      borderColor: _drawColor,
                      borderStrokeWidth: 2.5,
                    ),
                  ],
                ),
              PolylineLayer(
                polylines: [
                  if (_points.length >= 2)
                    Polyline(
                      points: [..._points, if (hasPolygon) _points.first],
                      color: _drawColor,
                      strokeWidth: 2,
                      pattern: const StrokePattern.dotted(),
                    ),
                ],
              ),
              MarkerLayer(
                markers: _points.asMap().entries.map((e) {
                  final isFirst = e.key == 0;
                  return Marker(
                    point: e.value,
                    width: isFirst ? 20 : 14,
                    height: isFirst ? 20 : 14,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isFirst ? _drawColor : Colors.white,
                        border: Border.all(
                          color: _drawColor,
                          width: 2,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),

          // Instruction banner
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _points.isEmpty
                    ? 'Tap the map to place polygon points'
                    : _points.length < 3
                    ? 'Keep tapping — need ${3 - _points.length} more point(s)'
                    : '${_points.length} points  •  tap to add more',
                style: const TextStyle(color: Colors.white, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
          ),

          // Bottom panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.of(context).padding.bottom,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 12,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Region Name',
                      hintText: widget.parentZoneName != null
                          ? 'e.g. ${widget.parentZoneName} — no-delivery'
                          : 'e.g. George Town',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _noDelivery,
                    activeThumbColor: const Color(0xFFEF4444),
                    title: const Text('No-delivery area',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                      'Block delivery to any address inside this area',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (v) => setState(() => _noDelivery = v),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_points.length} point${_points.length == 1 ? "" : "s"} placed',
                        style: TextStyle(
                          fontSize: 13,
                          color: hasPolygon
                              ? _drawColor
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_points.isNotEmpty)
                        TextButton.icon(
                          icon: const Icon(Icons.undo, size: 16),
                          label: const Text('Undo'),
                          onPressed: _undoLast,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.check, color: Colors.white),
                      label: Text(
                        _noDelivery ? 'Save No-Delivery Area' : 'Save Region',
                        style: const TextStyle(color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: hasPolygon ? _drawColor : Colors.grey,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: hasPolygon ? _submit : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
