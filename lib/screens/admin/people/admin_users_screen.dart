import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../../../utils/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/user/user_model.dart' as user_models;
import '../../../providers/admin/admin_provider.dart';
import '../../../providers/auth_user/user_provider.dart' show CartItem;
import '../../../utils/friendly_error.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../widgets/common/full_screen_image.dart';
import 'package:food_driver/config/app_constants.dart';
import '../finance/admin_wallet_adjust_sheet.dart';
import '../finance/admin_wallet_history_screen.dart';
import '../../../config/supabase_config.dart';

/// userId → Stripe Radar risk level ('normal' | 'elevated' | 'highest'),
/// stored on users by the stripe-payment / sync-stripe-risk functions. Only
/// users with a recorded risk level appear in the map.
final userRiskLevelsProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final rows = await SupabaseConfig.client
      .from('users')
      .select('id, stripe_risk_level')
      .not('stripe_risk_level', 'is', null);
  final map = <String, String>{};
  for (final r in (rows as List)) {
    final id = r['id'] as String?;
    final lvl = (r['stripe_risk_level'] as String?)?.trim();
    if (id != null && lvl != null && lvl.isNotEmpty) map[id] = lvl;
  }
  return map;
});

/// Distinct delivery addresses the customer's ORDERS were actually sent to
/// (separate from their saved addresses — an order may have gone somewhere not
/// saved). Deduped by address text, with how many orders went there and when
/// it was last used. Most-used first.
final customerDeliveryAddressesProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, userId) async {
  final rows = await SupabaseConfig.client
      .from('orders')
      .select('delivery_address, delivery_latitude, delivery_longitude, created_at')
      .eq('user_id', userId)
      .not('delivery_address', 'is', null)
      .order('created_at', ascending: false)
      .limit(200);
  final map = <String, Map<String, dynamic>>{};
  for (final r in (rows as List)) {
    final addr = (r['delivery_address'] as String?)?.trim() ?? '';
    if (addr.isEmpty) continue;
    final key = addr.toLowerCase();
    final existing = map[key];
    if (existing == null) {
      map[key] = {
        'address': addr,
        'latitude': r['delivery_latitude'],
        'longitude': r['delivery_longitude'],
        'count': 1,
        'last': r['created_at'],
      };
    } else {
      existing['count'] = (existing['count'] as int) + 1;
    }
  }
  final list = map.values.toList()
    ..sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
  return list;
});

