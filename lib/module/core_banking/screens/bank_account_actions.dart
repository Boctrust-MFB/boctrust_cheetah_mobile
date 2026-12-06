import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';

/// One shortcut in an account's action row.
typedef BankAccountAction = ({IconData icon, String label, VoidCallback onTap});

/// An account's shortcuts in the Home quick-action style: one row of equal
/// columns, or two columns when the text is scaled up past 1.3.
class BankAccountActions extends StatelessWidget {
  const BankAccountActions({required this.actions, super.key});

  final List<BankAccountAction> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final foreground = Theme.of(context).brightness == Brightness.dark
        ? colors.textPrimary
        : BocColors.navy;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tiles = [
          for (final action in actions)
            QuickAction(
              icon: action.icon,
              label: action.label,
              background: colors.smartSaveContainer,
              foreground: foreground,
              onTap: action.onTap,
            ),
        ];
        if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
          final width = constraints.maxWidth / 2;
          return Wrap(
            runSpacing: BocSpace.sm,
            children: [
              for (final tile in tiles) SizedBox(width: width, child: tile),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final tile in tiles) Expanded(child: tile)],
        );
      },
    );
  }
}
