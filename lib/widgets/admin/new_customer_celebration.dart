import 'package:material_ui/material_ui.dart';
import 'package:confetti/confetti.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/supabase_config.dart';

/// A celebratory banner + confetti burst shown on the admin Overview when one
/// or more customers have signed up since the admin last looked. Self-contained:
/// renders nothing (SizedBox.shrink) until it finds new customers, so it can be
/// dropped anywhere in a list.
class NewCustomerCelebration extends StatefulWidget {
  const NewCustomerCelebration({super.key});

  @override
  State<NewCustomerCelebration> createState() => _NewCustomerCelebrationState();
}

class _NewCustomerCelebrationState extends State<NewCustomerCelebration> {
  static const _lastSeenKey = 'admin_last_customer_seen';
  late final ConfettiController _confetti;
  int _count = 0;
  String? _name;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _check();
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastStr = prefs.getString(_lastSeenKey);
      final since = DateTime.tryParse(lastStr ?? '') ??
          DateTime.now().toUtc().subtract(const Duration(hours: 24));

      final rows = await SupabaseConfig.client
          .from('users')
          .select('name, email, created_at')
          .inFilter('role', ['user', 'customer'])
          .eq('is_mock_data', false)
          .gt('created_at', since.toUtc().toIso8601String())
          .order('created_at', ascending: false);

      final list = (rows as List);
      if (!mounted || list.isEmpty) return;

      final first = list.first as Map;
      final name = (first['name'] as String?)?.trim();
      final email = (first['email'] as String?)?.trim();
      setState(() {
        _count = list.length;
        _name = (name != null && name.isNotEmpty)
            ? name
            : (email != null && email.isNotEmpty ? email : 'A new customer');
        _show = true;
      });
      _confetti.play();
    } catch (_) {
      // Non-fatal: the celebration is a nice-to-have.
    }
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    _confetti.stop();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _lastSeenKey, DateTime.now().toUtc().toIso8601String());
    } catch (_) {/* best-effort */}
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final many = _count > 1;
    return Column(
      children: [
        // Confetti bursts outward from the top of the banner.
        Align(
          alignment: Alignment.topCenter,
          child: ConfettiWidget(
            confettiController: _confetti,
            blastDirectionality: BlastDirectionality.explosive,
            shouldLoop: false,
            numberOfParticles: 24,
            maxBlastForce: 22,
            minBlastForce: 8,
            emissionFrequency: 0.05,
            gravity: 0.25,
            colors: const [
              Color(0xFFFF5A1F),
              Color(0xFF10B981),
              Color(0xFF2563EB),
              Color(0xFFF59E0B),
              Color(0xFF6366F1),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFF5A1F), Color(0xFFF59E0B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF5A1F).withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              const Text('🎉', style: TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      many ? '$_count new customers! 🥳' : 'New customer! 🥳',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      many
                          ? 'Including ${_name!} — welcome them all to HotBite!'
                          : 'Say hello to ${_name!} on HotBite!',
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
              const SizedBox(width: 8),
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
        const SizedBox(height: 16),
      ],
    );
  }
}
