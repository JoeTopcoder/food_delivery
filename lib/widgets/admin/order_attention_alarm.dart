import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import '../../providers/admin/admin_provider.dart';

/// Loud, repeating in-app alarm for the admin: any order still **pending after
/// 5 minutes** (unactioned) loops an alert sound and shows a red banner until
/// it's handled. Mount it once high in the admin UI (e.g. the overview) so it
/// keeps alerting while the admin moves around the app.
///
/// The admin can tap "Silence" to mute the current batch; it automatically
/// re-arms once all orders are actioned and a new one later crosses 5 minutes.
class OrderAttentionAlarm extends ConsumerStatefulWidget {
  const OrderAttentionAlarm({super.key});

  @override
  ConsumerState<OrderAttentionAlarm> createState() =>
      _OrderAttentionAlarmState();
}

class _OrderAttentionAlarmState extends ConsumerState<OrderAttentionAlarm> {
  final AudioPlayer _player = AudioPlayer();
  bool _ready = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _player.setAsset('assets/audio/order_alert.wav');
      await _player.setLoopMode(LoopMode.one); // keep looping until actioned
      await _player.setVolume(1.0);
      _ready = true;
    } catch (_) {/* alarm just won't sound; banner still shows */}
  }

  void _sync(int count) {
    // Re-arm once everything is handled.
    if (count == 0 && _muted) _muted = false;
    if (!_ready) return;
    final shouldPlay = count > 0 && !_muted;
    if (shouldPlay && !_player.playing) {
      _player.seek(Duration.zero);
      _player.play();
    } else if (!shouldPlay && _player.playing) {
      _player.pause();
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(unactionedOrdersCountProvider).valueOrNull ?? 0;
    // Control playback after the frame (can't mutate player state in build).
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync(count));

    if (count == 0) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFDC2626).withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_active_rounded,
              color: Colors.white, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count order${count == 1 ? '' : 's'} need attention',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5),
                ),
                const Text(
                  'Waiting over 5 minutes without action',
                  style: TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              _muted = !_muted;
              _sync(count);
            }),
            style: TextButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 16),
                const SizedBox(width: 5),
                Text(_muted ? 'Muted' : 'Silence',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
