import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../auth_user/auth_provider.dart';

/// Providers + models for the admin "AI Staff" section (Stages 2–6).
///
/// All reads go through the normal authenticated Supabase client, so the RLS
/// policies on ai_staff_* (admin-only, public.is_admin()) are the access
/// control — no service key is ever in the app. Workflow writes (approve /
/// reject / assign / start / complete a suggestion, acknowledge / resolve an
/// alert) go through the admin-only UPDATE policies and record who + when.
///
/// The AI never executes an action here. Approving a suggestion only records
/// the decision; anything touching prices, refunds, payouts, rider
/// restrictions or customer messages still runs through its existing human
/// workflow elsewhere in the app.

class AiRole {
  final String id, slug, title, jobDescription, status;
  final String? department, dailyReporting;
  final List<String> dataCategories;
  final int maxSuggestions;
  AiRole(this.id, this.slug, this.title, this.jobDescription, this.status,
      this.department, this.dailyReporting, this.dataCategories, this.maxSuggestions);
  factory AiRole.fromJson(Map<String, dynamic> j) => AiRole(
        j['id'] as String,
        j['slug'] as String,
        (j['title'] as String?) ?? j['slug'] as String,
        (j['job_description'] as String?) ?? '',
        (j['status'] as String?) ?? 'active',
        j['department'] as String?,
        j['daily_reporting_requirements'] as String?,
        ((j['data_categories'] as List?) ?? const []).map((e) => e.toString()).toList(),
        (j['max_suggestions'] as num?)?.toInt() ?? 3,
      );
}

class AiStaffReport {
  final String id, roleId, reportDate, status;
  final String? summary;
  final Map<String, dynamic> metrics;
  final Map<String, dynamic> evidence; // { findings:[], data_limitations }
  final String? error;
  final DateTime? createdAt;
  AiStaffReport(this.id, this.roleId, this.reportDate, this.status, this.summary,
      this.metrics, this.evidence, this.error, this.createdAt);
  factory AiStaffReport.fromJson(Map<String, dynamic> j) => AiStaffReport(
        j['id'] as String,
        j['role_id'] as String,
        j['report_date'].toString(),
        (j['status'] as String?) ?? 'completed',
        j['summary'] as String?,
        _asMap(j['metrics']),
        // Some staff (e.g. the security assessment) store evidence as a bare
        // findings array ([]) rather than an object. Normalise both shapes.
        _asEvidence(j['evidence']),
        j['error'] as String?,
        j['created_at'] != null ? DateTime.tryParse(j['created_at'].toString()) : null,
      );
  static Map<String, dynamic> _asMap(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static Map<String, dynamic> _asEvidence(dynamic v) {
    if (v is Map) return Map<String, dynamic>.from(v);
    if (v is List) return {'findings': v}; // bare array → {findings:[...]}
    return <String, dynamic>{};
  }
  List<dynamic> get findings => (evidence['findings'] as List?) ?? const [];
  String get dataLimitations => (evidence['data_limitations'] as String?) ?? '';
}

class AiSuggestion {
  final String id, reportDate, title, description, priority, status;
  final String? roleId, rationale, estimatedImpact, reviewedBy, assignedTo, reviewNotes;
  final DateTime? reviewedAt, assignedAt, completedAt;
  final Map<String, dynamic> evidence;
  // Stage 8 action proposal + execution lifecycle
  final String? actionType, actionStatus;
  final bool requiresManualAdmin, hasExternalEffect;
  final Map<String, dynamic>? actionPayload;
  AiSuggestion(this.id, this.reportDate, this.title, this.description, this.priority,
      this.status, this.roleId, this.rationale, this.estimatedImpact, this.reviewedBy,
      this.assignedTo, this.reviewNotes, this.reviewedAt, this.assignedAt, this.completedAt,
      this.evidence, this.actionType, this.actionStatus, this.requiresManualAdmin,
      this.hasExternalEffect, this.actionPayload);
  factory AiSuggestion.fromJson(Map<String, dynamic> j) => AiSuggestion(
        j['id'] as String,
        j['report_date'].toString(),
        (j['title'] as String?) ?? 'Suggestion',
        (j['description'] as String?) ?? '',
        (j['priority'] as String?) ?? 'medium',
        (j['status'] as String?) ?? 'pending',
        j['role_id'] as String?,
        j['rationale'] as String?,
        j['estimated_impact'] as String?,
        j['reviewed_by'] as String?,
        j['assigned_to'] as String?,
        j['review_notes'] as String?,
        j['reviewed_at'] != null ? DateTime.tryParse(j['reviewed_at'].toString()) : null,
        j['assigned_at'] != null ? DateTime.tryParse(j['assigned_at'].toString()) : null,
        j['completed_at'] != null ? DateTime.tryParse(j['completed_at'].toString()) : null,
        AiStaffReport._asEvidence(j['evidence']),
        j['action_type'] as String?,
        j['action_status'] as String?,
        (j['requires_manual_admin'] as bool?) ?? false,
        (j['has_external_effect'] as bool?) ?? false,
        j['action_payload'] is Map ? Map<String, dynamic>.from(j['action_payload'] as Map) : null,
      );
  bool get isExecutable => actionType != null && actionPayload != null && !requiresManualAdmin;
}

/// Executions + tasks produced for a suggestion (evidence of work).
final aiSuggestionWorkProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, suggestionId) async {
  final execs = await SupabaseConfig.client
      .from('ai_action_executions').select().eq('suggestion_id', suggestionId)
      .order('created_at', ascending: false);
  final tasks = await SupabaseConfig.client
      .from('ai_admin_tasks').select().eq('suggestion_id', suggestionId)
      .order('created_at', ascending: false);
  return {'executions': execs as List, 'tasks': tasks as List};
});

