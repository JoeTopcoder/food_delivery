import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../providers/admin/admin_provider.dart';
import '../../../utils/friendly_error.dart';

/// Super-admin System Health monitor.
///
/// Two live sources, fetched in parallel:
///  • Host CPU / Memory / Disk — from Supabase's privileged Prometheus metrics
///    endpoint, fetched server-side by the `admin-lookup` edge function
///    (`action: host_metrics`, super-admin gated). Postgres can't read its own
///    host, so this is the only in-app source for those gauges.
///  • Connections, cache, queries, service checks — from the `admin_db_health()`
///    RPC (super-admin gated).
///
/// Dark, card-based layout with colour-coded status so trouble is obvious at a
/// glance (this is what caught the Nano instance pegging CPU at 98%).
class AdminDbHealthScreen extends ConsumerStatefulWidget {
  const AdminDbHealthScreen({super.key});

  @override
  ConsumerState<AdminDbHealthScreen> createState() =>
      _AdminDbHealthScreenState();
}

// ── Palette (this screen is always dark, like the design) ──
const _bg = Color(0xFF0D0B12);
const _card = Color(0xFF17141F);
const _cardBorder = Color(0xFF2A2533);
const _headerCard = Color(0xFF231634);
const _headerBorder = Color(0xFF4A2E6B);
const _purple = Color(0xFFA855F7);
const _textHi = Color(0xFFF4F2F8);
const _textLo = Color(0xFF9A93A8);
const _green = Color(0xFF22C55E);
const _amber = Color(0xFFF59E0B);
const _red = Color(0xFFEF4444);
const _grey = Color(0xFF6B7280);

