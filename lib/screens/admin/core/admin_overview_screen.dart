import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/admin/ai_staff_provider.dart';
import '../../../providers/admin/admin_provider.dart';
import 'package:food_driver/config/app_constants.dart';
import '../../../widgets/admin/order_attention_alarm.dart';
import '../../../widgets/admin/new_customer_celebration.dart';
import '../../../widgets/admin/customer_chat_alert.dart';

/// Redesigned admin Overview — matches the HotBite admin mockup: greeting,
/// 2×2 KPI grid, dark AI Staff hero, "Needs attention", "Manage your business"
/// grid, and a bottom nav. Wired to real providers.
class AdminOverviewScreen extends ConsumerWidget {
  const AdminOverviewScreen({super.key});

  static const _orange = Color(0xFFFF6B00);
  static const _orangeDeep = Color(0xFFFF3D00);
  static const _ink = Color(0xFF14121A);

  // Soft, elevated "glass" card used across the modern overview.
  static BoxDecoration get _softCard => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFEDEEF2)),
        boxShadow: const [
          BoxShadow(color: Color(0x0D101828), blurRadius: 24, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x05101828), blurRadius: 2, offset: Offset(0, 1)),
        ],
      );

  // Page backdrop: a faint warm wash at the top fading into cool off-white.
  static const _bgGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFF4EC), Color(0xFFF4F5F7), Color(0xFFF4F5F7)],
    stops: [0.0, 0.32, 1.0],
  );

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static const _periodLabels = {'today': 'Today', '7d': 'Last 7 days', '30d': 'Last 30 days', 'all': 'All time'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(adminOverviewPeriodProvider);
    final stats = ref.watch(adminOverviewStatsProvider(period));
    final ai = ref.watch(aiStaffOverviewProvider);
    final user = ref.watch(currentUserProvider);
    final fullName = (user?.name ?? '').trim();
    final name = fullName.isNotEmpty ? fullName.split(' ').first : 'Admin';
    final initials = name.length >= 2 ? name.substring(0, 2).toUpperCase() : name.toUpperCase();

    // Regular (non-super) admins get a restricted dashboard: only Orders,
    // Riders, Restaurants and Stores. Super admins get the full dashboard.
    final isSuper = ref.watch(adminIsSuperAdminProvider).valueOrNull;
    if (isSuper == false) {
      return _limitedDashboard(context, ref, name, initials);
    }

    final s = stats.valueOrNull ?? const {};
    final totalSales = ((s['total_sales'] ?? s['revenue'] ?? 0) as num).toDouble();
    final platformRevenue = ((s['platform_revenue'] ?? 0) as num).toDouble();
    final orderCount = (s['orders'] ?? 0).toString();
    final onlineRiders = (s['online_riders'] ?? 0).toString();
    final activeStores = (s['active_stores'] ?? 0).toString();
    final loading = stats.isLoading;

    // Tithes = 10% of this quarter's ACCRUAL platform revenue (earned on
    // delivered orders), refreshes daily. Uses accounting_net_revenue, not the
    // cash-basis platform_revenue, so paying out a driver (or reversing a
    // payout) never moves the tithe — it only grows as orders are delivered.
    final quarterStats =
        ref.watch(adminOverviewStatsProvider('quarter')).valueOrNull ??
            const {};
    final quarterRev = ((quarterStats['accounting_net_revenue'] ??
            quarterStats['platform_revenue'] ??
            0) as num)
        .toDouble();
    final tithesDue = quarterRev > 0 ? quarterRev * 0.10 : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F5F7),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: _bgGradient),
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(adminOverviewStatsProvider);
            ref.invalidate(aiStaffOverviewProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              // Celebratory alert when new customers have signed up.
              const NewCustomerCelebration(),
              // Tappable alert when a customer sends a support message —
              // takes the admin straight into the chat to reply.
              const CustomerChatAlert(),
              // Loud alarm for orders unactioned past 5 minutes.
              const OrderAttentionAlarm(),
              // ── Header ──
              Row(children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_orange, _orangeDeep]),
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [BoxShadow(color: _orange.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))],
                  ),
                  child: const Icon(Icons.local_fire_department_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 9),
                const Text('HotBite', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Color(0xFF101828), letterSpacing: -0.3)),
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: _orange.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7)),
                  child: const Text('ADMIN', style: TextStyle(color: _orange, fontWeight: FontWeight.w800, letterSpacing: 1, fontSize: 10)),
                ),
                const Spacer(),
                // ① Notifications bell
                _NotificationBell(),
                const SizedBox(width: 4),
                // ② Account avatar
                GestureDetector(
                  onTap: () => _showAccountMenu(context, ref, name),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [_orange.withValues(alpha: 0.18), _orangeDeep.withValues(alpha: 0.18)]),
                      border: Border.all(color: _orange.withValues(alpha: 0.35)),
                    ),
                    padding: const EdgeInsets.all(2),
                    child: CircleAvatar(radius: 16, backgroundColor: Colors.white,
                        child: Text(initials, style: const TextStyle(color: _orange, fontWeight: FontWeight.w900, fontSize: 13))),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              // ── Greeting ──
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_greeting()},', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.grey[600])),
                  const SizedBox(height: 2),
                  Text(name, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.05, color: Color(0xFF101828), letterSpacing: -0.8)),
                  const SizedBox(height: 6),
                  Text("Here's how HotBite is doing ${period == 'today' ? 'today' : _periodLabels[period]!.toLowerCase()}.",
                      style: TextStyle(color: Colors.grey[600], fontSize: 14)),
                ])),
                // ③ Period selector (working) — pill
                PopupMenuButton<String>(
                  initialValue: period,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  onSelected: (v) => ref.read(adminOverviewPeriodProvider.notifier).state = v,
                  itemBuilder: (_) => _periodLabels.entries
                      .map((e) => PopupMenuItem(value: e.key, child: Text(e.value))).toList(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE6E8EC)),
                      boxShadow: const [BoxShadow(color: Color(0x0A101828), blurRadius: 10, offset: Offset(0, 4))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_periodLabels[period]!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      const SizedBox(width: 2),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 18),

              // ── System Health strip (live CPU/RAM/disk/connections) ──
              _healthStrip(context, ref),
              const SizedBox(height: 16),

              // ── KPI grid (④ tappable) ──
              // Row 1: money — Total Sales (all sales the company made, GMV)
              // beside Platform Revenue (what HotBite actually earns).
              Row(children: [
                Expanded(child: _kpi('Total sales', '${AppConstants.currencyCode} ${_fmt(totalSales)}', Icons.receipt_long_rounded, const Color(0xFF0EA5E9), loading, () => Navigator.pushNamed(context, '/admin-financials'))),
                const SizedBox(width: 12),
                Expanded(child: _kpi('Platform revenue', '${AppConstants.currencyCode} ${_fmt(platformRevenue)}', Icons.attach_money_rounded, const Color(0xFF10B981), loading, () => Navigator.pushNamed(context, '/admin-platform-earnings'))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _kpi('Active orders', orderCount, Icons.shopping_cart_rounded, _orange, loading, () => Navigator.pushNamed(context, '/admin-orders'))),
                const SizedBox(width: 12),
                Expanded(child: _kpi('Online riders', onlineRiders, Icons.groups_rounded, const Color(0xFF2563EB), loading, () => Navigator.pushNamed(context, '/admin-drivers'))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _kpi('Active stores', activeStores, Icons.storefront_rounded, const Color(0xFF7C3AED), loading, () => Navigator.pushNamed(context, '/admin-restaurants'))),
                const SizedBox(width: 12),
                Expanded(child: _kpi('Tithes (10%)', '${AppConstants.currencyCode} ${_fmt(tithesDue)}', Icons.volunteer_activism_rounded, const Color(0xFFDB2777), loading, () => Navigator.pushNamed(context, '/admin-tithes'))),
              ]),
              const SizedBox(height: 16),

              // ── AI Staff hero (⑤ tappable stats) ──
              _aiStaffCard(context, ai),
              const SizedBox(height: 16),

              // ── Needs attention ──
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _softCard,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Needs attention', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF101828))),
                  const Divider(height: 20),
                  _attentionRow(context, Icons.access_time_rounded, const Color(0xFFF59E0B),
                      'Orders awaiting riders', 'Assign riders to keep things moving.', '/admin-orders'),
                  const Divider(height: 20),
                  _attentionRow(context, Icons.lightbulb_rounded, _orange,
                      '${ai.valueOrNull?['awaiting'] ?? 0} suggestions ready to review', 'AI found ways to improve your business.', '/admin-ai-staff/suggestions'),
                ]),
              ),
              const SizedBox(height: 20),

              // ── Manage your business ──
              Text('Manage your business', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: const Color(0xFF101828))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _manageTile(context, Icons.receipt_long_rounded, 'Orders', 'View and manage orders', '/admin-orders')),
                const SizedBox(width: 12),
                Expanded(child: _manageTile(context, Icons.storefront_rounded, 'Stores', 'Manage store settings', '/admin-restaurants')),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _manageTile(context, Icons.pedal_bike_rounded, 'Riders', 'Track and manage riders', '/admin-drivers')),
                const SizedBox(width: 12),
                Expanded(child: _manageTile(context, Icons.credit_card_rounded, 'Payments', 'View earnings and payouts', '/admin-payouts')),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _manageTile(context, Icons.people_rounded, 'Customers', 'Manage your customers', '/admin-users')),
                const SizedBox(width: 12),
                Expanded(child: _manageTile(context, Icons.campaign_rounded, 'Marketing', 'Promotions and growth', '/admin-promos')),
              ]),
              const SizedBox(height: 24),

              // ── All admin tools (every function from the classic dashboard) ──
              Text('All admin tools', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: const Color(0xFF101828))),
              const SizedBox(height: 4),
              Text('Everything from the classic dashboard.', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
              const SizedBox(height: 12),
              ..._allTools.map((cat) => _toolCategory(context, cat)),
            ],
          ),
        ),
        ),
      ),
      bottomNavigationBar: _bottomNav(context),
    );
  }

  // Complete function catalog carried over from the classic admin dashboard.
  static const List<_ToolCat> _allTools = [
    _ToolCat('Operations & Integrity', [
      _Tool('Stuck Operations', Icons.warning_amber_rounded, '/admin-stuck-ops'),
      _Tool('Reconciliation', Icons.balance_rounded, '/admin-reconciliation'),
      _Tool('Config Audit', Icons.history_rounded, '/admin-config-audit'),
      _Tool('Refund Center', Icons.gavel_rounded, '/admin-refund-center'),
      _Tool('Test Data', Icons.cleaning_services_rounded, '/admin-mock-data'),
      _Tool('Delivery Waiver', Icons.local_shipping_rounded, '/admin-delivery-waiver'),
    ]),
    _ToolCat('Dashboards & Finance', [
      _Tool('Operating', Icons.insights_rounded, '/admin-operating-dashboard'),
      _Tool('Survival', Icons.speed_rounded, '/admin-survival'),
      _Tool('Margins', Icons.trending_up_rounded, '/admin-margins'),
      _Tool('Financials', Icons.account_balance_wallet_rounded, '/admin-financials'),
      _Tool('Cash Flow', Icons.waterfall_chart_rounded, '/admin-cash-flow'),
      _Tool('Commissions', Icons.percent_rounded, '/admin-platform-earnings'),
      _Tool('Analytics', Icons.bar_chart_rounded, '/admin-analytics'),
      _Tool('Banking', Icons.account_balance_rounded, '/admin-banking'),
      _Tool('Payouts', Icons.payments_rounded, '/admin-payouts'),
      _Tool('Payout Run', Icons.batch_prediction_rounded, '/admin-payout-batch'),
      _Tool('Member Savings', Icons.workspace_premium_rounded, '/admin-member-savings'),
      _Tool('Phone Fallback', Icons.phone_forwarded_rounded, '/admin-call-fallback-log'),
      _Tool('AI Decision Room', Icons.psychology_rounded, '/admin-ai-decision-room'),
      _Tool('Pricing', Icons.sell_rounded, '/admin-pricing'),
      _Tool('Driver Pay', Icons.payments_rounded, '/admin-driver-pay'),
      _Tool('Float Management', Icons.account_balance_wallet_rounded, '/admin-float'),
      _Tool('Loyalty', Icons.card_giftcard_rounded, '/admin-loyalty'),
      _Tool('Contracts', Icons.description_rounded, '/admin-contract'),
    ]),
    _ToolCat('People & Places', [
      _Tool('Users', Icons.people_rounded, '/admin-users'),
      _Tool('Top Customers', Icons.emoji_events_rounded, '/admin-top-customers'),
      _Tool('Restaurants', Icons.restaurant_rounded, '/admin-restaurants'),
      _Tool('Drivers', Icons.two_wheeler_rounded, '/admin-drivers'),
      _Tool('Add Driver', Icons.person_add_rounded, '/admin-drivers'),
      _Tool('Add Restaurant', Icons.add_business_rounded, '/admin-restaurants'),
      _Tool('Regions', Icons.map_rounded, '/admin-regions'),
      _Tool('Grocery Products', Icons.local_grocery_store_rounded, '/admin-grocery-products'),
      _Tool('Student Verify', Icons.school_rounded, '/admin-student-verification'),
      _Tool('Peak Time', Icons.schedule_rounded, '/admin-peak-time'),
      _Tool('Categories', Icons.category_rounded, '/admin-categories'),
    ]),
    _ToolCat('Services & Catalog', [
      _Tool('Close App / Holidays', Icons.power_settings_new_rounded, '/admin-app-closure'),
      _Tool('Manage Services', Icons.tune_rounded, '/admin-services'),
      _Tool('Cooking Gas', Icons.propane_tank_rounded, '/gas-admin'),
      _Tool('HotBite Picks', Icons.local_fire_department_rounded, '/admin-hotbite-picks'),
      _Tool('Menu Word Filter', Icons.filter_alt_rounded, '/admin-menu-filters'),
      _Tool('AI Menu Photos', Icons.image_search_rounded, '/admin-ai/menu-photos'),
      _Tool('HotBite+', Icons.workspace_premium_rounded, '/admin-mealhub'),
      _Tool('Meal Plans', Icons.lunch_dining_rounded, '/admin-meal-plans'),
      _Tool('Driver Priority', Icons.star_rounded, '/admin-driver-priority'),
      _Tool('Priority Delivery', Icons.bolt_rounded, '/admin-priority-delivery'),
      _Tool('Shipping Cos', Icons.local_shipping_rounded, '/admin-shipping-companies'),
      _Tool('Host Rewards', Icons.qr_code_2_rounded, '/admin-host-rewards'),
    ]),
    _ToolCat('Rides / Taxi', [
      _Tool('Rides Hub', Icons.local_taxi_rounded, '/admin-rides'),
      _Tool('All Rides', Icons.list_alt_rounded, '/admin-rides/list'),
      _Tool('Ride Pricing', Icons.attach_money_rounded, '/admin-rides/pricing'),
      _Tool('Driver Approvals', Icons.how_to_reg_rounded, '/admin-rides/driver-approval'),
    ]),
    _ToolCat('Laundry, Car & Packages', [
      _Tool('Laundry', Icons.local_laundry_service_rounded, '/admin/laundry'),
      _Tool('Car Services', Icons.directions_car_rounded, '/admin/car-services'),
      _Tool('Deliveries Hub', Icons.inventory_2_rounded, '/admin-packages'),
      _Tool('All Deliveries', Icons.local_shipping_rounded, '/admin-packages/deliveries'),
      _Tool('Package Records', Icons.receipt_long_rounded, '/admin-packages/records'),
    ]),
    _ToolCat('Ads & Marketing', [
      _Tool('Restaurant Ads', Icons.ad_units_rounded, '/admin-ads'),
      _Tool('Ad Campaigns', Icons.campaign_rounded, '/admin-restaurant-ads'),
      _Tool('Banners', Icons.view_carousel_rounded, '/admin-banners'),
      _Tool('Promos', Icons.local_offer_rounded, '/admin-promos'),
      _Tool('Email Blast', Icons.email_rounded, '/admin-email-notifications'),
      _Tool('Surge Zones', Icons.whatshot_rounded, '/admin-surge'),
      _Tool('Birthday Campaign', Icons.cake_rounded, '/admin-birthday-campaign'),
      _Tool('Home Notice', Icons.campaign_rounded, '/admin-home-notice'),
      _Tool('Referral Rewards', Icons.share_rounded, '/admin-referral'),
    ]),
    _ToolCat('Support & Feedback', [
      _Tool('Ratings & Reviews', Icons.star_rounded, '/admin-ratings-reviews'),
      _Tool('Support', Icons.support_agent_rounded, '/admin-chats'),
      _Tool('Support Requests', Icons.contact_support_rounded, '/admin-support-requests'),
      _Tool('Disputes', Icons.gavel_rounded, '/admin-disputes'),
      _Tool('Feedback', Icons.rate_review_rounded, '/admin-feedback'),
      _Tool('DB Lookup', Icons.search_rounded, '/admin-lookup'),
    ]),
    _ToolCat('AI Operations', [
      _Tool('AI Staff', Icons.groups_rounded, '/admin-ai-staff'),
      _Tool('Pickup Coordinator', Icons.phone_in_talk_rounded, '/admin-pickup-coordinator'),
      _Tool('AI Ops Hub', Icons.smart_toy_rounded, '/admin-ai-operations'),
      _Tool('AI Engine', Icons.memory_rounded, '/admin-ai-panel'),
      _Tool('Workflow Station', Icons.account_tree_rounded, '/admin-workflow-station'),
      _Tool('Ask AI', Icons.chat_rounded, '/admin-ai/ask'),
    ]),
    _ToolCat('System', [
      _Tool('System Health', Icons.monitor_heart_rounded, '/admin-db-health'),
      _Tool('Accounting Export', Icons.table_chart_rounded, '/admin-accounting-export'),
    ]),
  ];

  // ── Live System Health strip (dark card, tappable → full screen) ──
  Widget _healthStrip(BuildContext context, WidgetRef ref) {
    const bg = Color(0xFF17141F);
    const border = Color(0xFF2A2533);
    const purple = Color(0xFFA855F7);
    const textLo = Color(0xFF9A93A8);
    const green = Color(0xFF22C55E);
    const amber = Color(0xFFF59E0B);
    const red = Color(0xFFEF4444);
    const grey = Color(0xFF6B7280);

    Color statusColor(String s) => switch (s) {
          'critical' || 'down' => red,
          'warning' || 'degraded' || 'idle' => amber,
          'operational' || 'healthy' => green,
          _ => grey,
        };
    String pctStatus(double p, {double w = 75, double c = 90}) =>
        p >= c ? 'critical' : (p >= w ? 'warning' : 'healthy');
    double? asNum(dynamic v) =>
        v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
    String fmtPct(double v) =>
        v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);

    final async = ref.watch(dbHealthSummaryProvider);

    Widget gauge(String label, String value, double frac, Color color) =>
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: textLo, fontSize: 11, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w800, height: 1.0)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: frac.clamp(0, 1).toDouble(),
                minHeight: 5,
                backgroundColor: border,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ]),
        );

    List<Widget> gauges() {
      final data = async.valueOrNull;
      if (data == null) {
        // loading / error placeholders
        return [
          for (final l in const ['CPU', 'RAM', 'Disk', 'Conns'])
            gauge(l, '—', 0, grey),
        ].expand((w) => [w, const SizedBox(width: 14)]).toList()
          ..removeLast();
      }
      final host = Map<String, dynamic>.from(data['host'] ?? {});
      final rpc = Map<String, dynamic>.from(data['rpc'] ?? {});
      final metrics = (rpc['metrics'] as List?) ?? const [];
      final conn = metrics.cast<Map>().firstWhere(
          (m) => m['key'] == 'connections', orElse: () => const {});
      final cpu = asNum(host['cpu_pct']);
      final mem = asNum(host['memory_pct']);
      final disk = asNum(host['disk_pct']);
      final connPct = asNum(conn['pct']) ?? 0;
      final connUsed = (conn['value'] ?? '—').toString();
      final connMax = (conn['max'] ?? '').toString();

      return [
        gauge('CPU', cpu == null ? 'n/a' : '${fmtPct(cpu)}%',
            cpu == null ? 0 : cpu / 100,
            cpu == null ? grey : statusColor(pctStatus(cpu, w: 70, c: 85))),
        const SizedBox(width: 14),
        gauge('RAM', mem == null ? 'n/a' : '${fmtPct(mem)}%',
            mem == null ? 0 : mem / 100,
            mem == null ? grey : statusColor(pctStatus(mem))),
        const SizedBox(width: 14),
        gauge('Disk', disk == null ? 'n/a' : '${fmtPct(disk)}%',
            disk == null ? 0 : disk / 100,
            disk == null ? grey : statusColor(pctStatus(disk, w: 80, c: 90))),
        const SizedBox(width: 14),
        gauge('Conns', '$connUsed/$connMax', (connPct / 100).clamp(0, 1).toDouble(),
            statusColor(pctStatus(connPct))),
      ];
    }

    final overall = (async.valueOrNull?['rpc']?['overall_status'] as String?) ?? 'healthy';
    final oc = async.isLoading ? grey : statusColor(overall);

    return InkWell(
      onTap: () => Navigator.pushNamed(context, '/admin-db-health'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.monitor_heart_rounded, color: purple, size: 18),
            const SizedBox(width: 8),
            const Text('System Health',
                style: TextStyle(color: Color(0xFFF4F2F8), fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(color: oc, shape: BoxShape.circle),
            ),
            const Spacer(),
            Row(children: [
              Text(async.isLoading ? 'Loading…' : 'View', style: const TextStyle(color: textLo, fontSize: 12, fontWeight: FontWeight.w600)),
              const Icon(Icons.chevron_right_rounded, color: textLo, size: 18),
            ]),
          ]),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: gauges()),
        ]),
      ),
    );
  }

  Widget _toolCategory(BuildContext context, _ToolCat cat) {
    const gap = 12.0;
    // Four tiles per row, square-ish, filling the full content width.
    final cols = 4;
    final tileW = (MediaQuery.of(context).size.width - 32 - gap * (cols - 1)) / cols;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 12, left: 2),
          child: Row(children: [
            Container(
              width: 4, height: 16,
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_orange, _orangeDeep]),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Text(cat.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF101828), letterSpacing: -0.2)),
          ]),
        ),
        Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in cat.items)
              SizedBox(
                width: tileW,
                child: _toolTile(context, t),
              ),
          ],
        ),
      ],
    );
  }

  Widget _toolTile(BuildContext context, _Tool t) => DecoratedBox(
        decoration: _softCard,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: () => Navigator.pushNamed(context, t.route),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [_orange.withValues(alpha: 0.18), _orangeDeep.withValues(alpha: 0.08)],
                      ),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(t.icon, size: 21, color: _orange),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, height: 1.15, fontWeight: FontWeight.w600, color: Color(0xFF344054)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  static String _fmt(double v) {
    final neg = v < 0;
    final cents = (v.abs() * 100).round();
    final whole = (cents ~/ 100).toString();
    final frac = (cents % 100).toString().padLeft(2, '0');
    final b = StringBuffer();
    for (int i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
      b.write(whole[i]);
    }
    return '${neg ? '-' : ''}$b.$frac';
  }

  Widget _kpi(String label, String value, IconData icon, Color color, bool loading, VoidCallback onTap) => DecoratedBox(
        decoration: _softCard,
        child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.10)],
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(height: 12),
          Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 12, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          loading
              ? const Padding(padding: EdgeInsets.symmetric(vertical: 3), child: SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)))
              : FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF111827), letterSpacing: -0.5))),
        ]),
      ),
        ),
        ),
      );

  Widget _aiStaffCard(BuildContext context, AsyncValue<Map<String, int>> ai) {
    final d = ai.valueOrNull ?? const {};
    Widget stat(int v, String l, String route) => Expanded(child: InkWell(
          onTap: () => Navigator.pushNamed(context, route),
          borderRadius: BorderRadius.circular(8),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
            Text('$v', style: const TextStyle(color: _orange, fontSize: 26, fontWeight: FontWeight.w800)),
            Text(l, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ]))));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF221C2E), _ink, Color(0xFF0E0C13)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        boxShadow: [BoxShadow(color: _ink.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 12))],
      ),
      child: Column(children: [
        Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [_orange.withValues(alpha: 0.28), _orangeDeep.withValues(alpha: 0.14)]),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.memory_rounded, color: _orange, size: 26),
          ),
          const SizedBox(width: 2),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('AI Staff', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            Text('${d['roles'] ?? 24} staff members', style: const TextStyle(color: Colors.white54, fontSize: 13)),
          ])),
          const Icon(Icons.auto_awesome_rounded, color: _orange, size: 22),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          stat(d['awaiting'] ?? 0, 'Awaiting approval', '/admin-ai-staff/suggestions'),
          Container(width: 1, height: 44, color: Colors.white24),
          stat(d['working'] ?? 0, 'Working', '/admin-ai-staff/suggestions'),
          Container(width: 1, height: 44, color: Colors.white24),
          stat(d['verified'] ?? 0, 'Verified fixes', '/admin-ai-staff'),
        ]),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: ElevatedButton(
          onPressed: () => Navigator.pushNamed(context, '/admin-ai-staff'),
          style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Review AI activity', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            SizedBox(width: 8), Icon(Icons.arrow_forward_rounded, size: 18),
          ]),
        )),
      ]),
    );
  }

  /// Restricted dashboard for regular (non-super) admins: only Orders, Riders,
  /// Restaurants and Stores.
  Widget _limitedDashboard(
      BuildContext context, WidgetRef ref, String name, String initials) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F5F7),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: _bgGradient),
        child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const OrderAttentionAlarm(),
            Row(children: [
              const Icon(Icons.local_fire_department_rounded,
                  color: _orange, size: 28),
              const SizedBox(width: 6),
              const Text('HotBite',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      color: Color(0xFF101828))),
              const SizedBox(width: 6),
              Text('ADMIN',
                  style: TextStyle(
                      color: Colors.grey[500],
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      fontSize: 12)),
              const Spacer(),
              _NotificationBell(),
              GestureDetector(
                onTap: () => _showAccountMenu(context, ref, name),
                child: CircleAvatar(
                    radius: 18,
                    backgroundColor: _orange.withValues(alpha: 0.15),
                    child: Text(initials,
                        style: const TextStyle(
                            color: _orange,
                            fontWeight: FontWeight.w800,
                            fontSize: 13))),
              ),
            ]),
            const SizedBox(height: 16),
            Text('Good day, $name',
                style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF101828))),
            const SizedBox(height: 4),
            Text('Manage orders, riders, restaurants and stores.',
                style: TextStyle(color: Colors.grey[600], fontSize: 14)),
            const SizedBox(height: 20),
            _manageTile(context, Icons.receipt_long_rounded, 'Orders',
                'View and manage orders', '/admin-orders'),
            const SizedBox(height: 12),
            _manageTile(context, Icons.pedal_bike_rounded, 'Riders',
                'Track and manage riders', '/admin-drivers'),
            const SizedBox(height: 12),
            _manageTile(context, Icons.restaurant_rounded, 'Restaurants',
                'Manage restaurants', '/admin-restaurants'),
            const SizedBox(height: 12),
            _manageTile(context, Icons.storefront_rounded, 'Stores',
                'Manage grocery stores', '/admin-grocery-products'),
          ],
        ),
        ),
      ),
      bottomNavigationBar: _bottomNav(context),
    );
  }

  Widget _attentionRow(BuildContext context, IconData icon, Color color, String title, String sub, String route) => InkWell(
        onTap: () => Navigator.pushNamed(context, route),
        child: Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle), child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: const Color(0xFF101828))),
            Text(sub, style: TextStyle(color: Colors.grey[600], fontSize: 12.5)),
          ])),
          Icon(Icons.chevron_right_rounded, color: Colors.grey[400]),
        ]),
      );

  Widget _manageTile(BuildContext context, IconData icon, String title, String sub, String route) => DecoratedBox(
        decoration: _softCard,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: () => Navigator.pushNamed(context, route),
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: [_orange.withValues(alpha: 0.18), _orangeDeep.withValues(alpha: 0.10)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: _orange, size: 20),
                ),
                const SizedBox(width: 11),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF101828), fontSize: 14.5)),
                  const SizedBox(height: 1),
                  Text(sub, style: TextStyle(color: Colors.grey[600], fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                ])),
                Icon(Icons.chevron_right_rounded, color: Colors.grey[400], size: 18),
              ]),
            ),
          ),
        ),
      );

  // ② Account menu: profile, settings, sign out.
  void _showAccountMenu(BuildContext context, WidgetRef ref, String name) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 12),
        CircleAvatar(radius: 26, backgroundColor: _orange.withValues(alpha: 0.15),
            child: Icon(Icons.person_rounded, color: _orange, size: 28)),
        const SizedBox(height: 8),
        Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const Text('Administrator', style: TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 12),
        ListTile(leading: const Icon(Icons.settings_rounded), title: const Text('Settings'),
            onTap: () { Navigator.pop(ctx); Navigator.pushNamed(context, '/settings'); }),
        ListTile(leading: const Icon(Icons.shield_rounded), title: const Text('Two-step verification'),
            onTap: () { Navigator.pop(ctx); Navigator.pushNamed(context, '/admin-mfa-setup'); }),
        ListTile(leading: const Icon(Icons.people_rounded), title: const Text('Manage admins'),
            onTap: () { Navigator.pop(ctx); Navigator.pushNamed(context, '/admin-users'); }),
        ListTile(
          leading: const Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
          title: const Text('Sign out', style: TextStyle(color: Color(0xFFDC2626))),
          onTap: () async {
            Navigator.pop(ctx);
            await ref.read(authNotifierProvider.notifier).signOut();
          },
        ),
        const SizedBox(height: 8),
      ])),
    );
  }

  Widget _bottomNav(BuildContext context) => SafeArea(
        top: false,
        child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: _ink,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: _ink.withValues(alpha: 0.30), blurRadius: 22, offset: const Offset(0, 10))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(context, Icons.home_rounded, 'Overview', true, null),
            _navItem(context, Icons.receipt_long_rounded, 'Orders', false, '/admin-orders'),
            _navItem(context, Icons.smart_toy_rounded, 'AI Staff', false, '/admin-ai-staff'),
            _navItem(context, Icons.bar_chart_rounded, 'Reports', false, '/admin-analytics'),
          ],
        ),
        ),
      );

  Widget _navItem(BuildContext context, IconData icon, String label, bool active, String? route) => Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: route == null ? null : () => Navigator.pushNamed(context, route),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.symmetric(horizontal: active ? 16 : 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: active ? const LinearGradient(colors: [_orange, _orangeDeep]) : null,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 20, color: active ? Colors.white : Colors.white54),
              if (active) ...[
                const SizedBox(width: 7),
                Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ],
            ]),
          ),
        ),
      );
}