class AiAlert {
  final String id, reportDate, severity, title, message, status;
  final String? roleId, acknowledgedBy, resolvedBy;
  final DateTime? createdAt, acknowledgedAt, resolvedAt;
  final Map<String, dynamic> evidence;
  AiAlert(this.id, this.reportDate, this.severity, this.title, this.message, this.status,
      this.roleId, this.acknowledgedBy, this.resolvedBy, this.createdAt, this.acknowledgedAt,
      this.resolvedAt, this.evidence);
  factory AiAlert.fromJson(Map<String, dynamic> j) => AiAlert(
        j['id'] as String,
        j['report_date'].toString(),
        (j['severity'] as String?) ?? 'high',
        (j['title'] as String?) ?? 'Alert',
        (j['message'] as String?) ?? '',
        (j['status'] as String?) ?? 'open',
        j['role_id'] as String?,
        j['acknowledged_by'] as String?,
        j['resolved_by'] as String?,
        j['created_at'] != null ? DateTime.tryParse(j['created_at'].toString()) : null,
        j['acknowledged_at'] != null ? DateTime.tryParse(j['acknowledged_at'].toString()) : null,
        j['resolved_at'] != null ? DateTime.tryParse(j['resolved_at'].toString()) : null,
        AiStaffReport._asEvidence(j['evidence']),
      );
}

class AiBriefing {
  final String id, briefingDate;
  final String? headline, summary;
  final Map<String, dynamic> highlights, metrics;
  final int rolesReported, suggestionsCount, urgentCount;
  AiBriefing(this.id, this.briefingDate, this.headline, this.summary, this.highlights,
      this.metrics, this.rolesReported, this.suggestionsCount, this.urgentCount);
  factory AiBriefing.fromJson(Map<String, dynamic> j) => AiBriefing(
        j['id'] as String,
        j['briefing_date'].toString(),
        j['headline'] as String?,
        j['summary'] as String?,
        AiStaffReport._asMap(j['highlights']),
        AiStaffReport._asMap(j['metrics']),
        (j['roles_reported'] as num?)?.toInt() ?? 0,
        (j['suggestions_count'] as num?)?.toInt() ?? 0,
        (j['urgent_count'] as num?)?.toInt() ?? 0,
      );
}

