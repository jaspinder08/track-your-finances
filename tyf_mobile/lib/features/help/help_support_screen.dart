import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/option_row.dart';
import '../support/support.dart';
import 'how_to_screen.dart';
import '../../core/design/palette.dart';

/// Consolidated Help & Support page.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: const InnerAppBar(title: Text('Help & Support')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          OptionRow(
            icon: AppIcons.schoolOutlined,
            color: FinanceColors.incomeOf(context),
            title: 'How to use TYF',
            subtitle: 'A quick guide to every feature',
            onTap: () => Navigator.of(
              context,
            ).push(appPageRoute<void>(const HowToScreen())),
          ),
          if (supportEmailConfigured) ...[
            OptionRow(
              icon: AppIcons.chatCircle,
              color: scheme.primary,
              title: 'Send feedback',
              subtitle: 'Share ideas or suggestions',
              onTap: () async {
                await sendFeedback(FeedbackKind.feedback);
              },
            ),
            OptionRow(
              icon: AppIcons.bug,
              color: FinanceColors.expenseOf(context),
              title: 'Report a bug',
              subtitle: 'Includes app version and device model',
              onTap: () async {
                await sendFeedback(FeedbackKind.bug);
              },
            ),
          ],
          OptionRow(
            icon: AppIcons.starOutline,
            color: AppPalette.amber,
            title: 'Rate TYF',
            subtitle: 'Enjoying TYF? Leave a review',
            onTap: () async {
              await openStoreListing();
            },
          ),
          OptionRow(
            icon: AppIcons.shareNetwork,
            color: scheme.primary,
            title: 'Recommend TYF',
            subtitle: 'Share TYF with friends',
            onTap: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'I track my money with TYF – Track Your Finances. '
                    'Track spending, set budgets, and see where your money goes.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
