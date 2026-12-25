import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/models.dart';
import 'widgets/boarding_pass.dart';

/// Night-mode trip detail — the pass is the only lit surface on the screen.
class TicketDetailScreen extends StatelessWidget {
  const TicketDetailScreen({
    super.key,
    required this.ticket,
    this.title = 'Upcoming Flights',
  });

  final Ticket ticket;
  final String title;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.night,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                child: PageHeader(
                  title: title,
                  onDark: true,
                  trailing: const CircleIconButton(
                    icon: AppIcons.scan,
                    size: 44,
                    iconSize: 18,
                    dark: true,
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    Text(
                      Fmt.dayMonthTime(ticket.flight.departure),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      ticket.flight.cityRoute,
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.45,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 22),
                    FadeInUp(order: 1, child: BoardingPass(ticket: ticket)),
                    if (ticket.extras.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      FadeInUp(
                        order: 2,
                        child: _ExtrasRow(extras: ticket.extras),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 18 + bottomInset),
                child: Center(
                  child: PrimaryButton(
                    label: 'Download PDF',
                    icon: AppIcons.download,
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: AppColors.nightAlt,
                        margin: const EdgeInsets.all(20),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        content: Text(
                          'Ticket ${ticket.reference} saved to your device',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExtrasRow extends StatelessWidget {
  const _ExtrasRow({required this.extras});

  final List<String> extras;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final extra in extras)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.nightAlt,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: AppColors.nightLine),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  AppIcons.check,
                  size: 14,
                  color: AppColors.primaryOnDark,
                ),
                const SizedBox(width: 7),
                Text(
                  extra,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
