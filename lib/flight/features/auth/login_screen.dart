import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/plane_mark.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/primary_button.dart';
import '../root/root_scaffold.dart';
import 'create_account_screen.dart';
import 'widgets/auth_field.dart';
import 'widgets/logging_in_overlay.dart';
import 'widgets/social_button.dart';

/// Sign-in screen the splash hands over to.
///
/// The artwork is pinned to the top edge and the form rides over it on a
/// white sheet with a curved top, so opening the keyboard scrolls the sheet
/// up across the illustration instead of squashing it.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  bool _obscure = true;
  bool _remember = true;

  /// Set once Login is tapped. The overlay owns the wait from here and calls
  /// back when it is done, so the screen has nothing left to time.
  bool _signingIn = false;

  /// How far the sheet rides up over the artwork.
  static const double _overlap = 34;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _signIn() {
    if (_signingIn) return;
    FocusScope.of(context).unfocus();
    setState(() => _signingIn = true);
  }

  /// Up from the sheet rather than in from the side: sign-up is the same
  /// front door opened wider, so it arrives the way the sheet itself did.
  void _createAccount() {
    if (_signingIn) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, _, _) => const CreateAccountScreen(),
        transitionsBuilder: (_, animation, _, child) {
          final Animation<double> eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.14),
                end: Offset.zero,
              ).animate(eased),
              child: child,
            ),
          );
        },
      ),
    );
  }

  void _enterApp() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 460),
        pageBuilder: (_, _, _) => const RootScaffold(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Measured off the screen, not the viewport, so the artwork keeps its
    // height when the keyboard shrinks the layout.
    final double screenHeight = MediaQuery.sizeOf(context).height;
    // 0.36 keeps the illustration generous while leaving the whole sheet —
    // the sign-up link at the foot of it included — above the fold on a
    // standard phone. Past that the one link out of this screen is the one
    // thing on it you have to go looking for.
    final double artHeight = screenHeight * 0.36;
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: artHeight,
              child: const _Artwork(),
            ),
            SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                children: [
                  SizedBox(height: artHeight - _overlap),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: screenHeight - artHeight + _overlap,
                    ),
                    child: _FormSheet(
                      email: _email,
                      password: _password,
                      obscure: _obscure,
                      remember: _remember,
                      bottomInset: bottomInset,
                      onToggleObscure: () =>
                          setState(() => _obscure = !_obscure),
                      onToggleRemember: () =>
                          setState(() => _remember = !_remember),
                      onSignIn: _signIn,
                      onCreateAccount: _createAccount,
                    ),
                  ),
                ],
              ),
            ),
            // Last in the stack so the blur has the whole screen to work on.
            if (_signingIn)
              Positioned.fill(child: LoggingInOverlay(onDone: _enterApp)),
          ],
        ),
      ),
    );
  }
}

/// The header illustration, cropped to fill the band above the sheet, with the
/// scene brought to life on arrival.
///
/// Two things move. The picture itself pushes out of a slight zoom and settles
/// — the traveller drifts down into place rather than snapping there — and a
/// plane crosses the sky above her, drawing the same dashed trail the splash
/// orbit uses, so the two screens read as one idea.
///
/// It plays once. Motion behind a form the user is typing into is a
/// distraction, and a hero that never comes to rest fights the fields for
/// attention, so the scene lands and then holds still.
class _Artwork extends StatefulWidget {
  const _Artwork();

  /// Long enough for the plane to cross unhurried; the picture has settled
  /// well before it lands.
  static const Duration duration = Duration(milliseconds: 2800);

