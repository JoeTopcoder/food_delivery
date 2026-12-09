import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../utils/app_theme.dart';

/// AI Menu Photos — finds clean web photos for menu items that have none and
/// re-hosts them in our own bucket, then lets an admin approve each one before
/// it goes live. Backed by the `menu-image-finder` edge function and the
/// `menu_image_suggestions` table. Auto-apply skips the review step.
class AdminMenuPhotosScreen extends StatefulWidget {
  const AdminMenuPhotosScreen({super.key});

  @override
  State<AdminMenuPhotosScreen> createState() => _AdminMenuPhotosScreenState();
}

class _AdminMenuPhotosScreenState extends State<AdminMenuPhotosScreen> {
  final _client = Supabase.instance.client;

  bool _running = false;
  bool _loadingQueue = true;
  bool _autoApply = false;
  String? _message;
  String? _error;

  int _missingCount = 0;
  List<Map<String, dynamic>> _pending = [];
  final Map<String, String> _restaurantNames = {};
  final Set<String> _busyIds = {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loadingQueue = true;
      _error = null;
    });
    try {
      // Count items still missing an image (approved restaurants, non-mock).
      final missing = await _client
          .from('menus')
          .select('id')
          .or('image_url.is.null,image_url.eq.')
          .or('is_mock_data.is.null,is_mock_data.eq.false')
          .count();

      final pending = await _client
          .from('menu_image_suggestions')
          .select('*')
          .eq('status', 'pending')
          .order('created_at', ascending: false)
          .limit(100);

      final pendingList = List<Map<String, dynamic>>.from(pending);

      // Resolve restaurant names for the pending items so each card says which
      // restaurant the photo is for.
      final restaurantIds = pendingList
          .map((r) => r['restaurant_id'] as String?)
          .whereType<String>()
          .toSet()
          .where((id) => !_restaurantNames.containsKey(id))
          .toList();
      if (restaurantIds.isNotEmpty) {
        final rows = await _client
            .from('restaurants')
            .select('id, name')
            .inFilter('id', restaurantIds);
        for (final row in rows) {
          _restaurantNames[row['id'] as String] = (row['name'] as String?) ?? '';
        }
      }

      if (!mounted) return;
      setState(() {
        _missingCount = missing.count;
        _pending = pendingList;
        _loadingQueue = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingQueue = false;
      });
    }
  }

  Future<void> _findPhotos() async {
    setState(() {
      _running = true;
      _message = null;
      _error = null;
    });
    try {
      final res = await _client.functions.invoke(
        'menu-image-finder',
        body: {'limit': 20, 'autoApply': _autoApply},
      );
      final data = res.data;
      if (data is Map && data['error'] != null) throw Exception(data['error']);
      final applied = (data['applied'] ?? 0) as int;
      final pending = (data['pending'] ?? 0) as int;
      final failed = (data['failed'] ?? 0) as int;
      if (!mounted) return;
      setState(() {
        _message = _autoApply
            ? 'Applied $applied photos directly. $failed had no good match.'
            : 'Found $pending photos to review. $failed had no good match.';
        _running = false;
      });
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _running = false;
      });
    }
  }

  Future<void> _decide(Map<String, dynamic> row, bool approve) async {
    final id = row['id'] as String;
    final itemId = row['menu_item_id'] as String;
    final imageUrl = row['image_url'] as String?;
    setState(() => _busyIds.add(id));
    try {
      if (approve && imageUrl != null) {
        await _client.from('menus').update({'image_url': imageUrl}).eq('id', itemId);
        await _client.from('menu_image_suggestions').update({
          'status': 'applied',
          'reviewed_at': DateTime.now().toIso8601String(),
          'reviewed_by': _client.auth.currentUser?.id,
        }).eq('id', id);
      } else {
        await _client.from('menu_image_suggestions').update({
          'status': 'rejected',
          'reviewed_at': DateTime.now().toIso8601String(),
          'reviewed_by': _client.auth.currentUser?.id,
        }).eq('id', id);
      }
      if (!mounted) return;
      setState(() {
        _pending.removeWhere((r) => r['id'] == id);
        _busyIds.remove(id);
        if (approve) _missingCount = (_missingCount - 1).clamp(0, 1 << 30);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyIds.remove(id);
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Menu Photos',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _loadingQueue ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.image_search, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$_missingCount items have no photo',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        const Text(
                          'Search the web for a clean food photo, re-host it, and approve each before it goes live.',
                          style: TextStyle(fontSize: 12.5, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _autoApply,
              onChanged: _running ? null : (v) => setState(() => _autoApply = v),
              title: const Text('Auto-apply best match',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: const Text(
                'Skip review and write the top photo straight onto the item. Faster, but a wrong photo can slip through.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _running ? null : _findPhotos,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: _running
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.auto_awesome),
                label: Text(_running ? 'Searching the web…' : 'Find photos (next 20)'),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(_message!, style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                const Text('To review',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                if (!_loadingQueue)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${_pending.length}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingQueue)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_pending.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: Text('Nothing waiting for review.',
                      style: TextStyle(color: Colors.black45)),
                ),
              )
            else
              ..._pending.map(_suggestionCard),
          ],
        ),
      ),
    );
  }

  Widget _suggestionCard(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final name = (row['item_name'] as String?) ?? 'Menu item';
    final imageUrl = row['image_url'] as String?;
    final domain = (row['source_domain'] as String?) ?? '';
    final restaurantId = row['restaurant_id'] as String?;
    final restaurant = (restaurantId != null ? _restaurantNames[restaurantId] : null) ?? '';
    final busy = _busyIds.contains(id);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: imageUrl == null
                ? const ColoredBox(color: Color(0xFFEDEDED), child: Icon(Icons.image_not_supported))
                : Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(
                        color: Color(0xFFEDEDED),
                        child: Icon(Icons.broken_image, color: Colors.black38)),
                    loadingBuilder: (c, child, progress) => progress == null
                        ? child
                        : const ColoredBox(
                            color: Color(0xFFF5F5F5),
                            child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (restaurant.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.storefront_rounded, size: 14, color: AppTheme.primaryColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(restaurant,
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Text(name,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (domain.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('from $domain',
                      style: const TextStyle(fontSize: 12, color: Colors.black45)),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : () => _decide(row, false),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Reject'),
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: busy ? null : () => _decide(row, true),
                        icon: busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check, size: 18),
                        label: const Text('Use photo'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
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
}
