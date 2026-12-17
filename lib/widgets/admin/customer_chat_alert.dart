import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/supabase_config.dart';

/// A tappable alert shown on the admin Overview when a customer has sent a
/// support message since the admin last looked. Mirrors [NewCustomerCelebration]
/// in behaviour: self-contained, renders nothing (SizedBox.shrink) until it
/// finds a new customer message, so it can be dropped anywhere in a list.
///
/// Tapping it takes the admin straight into that conversation on the `/chat`
/// screen so they can reply. It re-checks every 20s so messages that arrive
/// while the admin is sitting on the overview still surface.
class CustomerChatAlert extends StatefulWidget {
  const CustomerChatAlert({super.key});

  @override
  State<CustomerChatAlert> createState() => _CustomerChatAlertState();
}

class _CustomerChatAlertState extends State<CustomerChatAlert> {
  static const _lastSeenKey = 'admin_last_chat_seen';
  Timer? _timer;

  int _count = 0; // number of distinct conversations with new messages
  String _name = 'A customer';
  String _preview = '';
  String _orderId = '';
  String? _senderId;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _check();
    // A support message is time-sensitive — keep looking while the admin is
    // on this screen, not just once on load.
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<DateTime> _since() async {
    final prefs = await SharedPreferences.getInstance();
    final lastStr = prefs.getString(_lastSeenKey);
    return DateTime.tryParse(lastStr ?? '') ??
        DateTime.now().toUtc().subtract(const Duration(hours: 24));
  }

  Future<void> _check() async {
    try {
      final since = await _since();

      final rows = await SupabaseConfig.client
          .from('chat_messages')
          .select('order_id, sender_id, message, created_at')
          .eq('sender_role', 'customer')
          .eq('is_mock_data', false)
          .gt('created_at', since.toUtc().toIso8601String())
          .order('created_at', ascending: false);

      final list = (rows as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      if (list.isEmpty) {
        if (_show) setState(() => _show = false);
        return;
      }

      final latest = list.first;
      final orderId = (latest['order_id'] as String?) ?? '';
      final senderId = latest['sender_id'] as String?;
      final preview = (latest['message'] as String?)?.trim() ?? '';
      // Count distinct conversations waiting, not raw messages.
      final distinctOrders = list
          .map((m) => (m['order_id'] as String?) ?? '')
          .toSet()
          .where((id) => id.isNotEmpty)
          .length;

      // Resolve the customer's display name (best-effort).
      String name = 'A customer';
      if (senderId != null && senderId.isNotEmpty) {
        try {
          final u = await SupabaseConfig.client
              .from('users')
              .select('name, email')
              .eq('id', senderId)
              .maybeSingle();
          final n = (u?['name'] as String?)?.trim();
          final e = (u?['email'] as String?)?.trim();
          if (n != null && n.isNotEmpty) {
            name = n;
          } else if (e != null && e.isNotEmpty) {
            name = e;
          }
        } catch (_) {/* name is a nicety */}
      }

      if (!mounted) return;
      setState(() {
        _count = distinctOrders == 0 ? 1 : distinctOrders;
        _name = name;
        _preview = preview;
        _orderId = orderId;
        _senderId = senderId;
        _show = true;
      });
    } catch (_) {
      // Non-fatal: the alert is a nice-to-have.
    }
  }

  Future<void> _markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _lastSeenKey, DateTime.now().toUtc().toIso8601String());
    } catch (_) {/* best-effort */}
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    await _markSeen();
  }

  Future<void> _open() async {
    final orderId = _orderId;
    final senderId = _senderId;
    // Marking seen before navigating stops the same message re-popping when
    // the admin comes back to the overview.
    await _markSeen();
    if (!mounted) return;
    setState(() => _show = false);
    final shortId = orderId.length >= 8
        ? orderId.substring(0, 8).toUpperCase()
        : orderId.toUpperCase();
    Navigator.pushNamed(
      context,
      '/chat',
      arguments: {
        'orderId': orderId,
        'otherPartyName': _name != 'A customer' ? _name : 'Order #$shortId',
        'receiverId': (senderId == null || senderId.isEmpty) ? null : senderId,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final many = _count > 1;
    return Column(
      children: [
        GestureDetector(
          onTap: _open,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF6366F1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                const Text('💬', style: TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        many
                            ? '$_count customers are waiting to chat'
                            : 'New message from $_name',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _preview.isNotEmpty
                            ? '"$_preview" — tap to reply'
                            : 'Tap to open the chat and reply',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.95),
                          fontSize: 12.5,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded,
                    color: Colors.white, size: 22),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: Colors.white, size: 20),
                  onPressed: _dismiss,
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
