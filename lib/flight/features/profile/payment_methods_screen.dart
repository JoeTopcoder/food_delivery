import 'package:material_ui/material_ui.dart';

import 'package:food_driver/screens/customer/wallet_payments/add_card_screen.dart'
    as app_cards;

import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import 'widgets/payment_card_visual.dart';
import 'widgets/profile_kit.dart';

/// The cards on file, drawn as cards, the default one in brand blue.
///
/// Tapping a card is how it is managed — made the default or removed — so
/// the page itself stays a calm stack of cards rather than a column of
/// buttons.
class PaymentMethodsScreen extends StatelessWidget {
  const PaymentMethodsScreen({super.key});

  /// Adds a card with the app's own Stripe add-card flow — the same screen,
  /// verification and `saved_cards` store the rest of the app uses — then
  /// reloads the list so the new card shows here too. Opened on the root
  /// navigator so it appears as a full app screen.
  static Future<void> _add(BuildContext context) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const app_cards.AddCardScreen(),
      ),
    );
    await AccountStore.instance.refreshCards();
  }

  static void _manage(BuildContext context, PaymentMethod card) {
    final AccountStore account = AccountStore.instance;
    final bool isDefault = account.defaultPaymentMethod?.id == card.id;

    showAppSheet<void>(
      context,
      title: card.label,
      subtitle: 'Expires ${card.expiry} · ${card.holder}',
      children: [
        Builder(
          builder: (sheet) => Column(
            children: [
              if (!isDefault)
                SheetAction(
                  icon: AppIcons.cardDefault,
                  label: 'Set as default',
                  subtitle: 'Offered first at every checkout',
                  onTap: () {
                    Navigator.of(sheet).pop();
                    account.setDefaultPaymentMethod(card.id);
                    showProfileToast(
                      context,
                      '${card.label} is now your default',
                      icon: AppIcons.cardDefault,
                    );
                  },
                ),
              SheetAction(
                icon: AppIcons.trashBin,
                label: 'Remove card',
                subtitle: isDefault && account.paymentMethods.length > 1
                    ? 'Your next card becomes the default'
                    : null,
                danger: true,
                onTap: () {
                  Navigator.of(sheet).pop();
                  _remove(context, card);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Future<void> _remove(BuildContext context, PaymentMethod card) async {
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Remove ${card.label}?',
      message:
          'It won’t be offered at checkout any more. Bookings already paid '
          'with it aren’t affected.',
      confirmLabel: 'Remove',
      icon: AppIcons.trashBin,
    );
    if (!confirmed || !context.mounted) return;
    AccountStore.instance.removePaymentMethod(card.id);
    showProfileToast(context, '${card.label} removed', icon: AppIcons.trashBin);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AccountStore.instance,
      builder: (context, _) {
        final AccountStore account = AccountStore.instance;
        final List<PaymentMethod> cards = account.paymentMethods;
        final String? defaultId = account.defaultPaymentMethod?.id;

        return FeaturePage(
          title: 'Payment methods',
          trailing: CircleIconButton(
            icon: AppIcons.cardAdd,
            size: 44,
            iconSize: 19,
            onTap: () => _add(context),
          ),
          children: [
            FadeInUp(
              child: PageGutter(
                child: PageIntro(
                  title: 'Your cards',
                  subtitle: cards.isEmpty
                      ? 'Add a card and checkout is a single tap.'
                      : 'Your default card is offered first at checkout. '
                            'Tap a card to manage it.',
                ),
              ),
            ),
            const SizedBox(height: 20),
            for (final (int i, PaymentMethod card) in cards.indexed) ...[
              FadeInUp(
                order: i + 1,
                child: PageGutter(
                  child: PaymentCardVisual(
                    key: ValueKey(card.id),
                    brand: card.brand,
                    number: PaymentCardVisual.maskedNumber(card),
                    holder: card.holder,
                    expiry: card.expiry,
                    highlighted: card.id == defaultId,
                    badge: card.id == defaultId ? 'Default' : null,
                    onTap: () => _manage(context, card),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            FadeInUp(
              order: cards.length + 1,
              child: PageGutter(
                child: AddSlot(
                  icon: AppIcons.cardAdd,
                  label: 'Add a card',
                  caption: 'Visa, Mastercard, Amex or JCB',
                  onTap: () => _add(context),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FadeInUp(
              order: cards.length + 2,
              child: const PageGutter(
                child: InfoNote(
                  icon: AppIcons.lock,
                  text:
                      'Card numbers are encrypted and held by our payment '
                      'partner. Skyward only ever sees the last four digits.',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
