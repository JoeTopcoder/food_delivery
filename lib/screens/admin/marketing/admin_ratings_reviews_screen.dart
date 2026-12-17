import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../utils/app_theme.dart';
import '../../../widgets/reviews/review_card.dart';

/// Admin view of all ratings & reviews, split into Restaurants and Drivers.
/// Each tab lists every rated entity once (name · average · count), expanding
/// to that entity's individual reviews.
class AdminRatingsReviewsScreen extends StatefulWidget {
  const AdminRatingsReviewsScreen({super.key});

  @override
  State<AdminRatingsReviewsScreen> createState() =>
      _AdminRatingsReviewsScreenState();
}

class _AdminRatingsReviewsScreenState extends State<AdminRatingsReviewsScreen> {
  final _client = Supabase.instance.client;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _reviews = [];
  Map<String, String> _driverNames = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _client
          .from('reviews')
          .select('*, restaurants(name), users!reviews_user_id_fkey(name)')
          .order('created_at', ascending: false);
      final reviews = List<Map<String, dynamic>>.from(rows as List);

      // Resolve driver display names for the Drivers tab.
      final driverIds = reviews
          .map((r) => r['driver_id'] as String?)
          .whereType<String>()
          .toSet()
          .toList();
      final Map<String, String> driverNames = {};
      if (driverIds.isNotEmpty) {
        final drows = await _client
            .from('drivers')
            .select('id, full_name')
            .inFilter('id', driverIds);
        for (final d in (drows as List)) {
          final id = d['id'] as String?;
          if (id != null) {
            driverNames[id] = (d['full_name'] as String?)?.trim().isNotEmpty == true
                ? d['full_name'] as String
                : 'Driver';
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _reviews = reviews;
        _driverNames = driverNames;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  /// Groups reviews by an entity key, returning groups sorted by review count.
  List<_Group> _group({
    required bool Function(Map<String, dynamic>) keep,
    required String Function(Map<String, dynamic>) keyOf,
    required String Function(Map<String, dynamic>) nameOf,
  }) {
    final Map<String, _Group> byKey = {};
    for (final r in _reviews) {
      if (!keep(r)) continue;
      final k = keyOf(r);
      if (k.isEmpty) continue;
      byKey.putIfAbsent(k, () => _Group(name: nameOf(r))).reviews.add(r);
    }
    final list = byKey.values.toList()
      ..sort((a, b) => b.reviews.length.compareTo(a.reviews.length));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F1117),
        appBar: AppBar(
          title: const Text('Ratings & Reviews',
              style:
                  TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          backgroundColor: const Color(0xFF1E2030),
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            IconButton(
                icon: const Icon(Icons.refresh_rounded), onPressed: _load),
          ],
          bottom: TabBar(
            indicatorColor: AppTheme.primaryColor,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            tabs: const [
              Tab(text: 'Restaurants'),
              Tab(text: 'Drivers'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.white70)),
                    ),
                  )
                : TabBarView(
                    children: [
                      _GroupList(
                        groups: _group(
                          keep: (r) => r['restaurant_id'] != null,
                          keyOf: (r) => r['restaurant_id'] as String? ?? '',
                          nameOf: (r) =>
                              (r['restaurants'] as Map?)?['name'] as String? ??
                              'Restaurant',
                        ),
                        emptyText: 'No restaurant reviews yet',
                      ),
                      _GroupList(
                        groups: _group(
                          keep: (r) => r['driver_id'] != null,
                          keyOf: (r) => r['driver_id'] as String? ?? '',
                          nameOf: (r) =>
                              _driverNames[r['driver_id']] ?? 'Driver',
                        ),
                        emptyText: 'No driver reviews yet',
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _Group {
  _Group({required this.name});
  final String name;
  final List<Map<String, dynamic>> reviews = [];

  double get average {
    final rated =
        reviews.map(ReviewCard.ratingOf).where((r) => r > 0).toList();
    if (rated.isEmpty) return 0;
    return rated.reduce((a, b) => a + b) / rated.length;
  }
}

class _GroupList extends StatelessWidget {
  const _GroupList({required this.groups, required this.emptyText});
  final List<_Group> groups;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.reviews_outlined, size: 56, color: Color(0xFF4B5563)),
            const SizedBox(height: 12),
            Text(emptyText,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: groups.length,
      itemBuilder: (context, i) => _EntityTile(group: groups[i]),
    );
  }
}

class _EntityTile extends StatelessWidget {
  const _EntityTile({required this.group});
  final _Group group;

  @override
  Widget build(BuildContext context) {
    final avg = group.average;
    final count = group.reviews.length;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2030),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2A2D3E)),
      ),
      child: Theme(
        // Make the embedded ReviewCards render for a dark surface.
        data: Theme.of(context).copyWith(
          cardColor: const Color(0xFF161824),
          dividerColor: const Color(0xFF2A2D3E),
          colorScheme: Theme.of(context).colorScheme.copyWith(
                onSurface: Colors.white,
                onSurfaceVariant: Colors.white70,
              ),
        ),
        child: ExpansionTile(
          iconColor: Colors.white70,
          collapsedIconColor: Colors.white70,
          title: Text(group.name,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
                const SizedBox(width: 3),
                Text(avg > 0 ? avg.toStringAsFixed(1) : '—',
                    style: const TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5)),
                const SizedBox(width: 8),
                Text('$count ${count == 1 ? 'review' : 'reviews'}',
                    style: const TextStyle(
                        color: Colors.white60, fontSize: 12.5)),
              ],
            ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          children: group.reviews
              .map((r) => ReviewCard(
                    review: r,
                    responseLabel: 'Response',
                  ))
              .toList(),
        ),
      ),
    );
  }
}