/// Small coloured chip for a Stripe risk level. Returns an empty box for an
/// unknown/empty level so it can be dropped in beside a name unconditionally.
class StripeRiskBadge extends StatelessWidget {
  final String? level;
  /// Icon-only (no text) — used in the tight list row so it can't overflow.
  final bool compact;
  const StripeRiskBadge({super.key, required this.level, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final l = (level ?? '').toLowerCase();
    final (Color c, String label) = switch (l) {
      'highest' => (const Color(0xFFEF4444), 'High risk'),
      'elevated' => (const Color(0xFFF59E0B), 'Elevated'),
      'normal' => (const Color(0xFF10B981), 'Normal'),
      _ => (const Color(0xFF9CA3AF), ''),
    };
    if (label.isEmpty) return const SizedBox.shrink();
    if (compact) {
      return Tooltip(
        message: 'Stripe risk: $label',
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(Icons.shield_rounded, size: 13, color: c),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.shield_rounded, size: 11, color: c),
        const SizedBox(width: 3),
        Text(label,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c)),
      ]),
    );
  }
}

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final _searchCtrl = TextEditingController();
  String _selectedRole = 'all';
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(allUsersProvider);
    ref.invalidate(usersByRoleProvider);
    ref.invalidate(userSearchProvider);
    ref.invalidate(userStatisticsProvider);
    ref.invalidate(platformBreakdownProvider);
    ref.invalidate(usersWithCardsProvider);
    ref.invalidate(usersWithCartsProvider);
    ref.invalidate(userRiskLevelsProvider);
  }

  /// Pull the latest Stripe Radar risk level for every user with a Stripe
  /// customer (backfill), then refresh the list badges.
  Future<void> _syncStripeRisk() async {
    AppSnackbar.info(context, 'Syncing Stripe risk levels…');
    try {
      final res = await SupabaseConfig.client.functions
          .invoke('sync-stripe-risk', body: {'all': true});
      final data = res.data is Map ? res.data as Map : const {};
      final updated = (data['updated'] as num?)?.toInt() ?? 0;
      ref.invalidate(userRiskLevelsProvider);
      if (mounted) {
        AppSnackbar.success(
            context, 'Stripe risk synced — $updated user(s) updated.');
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  void _showUserDetails(user_models.User user) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UserDetailsSheet(
        user: user,
        onBanToggle: () => _toggleBan(user),
        onMessage: () => _messageUser(user),
      ),
    );
  }

  /// Start a chat with a customer. Chat is order-based, so this opens a
  /// conversation on the customer's most recent order (which they already see
  /// and can reply to from order tracking/history). Admins are authorised to
  /// message on any order server-side (send_message_secure).
  Future<void> _messageUser(user_models.User user) async {
    try {
      final row = await SupabaseConfig.client
          .from('orders')
          .select('id')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final orderId = row?['id'] as String?;
      if (orderId == null) {
        if (mounted) {
          AppSnackbar.info(context,
              '${user.name ?? 'This customer'} has no orders yet, so there\'s no chat to start.');
        }
        return;
      }
      if (!mounted) return;
      Navigator.pushNamed(context, '/chat', arguments: {
        'orderId': orderId,
        'otherPartyName': user.name ?? user.email ?? 'Customer',
        'receiverId': user.id,
      });
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Future<void> _toggleBan(user_models.User user) async {
    final isBanning = user.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(isBanning ? 'Ban User?' : 'Unban User?'),
        content: Text(
          isBanning
              ? 'Ban "${user.name ?? user.email}"? They will lose access to the app.'
              : 'Restore access for "${user.name ?? user.email}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isBanning ? Colors.red : Colors.green,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(isBanning ? 'Ban' : 'Unban'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(adminServiceProvider)
          .toggleUserStatus(user.id, !user.isActive);
      ref.invalidate(allUsersProvider);
      ref.invalidate(usersByRoleProvider);
      ref.invalidate(userSearchProvider);
      if (mounted) {
        AppSnackbar.success(
          context,
          '${user.name ?? user.email} ${isBanning ? 'banned' : 'unbanned'}',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = _searchQuery.isNotEmpty
        ? ref.watch(userSearchProvider(_searchQuery))
        : _selectedRole == 'all'
        ? ref.watch(allUsersProvider((0, 100)))
        : ref.watch(usersByRoleProvider(_selectedRole));

    // Per-role counts for the filter chips (e.g. "Customers (1,204)").
    final stats = ref.watch(userStatisticsProvider).valueOrNull;
    final roleCounts = <String, int?>{
      'all': stats?['total_users'] as int?,
      'user': stats?['customers'] as int?,
      'restaurant': stats?['restaurants'] as int?,
      'driver': stats?['drivers'] as int?,
    };
    String fmtCount(int n) {
      final s = n.toString();
      final b = StringBuffer();
      for (var i = 0; i < s.length; i++) {
        if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
        b.write(s[i]);
      }
      return b.toString();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'User Management',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Sync Stripe risk levels',
            icon: const Icon(Icons.shield_rounded),
            onPressed: _syncStripeRisk,
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Search & Filter ───────────────────────────────────────────────
          Container(
            color: AppTheme.primaryColor,
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search by name or email…',
                      hintStyle: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        color: AppTheme.primaryColor,
                        size: 20,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.close,
                                size: 18,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppTheme.primaryColor,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['all', 'user', 'restaurant', 'driver'].map((
                        role,
                      ) {
                        final selected = _selectedRole == role;
                        final baseLabel = role == 'all'
                            ? 'All'
                            : role == 'user'
                            ? 'Customers'
                            : '${role[0].toUpperCase()}${role.substring(1)}s';
                        final count = roleCounts[role];
                        final label = count == null
                            ? baseLabel
                            : '$baseLabel (${fmtCount(count)})';
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFF374151),
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            selected: selected,
                            onSelected: (_) =>
                                setState(() => _selectedRole = role),
                            selectedColor: AppTheme.primaryColor,
                            backgroundColor: Theme.of(context).cardColor,
                            checkmarkColor: Colors.white,
                            side: BorderSide(
                              color: selected
                                  ? AppTheme.primaryColor
                                  : Colors.grey[300]!,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Platform split (Android vs iOS) ───────────────────────────────
          const _PlatformBreakdownBanner(),

          // ── User List ─────────────────────────────────────────────────────
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              color: AppTheme.primaryColor,
              child: usersAsync.when(
                data: (users) {
                  if (users.isEmpty) {
                    return ListView(
                      children: const [
                        SizedBox(height: 80),
                        AppEmptyState(
                          icon: Icons.people_outline,
                          title: 'No users found',
                        ),
                      ],
                    );
                  }

                  final addressMap =
                      ref.watch(userDefaultAddressesProvider).valueOrNull ??
                          const <String, String>{};
                  final cards = ref.watch(usersWithCardsProvider).valueOrNull;
                  final cartUsers =
                      ref.watch(usersWithCartsProvider).valueOrNull;
                  final riskMap =
                      ref.watch(userRiskLevelsProvider).valueOrNull ??
                          const <String, String>{};
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      final cardStatus = cards == null
                          ? null
                          : cards.verified.contains(user.id)
                              ? 'verified'
                              : cards.anyCard.contains(user.id)
                                  ? 'unverified'
                                  : 'none';
                      return _UserCard(
                        user: user,
                        cardStatus: cardStatus,
                        riskLevel: riskMap[user.id],
                        hasCart: cartUsers?.contains(user.id) ?? false,
                        address: user.address?.trim().isNotEmpty == true
                            ? user.address
                            : addressMap[user.id],
                        onDetails: () => _showUserDetails(user),
                        onBanToggle: () => _toggleBan(user),
                        onMessage: () => _messageUser(user),
                        onWalletAdjust: () => AdminWalletAdjustSheet.show(
                          context,
                          userId: user.id,
                          customerName: user.name ?? user.email ?? 'User',
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(
                  child: AppLoadingIndicator(message: 'Loading users...'),
                ),
                error: (e, _) => ListView(
                  children: [
                    const SizedBox(height: 80),
                    AppErrorState(message: friendlyError(e), onRetry: _refresh),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Platform Breakdown Banner ───────────────────────────────────────────────

/// Compact banner at the top of User Management showing what share of the user
/// base is on Android vs iOS (vs Web). Percentages are of users who HAVE a
/// platform recorded; older accounts with no platform yet are noted separately
/// so they don't skew the split.
class _PlatformBreakdownBanner extends ConsumerWidget {
  const _PlatformBreakdownBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(platformBreakdownProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (d) {
        final known = d['known'] ?? 0;
        if (known == 0) return const SizedBox.shrink();
        final android = d['android'] ?? 0;
        final ios = d['ios'] ?? 0;
        final web = d['web'] ?? 0;
        final unknown = d['unknown'] ?? 0;

        double pct(int n) => known == 0 ? 0 : 100.0 * n / known;
        String p(int n) => '${pct(n).toStringAsFixed(1)}%';

        const androidColor = Color(0xFF3DDC84);
        const iosColor = Color(0xFF111827);
        const webColor = Color(0xFF2563EB);

        final leader = android == ios
            ? 'Android and iOS are even'
            : android > ios
                ? 'Android leads by ${(pct(android) - pct(ios)).toStringAsFixed(1)} pts'
                : 'iOS leads by ${(pct(ios) - pct(android)).toStringAsFixed(1)} pts';

        final segments = <({int n, Color c})>[
          (n: android, c: androidColor),
          (n: ios, c: iosColor),
          if (web > 0) (n: web, c: webColor),
        ];

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.devices_rounded,
                      size: 16, color: Color(0xFF6B7280)),
                  const SizedBox(width: 6),
                  const Text(
                    'Platform Split',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const Spacer(),
                  Text(
                    leader,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: android >= ios ? androidColor : iosColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Proportional bar
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 12,
                  child: Row(
                    children: [
                      for (final s in segments)
                        if (s.n > 0)
                          Expanded(
                            flex: s.n,
                            child: Container(color: s.c),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _legend(Icons.android, 'Android', p(android), android,
                      androidColor),
                  _legend(Icons.apple, 'iOS', p(ios), ios, iosColor),
                  if (web > 0)
                    _legend(Icons.language, 'Web', p(web), web, webColor),
                ],
              ),
              if (unknown > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '$known of ${d['total'] ?? known} users have a platform recorded '
                  '· $unknown not yet tracked',
                  style: const TextStyle(
                      fontSize: 11, color: Color(0xFF9CA3AF)),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _legend(
      IconData icon, String label, String pct, int count, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(
          '$label  ',
          style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
        ),
        Text(
          pct,
          style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w800, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          '($count)',
          style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
        ),
      ],
    );
  }
}

// ─── User Card ──────────────────────────────────────────────────────────────

class _UserCard extends StatelessWidget {
  final user_models.User user;
  final String? address;
  /// 'verified' (has a usable card), 'unverified' (card added but not verified),
  /// 'none' (no card on file), or null while the card data is still loading.
  final String? cardStatus;
  /// Stripe Radar risk level ('normal'|'elevated'|'highest') or null if unknown.
  final String? riskLevel;
  /// Whether the customer has items sitting in a server-synced cart right now.
  final bool hasCart;
  final VoidCallback onDetails;
  final VoidCallback onBanToggle;
  final VoidCallback onWalletAdjust;
  final VoidCallback onMessage;

  const _UserCard({
    required this.user,
    this.address,
    this.cardStatus,
    this.riskLevel,
    this.hasCart = false,
    required this.onDetails,
    required this.onBanToggle,
    required this.onWalletAdjust,
    required this.onMessage,
  });

  Color get _roleColor {
    switch (user.role) {
      case 'admin':
        return const Color(0xFF6366F1);
      case 'restaurant':
        return AppTheme.primaryColor;
      case 'driver':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFF6B7280);
    }
  }

  String get _roleLabel {
    switch (user.role) {
      case 'customer':
      case 'user':
        return 'Customer';
      case 'service_provider':
        return 'Service Provider';
      case 'admin':
        return 'Admin';
      default:
        return user.role
            .split('_')
            .map((w) => w.isNotEmpty ? w[0].toUpperCase() + w.substring(1) : w)
            .join(' ');
    }
  }

  Widget _initialAvatarTile(String initial) => Container(
        color: _roleColor.withValues(alpha: 0.15),
        alignment: Alignment.center,
        child: Text(
          initial,
          style: TextStyle(
            color: _roleColor,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isActive = user.isActive;
    final email = user.email ?? '';
    final initial = (user.name?.isNotEmpty ?? false)
        ? user.name![0].toUpperCase()
        : (email.isNotEmpty ? email[0].toUpperCase() : 'U');

    return GestureDetector(
      onTap: onDetails,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Avatar — show the uploaded profile picture when the user has
              // one, else fall back to the coloured initial.
              ClipOval(
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: (user.profileImageUrl != null &&
                          user.profileImageUrl!.isNotEmpty)
                      ? Image.network(
                          user.profileImageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _initialAvatarTile(initial),
                        )
                      : _initialAvatarTile(initial),
                ),
              ),
              const SizedBox(width: 12),

              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            user.name ?? 'No name',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (riskLevel != null) ...[
                          const SizedBox(width: 6),
                          StripeRiskBadge(level: riskLevel, compact: true),
                        ],
                        const SizedBox(width: 6),
                        _badge(
                          isActive ? 'Active' : 'Banned',
                          isActive ? Colors.green : Colors.red,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if ((address ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(Icons.location_on_outlined,
                                size: 12, color: Color(0xFF9CA3AF)),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              address!.trim(),
                              style: TextStyle(
                                fontSize: 11.5,
                                color:
                                    Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 4),
                    // Wrap (not Row) so the role / platform / card / phone chips
                    // flow onto a second line instead of overflowing when they
                    // don't all fit — "Card • unverified" is wide enough to blow
                    // out a fixed Row on narrow phones.
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _badge(_roleLabel, _roleColor, small: true),
                        if (user.devicePlatform != null)
                          _platformChip(user.devicePlatform!),
                        if (cardStatus != null) _cardChip(cardStatus!),
                        if (hasCart) _cartChip(),
                        if (user.phone != null && user.phone!.isNotEmpty)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 150),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.phone,
                                    size: 11, color: Color(0xFF9CA3AF)),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    user.phone!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Call button
              if (user.phone != null && user.phone!.isNotEmpty)
                IconButton(
                  icon: const Icon(
                    Icons.call_rounded,
                    color: Color(0xFF10B981),
                    size: 20,
                  ),
                  tooltip: 'Call ${user.name ?? 'user'}',
                  onPressed: () =>
                      launchUrl(Uri(scheme: 'tel', path: user.phone!)),
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(8),
                ),

              // Menu
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert,
                  color: Color(0xFF9CA3AF),
                  size: 20,
                ),
                onSelected: (action) {
                  if (action == 'details') {
                    onDetails();
                  } else if (action == 'message') {
                    onMessage();
                  } else if (action == 'wallet') {
                    onWalletAdjust();
                  } else if (action == 'wallet_history') {
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => AdminWalletHistoryScreen(
                        userId: user.id, userName: user.name ?? 'Customer'),
                    ));
                  } else {
                    onBanToggle();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'details',
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 18),
                        SizedBox(width: 8),
                        Text('View Details'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'message',
                    child: Row(
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded,
                            size: 18, color: Color(0xFF2563EB)),
                        SizedBox(width: 8),
                        Text('Message',
                            style: TextStyle(color: Color(0xFF2563EB))),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'wallet_history',
                    child: Row(
                      children: [
                        Icon(Icons.history_rounded, size: 18, color: Color(0xFF2563EB)),
                        SizedBox(width: 8),
                        Text('Wallet History', style: TextStyle(color: Color(0xFF2563EB))),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'wallet',
                    child: Row(
                      children: [
                        Icon(Icons.account_balance_wallet_rounded,
                            size: 18, color: Color(0xFF10B981)),
                        SizedBox(width: 8),
                        Text('Adjust Wallet',
                            style: TextStyle(color: Color(0xFF10B981))),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Row(
                      children: [
                        Icon(
                          isActive ? Icons.block : Icons.check_circle_outline,
                          size: 18,
                          color: isActive ? Colors.red : Colors.green,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isActive ? 'Ban User' : 'Unban User',
                          style: TextStyle(
                            color: isActive ? Colors.red : Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Small chip showing the platform the customer last opened the app on.
  /// Null (never recorded yet) renders nothing.
  Widget _platformChip(String platform) {
    final (IconData icon, String label, Color color) = switch (platform) {
      'ios' => (Icons.apple, 'iOS', const Color(0xFF111827)),
      'android' => (Icons.android, 'Android', const Color(0xFF3DDC84)),
      'web' => (Icons.language, 'Web', const Color(0xFF2563EB)),
      _ => (Icons.devices_other, 'Other', const Color(0xFF9CA3AF)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  /// Shows at a glance whether the user has a payment card on file:
  /// green = verified/usable, amber = added but not verified, grey = none.
  Widget _cardChip(String status) {
    final (IconData icon, String label, Color color) = switch (status) {
      'verified' => (Icons.credit_card_rounded, 'Card', const Color(0xFF10B981)),
      'unverified' => (
          Icons.credit_card_rounded,
          'Card • unverified',
          const Color(0xFFF59E0B)
        ),
      _ => (Icons.credit_card_off_rounded, 'No card', const Color(0xFF9CA3AF)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  /// Green "In cart" chip shown when the customer has items waiting in a cart.
  Widget _cartChip() {
    const color = Color(0xFF16A34A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shopping_cart_rounded, size: 11, color: color),
          SizedBox(width: 3),
          Text(
            'In cart',
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color, {bool small = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: small ? 10 : 11,
          fontWeight: FontWeight.w600,
          color: color.withValues(alpha: 0.9),
        ),
      ),
    );
  }
}

// ─── User Details Sheet ──────────────────────────────────────────────────────

class _UserDetailsSheet extends ConsumerWidget {
  final user_models.User user;
  final VoidCallback onBanToggle;
  final VoidCallback onMessage;

  const _UserDetailsSheet({
    required this.user,
    required this.onBanToggle,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isActive = user.isActive;
    final roleColor = _roleColor(user.role);
    final email = user.email ?? '';
    final initial = (user.name?.isNotEmpty ?? false)
        ? user.name![0].toUpperCase()
        : (email.isNotEmpty ? email[0].toUpperCase() : 'U');

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 32 + MediaQuery.of(context).padding.bottom),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Header
          Row(
            children: [
              // Profile picture when the customer has one, else an initial.
              // Tapping a real photo opens it full screen.
              GestureDetector(
                onTap: (user.profileImageUrl != null &&
                        user.profileImageUrl!.isNotEmpty)
                    ? () => FullScreenImage.show(
                          context,
                          imageUrl: user.profileImageUrl!,
                          title: user.name ?? 'Profile photo',
                        )
                    : null,
                child: ClipOval(
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: (user.profileImageUrl != null &&
                            user.profileImageUrl!.isNotEmpty)
                        ? Image.network(
                            user.profileImageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                _initialAvatar(roleColor, initial),
                          )
                        : _initialAvatar(roleColor, initial),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name ?? 'No name',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Builder(builder: (_) {
                          final risk = ref
                                  .watch(userRiskLevelsProvider)
                                  .valueOrNull?[user.id];
                          if (risk == null) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: StripeRiskBadge(level: risk),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _chip(
                          user.role == 'user' || user.role == 'customer'
                              ? 'Customer'
                              : user.role[0].toUpperCase() +
                                    user.role.substring(1),
                          roleColor,
                        ),
                        const SizedBox(width: 6),
                        _chip(
                          isActive ? 'Active' : 'Banned',
                          isActive ? Colors.green : Colors.red,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 16),

          // Details
          _row(context, Icons.email_outlined, 'Email', email),
          if (user.phone != null && user.phone!.isNotEmpty)
            _row(context, Icons.phone_outlined, 'Phone', user.phone!),
          if (user.address != null && user.address!.isNotEmpty)
            _row(context, Icons.location_on_outlined, 'Address', user.address!),
          if (user.birthday != null)
            _row(context, Icons.cake_outlined, 'Birthday',
                _formatDate(user.birthday!)),
          if (user.referralCode != null && user.referralCode!.isNotEmpty)
            _row(context, Icons.card_giftcard_outlined, 'Referral',
                user.referralCode!),
          if (user.devicePlatform != null)
            _row(context, Icons.devices_outlined, 'Platform',
                user.devicePlatform!),
          _row(context, Icons.calendar_today_outlined, 'Joined',
              _formatDate(user.createdAt)),
          // Tap to copy the full UUID (admins need it for DB/support lookups).
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: user.id));
              AppSnackbar.success(context, 'User ID copied');
            },
            child: _row(context, Icons.tag, 'User ID', user.id,
                trailing: const Icon(Icons.copy_rounded,
                    size: 14, color: Color(0xFF9CA3AF))),
          ),

          const SizedBox(height: 12),
          // Saved delivery addresses (full text + navigate-to-maps).
          _CustomerAddresses(userId: user.id),

          const SizedBox(height: 12),
          // Where the customer's ORDERS were actually delivered (may differ
          // from their saved addresses).
          _CustomerDeliveryAddresses(userId: user.id),

          const SizedBox(height: 8),
          // Wallet balance + order history summary
          _CustomerActivity(userId: user.id),

          const SizedBox(height: 12),
          // Full list of the customer's past orders, each tappable for detail.
          _CustomerPastOrders(
              userId: user.id, userName: user.name ?? user.email ?? 'Customer'),

          const SizedBox(height: 12),
          // What the customer currently has in their cart (even if not ordered).
          _CustomerCart(userId: user.id),

          const SizedBox(height: 12),
          // Cards on file + card top-up/charge history (successful + failed)
          _UserCardsAndTopups(userId: user.id),

          const SizedBox(height: 20),

          // Message the customer (opens a chat on their latest order).
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onMessage();
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: const Text('Message Customer'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Wallet actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AdminWalletHistoryScreen(
                          userId: user.id,
                          userName: user.name ?? 'Customer',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: const Text('Wallet History'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF2563EB),
                    side: const BorderSide(color: Color(0xFF2563EB)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    AdminWalletAdjustSheet.show(
                      context,
                      userId: user.id,
                      customerName: user.name ?? user.email ?? 'User',
                    );
                  },
                  icon: const Icon(Icons.account_balance_wallet_rounded,
                      size: 18),
                  label: const Text('Adjust'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF10B981),
                    side: const BorderSide(color: Color(0xFF10B981)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Call button
          if (user.phone != null && user.phone!.isNotEmpty) ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () =>
                    launchUrl(Uri(scheme: 'tel', path: user.phone!)),
                icon: const Icon(Icons.call_rounded, size: 18),
                label: Text('Call ${user.name ?? 'User'}'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Action button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onBanToggle();
              },
              icon: Icon(
                isActive ? Icons.block : Icons.check_circle_outline,
                size: 18,
              ),
              label: Text(isActive ? 'Ban This User' : 'Unban This User'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isActive ? Colors.red : Colors.green,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Color _roleColor(String role) {
    switch (role) {
      case 'admin':
        return const Color(0xFF6366F1);
      case 'restaurant':
        return AppTheme.primaryColor;
      case 'driver':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFF6B7280);
    }
  }

  Widget _initialAvatar(Color color, String initial) {
    return Container(
      color: color.withValues(alpha: 0.15),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 22,
        ),
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color.withValues(alpha: 0.9),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, IconData icon, String label, String value,
      {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF9CA3AF)),
          const SizedBox(width: 10),
          SizedBox(
            width: 70,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month]} ${date.day}, ${date.year}';
  }
}

// ─── Customer activity (wallet balance + order summary) ──────────────────────

/// The customer's current carts (server-synced: food and grocery), shown in
/// the admin detail sheet with what's in each, the total, and how long the
/// cart has been sitting.
class _CustomerCart extends ConsumerWidget {
  final String userId;
  const _CustomerCart({required this.userId});

  /// "3d 4h", "2h 15m", "12m", "just now".
  static String _age(DateTime? t) {
    if (t == null) return '—';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes}m';
    if (d.inDays < 1) {
      final m = d.inMinutes % 60;
      return m == 0 ? '${d.inHours}h' : '${d.inHours}h ${m}m';
    }
    final h = d.inHours % 24;
    return h == 0 ? '${d.inDays}d' : '${d.inDays}d ${h}h';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartsAsync = ref.watch(customerCartProvider(userId));
    return cartsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (carts) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.shopping_cart_outlined,
                      size: 16, color: Color(0xFFFF5A1F)),
                  const SizedBox(width: 6),
                  const Text('Current Carts',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const Spacer(),
                  InkWell(
                    onTap: () => ref.invalidate(customerCartProvider(userId)),
                    child: Icon(Icons.refresh_rounded,
                        size: 16, color: Colors.grey.shade600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (carts.isEmpty)
                Text('Food and grocery carts are empty',
                    style:
                        TextStyle(fontSize: 12.5, color: Colors.grey.shade600))
              else
                for (var i = 0; i < carts.length; i++) ...[
                  if (i > 0) const Divider(height: 18),
                  _cartSection(carts[i]),
                ],
            ],
          ),
        );
      },
    );
  }

  Widget _cartSection(Map<String, dynamic> cart) {
    final isGrocery = cart['cart_type'] == 'grocery';
    final count = (cart['item_count'] as num?)?.toInt() ?? 0;
    final created = DateTime.tryParse(cart['created_at']?.toString() ?? '');
    final updated = DateTime.tryParse(cart['updated_at']?.toString() ?? '');
    final store = (cart['store_name'] as String?)?.trim();
    final sym = AppConstants.currencySymbol;

    final lines = <({String name, int qty, double? total})>[];
    double total = 0;
    var totalKnown = true;
    for (final raw in (cart['items'] as List?) ?? const []) {
      final m = Map<String, dynamic>.from(raw as Map);
      try {
        final ci = CartItem.fromJson(m);
        lines.add((name: ci.menuItem.name, qty: ci.quantity, total: ci.subtotal));
        total += ci.subtotal;
      } catch (_) {
        final mi = m['menuItem'] as Map?;
        lines.add((
          name: (mi?['name'] ?? 'Item').toString(),
          qty: (m['quantity'] as num?)?.toInt() ?? 1,
          total: null,
        ));
        totalKnown = false;
      }
    }

    final accent = isGrocery ? const Color(0xFF16A34A) : const Color(0xFFFF5A1F);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(isGrocery ? Icons.local_grocery_store_outlined
                    : Icons.restaurant_outlined,
                size: 15, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${isGrocery ? 'Grocery' : 'Food'}'
                '${store != null && store.isNotEmpty ? ' · $store' : ''}',
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 12.5, color: accent),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text('$count item${count == 1 ? "" : "s"}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _chip(Icons.schedule_rounded, 'In cart for ${_age(created)}',
                const Color(0xFFB45309)),
            _chip(Icons.edit_outlined, 'Last change ${_age(updated)} ago',
                Colors.grey.shade700),
          ],
        ),
        const SizedBox(height: 6),
        ...lines.map((l) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Text('${l.qty}×  ',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 12.5)),
                  Expanded(
                    child: Text(l.name,
                        style: const TextStyle(fontSize: 12.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  if (l.total != null)
                    Text('$sym${l.total!.toStringAsFixed(2)}',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade700)),
                ],
              ),
            )),
        if (totalKnown && lines.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: Text('Total $sym${total.toStringAsFixed(2)}',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 12.5)),
          ),
      ],
    );
  }

  Widget _chip(IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(text, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      );
}

/// Admin view of a customer's saved delivery addresses, each with a button that
/// opens it in the phone's maps app (coordinates when available, else the text).
class _CustomerAddresses extends ConsumerWidget {
  final String userId;
  const _CustomerAddresses({required this.userId});

  Future<void> _openInMaps(
      BuildContext context, Map<String, dynamic> a) async {
    final lat = (a['latitude'] as num?)?.toDouble();
    final lng = (a['longitude'] as num?)?.toDouble();
    final addr = (a['address'] as String?)?.trim() ?? '';
    final dest = (lat != null && lng != null && !(lat == 0 && lng == 0))
        ? '$lat,$lng'
        : Uri.encodeComponent(addr);
    if (dest.isEmpty) return;
    final uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$dest');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        AppSnackbar.error(context, 'Could not open maps');
      }
    } catch (_) {
      if (context.mounted) AppSnackbar.error(context, 'Could not open maps');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addrAsync = ref.watch(customerAddressesProvider(userId));
    return addrAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (addresses) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on_outlined,
                      size: 16, color: Color(0xFF2563EB)),
                  const SizedBox(width: 6),
                  const Text('Saved Addresses',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const Spacer(),
                  if (addresses.isNotEmpty)
                    Text('${addresses.length}',
                        style:
                            TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ],
              ),
              const SizedBox(height: 8),
              if (addresses.isEmpty)
                Text('No saved address',
                    style:
                        TextStyle(fontSize: 12.5, color: Colors.grey.shade600))
              else
                ...addresses.map((a) {
                  final label = (a['label'] as String?)?.trim() ?? '';
                  final addr = (a['address'] as String?)?.trim() ?? '';
                  final isDefault = a['is_default'] == true;
                  final hasCoords = (a['latitude'] as num?) != null &&
                      (a['longitude'] as num?) != null;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (label.isNotEmpty || isDefault)
                                Row(
                                  children: [
                                    if (label.isNotEmpty)
                                      Text(label,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12.5)),
                                    if (isDefault) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2563EB)
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text('Default',
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF2563EB))),
                                      ),
                                    ],
                                  ],
                                ),
                              Text(
                                addr.isEmpty ? '(no address text)' : addr,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: hasCoords
                              ? 'Open in maps'
                              : 'Search address in maps',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                              minWidth: 36, minHeight: 36),
                          icon: const Icon(Icons.directions_rounded,
                              size: 20, color: Color(0xFF2563EB)),
                          onPressed: (addr.isEmpty && !hasCoords)
                              ? null
                              : () => _openInMaps(context, a),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

/// Addresses the customer's ORDERS were delivered to (from order history),
/// deduped with an order count each — so an admin can see where this person
/// actually receives deliveries, even addresses they never saved.
class _CustomerDeliveryAddresses extends ConsumerWidget {
  final String userId;
  const _CustomerDeliveryAddresses({required this.userId});

  Future<void> _openInMaps(
      BuildContext context, Map<String, dynamic> a) async {
    final lat = (a['latitude'] as num?)?.toDouble();
    final lng = (a['longitude'] as num?)?.toDouble();
    final addr = (a['address'] as String?)?.trim() ?? '';
    final dest = (lat != null && lng != null && !(lat == 0 && lng == 0))
        ? '$lat,$lng'
        : Uri.encodeComponent(addr);
    if (dest.isEmpty) return;
    final uri =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$dest');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) AppSnackbar.error(context, 'Could not open maps');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerDeliveryAddressesProvider(userId));
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (addresses) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_shipping_outlined,
                      size: 16, color: Color(0xFF10B981)),
                  const SizedBox(width: 6),
                  const Text('Delivered-to Addresses',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const Spacer(),
                  if (addresses.isNotEmpty)
                    Text('${addresses.length}',
                        style:
                            TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ],
              ),
              const SizedBox(height: 8),
              if (addresses.isEmpty)
                Text('No delivered orders yet',
                    style:
                        TextStyle(fontSize: 12.5, color: Colors.grey.shade600))
              else
                ...addresses.map((a) {
                  final addr = (a['address'] as String?)?.trim() ?? '';
                  final count = (a['count'] as int?) ?? 1;
                  final hasCoords = (a['latitude'] as num?) != null &&
                      (a['longitude'] as num?) != null;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(addr.isEmpty ? '(no address text)' : addr,
                                  style: const TextStyle(fontSize: 12.5)),
                              Text(
                                  '$count order${count == 1 ? '' : 's'} delivered here',
                                  style: const TextStyle(
                                      fontSize: 10.5, color: Color(0xFF9CA3AF))),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: hasCoords
                              ? 'Open in maps'
                              : 'Search address in maps',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                              minWidth: 36, minHeight: 36),
                          icon: const Icon(Icons.directions_rounded,
                              size: 20, color: Color(0xFF10B981)),
                          onPressed: (addr.isEmpty && !hasCoords)
                              ? null
                              : () => _openInMaps(context, a),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _CustomerActivity extends ConsumerWidget {
  final String userId;
  const _CustomerActivity({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(customerProfileProvider(userId));
    return statsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => Text(
        'Activity unavailable: ${friendlyError(e)}',
        style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
      ),
      data: (s) {
        final balance = (s['wallet_balance'] as num?)?.toDouble() ?? 0;
        final orders = (s['order_count'] as int?) ?? 0;
        final delivered = (s['delivered_count'] as int?) ?? 0;
        final spent = (s['total_spent'] as num?)?.toDouble() ?? 0;
        final lastRaw = s['last_order_at'] as String?;
        final last = lastRaw != null ? DateTime.tryParse(lastRaw) : null;
        final sym = AppConstants.currencySymbol;

        String fmtDate(DateTime d) {
          const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul',
            'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
          return '${m[d.month]} ${d.day}, ${d.year}';
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Customer Activity',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6B7280),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _stat(context, 'Wallet',
                      '$sym${balance.toStringAsFixed(2)}',
                      const Color(0xFF10B981)),
                  _stat(context, 'Orders', '$orders',
                      const Color(0xFF2563EB)),
                  _stat(context, 'Delivered', '$delivered',
                      const Color(0xFF6366F1)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _stat(context, 'Total Spent',
                      '$sym${spent.toStringAsFixed(2)}',
                      const Color(0xFFF59E0B)),
                  _stat(
                      context,
                      'Last Order',
                      last != null ? fmtDate(last) : '—',
                      const Color(0xFF6B7280)),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(BuildContext context, String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }
}

// ── Customer past orders (admin view) ────────────────────────────────────────
class _CustomerPastOrders extends StatefulWidget {
  final String userId;
  final String userName;
  const _CustomerPastOrders({required this.userId, required this.userName});

  @override
  State<_CustomerPastOrders> createState() => _CustomerPastOrdersState();
}

class _CustomerPastOrdersState extends State<_CustomerPastOrders> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<Map<String, dynamic>>> _fetch() async {
    final rows = await SupabaseConfig.client
        .from('orders')
        .select(
            'id, created_at, status, payment_method, payment_status, '
            'subtotal, delivery_fee, tax_amount, total_amount, '
            'restaurant_cost_total, restaurants(name)')
        .eq('user_id', widget.userId)
        .order('created_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  String _fmt(String? iso) {
    final d = iso != null ? DateTime.tryParse(iso)?.toLocal() : null;
    if (d == null) return '';
    const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug',
      'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour < 12 ? 'AM' : 'PM';
    return '${m[d.month]} ${d.day}, ${d.year} · $h:${d.minute.toString().padLeft(2, '0')} $ap';
  }

  @override
  Widget build(BuildContext context) {
    final sym = AppConstants.currencySymbol;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Past Orders',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6B7280))),
          const SizedBox(height: 10),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                      child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                );
              }
              if (snap.hasError) {
                return Text('Orders unavailable: ${friendlyError(snap.error!)}',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF9CA3AF)));
              }
              final orders = snap.data ?? const [];
              if (orders.isEmpty) {
                return const Text('No orders yet.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)));
              }
              return Column(
                children: [
                  for (final o in orders)
                    _row(context, o, sym),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, Map<String, dynamic> o, String sym) {
    final status = (o['status'] ?? '').toString();
    final rest = (o['restaurants'] as Map?)?['name']?.toString() ?? 'Order';
    final total = (o['total_amount'] as num?)?.toDouble() ?? 0;
    final color = _statusColor(status);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _CustomerOrderDetailSheet(
              orderId: (o['id'] ?? '').toString(), customerName: widget.userName),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rest,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('${_fmt(o['created_at'] as String?)} · $status',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xFF9CA3AF))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('$sym${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w800)),
              const Icon(Icons.chevron_right_rounded,
                  size: 18, color: Color(0xFF9CA3AF)),
            ],
          ),
        ),
      ),
    );
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'delivered':
        return const Color(0xFF10B981);
      case 'cancelled':
        return const Color(0xFFEF4444);
      case 'pending':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF2563EB);
    }
  }
}

// Self-contained order detail for the admin customer view: items + money lines.
class _CustomerOrderDetailSheet extends StatefulWidget {
  final String orderId;
  final String customerName;
  const _CustomerOrderDetailSheet(
      {required this.orderId, required this.customerName});

  @override
  State<_CustomerOrderDetailSheet> createState() =>
      _CustomerOrderDetailSheetState();
}

class _CustomerOrderDetailSheetState extends State<_CustomerOrderDetailSheet> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<Map<String, dynamic>> _fetch() async {
    final client = SupabaseConfig.client;
    final order = await client
        .from('orders')
        .select(
            'id, created_at, status, payment_method, payment_status, '
            'delivery_address, special_instructions, subtotal, delivery_fee, '
            'tax_amount, discount, total_amount, restaurant_cost_total, '
            'restaurants(name)')
        .eq('id', widget.orderId)
        .single();
    final items = await client
        .from('order_items')
        .select('item_name, quantity, price, subtotal')
        .eq('order_id', widget.orderId);
    return {
      'order': Map<String, dynamic>.from(order as Map),
      'items': List<Map<String, dynamic>>.from(items as List),
    };
  }

  @override
  Widget build(BuildContext context) {
    final sym = AppConstants.currencySymbol;
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtl) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load order: ${friendlyError(snap.error!)}'),
              );
            }
            final order = snap.data!['order'] as Map<String, dynamic>;
            final items = snap.data!['items'] as List<Map<String, dynamic>>;
            final sub = (order['subtotal'] as num?)?.toDouble() ?? 0;
            final del = (order['delivery_fee'] as num?)?.toDouble() ?? 0;
            final tax = (order['tax_amount'] as num?)?.toDouble() ?? 0;
            final disc = (order['discount'] as num?)?.toDouble() ?? 0;
            final total = (order['total_amount'] as num?)?.toDouble() ?? 0;
            final cost = (order['restaurant_cost_total'] as num?)?.toDouble();
            // Service fee is not stored; it's the residual the customer paid.
            final service = total - sub - del - tax + disc;
            final rest = (order['restaurants'] as Map?)?['name']?.toString() ??
                'Restaurant';

            return ListView(
              controller: scrollCtl,
              padding: EdgeInsets.fromLTRB(
                  20, 14, 20, 24 + MediaQuery.of(context).padding.bottom),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(rest,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                    '${widget.customerName} · ${(order['status'] ?? '').toString()} · '
                    '${(order['payment_method'] ?? '').toString()}',
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xFF6B7280))),
                if ((order['delivery_address'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Deliver to: ${order['delivery_address']}',
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF6B7280))),
                ],
                if ((order['special_instructions'] ?? '')
                    .toString()
                    .trim()
                    .isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Note: ${order['special_instructions']}',
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF6B7280))),
                ],
                const SizedBox(height: 16),
                const Text('Items',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final it in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${it['quantity'] ?? 1}×',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text((it['item_name'] ?? 'Item').toString(),
                                style: const TextStyle(fontSize: 13))),
                        const SizedBox(width: 8),
                        Text(
                            '$sym${((it['subtotal'] ?? it['price'] ?? 0) as num).toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 10),
                _money(context, 'Subtotal', '$sym${sub.toStringAsFixed(2)}'),
                if (disc > 0)
                  _money(context, 'Discount', '-$sym${disc.toStringAsFixed(2)}'),
                _money(context, 'Delivery fee', '$sym${del.toStringAsFixed(2)}'),
                if (tax > 0)
                  _money(context, 'Tax', '$sym${tax.toStringAsFixed(2)}'),
                _money(context, 'Service fee',
                    '$sym${service.toStringAsFixed(2)}'),
                _money(context, 'Total', '$sym${total.toStringAsFixed(2)}',
                    bold: true),
                if (cost != null) ...[
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  _money(context, 'Restaurant cost (driver pays)',
                      '$sym${cost.toStringAsFixed(2)}'),
                  _money(context, 'HotBite margin on items',
                      '$sym${(sub - cost).toStringAsFixed(2)}'),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _money(BuildContext context, String label, String value,
      {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: bold ? 15 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                  color: bold ? null : const Color(0xFF4B5563))),
          Text(value,
              style: TextStyle(
                  fontSize: bold ? 15 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── Cards on file + card top-up/charge history (admin view) ──────────────────
class _UserCardsAndTopups extends StatelessWidget {
  final String userId;
  const _UserCardsAndTopups({required this.userId});

  Future<Map<String, dynamic>> _fetch() async {
    final res = await SupabaseConfig.client
        .rpc('admin_get_user_cards', params: {'p_user_id': userId});
    return (res as Map).cast<String, dynamic>();
  }

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'verified':
      case 'completed':
      case 'succeeded':
        return const Color(0xFF10B981);
      case 'pending':
      case 'processing':
        return const Color(0xFFF59E0B);
      default: // failed, declined, error
        return const Color(0xFFEF4444);
    }
  }

  String _fmtDate(String? raw) {
    final d = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    if (d == null) return '';
    const m = ['', 'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = d.minute.toString().padLeft(2, '0');
    final ampm = d.hour < 12 ? 'AM' : 'PM';
    return '${m[d.month]} ${d.day}, ${d.year} · $h12:$mm $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final sym = AppConstants.currencySymbol;
    return FutureBuilder<Map<String, dynamic>>(
      future: _fetch(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: SizedBox(width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        if (snap.hasError) {
          return Text('Cards unavailable: ${friendlyError(snap.error)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)));
        }
        final data = snap.data ?? const {};
        final cards = (data['saved_cards'] as List?) ?? const [];
        final topups = (data['card_topups'] as List?) ?? const [];
        final verifications = (data['card_verifications'] as List?) ?? const [];

        Widget badge(String s) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: _statusColor(s).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(s, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700,
              color: _statusColor(s))),
        );

        // Rows for a list of card charges (shared by Top-ups + Verifications).
        List<Widget> chargeRows(List items, String emptyMsg) {
          if (items.isEmpty) {
            return [Text(emptyMsg, style: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)))];
          }
          return items.map<Widget>((c) {
            final m = c as Map;
            final status = (m['status'] ?? '').toString();
            final amt = (m['amount'] as num?)?.toDouble() ?? 0;
            final ok = _statusColor(status) == const Color(0xFF10B981);
            // Verification rows carry card brand/last4; top-up (deposit) rows
            // carry a payment method / description instead.
            final brand = (m['brand'] ?? '').toString();
            final last4 = (m['last4'] ?? '').toString();
            final via = brand.isNotEmpty
                ? '${brand.toUpperCase()} •••• ${last4.isEmpty ? '----' : last4}'
                : (m['method'] ?? m['description'] ?? '').toString();
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
                    size: 16, color: _statusColor(status)),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$sym${amt.toStringAsFixed(2)}${via.isEmpty ? '' : ' · $via'}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  Text(_fmtDate(m['created_at'] as String?),
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF))),
                ])),
                badge(status),
              ]),
            );
          }).toList();
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Cards on File',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
              const SizedBox(height: 8),
              if (cards.isEmpty)
                const Text('No cards added.', style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)))
              else
                ...cards.map((c) {
                  final m = c as Map;
                  final status = (m['status'] ?? '').toString();
                  final attempts = (m['attempts'] as num?)?.toInt() ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.credit_card_rounded, size: 18, color: Color(0xFF6B7280)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${(m['brand'] ?? 'Card').toString().toUpperCase()} •••• ${m['last4'] ?? '----'}'
                                '${m['is_default'] == true ? '  ★' : ''}',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                              Text(
                                attempts == 0
                                    ? 'Verified on first try'
                                    : '$attempts verification attempt${attempts == 1 ? '' : 's'}',
                                style: const TextStyle(
                                    fontSize: 10.5, color: Color(0xFF9CA3AF))),
                            ],
                          ),
                        ),
                        badge(status),
                      ],
                    ),
                  );
                }),

              const SizedBox(height: 14),
              Text('Card Top-ups${topups.isEmpty ? '' : ' (${topups.length})'}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
              const SizedBox(height: 8),
              ...chargeRows(topups, 'No card top-ups yet.'),

              const SizedBox(height: 14),
              // How many times a verification charge was attempted + the total
              // amount entered across those attempts.
              Builder(builder: (_) {
                final n = verifications.length;
                final totalAmt = verifications.fold<double>(
                    0, (s, v) => s + (((v as Map)['amount'] as num?)?.toDouble() ?? 0));
                final suffix = n == 0
                    ? ''
                    : ' ($n time${n == 1 ? '' : 's'} · $sym${totalAmt.toStringAsFixed(2)} total)';
                return Text('Card Verifications$suffix',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6B7280)));
              }),
              const SizedBox(height: 8),
              ...chargeRows(verifications, 'No card verifications yet.'),
            ],
          ),
        );
      },
    );
  }
}
