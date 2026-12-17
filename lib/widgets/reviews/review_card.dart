import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

/// A single review rendered consistently wherever reviews are shown — admin,
/// restaurant owner and driver surfaces. Reads the `reviews` table row shape:
/// rating, food_quality, delivery_speed, driver_behavior, review_text,
/// response_text, created_at, and an optional embedded `users(name)`.
///
/// Theme-aware so it looks right on both the dark operator screens and the
/// lighter customer screens.
class ReviewCard extends StatelessWidget {
  const ReviewCard({
    super.key,
    required this.review,
    this.subtitle,
    this.responseLabel = 'Response',
  });

  final Map<String, dynamic> review;

  /// Optional line under the reviewer (e.g. the restaurant or driver name,
  /// used on the admin screen where reviews span many subjects).
  final String? subtitle;

  /// Label shown above an owner/admin response block.
  final String responseLabel;

  static double ratingOf(Map<String, dynamic> r) =>
      (r['rating'] as num?)?.toDouble() ?? 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rating = ratingOf(review);
    final text =
        (review['review_text'] as String?) ?? (review['review'] as String?);
    final name = (review['users'] as Map?)?['name'] as String? ?? 'Customer';
    final createdAt = review['created_at'] as String?;
    final response = review['response_text'] as String?;

    final food = (review['food_quality'] as num?)?.toInt();
    final speed = (review['delivery_speed'] as num?)?.toInt();
    final behavior = (review['driver_behavior'] as num?)?.toInt();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: Colors.amber.withValues(alpha: 0.15),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: cs.onSurface)),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w500)),
                    if (createdAt != null)
                      Text(_fmt(createdAt),
                          style:
                              TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              _Stars(rating: rating),
            ],
          ),
          if (food != null || speed != null || behavior != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (food != null) _SubRating(label: 'Food', value: food),
                if (speed != null) _SubRating(label: 'Speed', value: speed),
                if (behavior != null)
                  _SubRating(label: 'Driver', value: behavior),
              ],
            ),
          ],
          if (text != null && text.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(text,
                style: TextStyle(fontSize: 13, height: 1.4, color: cs.onSurface)),
          ],
          if (response != null && response.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border:
                    Border.all(color: const Color(0xFF0EA5E9).withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.reply_rounded,
                          size: 14, color: Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                      Text(responseLabel,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0284C7))),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(response,
                      style: TextStyle(
                          fontSize: 12, height: 1.4, color: cs.onSurface)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _fmt(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inDays == 0) return 'Today';
      if (diff.inDays == 1) return 'Yesterday';
      if (diff.inDays < 7) return '${diff.inDays} days ago';
      return DateFormat('MMM d, y').format(dt);
    } catch (_) {
      return '';
    }
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating});
  final double rating;
  @override
  Widget build(BuildContext context) {
    final r = rating.round();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(
          i < r ? Icons.star_rounded : Icons.star_outline_rounded,
          size: 16,
          color: i < r ? Colors.amber : Colors.grey,
        ),
      ),
    );
  }
}

class _SubRating extends StatelessWidget {
  const _SubRating({required this.label, required this.value});
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label ',
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB45309))),
          const Icon(Icons.star_rounded, size: 12, color: Colors.amber),
          Text(' $value',
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFB45309))),
        ],
      ),
    );
  }
}

/// A compact header summarising an entity's rating: big average, star row,
/// and total count. Used atop the driver and restaurant review lists.
class RatingSummaryHeader extends StatelessWidget {
  const RatingSummaryHeader({
    super.key,
    required this.average,
    required this.count,
  });

  final double average;
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Column(
            children: [
              Text(average > 0 ? average.toStringAsFixed(1) : '—',
                  style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface)),
              _Stars(rating: average),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count ${count == 1 ? 'review' : 'reviews'}',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface)),
                const SizedBox(height: 4),
                Text(
                  count == 0
                      ? 'No reviews yet'
                      : 'Based on customer ratings',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
