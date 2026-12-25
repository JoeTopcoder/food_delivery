import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/choice_pills.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import 'contact_screen.dart';
import 'data/profile_content.dart';
import 'widgets/profile_kit.dart';

/// Answers before agents: a search across every question, a strip of
/// topics, and the questions themselves, each opening in place.
///
/// Searching looks through answers as well as questions — someone typing
/// "lounge" or "refund" means the answer that mentions it, whatever the
/// question happens to be called.
class HelpCentreScreen extends StatefulWidget {
  const HelpCentreScreen({super.key});

  @override
  State<HelpCentreScreen> createState() => _HelpCentreScreenState();
}

class _HelpCentreScreenState extends State<HelpCentreScreen> {
  /// Null for every topic.
  FaqCategory? _category;
  String _query = '';
  final Set<Faq> _open = {};

  List<Faq> get _matches {
    final String needle = _query.trim().toLowerCase();
    return ProfileContent.faqs
        .where((f) => _category == null || f.category == _category)
        .where((f) => needle.isEmpty || f.matches(needle))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final List<Faq> matches = _matches;

    return FeaturePage(
      title: 'Help centre',
      children: [
        const FadeInUp(
          child: PageGutter(
            child: PageIntro(
              title: 'How can we help?',
              subtitle: 'Answers to what travellers ask us most.',
            ),
          ),
        ),
        const SizedBox(height: 18),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: _SearchField(
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 2,
          child: ChoicePills<FaqCategory?>(
            options: const [null, ...FaqCategory.values],
            value: _category,
            labelOf: (c) => c?.label ?? 'All',
            onChanged: (c) {
              HapticFeedback.selectionClick();
              setState(() => _category = c);
            },
          ),
        ),
        const SizedBox(height: 18),
        FadeInUp(
          order: 3,
          child: PageGutter(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: matches.isEmpty
                  ? _NoMatch(query: _query.trim())
                  : Column(
                      children: [
                        for (final Faq faq in matches) ...[
                          _FaqTile(
                            key: ValueKey(faq.question),
                            faq: faq,
                            open: _open.contains(faq),
                            showCategory: _category == null,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(
                                () => _open.contains(faq)
                                    ? _open.remove(faq)
                                    : _open.add(faq),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeInUp(
          order: 4,
          child: PageGutter(
            child: PressEffect(
              onTap: () => openPage(context, const ContactScreen()),
              scale: 0.985,
              child: ProfileCard(
                child: Row(
                  children: [
                    const IconTile(
                      icon: AppIcons.support,
                      size: 44,
                      iconSize: 20,
                      background: AppColors.primarySoft,
                      foreground: AppColors.primary,
                    ),
                    const SizedBox(width: 13),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Still need a hand?',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: AppColors.ink,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Chat, call or email — someone’s there 24/7',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        AppIcons.arrowRight,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The search pill, white on the canvas with the canvas hairline.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(100),
        border: AppColors.cardBorder,
      ),
      child: Row(
        children: [
          const Icon(AppIcons.search, size: 18, color: AppColors.inkFaint),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              cursorColor: AppColors.primary,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.1,
                color: AppColors.ink,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Search baggage, refunds, check-in…',
                hintStyle: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkFaint,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One question: tap to open the answer under it. The chevron turns and the
/// card grows rather than the answer popping in.
class _FaqTile extends StatelessWidget {
  const _FaqTile({
    super.key,
    required this.faq,
    required this.open,
    required this.showCategory,
    required this.onTap,
  });

  final Faq faq;
  final bool open;
  final bool showCategory;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.99,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: open
                ? AppColors.primary.withValues(alpha: 0.35)
                : AppColors.lineOnCanvas,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showCategory) ...[
                        Text(
                          faq.category.label,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 3),
                      ],
                      Text(
                        faq.question,
                        style: const TextStyle(
                          fontSize: 14.5,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.15,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: open
                          ? AppColors.primarySoft
                          : AppColors.surfaceAlt,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      AppIcons.chevronDown,
                      size: 13,
                      color: open ? AppColors.primary : AppColors.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: open
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10, right: 20),
                      child: Text(
                        faq.answer,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return ProfileCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      child: Column(
        children: [
          const IconTile(
            icon: AppIcons.search,
            size: 46,
            iconSize: 20,
            foreground: AppColors.inkFaint,
          ),
          const SizedBox(height: 12),
          Text(
            query.isEmpty ? 'Nothing here yet' : 'Nothing matches “$query”',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try another word, or ask us directly below.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
