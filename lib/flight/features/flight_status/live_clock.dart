import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../data/mock_data.dart';
import '../../models/models.dart';

/// The status pages' clock: [MockData.now], moved on by real time while a
/// live page is on screen.
///
/// The prototype has no feed, so what makes the board live is the clock its
/// statuses are worked out at. It starts where the rest of the app stands —
/// [MockData.now] — and a [LiveClockDriver] on each live page walks it
/// forward one frame at a time, so countdowns tick, aircraft creep along
/// their routes and a flight that touches down while it is being watched
/// turns to Landed on its own. Nothing here reads `DateTime.now()`: the
/// steps come from the frame clock, which a widget test drives by hand.
///
/// One clock for the app, rather than one per page, so a flight opened from
/// the tab carries on from the very second the tab had reached instead of
/// jumping back to when the app opened.
///
/// It is published at two rates. [value] moves every whole second, for the
/// figures that count. [refreshed] moves every [refreshEvery], the way a real
/// board polls its feed — everything a status *says* (phase, gate, the
/// estimates) is read at that moment, so changes arrive together, and the
/// page can say truthfully how long ago it last heard.
class LiveClock extends ChangeNotifier implements ValueListenable<DateTime> {
  LiveClock._();

  static final LiveClock instance = LiveClock._();

  /// How often the board is refreshed.
  static const Duration refreshEvery = Duration(seconds: 30);

  /// The most a single frame may move the clock. Frames come every few
  /// milliseconds while the page is up; a longer gap means it was away —
  /// offstage behind another tab, under a pushed screen, or the app in the
  /// background — and that time is not counted. The board stands still while
  /// nobody is looking, the same as it starts still when the app opens.
  static const Duration maxStep = Duration(seconds: 1);

  Duration _elapsed = Duration.zero;
  int _seconds = 0;
  Duration? _lastFrame;

  final ValueNotifier<DateTime> _refreshed = ValueNotifier(MockData.now);

  /// The moment on the app's clock, to the second.
  @override
  DateTime get value => _at(_seconds);

  /// When the board last refreshed — the moment every status on it is read
  /// at. Notifies only when it moves.
  ValueListenable<DateTime> get refreshed => _refreshed;

  /// How long since [refreshed] last moved — "Updated 12s ago".
  Duration get sinceRefresh =>
      Duration(seconds: _seconds % refreshEvery.inSeconds);

  /// Real time the clock has run, all told.
  Duration get elapsed => _elapsed;

  /// Moves the clock on by [by]. Listeners hear once per whole second, and
  /// [refreshed]'s once per [refreshEvery].
  void advance(Duration by) {
    if (by <= Duration.zero) return;
    _elapsed += by;
    final int seconds = _elapsed.inSeconds;
    if (seconds == _seconds) return;
    _seconds = seconds;
    final int period = refreshEvery.inSeconds;
    _refreshed.value = _at(seconds - seconds % period);
    notifyListeners();
  }

  /// One frame's step, read off the frame clock. Every driver on screen
  /// reports every frame; only the first report of a frame counts, so two
  /// live pages up at once — the tab and a flight pushed over it, mid
  /// transition — never run the clock at double speed.
  void _onFrame(Duration stamp) {
    final Duration? last = _lastFrame;
    _lastFrame = stamp;
    if (last == null || stamp <= last) return;
    final Duration step = stamp - last;
    advance(step > maxStep ? maxStep : step);
  }

  /// Back to [MockData.now]. For tests.
  void reset() {
    _elapsed = Duration.zero;
    _seconds = 0;
    _lastFrame = null;
    _refreshed.value = MockData.now;
    notifyListeners();
  }

  static DateTime _at(int seconds) =>
      AppClock.shift(MockData.now, Duration(seconds: seconds));
}

/// Runs [LiveClock] while [child] is on screen.
///
/// A [Ticker], so it is the framework that stops it: muted by the
/// [TickerMode] the root wraps a hidden tab in, and by the one a covered
/// route sits under. It never starts while the platform asks for reduced
/// motion — the same switch `AmbientMotion` obeys — which also keeps widget
/// tests finite: a clock that never stops is a `pumpAndSettle` that never
/// returns, so under test the board holds at [MockData.now].
class LiveClockDriver extends StatefulWidget {
  const LiveClockDriver({super.key, required this.child});

  final Widget child;

  @override
  State<LiveClockDriver> createState() => _LiveClockDriverState();
}

class _LiveClockDriverState extends State<LiveClockDriver>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);

  void _tick(Duration _) => LiveClock.instance._onFrame(
    SchedulerBinding.instance.currentFrameTimeStamp,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool run = !MediaQuery.disableAnimationsOf(context);
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
