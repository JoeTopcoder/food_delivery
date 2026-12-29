import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// Plays a loud, attention-grabbing alert when new ride requests arrive for a
/// driver. Uses the driver ringtone at full volume plus a heavy haptic buzz.
/// Safe to call repeatedly — it restarts the ring from the top each time.
class RideAlertSound {
  RideAlertSound._();

  static final AudioPlayer _player = AudioPlayer();

  static Future<void> play() async {
    // Buzz immediately — works even when the device is on silent.
    HapticFeedback.heavyImpact();
    try {
      await _player.setVolume(1.0);
      // (Re)load the asset so a second alert restarts cleanly from the start.
      await _player.setAsset('assets/sounds/hotbite_ring_driver.mp3');
      await _player.seek(Duration.zero);
      await _player.play();
    } catch (_) {
      // Fall back to the system alert sound if the asset can't play.
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {/* ignore */}
    }
  }
}
