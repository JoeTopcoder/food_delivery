import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/app_brand.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/plane_mark.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/primary_button.dart';
import '../root/root_scaffold.dart';
import 'widgets/auth_field.dart';
import 'widgets/creating_account_overlay.dart';

/// Sign-up, reached from the link at the foot of the login sheet.
///
/// Built on the same bones as login — artwork pinned to the top edge, a white
/// sheet riding up over it — so the two screens read as one door with two
/// handles. The sky it uses is the app's own cloud plate rather than a
/// photograph, which is what lets the header carry the title in ink instead of
/// needing a scrim to hold white text off a busy picture.
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  bool _obscure = true;
  bool _obscureConfirm = true;
  bool _agreed = false;

  /// Set the first time Create Account is tapped.
  ///
  /// Nothing is marked wrong before then — a form that turns red while it is
  /// still being filled in is telling the user off for not having finished
  /// yet. After the first attempt the checks run on every keystroke, so a
  /// field clears the moment it is fixed.
  bool _checked = false;

  /// Set once the form passes. The overlay owns the wait from here and calls
  /// back when it is done, so the screen has nothing left to time.
  bool _creating = false;

  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  /// How far the sheet rides up over the artwork.
  static const double _overlap = 34;

  /// Both title lines and the gap between them, at text scale 1.
  static const double _titleBlock = 62;

  static final RegExp _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  @override
  void dispose() {
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _shake.dispose();
    super.dispose();
  }

  String? get _usernameError {
    if (!_checked) return null;
    final String value = _username.text.trim();
    if (value.isEmpty) return 'Pick a username';
    if (value.length < 3) return 'At least 3 characters';
    return null;
  }

  String? get _emailError {
    if (!_checked) return null;
    final String value = _email.text.trim();
    if (value.isEmpty) return 'Enter your email';
    if (!_emailShape.hasMatch(value)) return "That doesn't look like an email";
    return null;
  }

  String? get _passwordError {
    if (!_checked) return null;
    if (_password.text.isEmpty) return 'Choose a password';
    if (_password.text.length < 8) return 'Use at least 8 characters';
    return null;
  }

  String? get _confirmError {
    if (!_checked) return null;
    if (_confirm.text.isEmpty) return 'Repeat your password';
    if (_confirm.text != _password.text) return "Passwords don't match";
    return null;
  }

  bool get _valid =>
      _agreed &&
      _usernameError == null &&
      _emailError == null &&
      _passwordError == null &&
      _confirmError == null;

  /// Re-run the checks, but only once the user has asked for them.
  void _recheck() {
    if (_checked) setState(() {});
  }

  void _submit() {
    if (_creating) return;
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);

    if (!_valid) {
      HapticFeedback.mediumImpact();
      _shake.forward(from: 0);
      return;
    }

    HapticFeedback.lightImpact();
    setState(() => _creating = true);
  }

  void _enterApp() {
    if (!mounted) return;
    // The whole front door goes with it: there is no back from the app into a
    // sign-up form for an account that now exists.
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 560),
        pageBuilder: (_, _, _) => const RootScaffold(),
        // Eased at both ends: the hold behind it is holding still by now, so
        // a linear fade would be seen to start and seen to stop.
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
          child: child,
        ),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Measured off the screen, not the viewport, so the artwork keeps its
    // height when the keyboard shrinks the layout.
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    // The plate has to hold, top to bottom: the status bar, the back button,
    // a gap, the two title lines, and the strip the sheet covers. A share of
    // the screen alone would run the title up under the back button on a
    // short one, so the share is the preference and this is the rule.
    final double artFloor =
        MediaQuery.paddingOf(context).top +
        CircleIconButton.defaultSize +
        18 +
        MediaQuery.textScalerOf(context).scale(_titleBlock) +
        _overlap +
        20;
    final double artHeight = math.max(screenHeight * 0.34, artFloor);

    return PopScope(
      // Mid-flight there is nothing to go back to: the account is already
      // being made, and leaving now would strand it half-created.
      canPop: !_creating,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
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
                child: _SkyHeader(bottomPadding: _overlap),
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
                      child: AnimatedBuilder(
                        animation: _shake,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(_shakeAt(_shake.value), 0),
                          child: child,
                        ),
                        child: _FormSheet(
                          username: _username,
                          email: _email,
                          password: _password,
                          confirm: _confirm,
                          usernameError: _usernameError,
                          emailError: _emailError,
                          passwordError: _passwordError,
                          confirmError: _confirmError,
                          termsError: _checked && !_agreed
                              ? 'Please accept the terms to continue'
                              : null,
                          obscure: _obscure,
                          obscureConfirm: _obscureConfirm,
                          agreed: _agreed,
                          bottomInset: bottomInset,
                          onChanged: _recheck,
                          onToggleObscure: () =>
                              setState(() => _obscure = !_obscure),
                          onToggleObscureConfirm: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                          onToggleAgreed: () {
                            setState(() => _agreed = !_agreed);
                            HapticFeedback.selectionClick();
                          },
                          onSubmit: _submit,
                          onLogin: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Above the scroll view, which would otherwise swallow the tap:
              // a [Scrollable] hit-tests its whole box so it can be dragged from
              // anywhere inside it.
              Positioned(
                left: 16,
                top: MediaQuery.paddingOf(context).top + 6,
                // Frosted glass over the photo.
                child: CircleIconButton(
                  icon: AppIcons.back,
                  dark: false,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
              // Last in the stack so the blur has the whole screen to work on.
              if (_creating)
                Positioned.fill(
                  child: CreatingAccountOverlay(
                    name: _username.text.trim(),
                    onDone: _enterApp,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// A damped wobble: five swings, each smaller than the last.
  ///
  /// Used in place of a banner when the form is refused. The reasons are
  /// already written under the fields that earned them — the shake is only
  /// there to say that the tap was heard and the page did not simply ignore it.
  static double _shakeAt(double t) =>
      t == 0 || t == 1 ? 0 : math.sin(t * math.pi * 5) * 9 * (1 - t);
}

/// The cloud plate at the top of the screen, with the page title set into it.
///
/// Two things move, once, on arrival: the sky pushes out of a slight zoom and
/// settles, and a plane crosses it above the cloud drawing the same dashed
/// trail the login header and the splash orbit use. It plays once and stops —
/// motion behind a form the user is typing into is a distraction.
class _SkyHeader extends StatefulWidget {
  const _SkyHeader({required this.bottomPadding});

  /// How much of the band the sheet covers, kept clear of the title.
  final double bottomPadding;

  static const Duration duration = Duration(milliseconds: 2600);

  @override
  State<_SkyHeader> createState() => _SkyHeaderState();
}

class _SkyHeaderState extends State<_SkyHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _SkyHeader.duration,
  )..forward();

  late final Animation<double> _settle = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.5, curve: Curves.easeOutCubic),
  );

  /// Sine rather than cubic easing: a cubic spends so long at walking pace
  /// either side that the plane is still off the left edge a second in.
  late final Animation<double> _flight = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.06, 0.94, curve: Curves.easeInOutSine),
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
              'assets/flight/images/bg.jpeg',
              fit: BoxFit.cover,
              alignment: Alignment.center,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: AppColors.primarySoft),
            ),
            builder: (context, child) {
              final double t = _settle.value;
              return Opacity(
                opacity: (t * 3).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1.1 - 0.1 * t,
                  child: Transform.translate(
                    offset: Offset(-6 * (1 - t), -10 * (1 - t)),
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
                painter: SkyFlightPainter(progress: _flight.value),
              ),
            ),
          ),
          // The plate fades into the sheet it meets rather than butting up
          // against it, so the curved white top reads as cloud rather than as
          // a card edge laid over the sky.
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 96,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00FFFFFF), Color(0x66FFFFFF)],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              MediaQuery.paddingOf(context).top + 8,
              24,
              widget.bottomPadding + 20,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                FadeInUp(
                  order: 1,
                  offset: 18,
                  duration: Duration(milliseconds: 520),
                  child: Text(
                    'Create Account',
                    style: TextStyle(
                      fontSize: 27,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                SizedBox(height: 7),
                FadeInUp(
                  order: 2,
                  offset: 18,
                  duration: Duration(milliseconds: 520),
                  child: Text(
                    'Join ${AppBrand.name} and take the window seat',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.05,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A plane crossing the cloud plate, trailing a dashed route behind it.
///
/// The trail is a fixed-length tail cut out of the route with [ui.PathMetric],
/// so it follows the plane rather than growing from the edge of the frame, and
/// [PlaneMark]'s outline is rotated onto the tangent at its own position.
class SkyFlightPainter extends CustomPainter {
  const SkyFlightPainter({required this.progress});

  /// Position along the route, 0 to 1.
  final double progress;

  /// Fraction of the route the tail covers.
  static const double _tail = 0.32;

  static const double _dash = 5;
  static const double _gap = 5;

  /// The route, in the band's own coordinates.
  ///
  /// It enters and leaves off-frame so the plane is never seen to appear or
  /// stop, and climbs over the top of the cloud — the only line across the
  /// plate that keeps clear of both the title and the artwork.
  static Path routeFor(Size size) => Path()
    ..moveTo(-0.08 * size.width, 0.46 * size.height)
    ..quadraticBezierTo(
      0.40 * size.width,
      0.06 * size.height,
      1.12 * size.width,
      0.16 * size.height,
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
      stroke.color = AppColors.primary.withValues(alpha: 0.32 * along * fade);
      canvas.drawPath(route.extractPath(d, math.min(d + _dash, head)), stroke);
    }

    final ui.Tangent? tangent = route.getTangentForOffset(head);
    if (tangent == null) return;

    final double span = size.shortestSide * 0.05;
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
  bool shouldRepaint(SkyFlightPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _FormSheet extends StatelessWidget {
  const _FormSheet({
    required this.username,
    required this.email,
    required this.password,
    required this.confirm,
    required this.usernameError,
    required this.emailError,
    required this.passwordError,
    required this.confirmError,
    required this.termsError,
    required this.obscure,
    required this.obscureConfirm,
    required this.agreed,
    required this.bottomInset,
    required this.onChanged,
    required this.onToggleObscure,
    required this.onToggleObscureConfirm,
    required this.onToggleAgreed,
    required this.onSubmit,
    required this.onLogin,
  });

  final TextEditingController username;
  final TextEditingController email;
  final TextEditingController password;
  final TextEditingController confirm;
  final String? usernameError;
  final String? emailError;
  final String? passwordError;
  final String? confirmError;
  final String? termsError;
  final bool obscure;
  final bool obscureConfirm;
  final bool agreed;
  final double bottomInset;
  final VoidCallback onChanged;
  final VoidCallback onToggleObscure;
  final VoidCallback onToggleObscureConfirm;
  final VoidCallback onToggleAgreed;
  final VoidCallback onSubmit;
  final VoidCallback onLogin;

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
          const SizedBox(height: 22),
          _Block(
            order: 2,
            child: AuthField(
              icon: AppIcons.user,
              hint: 'Username',
              controller: username,
              errorText: usernameError,
              onChanged: (_) => onChanged(),
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newUsername],
            ),
          ),
          const SizedBox(height: 13),
          _Block(
            order: 3,
            child: AuthField(
              icon: AppIcons.mail,
              hint: 'Email address',
              controller: email,
              errorText: emailError,
              onChanged: (_) => onChanged(),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
            ),
          ),
          const SizedBox(height: 13),
          _Block(
            order: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthField(
                  icon: AppIcons.lock,
                  hint: 'Password',
                  controller: password,
                  obscure: obscure,
                  errorText: passwordError,
                  onChanged: (_) => onChanged(),
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  trailing: _ObscureToggle(
                    obscured: obscure,
                    onTap: onToggleObscure,
                  ),
                ),
                // Rebuilt off the field itself rather than off the screen, so
                // the meter keeps up with typing without the whole form
                // setting state on every keystroke.
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: password,
                  builder: (context, value, _) =>
                      _StrengthMeter(password: value.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          _Block(
            order: 5,
            child: AuthField(
              icon: AppIcons.lock,
              hint: 'Confirm password',
              controller: confirm,
              obscure: obscureConfirm,
              errorText: confirmError,
              onChanged: (_) => onChanged(),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit(),
              autofillHints: const [AutofillHints.newPassword],
              trailing: _ObscureToggle(
                obscured: obscureConfirm,
                onTap: onToggleObscureConfirm,
              ),
            ),
          ),
          const SizedBox(height: 18),
          _Block(
            order: 6,
            child: _TermsRow(
              agreed: agreed,
              errorText: termsError,
              onTap: onToggleAgreed,
            ),
          ),
          const SizedBox(height: 20),
          _Block(
            order: 7,
            child: PrimaryButton(
              label: 'Create Account',
              expand: true,
              onTap: onSubmit,
            ),
          ),
          const SizedBox(height: 18),
          _Block(order: 8, child: _HaveAccount(onTap: onLogin)),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// One block of the sheet arriving. Same entrance as the login sheet, so the
/// two screens deal themselves out identically.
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
      stagger: const Duration(milliseconds: 72),
      child: child,
    );
  }
}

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

class _ObscureToggle extends StatelessWidget {
  const _ObscureToggle({required this.obscured, required this.onTap});

  final bool obscured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Icon(
        obscured ? AppIcons.eyeOff : AppIcons.eye,
        size: 18,
        color: AppColors.inkFaint,
      ),
    );
  }
}

/// Four segments under the password field, filling as it gets harder to guess.
///
/// Rules of thumb, not a policy: the field itself only insists on eight
/// characters. The meter is there to make the difference between clearing the
/// bar and actually being safe visible while there is still time to act on it,
/// which is why it names the score as well as drawing it.
class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.password});

  final String password;

  static const int segments = 4;

  static const List<String> labels = <String>[
    'Too short',
    'Weak',
    'Fair',
    'Good',
    'Strong',
  ];

  static const List<Color> tints = <Color>[
    AppColors.danger,
    AppColors.danger,
    AppColors.gold,
    AppColors.primaryLift,
    AppColors.success,
  ];

  /// 0 (unusable) to 4 (strong): one point for length, and one each for
  /// mixing case, adding a digit and adding anything else.
  static int scoreFor(String password) {
    if (password.length < 8) return 0;
    int score = 1;
    if (RegExp('[a-z]').hasMatch(password) &&
        RegExp('[A-Z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
    return score;
  }

  @override
  Widget build(BuildContext context) {
    final int score = scoreFor(password);
    final Color tint = tints[score];

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: password.isEmpty
          ? const SizedBox(width: double.infinity, height: 0)
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 11, 20, 1),
              child: Row(
                children: [
                  for (int i = 0; i < segments; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        height: 4,
                        decoration: BoxDecoration(
                          color: i < score ? tint : AppColors.line,
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 58,
                    child: Text(
                      labels[score],
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.05,
                        color: tint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// The consent line. The whole row is the target, not just the box — a 20pt
/// checkbox is a small thing to ask someone to hit.
class _TermsRow extends StatelessWidget {
  const _TermsRow({
    required this.agreed,
    required this.errorText,
    required this.onTap,
  });

  final bool agreed;
  final String? errorText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const TextStyle body = TextStyle(
      fontSize: 13,
      height: 1.45,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.05,
      color: AppColors.inkMuted,
    );
    final TextStyle link = body.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.primary,
    );
    final bool failed = errorText != null;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: agreed ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: agreed
                          ? AppColors.primary
                          : (failed
                                ? AppColors.danger
                                : AppColors.lineOnCanvas),
                      width: 1.4,
                    ),
                  ),
                  child: agreed
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Colors.white,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'I agree to the '),
                      TextSpan(text: 'Terms of Service', style: link),
                      const TextSpan(text: ' and '),
                      TextSpan(text: 'Privacy Policy', style: link),
                    ],
                  ),
                  style: body,
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: failed
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(31, 7, 0, 0),
                    child: Text(
                      errorText!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.05,
                        color: AppColors.danger,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}

class _HaveAccount extends StatelessWidget {
  const _HaveAccount({required this.onTap});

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
          'Already have an account? ',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.05,
            color: AppColors.inkMuted,
          ),
        ),
        PressEffect(
          onTap: onTap,
          scale: 0.94,
          child: const Text(
            'Login',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.05,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }
}
