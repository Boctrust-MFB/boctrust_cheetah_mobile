import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../core_banking/model/customer_bank_account_models.dart';
import '../../core_banking/screens/account_status_pill.dart';
import '../../core_banking/screens/existing_customer_widgets.dart';

/// A separate visual identity from Flex: teal, mint and circular artwork.
class HomeBankAccountCard extends StatelessWidget {
  const HomeBankAccountCard({
    super.key,
    required this.account,
    required this.balanceHidden,
    required this.loading,
    required this.stale,
    required this.onToggle,
    this.onCopy,
    this.onOpen,
  });

  final ExistingBankAccount account;
  final bool balanceHidden, loading, stale;
  final VoidCallback onToggle;

  /// Resolves true only when the number reached the clipboard.
  final Future<bool> Function()? onCopy;
  final VoidCallback? onOpen;

  static const _mint = Color(0xFFA8F2D8);
  static const _muted = Color(0xFFD0E8E3);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final amount = formatApiAmount(account.balance, currency: 'NGN');
    final full = account.hasFullNumber;
    final copy = full ? onCopy : null;
    final open = full ? onOpen : null;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(BocRadius.md),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF075D5D), Color(0xFF003F41)],
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: CustomPaint(painter: _AccountCircles()),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(BocSpace.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.productName,
                  style: text.titleSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: BocSpace.xs),
                AccountStatusPill(account.coreStatus),
                const SizedBox(height: BocSpace.xs),
                Row(
                  children: [
                    Text(
                      'Balance',
                      style: text.bodySmall?.copyWith(color: _muted),
                    ),
                    if (loading) ...[
                      const SizedBox(width: BocSpace.xs),
                      const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _mint,
                        ),
                      ),
                    ],
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: amount == null
                          ? Semantics(
                              label: 'Balance unavailable',
                              excludeSemantics: true,
                              child: Text(
                                '—',
                                style: text.displayMedium?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: BocMoneyText(
                                amount,
                                hidden: balanceHidden,
                                semanticsLabel: 'Balance',
                                style: text.displayMedium?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                    ),
                    IconButton(
                      tooltip: balanceHidden ? 'Show balance' : 'Hide balance',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: onToggle,
                      color: _mint,
                      icon: BocAnimatedIcon(
                        state: balanceHidden,
                        child: Icon(
                          balanceHidden
                              ? IconsaxPlusLinear.eye_slash
                              : IconsaxPlusLinear.eye,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          full
                              ? account.accountNumber
                              : ExistingAccountTile.displayNumber(
                                  account.accountNumber,
                                ),
                          style: text.titleSmall
                              ?.copyWith(color: _mint)
                              .figures,
                        ),
                      ),
                    ),
                    if (copy != null)
                      IconTheme.merge(
                        data: const IconThemeData(color: _mint),
                        child: BocCopyFeedback(
                          onCopy: copy,
                          builder: (_, onPressed, copied) => IconButton(
                            tooltip: 'Copy account number',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: onPressed,
                            color: _mint,
                            icon: BocAnimatedIcon(
                              state: copied,
                              child: Icon(
                                copied
                                    ? IconsaxPlusLinear.tick_circle
                                    : IconsaxPlusLinear.copy,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (stale)
                  Text(
                    'Last known balance',
                    style: text.bodySmall?.copyWith(color: _mint),
                  ),
                const SizedBox(height: BocSpace.xs),
                Text(
                  'Not included in your Flex balance.',
                  style: text.bodySmall?.copyWith(color: _muted),
                ),
                if (open != null) ...[
                  const SizedBox(height: BocSpace.xs),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: _mint,
                      side: const BorderSide(color: _mint),
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: open,
                    child: const Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('View account'),
                        Icon(IconsaxPlusLinear.arrow_right_1, size: 18),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCircles extends CustomPainter {
  const _AccountCircles();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 1.03, size.height * 1.08);
    for (final radius in [0.82, 0.59, 0.36]) {
      canvas.drawCircle(
        center,
        size.shortestSide * radius,
        Paint()..color = const Color(0xFF7FE2CD).withValues(alpha: 0.10),
      );
    }
  }

  @override
  bool shouldRepaint(_AccountCircles oldDelegate) => false;
}
