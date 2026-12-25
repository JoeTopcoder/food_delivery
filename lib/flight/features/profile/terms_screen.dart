import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/segmented_toggle.dart';
import 'data/profile_content.dart';
import 'widgets/profile_kit.dart';

enum _Doc { terms, privacy }

/// The terms of use and the privacy notice, one toggle apart, set for
/// reading: short numbered sections, generous line height, nothing else on
/// the page competing with the words.
class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  _Doc _doc = _Doc.terms;

  @override
  Widget build(BuildContext context) {
    final List<DocSection> sections = _doc == _Doc.terms
        ? ProfileContent.terms
        : ProfileContent.privacy;

    return FeaturePage(
      title: 'Terms & privacy',
      children: [
        FadeInUp(
          child: PageGutter(
            child: SegmentedToggle<_Doc>(
              options: _Doc.values,
              value: _doc,
              labelOf: (d) => d == _Doc.terms ? 'Terms of use' : 'Privacy',
              onChanged: (d) {
                HapticFeedback.selectionClick();
                setState(() => _doc = d);
              },
            ),
          ),
        ),
        const SizedBox(height: 22),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOut,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: ProfileCard(
                key: ValueKey(_doc),
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _doc == _Doc.terms ? 'Terms of use' : 'Privacy notice',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ProfileContent.legalUpdated,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 18),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.line,
                    ),
                    const SizedBox(height: 18),
                    for (final (int i, DocSection s) in sections.indexed)
                      _Section(number: i + 1, section: s),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const FadeInUp(
          order: 2,
          child: PageGutter(
            child: Center(
              child: Text(
                'Questions about these? legal@skyward.app',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkFaint,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.number, required this.section});

  final int number;
  final DocSection section;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    section.heading,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  section.body,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkMuted,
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