/// Selected period for the admin overview KPIs.
// Default to a 30-day window so the dashboard opens on real activity rather than
// a quiet "today" that reads $0 when nothing has been delivered yet today.
final adminOverviewPeriodProvider = StateProvider<String>((ref) => '30d');

/// Admin overview KPIs for a selected period (today/7d/30d/all).
/// Direct table queries (admin RLS) so it can't hang on an RPC; America/Jamaica
/// day windows (UTC-5). Revenue = delivered orders' total in the window; orders
/// = placed in the window; riders/stores = current live counts.
final adminOverviewStatsProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, period) async {
  final client = SupabaseConfig.client;

  // ── Live updates ──────────────────────────────────────────────────────────
  // Keep the headline KPIs current without the admin pulling to refresh:
  //  • Realtime — refresh the moment an order or driver row changes (a new
  //    order, a delivery completing, a rider going online/offline, a store
  //    opening/closing).
  //  • A short periodic fallback so figures still tick over even if a realtime
  //    event is missed or a table isn't in the realtime publication.
  // The subscription/timer are torn down when the provider is disposed.
  var refreshScheduled = false;
  void scheduleRefresh() {
    if (refreshScheduled) return;
    refreshScheduled = true;
    // Debounce a burst of row changes into a single refresh.
    Timer(const Duration(milliseconds: 600), () => ref.invalidateSelf());
  }

  final channel = Supabase.instance.client.channel('admin_overview_$period');
  for (final table in ['orders', 'drivers', 'restaurants', 'gas_orders']) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: (_) => scheduleRefresh(),
    );
  }
  channel.subscribe();

  // Periodic fallback (every 20s) so counts like Online riders stay live even
  // if a table isn't in supabase_realtime.
  final pollTimer = Timer(const Duration(seconds: 20), () => ref.invalidateSelf());

  ref.onDispose(() {
    pollTimer.cancel();
    Supabase.instance.client.removeChannel(channel);
  });

  // Jamaica midnight (05:00 UTC) for the requested window.
  final jamNow = DateTime.now().toUtc().subtract(const Duration(hours: 5));
  final jamMidnightUtc = DateTime.utc(jamNow.year, jamNow.month, jamNow.day, 5);
  DateTime? from;
  if (period == 'today') {
    from = jamMidnightUtc;
  } else if (period == '7d') {
    from = jamMidnightUtc.subtract(const Duration(days: 6));
  } else if (period == '30d') {
    from = jamMidnightUtc.subtract(const Duration(days: 29));
  } else if (period == 'quarter') {
    // Current calendar quarter (every 3 months: Jan–Mar, Apr–Jun, …), used by
    // the Tithes screen to take 10% of the quarter's platform revenue.
    final qStartMonth = ((jamNow.month - 1) ~/ 3) * 3 + 1;
    from = DateTime.utc(jamNow.year, qStartMonth, 1, 5);
  } // else 'all' → no lower bound

  Future<T> guarded<T>(Future<T> f, T fallback) =>
      f.timeout(const Duration(seconds: 12)).catchError((_) => fallback);

  // Active (in-progress) orders — everything that isn't in a terminal status.
  // This mirrors the Order Management screen's "Active"/"All" view so the
  // Overview count matches what the admin sees there (a delivered order is done,
  // not active, so it must not inflate this number).
  final ordersRows = await guarded(() {
    var q = client
        .from('orders')
        .select('id')
        .not(
          'status',
          'in',
          '(delivered,completed,cancelled,rejected,declined,failed,refunded,expired)',
        );
    if (from != null) q = q.gte('ordered_at', from.toIso8601String());
    return q;
  }(), const <dynamic>[]);
  var orders = ordersRows.length;

  // Cooking Gas — count in-progress gas orders too (mirrors the gas tab in
  // Order Management). Gas lives in its own table with its own status set.
  const gasTerminal =
      '(cancelled,rejected,refunded,refund_pending,delivered,exchange_completed,completed,failed_delivery)';
  final gasActiveRows = await guarded(() {
    var q = client.from('gas_orders').select('id').not('status', 'in', gasTerminal);
    if (from != null) q = q.gte('placed_at', from.toIso8601String());
    return q;
  }(), const <dynamic>[]);
  orders += gasActiveRows.length;

  // Delivered orders in window: one fetch gives both figures.
  //  • Total sales (GMV)   = sum of total_amount (all sales the company made)
  //  • Platform revenue    = TRUE net, computed EXACTLY like the Financials
  //    screen's "Net Revenue" (get_financial_statistics):
  //        total − restaurant payout − driver payout − processor (Stripe) fee
  //    so the dashboard card and the Financials page always say the same thing.
  final revRows = await guarded(() {
    var q = client
        .from('orders')
        .select('total_amount, subtotal, commission_rate, commission_amount, '
            'delivery_fee, driver_tip, payment_method, stripe_fee_amount')
        .eq('status', 'delivered');
    if (from != null) q = q.gte('delivered_at', from.toIso8601String());
    return q;
  }(), const <dynamic>[]);

  // Driver gets `driver_pay_percent` of the delivery fee (mirrors the Financials
  // model, which pays the driver delivery_fee × pct + tip).
  final driverPctRaw = await guarded(
      client.from('app_config').select('value').eq('key', 'driver_pay_percent').maybeSingle(),
      null);
  final driverPct =
      double.tryParse('${(driverPctRaw as Map?)?['value'] ?? ''}') ?? 0.80;

  double totalSales = 0;
  double platformRevenue = 0; // accrual (accounting) net
  double driverEarned = 0; // driver pay EARNED over delivered orders in window
  double d(Map m, String k) => (m[k] as num?)?.toDouble() ?? 0;
  for (final row in revRows) {
    final r = row as Map;
    final total = d(r, 'total_amount');
    totalSales += total;

    // Mirror get_financial_statistics exactly:
    final commissionAmt = (r['commission_amount'] as num?)?.toDouble();
    final commission =
        commissionAmt ?? (d(r, 'subtotal') * d(r, 'commission_rate'));
    final restaurantPayout =
        (d(r, 'subtotal') - commission) > 0 ? (d(r, 'subtotal') - commission) : 0.0;
    final driverPayout = d(r, 'delivery_fee') * driverPct + d(r, 'driver_tip');
    // Processor (Stripe) fee: 0 for cash; stored fee; else a card estimate.
    final pm = (r['payment_method'] as String? ?? '').toLowerCase();
    final storedStripe = (r['stripe_fee_amount'] as num?)?.toDouble();
    final double stripeFee;
    if (pm == 'cash' || pm == 'cash_on_delivery' || pm == 'cod') {
      stripeFee = 0;
    } else if (storedStripe != null) {
      stripeFee = storedStripe;
    } else if (pm == 'stripe' || pm == 'card' || pm == 'credit_card' || pm == 'debit_card') {
      stripeFee = d(r, 'subtotal') * 0.029 + 0.30;
    } else {
      stripeFee = 0;
    }

    driverEarned += driverPayout;
    platformRevenue += total - restaurantPayout - driverPayout - stripeFee;
  }

  // Membership fees (HotBite+) are sales the company made AND 100% platform
  // revenue — add to both. Windowed by when the membership was purchased.
  // Only count memberships whose payment actually confirmed: a row is created
  // 'pending' and the Stripe webhook flips it to 'active' on a successful first
  // invoice. A 'pending' row (payment never went through) must NOT be counted.
  final memRows = await guarded(() {
    var q = client
        .from('customer_memberships')
        .select('price_paid')
        .eq('status', 'active');
    if (from != null) q = q.gte('created_at', from.toIso8601String());
    return q;
  }(), const <dynamic>[]);
  double membershipRevenue = 0;
  for (final r in memRows) {
    membershipRevenue += ((r as Map)['price_paid'] as num?)?.toDouble() ?? 0;
  }
  totalSales += membershipRevenue;
  // HotBite+ membership fees are straight profit — add them to Platform revenue.
  // get_financial_statistics (the Financials "Net Revenue") adds the same figure,
  // so the two stay identical.
  platformRevenue += membershipRevenue;

  // Cash-basis Platform revenue: unpaid driver pay is added back until the
  // driver is actually paid, so this equals the Financials "Net Revenue (Cash
  // Basis)". Completed driver payouts (status='completed') are the settled cash;
  // the outstanding remainder is still money on hand.
  final completedRows = await guarded(
      client
          .from('payout_requests')
          .select('amount')
          .eq('requester_type', 'driver')
          .eq('status', 'completed'),
      const <dynamic>[]);
  double driverCompleted = 0;
  for (final r in completedRows) {
    driverCompleted += ((r as Map)['amount'] as num?)?.toDouble() ?? 0;
  }
  final driverOutstanding =
      (driverEarned - driverCompleted) > 0 ? (driverEarned - driverCompleted) : 0.0;
  // Accounting (accrual) net is platformRevenue as computed above; cash basis
  // adds the still-unpaid driver liability back.
  final accountingNetRevenue = platformRevenue;
  final cashBasedPlatformRevenue = platformRevenue + driverOutstanding;

  final riderRows = await guarded(
      client.from('drivers').select('id').eq('is_online', true), const <dynamic>[]);
  // Active stores = verified, not deactivated, and currently open (operating) —
  // not merely enabled partners. A closed store isn't "active" for the day.
  final storeRows = await guarded(
      client
          .from('restaurants')
          .select('id')
          .eq('is_verified', true)
          .eq('is_active', true)
          .eq('is_open', true),
      const <dynamic>[]);

  // ── Cooking Gas money (JMD cents → dollars) ───────────────────────────────
  // Same discipline as get_financial_statistics / get_gas_financials:
  //  • Gas sales      = cash collected (total_cents), paid non-refunded orders.
  //  • Gas platform revenue = service fees + supplier commission + delivery
  //    (deposits & supplier payout are liabilities, never counted as revenue).
  // Windowed by placed_at so it matches the selected period.
  final gasRows = await guarded(() {
    var q = client
        .from('gas_orders')
        .select('total_cents, items_cents, delivery_cents, service_fee_cents, '
            'supplier_id, gas_suppliers(commission_bps)')
        .eq('payment_status', 'paid')
        .neq('status', 'refunded');
    if (from != null) q = q.gte('placed_at', from.toIso8601String());
    return q;
  }(), const <dynamic>[]);
  double gasSales = 0;
  double gasPlatformRevenue = 0;
  double cents(Map m, String k) => ((m[k] as num?)?.toDouble() ?? 0) / 100.0;
  for (final row in gasRows) {
    final r = row as Map;
    gasSales += cents(r, 'total_cents');
    final sup = r['gas_suppliers'];
    final bps = (sup is Map ? (sup['commission_bps'] as num?) : null)?.toDouble() ?? 0;
    final commission = cents(r, 'items_cents') * bps / 10000.0;
    gasPlatformRevenue +=
        cents(r, 'service_fee_cents') + cents(r, 'delivery_cents') + commission;
  }
  // Fold gas into the headline figures (gas platform revenue is pure profit —
  // supplier payout has already been excluded, matching the Financials screen).
  totalSales += gasSales;

  return {
    'total_sales': totalSales,
    // Platform revenue card shows the cash-basis figure (matches Financials
    // "Net Revenue (Cash Basis)"): unpaid driver pay is added back until settled.
    'platform_revenue': cashBasedPlatformRevenue + gasPlatformRevenue,
    'accounting_net_revenue': accountingNetRevenue + gasPlatformRevenue,
    'driver_payouts_outstanding': driverOutstanding,
    'driver_payouts_completed': driverCompleted,
    // Back-compat: existing readers of 'revenue' get gross sales as before.
    'revenue': totalSales,
    'orders': orders,
    'online_riders': riderRows.length,
    'active_stores': storeRows.length,
  };
});

