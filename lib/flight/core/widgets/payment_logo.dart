import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/models.dart';
import '../theme/app_colors.dart';

/// The payment marks bundled under `assets/flight/payments/`. Their source and
/// license are recorded in the folder's README.
///
/// Every file is cropped to the mark itself, so each kind also says how much
/// of the tile its mark may fill: wide wordmarks (Visa, the wallets) are
/// limited by width, compact marks (Mastercard, JCB) by height. That keeps
/// all six looking the same size when they sit in one column.
enum PaymentLogoKind {
  visa('visa', 'Visa', width: 0.68, height: 0.34),
  mastercard('mastercard', 'Mastercard', width: 0.64, height: 0.62),
  amex(
    'amex',
    'American Express',
    width: 0.6,
    height: 0.72,
    tile: Color(0xFF016FD0),
  ),
  jcb('jcb', 'JCB', width: 0.6, height: 0.64),
  applePay('apple-pay', 'Apple Pay', width: 0.7, height: 0.5),
  googlePay('google-pay', 'Google Pay', width: 0.74, height: 0.5);

  const PaymentLogoKind(
    this.file,
    this.label, {
    this.width = 1,
    this.height = 1,
    this.tile = Colors.white,
  });

  final String file;

  /// What a screen reader says for the mark.
  final String label;

  /// The most of the tile's width the mark may take, 0..1.
  final double width;

  /// The most of the tile's height the mark may take, 0..1.
  final double height;

  /// The tile behind the mark. White, except Amex, whose mark is a blue box:
  /// its tile is that blue, with the white letters centred on it.
  final Color tile;

  bool get onWhite => tile == Colors.white;

  String get asset => 'assets/flight/payments/$file.svg';

  static PaymentLogoKind forBrand(CardBrand brand) => switch (brand) {
    CardBrand.visa => visa,
    CardBrand.mastercard => mastercard,
    CardBrand.amex => amex,
    CardBrand.jcb => jcb,
  };
}

/// A payment method's real logo on a small white tile with a hairline, the
/// way Apple Wallet and card checkouts show them. The tile has a card's
/// proportions (3:2) at whatever [height] it is given.
class PaymentLogo extends StatelessWidget {
  const PaymentLogo(this.kind, {super.key, this.height = 30});

  /// A saved card's network.
  PaymentLogo.card(CardBrand brand, {Key? key, double height = 30})
    : this(PaymentLogoKind.forBrand(brand), key: key, height: height);

  final PaymentLogoKind kind;
  final double height;

  static const double aspectRatio = 1.5;

  /// Decodes every logo ahead of time, so a sheet that lists them opens with
  /// them already drawn rather than popping in a frame later.
  static void precache() {
    for (final PaymentLogoKind kind in PaymentLogoKind.values) {
      // Loading through the loader files the bytes in flutter_svg's cache
      // under the same key SvgPicture.asset looks them up by.
      SvgAssetLoader(kind.asset).loadBytes(null).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final double width = height * aspectRatio;
    final BorderRadius radius = BorderRadius.circular(height * 0.2);

    return Semantics(
      label: kind.label,
      image: true,
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: kind.tile,
          borderRadius: radius,
          // A coloured tile is its own edge; white needs the hairline.
          border: kind.onWhite
              ? Border.all(color: AppColors.lineOnCanvas)
              : null,
        ),
        child: SvgPicture.asset(
          kind.asset,
          width: width * kind.width,
          height: height * kind.height,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
