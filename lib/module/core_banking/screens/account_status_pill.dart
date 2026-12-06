import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../model/customer_bank_account_models.dart';

/// A Core account's status as a small pill: Active, Frozen, Closed or
/// Unavailable.
class AccountStatusPill extends StatelessWidget {
  const AccountStatusPill(this.status, {super.key});

  final CoreAccountStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final active = status == CoreAccountStatus.active;
    final foreground = active ? colors.successText : colors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: BocSpace.sm,
        vertical: BocSpace.xs,
      ),
      decoration: BoxDecoration(
        color: active ? colors.successContainer : colors.surfaceMuted,
        borderRadius: BorderRadius.circular(BocRadius.pill),
      ),
      child: Text(
        _label(status),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  static String _label(CoreAccountStatus status) => switch (status) {
    CoreAccountStatus.active => 'Active',
    CoreAccountStatus.frozen => 'Frozen',
    CoreAccountStatus.closed => 'Closed',
    CoreAccountStatus.unknown => 'Unavailable',
  };
}