/// Unread admin notifications count + recent list.
final adminNotificationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final uid = SupabaseConfig.client.auth.currentUser?.id;
  if (uid == null) return [];
  try {
    final rows = await SupabaseConfig.client
        .from('notifications').select().eq('user_id', uid)
        .order('created_at', ascending: false).limit(40);
    return (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return [];
  }
});

/// Headline counts for the admin overview AI-Staff card.
final aiStaffOverviewProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  Future<int> countSug(String col, String val) async {
    final r = await SupabaseConfig.client.from('ai_suggestions').select('id').eq(col, val).count();
    return r.count;
  }
  Future<int> countExec(String val) async {
    final r = await SupabaseConfig.client.from('ai_action_executions').select('id').eq('status', val).count();
    return r.count;
  }
  int roles = 24;
  try { roles = (await SupabaseConfig.client.from('ai_staff_roles').select('id').eq('status', 'active').count()).count; } catch (_) {}
  int awaiting = 0, working = 0, verified = 0;
  try { awaiting = await countSug('action_status', 'awaiting_approval'); } catch (_) {}
  try {
    working = await countExec('executing');
    working += (await SupabaseConfig.client.from('ai_suggestions').select('id').eq('action_status', 'executing').count()).count;
  } catch (_) {}
  try { verified = await countExec('completed'); } catch (_) {}
  return {'roles': roles, 'awaiting': awaiting, 'working': working, 'verified': verified};
});

