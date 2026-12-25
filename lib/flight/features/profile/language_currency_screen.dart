import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import 'data/profile_content.dart';
import 'widgets/profile_kit.dart';

/// The language the app reads in and the currency prices are shown in —
/// each a row that opens a sheet, and under them a fare from the schedule
/// priced the new way, so the choice is seen rather than imagined.
class LanguageCurrencyScreen extends StatelessWidget {
  const LanguageCurrencyScreen({super.key});

  static Future<void> _pickLanguage(BuildContext context) async {
    final TravelPreferences prefs = AccountStore.instance.preferences;
    final String? picked = await showAppSheet<String>(
      context,
      title: 'Language',
      subtitle: 'Menus, messages and emails',
      children: [
        Builder(
          builder: (sheet) => Column(
            children: [
              for (final AppLanguage l in ProfileContent.languages)
                SheetOption(
                  label: l.name,
                  subtitle: l.name == l.english ? null : l.english,
                  selected: l.name == prefs.language,
                  onTap: () => Navigator.of(sheet).pop(l.name),
                ),
            ],
          ),
        ),
      ],
    );
    if (picked == null || picked == prefs.language) return;
    HapticFeedback.selectionClick();
    AccountStore.instance.updatePreferences(prefs.copyWith(language: picked));
  }

  static Future<void> _pickCurrency(BuildContext context) async {
    final TravelPreferences prefs = AccountStore.instance.preferences;
    final String? picked = await showAppSheet<String>(
      context,
      title: 'Currency',
      subtitle: 'For showing prices — you’re always charged in US dollars',
      children: [
        Builder(
          builder: (sheet) => Column(
            children: [
              for (final AppCurrency c in ProfileContent.currencies)
                SheetOption(
                  label: c.name,
                  trailing: c.code,
                  selected: c.code == prefs.currency,
                  onTap: () => Navigator.of(sheet).pop(c.code),
                ),
            ],
          ),
        ),
      ],
    );
    if (picked == null || picked == prefs.currency) return;
    HapticFeedback.selectionClick();
    AccountStore.instance.updatePreferences(prefs.copyWith(currency: picked));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AccountStore.instance,
      builder: (context, _) {
        final TravelPreferences prefs = AccountStore.instance.preferences;
        final AppCurrency currency = ProfileContent.currency(prefs.currency);
        final AppLanguage language = ProfileContent.languages.firstWhere(
          (l) => l.name == prefs.language,
          orElse: () => ProfileContent.languages.first,
        );

        return FeaturePage(
          title: 'Language & currency',
          children: [
            const FadeInUp(
              child: PageGutter(
                child: PageIntro(
                  title: 'Read and pay your way',
                  subtitle:
                      'Change either at any time — nothing you’ve '
                      'booked is affected.',
                ),
              ),
            ),
            const SizedBox(height: 22),
            FadeInUp(
              order: 1,
              child: PageGutter(
                child: MenuGroup(
                  children: [
                    MenuRow(
                      icon: AppIcons.translate,
                      label: 'Language',
                      subtitle: language.name,
                      value: 'Change',
                      onTap: () => _pickLanguage(context),
                    ),
                    MenuRow(
                      icon: AppIcons.currencyCircle,
                      label: 'Currency',
                      subtitle: '${currency.name} · ${currency.code}',
                      value: 'Change',
                      onTap: () => _pickCurrency(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 2,
              child: PageGutter(
                child: BlockHeading(
                  title: 'Preview',
                  caption: 'Popular fares, priced your way',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              order: 3,
              child: PageGutter(child: _FarePreview(currency: currency)),
            ),
          ],
        );
      },
    );
  }
}

/// Popular fares from the schedule, written the way the chosen currency
/// writes them, each with the dollar figure it is charged at.
class _FarePreview extends StatelessWidget {
  const _FarePreview({required this.currency});

  final AppCurrency currency;

  @override
  Widget build(BuildContext context) {
    final List<Flight> flights = MockData.popularRoutes.isEmpty
        ? [MockData.flights.first]
        : MockData.popularRoutes.take(3).toList();

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(26),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          for (final (int i, Flight flight) in flights.indexed) ...[
            if (i > 0) const InsetDivider(),
            _FareRow(flight: flight, currency: currency),
          ],
        ],
      ),
    );
  }
}

class _FareRow extends StatelessWidget {
  const _FareRow({required this.flight, required this.currency});

  final Flight flight;
  final AppCurrency currency;

  @override
  Widget build(BuildContext context) {
    final double fare = flight.fareFor(CabinClass.economy);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${flight.from.code} → ${flight.to.code}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${flight.cityRoute} · Economy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkFaint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  currency.format(fare),
                  key: ValueKey(currency.code),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                    color: AppColors.primary,
                  ),
                ),
              ),
              Text(
                currency.code == 'USD'
                    ? 'Charged as shown'
                    : 'Charged ${Fmt.money(fare)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkFaint,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
