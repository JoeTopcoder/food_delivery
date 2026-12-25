import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/soft_tag.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import 'widgets/profile_kit.dart';

/// Three ways to reach a person, each with how fast it is — and, above them,
/// the booking reference an agent will ask for first, ready to copy.
class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final Booking? next = TripStore.instance.next;

    return FeaturePage(
      title: 'Contact us',
      children: [
        const FadeInUp(
          child: PageGutter(
            child: PageIntro(
              title: 'Talk to a person',
              subtitle: 'Our team is here around the clock, every day.',
            ),
          ),
        ),
        if (next != null) ...[
          const SizedBox(height: 18),
          FadeInUp(
            order: 1,
            child: PageGutter(child: _ReferenceCard(booking: next)),
          ),
        ],
        const SizedBox(height: 18),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: _ChannelCard(
              icon: AppIcons.liveChat,
              title: 'Live chat',
              detail: 'Fastest for changes and seats',
              wait: 'Replies in ~2 min',
              live: true,
              onTap: () => showProfileToast(
                context,
                'Connecting you to an agent…',
                icon: AppIcons.liveChat,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 3,
          child: PageGutter(
            child: _ChannelCard(
              icon: AppIcons.call,
              title: 'Call us',
              detail: '+62 21 2950 8000',
              wait: 'Average wait 4 min',
              onTap: () => showProfileToast(
                context,
                'Calling Skyward support…',
                icon: AppIcons.call,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 4,
          child: PageGutter(
            child: _ChannelCard(
              icon: AppIcons.mail,
              title: 'Email',
              detail: 'help@skyward.app',
              wait: 'Answered within a day',
              onTap: () => showProfileToast(
                context,
                'Opening a new email to help@skyward.app',
                icon: AppIcons.mail,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        const FadeInUp(
          order: 5,
          child: PageGutter(
            child: InfoNote(
              icon: AppIcons.flightTracking,
              text:
                  'Delayed or diverted on the day? The airline’s airport desk '
                  'can rebook you fastest — show them your boarding pass.',
            ),
          ),
        ),
      ],
    );
  }
}

/// The next trip's reference, set large, with a copy button — the first
/// thing any agent asks for.
class _ReferenceCard extends StatelessWidget {
  const _ReferenceCard({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    return ProfileCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Your next trip · ${booking.routeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  booking.reference,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Have this ready when you get in touch',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          PressEffect(
            onTap: () {
              Clipboard.setData(ClipboardData(text: booking.reference));
              showProfileToast(
                context,
                '${booking.reference} copied',
                icon: AppIcons.copyText,
              );
            },
            scale: 0.92,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.copyText, size: 15, color: AppColors.primary),
                  SizedBox(width: 6),
                  Text(
                    'Copy',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelCard extends StatelessWidget {
  const _ChannelCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.wait,
    required this.onTap,
    this.live = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String wait;
  final VoidCallback onTap;

  /// Agents are online now — said with a green dot.
  final bool live;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: ProfileCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            IconTile(
              icon: icon,
              size: 48,
              iconSize: 21,
              background: AppColors.primarySoft,
              foreground: AppColors.primary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      if (live) ...[
                        const SizedBox(width: 8),
                        SoftTag(
                          label: 'Online',
                          background: AppColors.success.withValues(alpha: 0.1),
                          foreground: AppColors.success,
                          dense: true,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.05,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        AppIcons.clock,
                        size: 12,
                        color: AppColors.inkFaint,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          wait,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkFaint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              AppIcons.chevronRight,
              size: 15,
              color: AppColors.inkFaint,
            ),
          ],
        ),
      ),
    );
  }
}