/// Today's (or the latest available) briefing.
final aiTodayBriefingProvider = FutureProvider.autoDispose<AiBriefing?>((ref) async {
  final rows = await SupabaseConfig.client
      .from('ai_admin_briefings')
      .select()
      .order('briefing_date', ascending: false)
      .limit(1);
  final list = rows as List;
  return list.isEmpty ? null : AiBriefing.fromJson(Map<String, dynamic>.from(list.first as Map));
});

/// All 24 roles, ordered.
final aiRolesProvider = FutureProvider.autoDispose<List<AiRole>>((ref) async {
  final rows = await SupabaseConfig.client
      .from('ai_staff_roles')
      .select()
      .order('sort_order');
  return (rows as List).map((e) => AiRole.fromJson(Map<String, dynamic>.from(e as Map))).toList();
});

/// Latest report per role (for "last report time" + the role list).
final aiLatestReportsProvider = FutureProvider.autoDispose<Map<String, AiStaffReport>>((ref) async {
  final rows = await SupabaseConfig.client
      .from('ai_staff_reports')
      .select()
      .order('report_date', ascending: false)
      .limit(200);
  final map = <String, AiStaffReport>{};
  for (final r in (rows as List)) {
    final rep = AiStaffReport.fromJson(Map<String, dynamic>.from(r as Map));
    map.putIfAbsent(rep.roleId, () => rep); // first seen = newest (ordered desc)
  }
  return map;
});

