import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/support_contacts.dart';
import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../model/customer_bank_account_models.dart';
import 'core_flow_widgets.dart';

/// One account the customer already holds at BOCTrust. [maskedNumber] must
/// already be masked; this tile never shows a full number.
class ExistingAccountTile extends StatelessWidget {
  const ExistingAccountTile({
    required this.productName,
    required this.maskedNumber,
    this.status,
    super.key,
  });

  /// A tile for an `existingAccounts` row, whose number may be full or
  /// masked; either way it is shown as `•••• 1234`.
  factory ExistingAccountTile.account(ExistingBankAccount account) =>
      ExistingAccountTile(
        productName: account.productName,
        maskedNumber: maskNumber(account.accountNumber),
        status: account.status,
      );

  final String productName;
  final String maskedNumber;
  final String? status;

  /// Every number in the app's `•••• 1234` look, whatever mask Core used
  /// (`******1234`, `XXXX1234`, full digits). Shown as given only when it
  /// does not end in four digits.
  static String displayNumber(String number) {
    final text = number.trim();
    return RegExp(r'\d{4}$').hasMatch(text) ? maskNumber(text) : text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final name = productName.toLowerCase();
    // Gold glyphs on a pale fill use the strong gold for contrast.
    final (badgeForeground, badgeBackground) = name.contains('flex')
        ? (colors.goldStrong, colors.flexContainer)
        : name.contains('smart')
        ? (colors.smartSaveAccent, colors.smartSaveContainer)
        : name.contains('fixed')
        ? (colors.fixedAccent, colors.fixedContainer)
        : name.contains('padi')
        ? (colors.padiAccent, colors.padiContainer)
        : (colors.blueStrong, colors.bluePale);
    final status = this.status?.trim();
    final hasStatus = status != null && status.isNotEmpty;
    final active = hasStatus && status.toLowerCase() == 'active';
    final number = displayNumber(maskedNumber);

    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(BocSpace.sm),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(BocRadius.sm),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: badgeBackground,
                borderRadius: BorderRadius.circular(BocRadius.xs),
              ),
              child: SizedBox.square(
                dimension: 40,
                child: Icon(
                  IconsaxPlusLinear.wallet,
                  size: 20,
                  color: badgeForeground,
                ),
              ),
            ),
            const SizedBox(width: BocSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    productName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: BocSpace.xxs),
                  Text(
                    number,
                    semanticsLabel: 'Account ending ${_lastDigits(number)}',
                    style: theme.textTheme.bodySmall?.figures.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (hasStatus) ...[
              const SizedBox(width: BocSpace.xs),
              SmallPill(
                text: active ? 'Active' : _titleCase(status),
                foreground: active ? colors.successText : colors.warningText,
                background: active
                    ? colors.successContainer
                    : colors.warningContainer,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _lastDigits(String number) {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    return digits.length <= 4 ? digits : digits.substring(digits.length - 4);
  }

  static String _titleCase(String value) => value
      .replaceAll('_', ' ')
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase())
      .join(' ');
}

/// What to do when the link has to finish at a branch: the referral and the
/// support contacts.
class BranchReferralBody extends StatelessWidget {
  const BranchReferralBody({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "Take a valid ID to any BOCTrust branch and we'll link your "
          'accounts.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: BocSpace.md),
        SettingsGroup(
          padding: EdgeInsets.zero,
          children: [
            SettingsTile(
              icon: IconsaxPlusLinear.call,
              title: 'Call customer care',
              subtitle: supportPhone,
              onTap: () => openSupportContact(
                context,
                Uri(scheme: 'tel', path: supportPhone),
                'Unable to open your phone app.',
              ),
            ),
            SettingsTile(
              icon: IconsaxPlusLinear.sms,
              title: 'Email support',
              subtitle: supportEmail,
              onTap: () => openSupportContact(
                context,
                Uri(scheme: 'mailto', path: supportEmail),
                'Unable to open your email app.',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The customer's other BOCTrust accounts on Home, view only. Null
/// [accounts] means BOCTrust's records could not be read, which shows a
/// retry rather than an empty list; an empty list shows nothing.
class ExistingAccountsSection extends StatelessWidget {
  const ExistingAccountsSection({
    required this.accounts,
    required this.onRetry,
    super.key,
  });

  final List<ExistingBankAccount>? accounts;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final accounts = this.accounts;
    if (accounts == null) {
      return ApiStateCard(
        title: "We couldn't load your other accounts",
        message: 'Tap Retry to try again.',
        tone: ApiStateTone.warning,
        actionLabel: 'Retry',
        onAction: onRetry,
      );
    }
    if (accounts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Other BOCTrust accounts',
            style: theme.textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: BocSpace.xxs),
        Text(
          'View only. Not included in your balance.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.bocColors.textSecondary,
          ),
        ),
        const SizedBox(height: BocSpace.xs),
        for (final (index, account) in accounts.indexed) ...[
          if (index > 0) const SizedBox(height: BocSpace.xs),
          ExistingAccountTile.account(account),
        ],
      ],
    );
  }
}