class _AdminDbHealthScreenState extends ConsumerState<AdminDbHealthScreen> {
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _rpc;
  Map<String, dynamic>? _host;
  String? _hostError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final client = Supabase.instance.client;
    try {
      // Fetch both in parallel; host metrics are allowed to fail softly.
      final results = await Future.wait([
        client.rpc('admin_db_health'),
        _loadHost(client),
      ]);
      if (!mounted) return;
      setState(() {
        _rpc = Map<String, dynamic>.from(results[0] as Map);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadHost(SupabaseClient client) async {
    try {
      final res = await client.functions.invoke(
        'admin-lookup',
        body: {'action': 'host_metrics'},
      );
      final data = res.data;
      if (data is Map) {
        _host = Map<String, dynamic>.from(data);
        if (_host!['available'] != true) {
          _hostError = (_host!['error'] as String?) ?? 'Host metrics unavailable';
        } else {
          _hostError = null;
        }
      }
    } catch (e) {
      _hostError = friendlyError(e);
      _host = null;
    }
  }

  // ── status helpers ──
  Color _statusColor(String s) => switch (s) {
        'critical' || 'down' => _red,
        'warning' || 'degraded' || 'idle' => _amber,
        'operational' || 'healthy' => _green,
        _ => _grey,
      };

  String _pctStatus(double pct, {double warn = 75, double crit = 90}) =>
      pct >= crit ? 'critical' : (pct >= warn ? 'warning' : 'healthy');

  @override
  Widget build(BuildContext context) {
    final isSuper = ref.watch(adminIsSuperAdminProvider);
    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: _bg,
        colorScheme: ThemeData.dark().colorScheme.copyWith(primary: _purple),
      ),
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          title: const Text('System Health',
              style: TextStyle(fontWeight: FontWeight.w800, color: _textHi)),
          iconTheme: const IconThemeData(color: _textHi),
          actions: [
            IconButton(
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _purple))
                  : const Icon(Icons.refresh, color: _textHi),
              tooltip: 'Refresh',
              onPressed: _loading ? null : _load,
            ),
          ],
        ),
        body: isSuper.when(
          loading: () =>
              const Center(child: CircularProgressIndicator(color: _purple)),
          error: (_, __) => const Center(
              child: Text('Could not verify access.',
                  style: TextStyle(color: _textLo))),
          data: (ok) => ok ? _body() : _denied(),
        ),
      ),
    );
  }

  Widget _denied() => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Super-admin access is required to view system health.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _textLo),
          ),
        ),
      );

  Widget _body() {
    if (_loading && _rpc == null) {
      return const Center(child: CircularProgressIndicator(color: _purple));
    }
    if (_error != null && _rpc == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: _textLo),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _textLo)),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _purple),
                onPressed: _load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final rpc = _rpc!;
    final overall = (rpc['overall_status'] as String?) ?? 'healthy';
    final region = (rpc['region'] as String?) ?? 'Primary database';
    final metrics = (rpc['metrics'] as List?) ?? const [];
    final services = (rpc['services'] as List?) ?? const [];
    final genAt = rpc['generated_at']?.toString();

    // Connections card comes from the RPC metrics list.
    final conn = metrics
        .cast<Map>()
        .firstWhere((m) => m['key'] == 'connections', orElse: () => const {});

    return RefreshIndicator(
      color: _purple,
      backgroundColor: _card,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _overallPill(overall),
          const SizedBox(height: 14),
          _primaryDbHeader(region),
          const SizedBox(height: 16),
          _statGrid(conn),
          const SizedBox(height: 24),
          _sectionTitle('Service checks'),
          const SizedBox(height: 10),
          _servicesCard(services),
          const SizedBox(height: 24),
          _sectionTitle('Database signals'),
          const SizedBox(height: 10),
          _dbSignals(metrics),
          const SizedBox(height: 16),
          if (genAt != null)
            Center(
              child: Text('Snapshot: ${_fmtTime(genAt)}',
                  style: const TextStyle(color: _textLo, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Widget _overallPill(String status) {
    final c = _statusColor(status);
    final label = switch (status) {
      'critical' => 'Critical',
      'warning' => 'Needs attention',
      _ => 'All systems healthy',
    };
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.withValues(alpha: 0.5)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: c, fontWeight: FontWeight.w700, fontSize: 13)),
          ]),
        ),
      ],
    );
  }

  Widget _primaryDbHeader(String region) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _headerCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _headerBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _purple.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.storage_rounded, color: _purple, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Primary Database',
                    style: TextStyle(
                        color: _textHi,
                        fontWeight: FontWeight.w800,
                        fontSize: 18)),
                const SizedBox(height: 3),
                Text(region,
                    style: const TextStyle(color: _textLo, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statGrid(Map conn) {
    final host = _host;
    double? cpu = _num(host?['cpu_pct']);
    double? mem = _num(host?['memory_pct']);
    double? disk = _num(host?['disk_pct']);
    final diskTotal = _num(host?['disk_total_bytes']);
    final cores = _num(host?['cpu_cores']);

    final connPct = _num(conn['pct']) ?? 0;
    final connDisplay = (conn['display'] ?? '—').toString();

    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 12) / 2;
      Widget cell(Widget child) => SizedBox(width: w, child: child);
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          cell(_statCard(
            'CPU',
            cpu == null ? null : '${_fmtPct(cpu)}%',
            cpu == null ? 0 : cpu / 100,
            cpu == null ? _grey : _statusColor(_pctStatus(cpu, warn: 70, crit: 85)),
            sub: cpu == null
                ? (_hostError != null ? 'Dashboard only' : '—')
                : _cpuLabel(cpu) +
                    (cores != null ? ' · ${cores.toInt()} cores' : ''),
          )),
          cell(_statCard(
            'RAM',
            mem == null ? null : '${_fmtPct(mem)}%',
            mem == null ? 0 : mem / 100,
            mem == null ? _grey : _statusColor(_pctStatus(mem)),
            sub: mem == null
                ? (_hostError != null ? 'Dashboard only' : '—')
                : _levelLabel(_pctStatus(mem)),
          )),
          cell(_statCard(
            'Disk',
            disk == null ? null : '${_fmtPct(disk)}%',
            disk == null ? 0 : disk / 100,
            disk == null ? _grey : _statusColor(_pctStatus(disk, warn: 80, crit: 90)),
            sub: disk == null
                ? (_hostError != null ? 'Dashboard only' : '—')
                : (diskTotal != null
                    ? '${_gb(diskTotal)} GB total'
                    : _levelLabel(_pctStatus(disk, warn: 80, crit: 90))),
          )),
          cell(_statCard(
            'DB connections',
            '${connDisplay.split(' ').first} / ${conn['max'] ?? ''}',
            (connPct / 100).clamp(0, 1).toDouble(),
            _statusColor(_pctStatus(connPct)),
            sub: '${_fmtPct(connPct)}% of pool',
            bigFont: 26,
          )),
        ],
      );
    });
  }

  Widget _statCard(String label, String? value, double fraction, Color color,
      {String sub = '', double bigFont = 34}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  color: _textLo,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(value ?? '—',
              style: TextStyle(
                  color: _textHi,
                  fontSize: bigFont,
                  fontWeight: FontWeight.w800,
                  height: 1.0)),
          const SizedBox(height: 6),
          if (sub.isNotEmpty)
            Text(sub,
                style: TextStyle(
                    color: color == _grey ? _textLo : color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraction.clamp(0, 1).toDouble(),
              minHeight: 7,
              backgroundColor: const Color(0xFF2A2533),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _servicesCard(List services) {
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        children: [
          for (int i = 0; i < services.length; i++)
            _serviceRow(Map<String, dynamic>.from(services[i] as Map),
                last: i == services.length - 1),
          // Edge functions check comes from whether host metrics loaded.
          _serviceRow({
            'label': 'Edge functions',
            'status': _host?['available'] == true ? 'operational' : 'degraded',
            'detail': _host?['available'] == true
                ? 'metrics responding'
                : (_hostError ?? 'no response'),
          }, last: true),
        ],
      ),
    );
  }

  Widget _serviceRow(Map<String, dynamic> s, {bool last = false}) {
    final status = (s['status'] as String?) ?? 'unknown';
    final c = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: _cardBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((s['label'] ?? '').toString(),
                    style: const TextStyle(
                        color: _textHi,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
                if ((s['detail'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(s['detail'].toString(),
                      style: const TextStyle(color: _textLo, fontSize: 12)),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: c, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(_cap(status),
                  style: TextStyle(
                      color: c, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _dbSignals(List metrics) {
    final rows = metrics
        .cast<Map>()
        .where((m) => m['key'] != 'connections')
        .toList();
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++)
            _signalRow(Map<String, dynamic>.from(rows[i]),
                last: i == rows.length - 1),
        ],
      ),
    );
  }

  Widget _signalRow(Map<String, dynamic> m, {bool last = false}) {
    final status = (m['status'] as String?) ?? 'healthy';
    final c = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: _cardBorder)),
      ),
      child: Row(
        children: [
          Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(top: 2, right: 10),
              decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text((m['label'] ?? '').toString(),
                          style: const TextStyle(
                              color: _textHi,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ),
                    Text((m['display'] ?? '').toString(),
                        style: TextStyle(
                            color: c,
                            fontSize: 14,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 2),
                Text((m['hint'] ?? '').toString(),
                    style: const TextStyle(
                        color: _textLo, fontSize: 11, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Text(t,
      style: const TextStyle(
          color: _textHi, fontSize: 18, fontWeight: FontWeight.w800));

  // ── formatting ──
  double? _num(dynamic v) =>
      v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
  String _fmtPct(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);
  String _gb(double bytes) => (bytes / 1073741824).toStringAsFixed(1);
  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _cpuLabel(double pct) =>
      pct >= 85 ? 'High CPU' : (pct >= 70 ? 'Elevated' : 'Normal');
  String _levelLabel(String status) => switch (status) {
        'critical' => 'Critical',
        'warning' => 'Elevated',
        _ => 'Normal',
      };

  String _fmtTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)} '
        '${two(dt.day)}/${two(dt.month)}/${dt.year}';
  }
}