/// All reports for one role (history), newest first.
final aiRoleReportsProvider =
    FutureProvider.autoDispose.family<List<AiStaffReport>, String>((ref, roleId) async {
  final rows = await SupabaseConfig.client
      .from('ai_staff_reports')
      .select()
      .eq('role_id', roleId)
      .order('report_date', ascending: false)
      .limit(60);
  return (rows as List).map((e) => AiStaffReport.fromJson(Map<String, dynamic>.from(e as Map))).toList();
});

/// Suggestions, optionally filtered by workflow status.
final aiSuggestionsProvider =
    FutureProvider.autoDispose.family<List<AiSuggestion>, String?>((ref, status) async {
  var q = SupabaseConfig.client.from('ai_suggestions').select();
  if (status != null && status.isNotEmpty) q = q.eq('status', status);
  final rows = await q.order('report_date', ascending: false).limit(300);
  return (rows as List).map((e) => AiSuggestion.fromJson(Map<String, dynamic>.from(e as Map))).toList();
});

/// Alerts, newest first.
final aiAlertsProvider = FutureProvider.autoDispose<List<AiAlert>>((ref) async {
  final rows = await SupabaseConfig.client
      .from('ai_urgent_alerts')
      .select()
      .order('created_at', ascending: false)
      .limit(200);
  return (rows as List).map((e) => AiAlert.fromJson(Map<String, dynamic>.from(e as Map))).toList();
});

