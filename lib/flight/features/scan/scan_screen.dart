import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/ambient_motion.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/glass/app_glass.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/flight_bookings_service.dart';
import '../../models/models.dart';
import '../auth/widgets/auth_field.dart';
import '../flight_status/flight_status_detail_screen.dart';
import '../trips/flight_ticket_screen.dart';
import '../trips/trip_detail_screen.dart';
import 'scan_resolver.dart';

/// The scan button's screen: the camera, full bleed, reading QR codes —
/// a booking confirmation or e-ticket opens the trip, a flight number opens
/// its live status, anything else is shown to copy.
///
/// The camera only reads inside the framed window, so a code beside the one
/// being aimed at is never picked up by mistake. Under the window, two ways
/// round the camera: type the code in, or go straight to the next boarding
/// pass — what this button opened before it scanned.
///
/// Without a camera (the iOS simulator, a denied permission) the frame says
/// so plainly and typing the code is the way in.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  /// The window the camera reads through, as a share of the screen's width.
  static const double windowShare = 0.7;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  /// A code has been read and is being acted on — the frame lights up, and
  /// nothing else is read until the traveller comes back.
  bool _found = false;

  final FlightBookingsService _bookingsService = FlightBookingsService();

  /// The traveller's real bookings, loaded once when the scanner opens, so a
  /// reference read off a pass or confirmation resolves to their own trip.
  List<FlightBooking> _myBookings = const [];

  @override
  void initState() {
    super.initState();
    _loadBookings();
  }

  Future<void> _loadBookings() async {
    try {
      final rows = await _bookingsService.myBookings();
      if (mounted) setState(() => _myBookings = rows);
    } catch (_) {
      // Leave the list empty — typed flight numbers and links still resolve.
    }
  }

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  /// Bare-matches a scanned/typed code against the traveller's own bookings:
  /// a booking reference on its own, or embedded in a "REF|flight" pass
  /// payload or a "Booking REF" line. Returns the matching booking, or null.
  FlightBooking? _matchBooking(String raw) {
    final pieces = <String>[
      raw.trim(),
      ...raw.trim().split(RegExp(r'[|\s,;/]+')).where((p) => p.isNotEmpty),
    ].map(_bare).where((p) => p.length >= 5).toSet();
    for (final b in _myBookings) {
      final ref = _bare(b.bookingReference ?? '');
      if (ref.length >= 5 && pieces.contains(ref)) return b;
    }
    return null;
  }

  static String _bare(String s) =>
      s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  void _onDetect(BarcodeCapture capture) {
    if (_found) return;
    final String? value = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .where((v) => v.trim().isNotEmpty)
        .firstOrNull;
    if (value == null) return;
    HapticFeedback.mediumImpact();
    setState(() => _found = true);
    _handle(value);
  }

  /// Acts on a raw code — a real booking of the traveller's first, then the
  /// resolver's flight numbers, links and plain text.
  Future<void> _handle(String raw) async {
    final FlightBooking? mine = _matchBooking(raw);
    if (mine != null) {
      await _openBooking(mine);
      return;
    }
    await _open(ScanResolver.resolve(raw));
  }

  /// Opens one of the traveller's real bookings as its boarding pass / ticket,
  /// then picks the camera back up on the way back.
  Future<void> _openBooking(FlightBooking booking) async {
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    await _pauseCamera();
    if (!mounted) return;
    await _push(FlightTicketScreen(booking: booking));
    if (!mounted) return;
    setState(() => _found = false);
    await _resumeCamera();
  }

  /// Takes the traveller to what the code was, and picks the camera back
  /// up when they come back to it.
  Future<void> _open(ScanMatch match) async {
    // A beat on the lit frame, so the read is seen before the page goes.
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    await _pauseCamera();
    if (!mounted) return;

    switch (match) {
      case BookingMatch(:final Booking booking):
        await _push(TripDetailScreen(reference: booking.reference));
      case FlightMatch(:final Flight flight):
        await _push(FlightStatusDetailScreen(flight: flight));
      case LinkMatch() || TextMatch():
        await showAppSheet<void>(
          context,
          title: match is LinkMatch ? 'Link found' : 'Code scanned',
          subtitle: match is LinkMatch
              ? 'Copy it to open in your browser'
              : 'It isn’t a booking or a flight we know',
          footer: PrimaryButton(
            label: 'Copy',
            icon: AppIcons.copyText,
            expand: true,
            onTap: () {
              Clipboard.setData(ClipboardData(text: match.raw));
              HapticFeedback.lightImpact();
              Navigator.of(context).pop();
            },
          ),
          children: [_ScannedValue(match: match)],
        );
    }

    if (!mounted) return;
    setState(() => _found = false);
    await _resumeCamera();
  }

  /// The camera let go while another page is up. A camera that never
  /// started — no camera, no permission — has nothing to stop.
  Future<void> _pauseCamera() async {
    try {
      await _camera.stop();
    } on Object catch (_) {}
  }

  /// And picked back up on the way back, unless it could not start at all,
  /// in which case the frame keeps saying why.
  Future<void> _resumeCamera() async {
    if (_camera.value.error != null) return;
    try {
      await _camera.start();
    } on Object catch (_) {}
  }

  Future<void> _push(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _enterCode() async {
    final String? typed = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _EnterCodeSheet(match: _matchBooking),
    );
    if (typed == null || !mounted) return;
    setState(() => _found = true);
    await _handle(typed);
  }

  /// What the scan button did before it scanned: the next trip's boarding
  /// pass. The real next upcoming booking of the signed-in traveller.
  Future<void> _myPass() async {
    final upcoming =
        _myBookings.where((b) => b.isUpcoming && b.departingAt != null).toList()
          ..sort((a, b) => a.departingAt!.compareTo(b.departingAt!));
    final FlightBooking? next =
        upcoming.isNotEmpty ? upcoming.first : null;
    if (next == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('No upcoming flights — your next pass appears here'),
        ),
      );
      return;
    }
    await _pauseCamera();
    if (!mounted) return;
    await _push(FlightTicketScreen(booking: next));
    if (mounted) await _resumeCamera();
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.midnight,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final Size size = constraints.biggest;
            final double side = math.min(
              size.width * ScanScreen.windowShare,
              300,
            );
            // A little above the middle, where a phone held up to a pass
            // naturally centres it — and clear of the buttons at the foot.
            final Rect window = Rect.fromCenter(
              center: Offset(size.width / 2, size.height * 0.43),
              width: side,
              height: side,
            );

            return ValueListenableBuilder<MobileScannerState>(
              valueListenable: _camera,
              builder: (context, state, _) {
                final MobileScannerException? error = state.error;

                return Stack(
                  children: [
                    Positioned.fill(
                      child: MobileScanner(
                        controller: _camera,
                        onDetect: _onDetect,
                        scanWindow: window,
                        placeholderBuilder: (_) =>
                            const ColoredBox(color: AppColors.midnight),
                        errorBuilder: (_, _) => const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppColors.splashGradient,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _ScrimPainter(window: window),
                        ),
                      ),
                    ),
                    Positioned.fromRect(
                      rect: window,
                      child: IgnorePointer(
                        child: error == null
                            ? _Viewfinder(found: _found)
                            : _CameraProblem(error: error),
                      ),
                    ),
                    // The bar: close, the title, the torch.
                    Positioned(
                      top: safe.top + 8,
                      left: 16,
                      right: 16,
                      child: Row(
                        children: [
                          GlassCircleButton(
                            icon: AppIcons.back,
                            dark: true,
                            semanticLabel: 'Close scanner',
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          const Expanded(
                            child: Text(
                              'Scan QR',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          _TorchButton(
                            state: state.torchState,
                            enabled: error == null && state.isRunning,
                            onTap: _camera.toggleTorch,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: window.bottom + 26,
                      left: 28,
                      right: 28,
                      child: _Hint(error: error),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: math.max(safe.bottom, 16) + 12,
                      child: Row(
                        children: [
                          Expanded(
                            child: _FrostedAction(
                              key: const ValueKey('scan-enter-code'),
                              icon: AppIcons.keyboard,
                              label: 'Enter code',
                              onTap: _enterCode,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _FrostedAction(
                              key: const ValueKey('scan-my-pass'),
                              icon: AppIcons.scanFrame,
                              label: 'Boarding pass',
                              onTap: _myPass,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// ── The frame ───────────────────────────────────────────────────────────────

/// Everything outside the window, dimmed — so the eye goes to the square
/// the camera actually reads.
class _ScrimPainter extends CustomPainter {
  const _ScrimPainter({required this.window});

  final Rect window;

  static const double radius = 30;

  @override
  void paint(Canvas canvas, Size size) {
    final Path scrim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(
        RRect.fromRectAndRadius(window, const Radius.circular(radius)),
      );
    canvas.drawPath(
      scrim,
      Paint()..color = AppColors.midnight.withValues(alpha: 0.62),
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.window != window;
}

/// The window's four corners, and a line of light sweeping down it while the
/// camera looks. When a code is read the corners close in and go cyan.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({required this.found});

  final bool found;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: found ? 1 : 0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, lit, _) => Stack(
        fit: StackFit.expand,
        children: [
          if (!found)
            AmbientMotion(
              period: const Duration(milliseconds: 2400),
              restingValue: 0.5,
              builder: (context, t) =>
                  CustomPaint(painter: _SweepPainter(t: t)),
            ),
          Transform.scale(
            scale: 1 - 0.06 * lit,
            child: CustomPaint(painter: _CornersPainter(lit: lit)),
          ),
        ],
      ),
    );
  }
}

class _CornersPainter extends CustomPainter {
  const _CornersPainter({required this.lit});

  /// 0 looking, 1 a code read.
  final double lit;

  @override
  void paint(Canvas canvas, Size size) {
    const double r = _ScrimPainter.radius;
    const double arm = 34;
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(Colors.white, AppColors.secondary, lit)!;

    final double w = size.width;
    final double h = size.height;

    // Each corner: down an arm, round the window's own radius, along an arm.
    for (final (double sx, double sy) in const [
      (1.0, 1.0),
      (-1.0, 1.0),
      (1.0, -1.0),
      (-1.0, -1.0),
    ]) {
      final double x = sx > 0 ? 0 : w;
      final double y = sy > 0 ? 0 : h;
      final Path corner = Path()
        ..moveTo(x, y + sy * (r + arm))
        ..lineTo(x, y + sy * r)
        ..arcToPoint(
          Offset(x + sx * r, y),
          radius: const Radius.circular(r),
          clockwise: sx * sy > 0,
        )
        ..lineTo(x + sx * (r + arm), y);
      canvas.drawPath(corner, paint);
    }
  }

  @override
  bool shouldRepaint(_CornersPainter old) => old.lit != lit;
}

/// A soft cyan line of light, down the window and back.
class _SweepPainter extends CustomPainter {
  const _SweepPainter({required this.t});

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const double inset = 22;
    // Down and back up, easing at each end.
    final double phase = Curves.easeInOut.transform(
      t < 0.5 ? t * 2 : 2 - t * 2,
    );
    final double y = ui.lerpDouble(inset, size.height - inset, phase)!;

    final Rect glow = Rect.fromLTRB(inset, y - 26, size.width - inset, y);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.secondary.withValues(alpha: 0),
            AppColors.secondary.withValues(alpha: 0.18),
          ],
        ).createShader(glow),
    );
    final Rect line = Rect.fromLTRB(inset, y - 1, size.width - inset, y + 1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(line, const Radius.circular(1)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.secondary.withValues(alpha: 0),
            AppColors.secondary,
            Colors.white,
            AppColors.secondary,
            AppColors.secondary.withValues(alpha: 0),
          ],
          stops: const [0, 0.25, 0.5, 0.75, 1],
        ).createShader(line),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}

/// In the window when there is no picture: why, in a line, and what to do.
class _CameraProblem extends StatelessWidget {
  const _CameraProblem({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final bool denied =
        error.errorCode == MobileScannerErrorCode.permissionDenied;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: const Icon(
              AppIcons.cameraOff,
              size: 24,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            denied ? 'Camera access is off' : 'No camera here',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            denied
                ? 'Allow Skyward to use the camera in Settings to scan.'
                : 'Scanning needs a phone camera. Enter the code instead.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

/// What can be scanned, under the window.
class _Hint extends StatelessWidget {
  const _Hint({required this.error});

  final MobileScannerException? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          error == null ? 'Point at a QR code' : 'Or type the code in',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Booking confirmations, e-tickets and flight numbers',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }
}

// ── Controls ────────────────────────────────────────────────────────────────

class _TorchButton extends StatelessWidget {
  const _TorchButton({
    required this.state,
    required this.enabled,
    required this.onTap,
  });

  final TorchState state;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool on = state == TorchState.on;
    final bool usable = enabled && state != TorchState.unavailable;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: usable ? 1 : 0.4,
      child: GlassCircleButton(
        icon: on ? AppIcons.torchOn : AppIcons.torchOff,
        dark: true,
        semanticLabel: on ? 'Turn torch off' : 'Turn torch on',
        onTap: usable ? onTap : null,
      ),
    );
  }
}

/// A frosted pill over the camera.
class _FrostedAction extends StatelessWidget {
  const _FrostedAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.96,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(100),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sheets ──────────────────────────────────────────────────────────────────

/// The way round the camera: a booking reference or a flight number, typed.
/// Pops with the raw text once it matches one of the traveller's own bookings
/// ([match]) or a flight on the board; the scanner then opens it.
class _EnterCodeSheet extends StatefulWidget {
  const _EnterCodeSheet({required this.match});

  final FlightBooking? Function(String raw) match;

  @override
  State<_EnterCodeSheet> createState() => _EnterCodeSheetState();
}

class _EnterCodeSheetState extends State<_EnterCodeSheet> {
  final TextEditingController _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _find() {
    final String typed = _code.text.trim();
    if (typed.isEmpty) {
      setState(() => _error = 'Enter a booking reference or flight number');
      return;
    }
    // One of the traveller's own bookings, or a flight on the board.
    final bool known = widget.match(typed) != null ||
        ScanResolver.resolve(typed) is FlightMatch;
    if (known) {
      Navigator.of(context).pop(typed);
      return;
    }
    setState(
      () => _error = 'No booking or flight matches ${typed.toUpperCase()}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: 'Enter code',
      subtitle:
          'The booking reference on your confirmation, or a flight '
          'number to follow.',
      footer: PrimaryButton(label: 'Find', expand: true, onTap: _find),
      children: [
        AuthField(
          icon: AppIcons.ticket,
          hint: 'e.g. GA-7X4K2Q or GA 404',
          controller: _code,
          capitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _find(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          errorText: _error,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// What was read, in a soft box, for a code the app has no screen for.
class _ScannedValue extends StatelessWidget {
  const _ScannedValue({required this.match});

  final ScanMatch match;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(18),
        border: AppColors.innerBorder,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            match is LinkMatch ? AppIcons.link : AppIcons.scan,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              match.raw,
              maxLines: 6,
              style: const TextStyle(
                fontSize: 14,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
