import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../widgets/reviews/review_card.dart';

/// A driver's own ratings & reviews. Reviewers stay as "Customer" (no personal
/// data), but drivers see their stars, the delivery-speed / behaviour sub-scores
/// and any written feedback.
class DriverReviewsScreen extends ConsumerStatefulWidget {
  final String driverId;
  const DriverReviewsScreen({super.key, required this.driverId});

  @override
  ConsumerState<DriverReviewsScreen> createState() =>
      _DriverReviewsScreenState();
}

class _DriverReviewsScreenState extends ConsumerState<DriverReviewsScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(restaurantServiceProvider).getDriverReviews(widget.driverId);
  }

  Future<void> _refresh() async {
    final f = ref.read(restaurantServiceProvider).getDriverReviews(widget.driverId);
    setState(() => _future = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1117),
      appBar: AppBar(
        title: const Text('My Reviews',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF1E2030),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoadingIndicator(message: 'Loading reviews...');
          }
          if (snap.hasError) {
            return AppErrorState(message: friendlyError(snap.error));
          }
          final reviews = snap.data ?? [];
          final rated = reviews
              .map(ReviewCard.ratingOf)
              .where((r) => r > 0)
              .toList();
          final avg = rated.isEmpty
              ? 0.0
              : rated.reduce((a, b) => a + b) / rated.length;

          return RefreshIndicator(
            color: AppTheme.primaryColor,
            backgroundColor: const Color(0xFF1E2030),
            onRefresh: _refresh,
            child: Theme(
              data: Theme.of(context).copyWith(
                cardColor: const Color(0xFF1E2030),
                dividerColor: const Color(0xFF2A2D3E),
                colorScheme: Theme.of(context).colorScheme.copyWith(
                      onSurface: Colors.white,
                      onSurfaceVariant: Colors.white70,
                    ),
              ),
              child: ListView(
              physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics()),
              padding: const EdgeInsets.all(16),
              children: [
                RatingSummaryHeader(average: avg, count: reviews.length),
                if (reviews.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: AppEmptyState(
                      icon: Icons.rate_review_outlined,
                      title: 'No reviews yet',
                      subtitle:
                          'Ratings from your deliveries will appear here.',
                    ),
                  )
                else
                  ...reviews.map((r) => ReviewCard(review: r)),
              ],
            ),
            ),
          );
        },
      ),
    );
  }
}