/// Briefing history (for the History screen), newest first.
final aiBriefingHistoryProvider = FutureProvider.autoDispose<List<AiBriefing>>((ref) async {
  final rows = await SupabaseConfig.client
      .from('ai_admin_briefings')
      .select()
      .order('briefing_date', ascending: false)
      .limit(120);
  return (rows as List).map((e) => AiBriefing.fromJson(Map<String, dynamic>.from(e as Map))).toList();
});

/// Workflow actions. Each records who acted (auth.uid via currentUserId) and
/// when. These only move a suggestion/alert through its human review states —
/// they never perform the underlying operational change.
class AiStaffActions {
  AiStaffActions(this._ref);
  final Ref _ref;

  String? get _uid => _ref.read(currentUserIdProvider);

  /// Stage 8: admin decision that can trigger the approved-action engine.
  /// decision ∈ execute | investigate | assign_human | reject.
  /// Returns the engine result (status: completed / waiting_human / failed / …).
  Future<Map<String, dynamic>> decideAction(String id, String decision, {String? notes}) async {
    final res = await SupabaseConfig.client.rpc('ai_review_suggestion_action',
        params: {'p_suggestion_id': id, 'p_decision': decision, 'p_notes': notes});
    _ref.invalidate(aiSuggestionsProvider);
    _ref.invalidate(aiSuggestionWorkProvider(id));
    return res is Map ? Map<String, dynamic>.from(res) : {'status': res.toString()};
  }

  Future<void> reviewSuggestion(String id, String status, {String? notes}) async {
    await SupabaseConfig.client.from('ai_suggestions').update({
      'status': status,
      'reviewed_by': _uid,
      'reviewed_at': DateTime.now().toIso8601String(),
      if (notes != null) 'review_notes': notes,
    }).eq('id', id);
    _ref.invalidate(aiSuggestionsProvider);
  }

  Future<void> assignSuggestion(String id, {String? assignee}) async {
    await SupabaseConfig.client.from('ai_suggestions').update({
      'status': 'assigned',
      'assigned_to': assignee ?? _uid,
      'assigned_by': _uid,
      'assigned_at': DateTime.now().toIso8601String(),
    }).eq('id', id);
    _ref.invalidate(aiSuggestionsProvider);
  }

  Future<void> setSuggestionStatus(String id, String status) async {
    final patch = <String, dynamic>{'status': status};
    if (status == 'completed') {
      patch['completed_by'] = _uid;
      patch['completed_at'] = DateTime.now().toIso8601String();
    }
    await SupabaseConfig.client.from('ai_suggestions').update(patch).eq('id', id);
    _ref.invalidate(aiSuggestionsProvider);
  }

  Future<void> acknowledgeAlert(String id) async {
    await SupabaseConfig.client.from('ai_urgent_alerts').update({
      'status': 'acknowledged',
      'acknowledged_by': _uid,
      'acknowledged_at': DateTime.now().toIso8601String(),
    }).eq('id', id);
    _ref.invalidate(aiAlertsProvider);
  }

  Future<void> resolveAlert(String id) async {
    await SupabaseConfig.client.from('ai_urgent_alerts').update({
      'status': 'resolved',
      'resolved_by': _uid,
      'resolved_at': DateTime.now().toIso8601String(),
    }).eq('id', id);
    _ref.invalidate(aiAlertsProvider);
  }
}

final aiStaffActionsProvider = Provider<AiStaffActions>((ref) => AiStaffActions(ref));
