import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/press_effect.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import 'data/card_rules.dart';
import 'widgets/payment_card_visual.dart';
import 'widgets/profile_kit.dart';

/// Adding a card, with the card itself building at the top of the page as it
/// is typed: the network lands after the first digit or four, the number
/// fills in over the dots, the name and the expiry drop into place.
///
/// The number is checked the way a payment terminal checks it — network,
/// length, then the Luhn digit — so a slip of one key is caught here, with a
/// reason, rather than declined by the bank later.
class AddCardScreen extends StatefulWidget {
  const AddCardScreen({super.key});

  @override
  State<AddCardScreen> createState() => _AddCardScreenState();
}

class _AddCardScreenState extends State<AddCardScreen> {
  final TextEditingController _number = TextEditingController();
  final TextEditingController _expiry = TextEditingController();
  final TextEditingController _cvv = TextEditingController();
  late final TextEditingController _holder = TextEditingController(
    text: AccountStore.instance.self.fullName,
  );

  /// The first card on file is the default whatever the switch says.
  late bool _makeDefault = AccountStore.instance.paymentMethods.isEmpty;
  bool _checked = false;

  @override
  void dispose() {
    _number.dispose();
    _expiry.dispose();
    _cvv.dispose();
    _holder.dispose();
    super.dispose();
  }

  String get _digits => CardRules.digitsOf(_number.text);
  CardBrand? get _brand => CardRules.brandOf(_digits);

  String? get _numberError =>
      _checked ? CardRules.numberError(_number.text) : null;

  String? get _expiryError =>
      _checked ? CardRules.expiryError(_expiry.text) : null;

  String? get _cvvError {
    if (!_checked) return null;
    final int need = CardRules.cvvLengthFor(_brand);
    return CardRules.digitsOf(_cvv.text).length == need
        ? null
        : '$need digits needed';
  }

  String? get _holderError => _checked && _holder.text.trim().length < 2
      ? 'Enter the name printed on the card'
      : null;

  /// Rewrites a field in place — grouped, capped — and leaves the caret at
  /// the end, where typing carries on.
  void _rewrite(TextEditingController controller, String text) {
    if (controller.text != text) {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    setState(() {});
  }

  void _onNumber(String text) {
    String digits = CardRules.digitsOf(text);
    final CardBrand? brand = CardRules.brandOf(digits);
    final int max = CardRules.lengthFor(brand);
    if (digits.length > max) digits = digits.substring(0, max);
    _rewrite(_number, CardRules.format(digits, brand));
  }

  void _onCvv(String text) {
    String digits = CardRules.digitsOf(text);
    final int max = CardRules.cvvLengthFor(_brand);
    if (digits.length > max) digits = digits.substring(0, max);
    _rewrite(_cvv, digits);
  }

  void _save() {
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);
    if (_numberError != null ||
        _expiryError != null ||
        _cvvError != null ||
        _holderError != null) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.lightImpact();

    final String digits = _digits;
    final PaymentMethod card = PaymentMethod(
      id:
          'card-${_brand!.name}-${digits.substring(digits.length - 4)}'
          '-${AccountStore.instance.paymentMethods.length}',
      brand: _brand!,
      last4: digits.substring(digits.length - 4),
      holder: _holder.text.trim(),
      expiry: _expiry.text,
    );
    AccountStore.instance.addPaymentMethod(card, makeDefault: _makeDefault);
    showProfileToast(
      context,
      '${card.label} added${_makeDefault ? ' as your default' : ''}',
      icon: AppIcons.cardDefault,
    );
    Navigator.of(context).pop();
  }

  /// The number as the preview shows it: what has been typed, then dots for
  /// what has not, grouped the way the network embosses it.
  String get _previewNumber {
    final CardBrand? brand = _brand;
    final String digits = _digits;
    final String padded = digits.padRight(CardRules.lengthFor(brand), '•');
    return CardRules.format(padded, brand);
  }

  @override
  Widget build(BuildContext context) {
    final CardBrand? brand = _brand;
    final bool first = AccountStore.instance.paymentMethods.isEmpty;

    return FeaturePage(
      title: 'Add card',
      bottomBar: FormActionBar(
        label: 'Add card',
        icon: AppIcons.lock,
        onTap: _save,
      ),
      children: [
        FadeInUp(
          child: PageGutter(
            child: PaymentCardVisual(
              brand: brand,
              number: _previewNumber,
              holder: _holder.text.trim().isEmpty
                  ? 'Your name'
                  : _holder.text.trim(),
              expiry: _expiry.text.isEmpty ? 'MM/YY' : _expiry.text,
              highlighted: true,
            ),
          ),
        ),
        const SizedBox(height: 18),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LabeledField(
                    label: 'Card number',
                    icon: AppIcons.card,
                    hint: '1234 5678 9012 3456',
                    controller: _number,
                    errorText: _numberError,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.creditCardNumber],
                    onChanged: _onNumber,
                    trailing: brand == null
                        ? null
                        : Text(
                            brand.label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.05,
                              color: AppColors.primary,
                            ),
                          ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: LabeledField(
                          label: 'Expiry',
                          icon: AppIcons.calendar,
                          hint: 'MM/YY',
                          controller: _expiry,
                          errorText: _expiryError,
                          keyboardType: TextInputType.number,
                          autofillHints: const [
                            AutofillHints.creditCardExpirationDate,
                          ],
                          onChanged: (text) =>
                              _rewrite(_expiry, CardRules.formatExpiry(text)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LabeledField(
                          label: 'Security code',
                          icon: AppIcons.lock,
                          hint: brand == CardBrand.amex ? '4 digits' : 'CVV',
                          controller: _cvv,
                          errorText: _cvvError,
                          obscure: true,
                          keyboardType: TextInputType.number,
                          autofillHints: const [
                            AutofillHints.creditCardSecurityCode,
                          ],
                          onChanged: _onCvv,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Name on card',
                    icon: AppIcons.user,
                    hint: 'As printed on the card',
                    controller: _holder,
                    errorText: _holderError,
                    capitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.creditCardName],
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: PressEffect(
              onTap: first
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      setState(() => _makeDefault = !_makeDefault);
                    },
              scale: 0.985,
              child: ProfileCard(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Make this my default',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.15,
                              color: AppColors.ink,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Offered first at checkout',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    BrandSwitch(
                      value: _makeDefault,
                      onChanged: (on) {
                        if (!first) setState(() => _makeDefault = on);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const FadeInUp(
          order: 3,
          child: PageGutter(
            child: InfoNote(
              icon: AppIcons.shield,
              text:
                  'Your card is checked with a zero-amount authorisation. '
                  'Nothing is charged until you book.',
            ),
          ),
        ),
      ],
    );
  }
}