  @override
  State<_Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<_Artwork>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _Artwork.duration,
  )..forward();

  /// The picture's own settle — done in the first stretch, leaving the rest of
  /// the run to the plane.
  late final Animation<double> _settle = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.55, curve: Curves.easeOutCubic),
  );

  /// How far the plane is along its route.
  ///
  /// Sine rather than cubic easing: a cubic spends so long at walking pace
  /// either side that the plane is still off the left edge a second in. This
  /// gets it into frame early and keeps it moving like something flying.
  late final Animation<double> _flight = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.08, 0.96, curve: Curves.easeInOutSine),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _settle,
            child: Image.asset(
              'assets/flight/images/login.jpeg',
              fit: BoxFit.cover,
              alignment: Alignment.center,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: AppColors.primarySoft),
            ),
            builder: (context, child) {
              final double t = _settle.value;
              return Opacity(
                // Fully opaque by the time the settle is a third done, so the
                // motion is what you notice, not the fade.
                opacity: (t * 3).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1.13 - 0.13 * t,
                  child: Transform.translate(
                    offset: Offset(8 * (1 - t), -12 * (1 - t)),
                    child: child,
                  ),
                ),
              );
            },
          ),
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _flight,
              builder: (context, _) => CustomPaint(
                painter: FlightPathPainter(progress: _flight.value),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A plane crossing the illustration's sky, trailing a dashed route behind it.
///
/// The trail is a fixed-length tail cut out of the route with [ui.PathMetric],
/// so it follows the plane rather than growing from the edge of the frame, and
/// [PlaneMark]'s outline is rotated onto the tangent at its own position — the
/// same trick the splash orbit plays.
class FlightPathPainter extends CustomPainter {
  const FlightPathPainter({required this.progress});

  /// Position along the route, 0 to 1.
  final double progress;

  /// Fraction of the route the tail covers.
  static const double _tail = 0.34;

  static const double _dash = 5;
  static const double _gap = 5;

  /// The route, in the band's own coordinates.
  ///
  /// It enters and leaves off-frame so the plane is never seen to appear or
  /// stop, and crosses the strip of open sky between the clouds on the left
  /// and the top of the bus sign on the right — the only line across the
  /// picture that does not cut through the scene.
  static Path routeFor(Size size) => Path()
    ..moveTo(-0.08 * size.width, 0.34 * size.height)
    ..quadraticBezierTo(
      0.44 * size.width,
      0.10 * size.height,
      1.12 * size.width,
      0.19 * size.height,
    );

  /// Overall opacity at [progress] — in quickly, out over the last stretch so
  /// nothing blinks off at the frame edge.
  static double fadeAt(double progress) => math.min(
    (progress / 0.08).clamp(0.0, 1.0),
    ((1 - progress) / 0.14).clamp(0.0, 1.0),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final double fade = fadeAt(progress);
    if (fade <= 0 || size.isEmpty) return;

    final ui.PathMetric route = routeFor(size).computeMetrics().first;
    final double head = route.length * progress;
    final double from = math.max(0, head - route.length * _tail);

    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    for (double d = from; d < head; d += _dash + _gap) {
      // Dashes thin out towards the tail, so the trail dissolves behind the
      // plane instead of ending on a hard edge.
      final double along = head - from <= 0 ? 1 : (d - from) / (head - from);
      stroke.color = AppColors.primary.withValues(alpha: 0.34 * along * fade);
      canvas.drawPath(route.extractPath(d, math.min(d + _dash, head)), stroke);
    }

    final ui.Tangent? tangent = route.getTangentForOffset(head);
    if (tangent == null) return;

    final double span = size.shortestSide * 0.042;
    canvas.save();
    canvas.translate(tangent.position.dx, tangent.position.dy);
    canvas.rotate(math.atan2(tangent.vector.dy, tangent.vector.dx));
    canvas.drawPath(
      PlaneMark.pathFor(span),
      Paint()..color = AppColors.primary.withValues(alpha: fade),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FlightPathPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _FormSheet extends StatelessWidget {
  const _FormSheet({
    required this.email,
    required this.password,
    required this.obscure,
    required this.remember,
    required this.bottomInset,
    required this.onToggleObscure,
    required this.onToggleRemember,
    required this.onSignIn,
    required this.onCreateAccount,
  });

  final TextEditingController email;
  final TextEditingController password;
  final bool obscure;
  final bool remember;
  final double bottomInset;
  final VoidCallback onToggleObscure;
  final VoidCallback onToggleRemember;
  final VoidCallback onSignIn;
  final VoidCallback onCreateAccount;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, 16 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Block(order: 1, child: _Grabber()),
          const SizedBox(height: 20),
          const _Title(order: 2),
          const SizedBox(height: 22),
          _Block(
            order: 4,
            child: AuthField(
              icon: AppIcons.mail,
              hint: 'Enter your email',
              controller: email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
            ),
          ),
          const SizedBox(height: 13),
          _Block(
            order: 5,
            child: AuthField(
              icon: AppIcons.lock,
              hint: 'Enter your password',
              controller: password,
              obscure: obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSignIn(),
              trailing: GestureDetector(
                onTap: onToggleObscure,
                behavior: HitTestBehavior.opaque,
                child: Icon(
                  obscure ? AppIcons.eyeOff : AppIcons.eye,
                  size: 18,
                  color: AppColors.inkFaint,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _Block(
            order: 6,
            child: Row(
              children: [
                Flexible(
                  child: _RememberMe(
                    checked: remember,
                    onTap: onToggleRemember,
                  ),
                ),
                const SizedBox(width: 12),
                _TextLink(label: 'Forgot password?', onTap: () {}),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _Block(
            order: 7,
            child: PrimaryButton(label: 'Login', expand: true, onTap: onSignIn),
          ),
          const SizedBox(height: 14),
          const _Block(order: 8, child: _OrDivider()),
          const SizedBox(height: 12),
          _Block(
            order: 9,
            child: Row(
              children: [
                Expanded(
                  child: SocialButton(
                    asset: BrandMark.google,
                    label: 'Google',
                    onTap: () {},
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: SocialButton(
                    asset: BrandMark.apple,
                    label: 'Apple',
                    tint: AppColors.ink,
                    iconSize: 20,
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _Block(order: 10, child: _CreateAccount(onTap: onCreateAccount)),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// One block of the sheet arriving.
///
/// Every block shares the same entrance and differs only by [order], so the
/// sheet deals itself out top to bottom as one gesture. Slower and further
/// than the app-wide default, with a touch of scale — this is the first screen
/// with a form on it, and the extra weight is what makes it read as an
/// entrance rather than a repaint.
class _Block extends StatelessWidget {
  const _Block({required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeInUp(
      order: order,
      offset: 22,
      scale: 0.97,
      duration: const Duration(milliseconds: 520),
      stagger: const Duration(milliseconds: 78),
      child: child,
    );
  }
}

/// Hairline pill at the top of the sheet — reads as a handle and separates the
/// white card from the artwork behind it.
class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.line,
          borderRadius: BorderRadius.circular(100),
        ),
      ),
    );
  }
}

/// A greeting rather than an instruction, on one line, with a quiet line
/// under it saying what signing in gets you — the same headline-and-caption
/// pair the sign-up page opens with.
///
/// Together they take less height than the two-line title they replaced: the
/// sheet is measured to fit above the fold with the sign-up link at its foot.
class _Title extends StatelessWidget {
  const _Title({required this.order});

  /// The headline's; the caption follows a beat behind.
  final int order;

  static const String headline = 'Welcome back';
  static const String caption = 'Your trips and boarding passes are waiting';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Block(
          order: order,
          child: const Text(
            headline,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 25,
              height: 1.25,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 6),
        _Block(
          order: order + 1,
          child: const Text(
            caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.05,
              color: AppColors.inkMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _RememberMe extends StatelessWidget {
  const _RememberMe({required this.checked, required this.onTap});

  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: checked ? AppColors.primary : AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: checked ? AppColors.primary : AppColors.lineOnCanvas,
                width: 1.4,
              ),
            ),
            child: checked
                ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 9),
          const Flexible(
            child: Text(
              'Remember me',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.05,
                color: AppColors.inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.94,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.05,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    const hairline = Expanded(child: Divider(height: 1, color: AppColors.line));

    return const Row(
      children: [
        hairline,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'Or continue with',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.05,
              color: AppColors.inkFaint,
            ),
          ),
        ),
        hairline,
      ],
    );
  }
}

class _CreateAccount extends StatelessWidget {
  const _CreateAccount({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Wrap, not Row: at the largest supported text scale the sentence and the
    // link no longer share a line on a narrow phone.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          "Don't have an account? ",
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.05,
            color: AppColors.inkMuted,
          ),
        ),
        _TextLink(label: 'Create an account', onTap: onTap),
      ],
    );
  }
}
