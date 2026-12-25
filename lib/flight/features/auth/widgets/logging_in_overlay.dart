import 'package:material_ui/material_ui.dart';
import 'package:lottie/lottie.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/frosted_loader.dart';

/// The hold between tapping Login and the app opening: the flight loader over
/// a frosted copy of the form.
class LoggingInOverlay extends StatelessWidget {
  const LoggingInOverlay({
    super.key,
    required this.onDone,
    this.hold = const Duration(milliseconds: 2600),
  });

  /// Fired once the loader has played out.
  final VoidCallback onDone;

  final Duration hold;

  static const String asset =
      'assets/flight/images/Flight loader Lottie JSON animation.json';

  @override
  Widget build(BuildContext context) => FrostedLoader(
    asset: asset,
    title: 'Logging you in',
    subtitle: 'Getting your tickets ready',
    hold: hold,
    onDone: onDone,
    // The composition ships every one of its 25 fills as flat black, which
    // reads as unbranded on the frosted white. One wildcard repaints the lot.
    delegates: LottieDelegates(
      values: [
        ValueDelegate.color(const ['**'], value: AppColors.primary),
      ],
    ),
  );
}
