import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/support_contacts.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../model/customer_bank_account_models.dart';
import 'account_status_pill.dart';
import 'core_flow_widgets.dart';

/// One account the customer already holds at BOCTrust. The default
/// constructor is the linking sheet's masked row: [maskedNumber] must already
/// be masked. [ExistingAccountTile.linked] is the Home tile, with the full
/// number, balance and status.
class ExistingAccountTile extends StatelessWidget {
  const ExistingAccountTile({
    required this.productName,
    required this.maskedNumber,
    this.status,
    super.key,
  }) : account = null,
       balanceHidden = false,
       onCopy = null,
       onOpen = null;

  /// The Home tile for a linked account. A number that is not full is shown
  /// masked, with neither copy nor open.
  const ExistingAccountTile.linked({
    required ExistingBankAccount this.account,
    required this.balanceHidden,
    this.onCopy,
    this.onOpen,
    super.key,
  }) : productName = '',
       maskedNumber = '',
       status = null;

  final String productName;
  final String maskedNumber;
  final String? status;

  final ExistingBankAccount? account;
  final bool balanceHidden;
  final VoidCallback? onCopy;
  final VoidCallback? onOpen;

  /// Every number in the app's `•••• 1234` look, whatever mask Core used
  /// (`******1234`, `XXXX1234`, full digits). Shown as given only when it
  /// does not end in four digits.
  static String displayNumber(String number) {
    final text = number.trim();
    return RegExp(r'\d{4}$').hasMatch(text) ? maskNumber(text) : text;
  }

  @override
  Widget build(BuildContext context) {
    final linked = account;
    if (linked != null) return _buildLinked(context, linked);
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final (badgeForeground, badgeBackground) = _badgeColors(
      colors,
      productName,
    );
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

  /// Gold glyphs on a pale fill use the strong gold for contrast.
  static (Color, Color) _badgeColors(
    BocSemanticColors colors,
    String productName,
  ) {
    final name = productName.toLowerCase();
    return name.contains('flex')
        ? (colors.goldStrong, colors.flexContainer)
        : name.contains('smart')
        ? (colors.smartSaveAccent, colors.smartSaveContainer)
        : name.contains('fixed')
        ? (colors.fixedAccent, colors.fixedContainer)
        : name.contains('padi')
        ? (colors.padiAccent, colors.padiContainer)
        : (colors.blueStrong, colors.bluePale);
  }

  Widget _buildLinked(BuildContext context, ExistingBankAccount account) {
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final (badgeForeground, badgeBackground) = _badgeColors(
      colors,
      account.productName,
    );
    final full = account.hasFullNumber;
    final copy = full ? onCopy : null;
    final open = full ? onOpen : null;
    final number = full
        ? account.accountNumber
        : maskNumber(account.accountNumber);
    final amount = formatApiAmount(account.balance, currency: 'NGN');
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: badgeBackground,
        borderRadius: BorderRadius.circular(BocRadius.xs),
      ),
      child: SizedBox.square(
        dimension: 40,
        child: Icon(IconsaxPlusLinear.wallet, size: 20, color: badgeForeground),
      ),
    );
    final name = Text(
      account.productName,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(color: colors.textPrimary),
    );
    final pill = AccountStatusPill(account.coreStatus);
    final numberText = Text(
      number,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall
          ?.copyWith(color: colors.textPrimary, fontWeight: FontWeight.w700)
          .figures,
    );
    final copyButton = copy == null
        ? null
        : IconButton(
            tooltip: 'Copy account number',
            onPressed: copy,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: SvgPicture.asset(
              'assets/svg/copy.svg',
              width: 18,
              height: 18,
              semanticsLabel: 'Copy account number',
            ),
          );
    final balance = amount == null
        ? Text(
            '—',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
          )
        : BocMoneyText(
            amount,
            hidden: balanceHidden,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.textPrimary,
            ),
          );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (stacked) ...[
          name,
          const SizedBox(height: BocSpace.xs),
          Align(alignment: Alignment.centerLeft, child: pill),
        ] else
          Row(
            children: [
              Expanded(child: name),
              const SizedBox(width: BocSpace.xs),
              pill,
            ],
          ),
        const SizedBox(height: BocSpace.xxs),
        Row(
          children: [
            Flexible(child: numberText),
            ?copyButton,
          ],
        ),
        balance,
      ],
    );

    final semantics =
        '${account.productName}, account ${account.accountNumber}, balance '
        '${amount == null
            ? 'unavailable'
            : balanceHidden
            ? 'hidden'
            : amount}, ${AccountStatusPill.label(account.coreStatus)}.'
        '${open == null ? '' : ' Opens account details.'}';

    final content = Padding(
      padding: const EdgeInsets.all(BocSpace.sm),
      child: Row(
        children: [
          badge,
          const SizedBox(width: BocSpace.sm),
          Expanded(child: body),
          if (open != null)
            Icon(
              IconsaxPlusLinear.arrow_right_3,
              size: 18,
              color: colors.textTertiary,
            ),
        ],
      ),
    );

    return MergeSemantics(
      child: Semantics(
        label: semantics,
        button: open != null,
        excludeSemantics: true,
        onTap: open,
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Copy account number'): ?copy,
        },
        child: Material(
          color: theme.cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BocRadius.sm),
            side: BorderSide(color: theme.dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: open == null
              ? content
              : InkWell(
                  onTap: open,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: content,
                  ),
                ),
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

/// The customer's other BOCTrust accounts on Home. Null [accounts] means
/// BOCTrust's records could not be read, which shows a retry rather than an
/// empty list; an empty list shows nothing. [stale] means the shown list is
/// the last good one.
class ExistingAccountsSection extends StatelessWidget {
  const ExistingAccountsSection({
    required this.accounts,
    required this.stale,
    required this.balanceHidden,
    required this.onRetry,
    required this.onCopy,
    this.onOpen,
    super.key,
  });

  final List<ExistingBankAccount>? accounts;
  final bool stale;
  final bool balanceHidden;
  final Future<void> Function() onRetry;
  final void Function(String accountNumber) onCopy;
  final void Function(String accountNumber)? onOpen;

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
    final staleColor = apiToneColor(context, ApiStateTone.warning);
    final open = onOpen;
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
          'Not included in your BocFlex balance.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.bocColors.textSecondary,
          ),
        ),
        if (stale)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Balances may be out of date.',
                style: theme.textTheme.bodySmall?.copyWith(color: staleColor),
              ),
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: staleColor,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        const SizedBox(height: BocSpace.xs),
        for (final (index, account) in accounts.indexed) ...[
          if (index > 0) const SizedBox(height: BocSpace.xs),
          ExistingAccountTile.linked(
            account: account,
            balanceHidden: balanceHidden,
            onCopy: () => onCopy(account.accountNumber),
            onOpen: open == null ? null : () => open(account.accountNumber),
          ),
        ],
      ],
    );
  }
}
