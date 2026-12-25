# Payment logos

Full-colour marks for the payment methods offered at checkout, drawn by
`PaymentLogo` (lib/core/widgets/payment_logo.dart) on its own white tile.

| File             | Mark             | Upstream file                    |
| ---------------- | ---------------- | -------------------------------- |
| `visa.svg`       | Visa             | `assets/cards/visa.svg`          |
| `mastercard.svg` | Mastercard       | `assets/cards/mastercard.svg`    |
| `amex.svg`       | American Express | `assets/cards/american-express.svg` |
| `jcb.svg`        | JCB              | `assets/cards/jcb.svg`           |
| `apple-pay.svg`  | Apple Pay        | `assets/wallets/apple-pay.svg`   |
| `google-pay.svg` | Google Pay       | `assets/wallets/google-pay.svg`  |

## Source

- Repository: https://github.com/datatrans/payment-logos
- Commit: `b4175c79813792f1e2ab16c10cfd9f15d5af0e77` (fetched 2026-10-27)
- Raw files: `https://raw.githubusercontent.com/datatrans/payment-logos/master/<upstream file>`

## License

The repository is licensed **CC BY-SA 4.0**
(https://creativecommons.org/licenses/by-sa/4.0/). Attribution: payment logos
by Datatrans AG, from github.com/datatrans/payment-logos.

The modified files here are shared under the same license. The changes:

- removed each file's white 120×80 card background, plus the black frame and
  clip group around Apple Pay, because the tile behind the logo is drawn in
  Flutter;
- cropped each `viewBox` to the mark itself, so the logo can be sized
  without guessing its padding;
- `amex.svg` is cropped to the "AM EX" letter block. Its white backing is
  trimmed to that block so no seam shows at the crop edge, and its blue is
  set to Amex's brand blue `#016FD0` (upstream `#0690FF`). The widget centres
  the block on a tile of the same blue, which is the Blue Box look.

The files use plain fills and linear gradients only, with no CSS, masks or
filters, so `flutter_svg` draws them exactly.

The marks themselves are trademarks of their owners: Visa Inc.,
Mastercard International, American Express, JCB Co., Apple Inc. and
Google LLC. They appear only to show which payment method is selected.