class _ToolCat {
  final String title;
  final List<_Tool> items;
  const _ToolCat(this.title, this.items);
}

class _Tool {
  final String label;
  final IconData icon;
  final String route;
  const _Tool(this.label, this.icon, this.route);
}

// ① Notification bell with unread dot + notifications sheet.
class _NotificationBell extends ConsumerWidget {
  static const _orange = Color(0xFFFF6B00);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifs = ref.watch(adminNotificationsProvider);
    final unread = notifs.valueOrNull?.where((n) => n['is_read'] != true).length ?? 0;
    return Stack(clipBehavior: Clip.none, children: [
      IconButton(
        icon: const Icon(Icons.notifications_none_rounded),
        onPressed: () => _open(context, ref),
      ),
      if (unread > 0)
        Positioned(right: 8, top: 8, child: Container(
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(color: _orange, shape: BoxShape.circle),
          constraints: const BoxConstraints(minWidth: 8, minHeight: 8),
        )),
    ]);
  }

  void _open(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6, maxChildSize: 0.9, minChildSize: 0.3, expand: false,
        builder: (ctx, sc) {
          final notifs = ref.watch(adminNotificationsProvider);
          return notifs.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
            error: (e, _) => Center(child: Padding(padding: const EdgeInsets.all(40), child: Text('$e'))),
            data: (list) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
              Row(children: [
                const Text('Notifications', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.refresh), onPressed: () => ref.invalidate(adminNotificationsProvider)),
              ]),
              if (list.isEmpty)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No notifications.', style: TextStyle(color: Colors.grey)))),
              for (final n in list) Container(
                margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: n['is_read'] == true ? Colors.grey.withValues(alpha: 0.06) : _orange.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((n['title'] ?? 'Notification').toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  if (n['body'] != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(n['body'].toString(), style: const TextStyle(fontSize: 13))),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}
