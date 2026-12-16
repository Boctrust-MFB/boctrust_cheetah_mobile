import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';

/// The navy identity card at the top of Account. Renders only what it is
/// given; the page decides which fields to pass.
class AccountIdentityCard extends StatelessWidget {
  const AccountIdentityCard({
    required this.displayName,
    required this.verified,
    required this.loading,
    required this.onOpenProfile,
    this.identifier,
    this.imageUrl,
    this.tier,
    this.accountNumber,
    this.bankName,
    this.onCopy,
    this.onShare,
    super.key,
  });

  final String displayName;

  /// Email or phone number, shown under the name.
  final String? identifier;
  final String? imageUrl;

  /// The current tier. Null with [loading] shows a small spinner instead.
  final int? tier;
  final bool verified;
  final bool loading;

  /// The funding account number. The account row and Share details appear
  /// only when this is set.
  final String? accountNumber;

  final String? bankName;

  /// Resolves true only when the number reached the clipboard.
  final Future<bool> Function()? onCopy;

  /// Called with the Share button's on-screen bounds, which iPad needs to
  /// anchor the share sheet.
  final ValueChanged<Rect>? onShare;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final account = accountNumber;
    final bank = bankName;
    final identifier = this.identifier;
    final tier = this.tier;
    final share = onShare;

    return Semantics(
      container: true,
      button: true,
      label: 'Open my profile',
      onTap: onOpenProfile,
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: onOpenProfile,
        child: NavyCardBackground(
          goldTreatment: tier == 3,
          padding: const EdgeInsets.all(BocSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProfileAvatar(
                    displayName: displayName,
                    imageUrl: imageUrl,
                    radius: 28,
                    previewable: true,
                  ),
                  const SizedBox(width: BocSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.onNavy,
                          ),
                        ),
                        if (identifier != null)
                          Text(
                            identifier,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onNavyMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (tier != null) ...[
                    const SizedBox(width: BocSpace.xs),
                    BocTierPill(
                      tier: tier,
                      verified: verified,
                      goldTreatment: tier == 3,
                    ),
                  ] else if (loading) ...[
                    const SizedBox(width: BocSpace.xs),
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onNavyMuted,
                      ),
                    ),
                  ],
                ],
              ),
              if (account != null) ...[
                const SizedBox(height: BocSpace.sm),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(
                              color: colors.onNavy,
                              fontWeight: FontWeight.w700,
                            )
                            .figures,
                      ),
                    ),
                    if (onCopy != null)
                      IconTheme.merge(
                        data: IconThemeData(color: colors.onNavy),
                        child: BocCopyFeedback(
                          onCopy: onCopy,
                          builder: (_, onPressed, copied) => IconButton(
                            tooltip: 'Copy account number',
                            onPressed: onPressed,
                            icon: BocAnimatedIcon(
                              state: copied,
                              child: copied
                                  ? Icon(
                                      IconsaxPlusLinear.tick_circle,
                                      size: 18,
                                      color: colors.onNavy,
                                    )
                                  : SvgPicture.asset(
                                      'assets/svg/copy.svg',
                                      width: 18,
                                      height: 18,
                                    ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (bank != null)
                  Text(
                    bank,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onNavyMuted,
                    ),
                  ),
                if (share != null) ...[
                  const SizedBox(height: BocSpace.sm),
                  SizedBox(
                    width: double.infinity,
                    child: Builder(
                      builder: (buttonContext) => OutlinedButton.icon(
                        onPressed: () {
                          final box =
                              buttonContext.findRenderObject()! as RenderBox;
                          share(box.localToGlobal(Offset.zero) & box.size);
                        },
                        style: OutlinedButton.styleFrom(
                          // The theme fills outlined buttons with
                          // surfaceMuted, which is near-white in light mode
                          // and hides onNavy text; keep the navy showing.
                          backgroundColor: Colors.transparent,
                          foregroundColor: colors.onNavy,
                          side: BorderSide(color: colors.onNavy),
                        ),
                        icon: const Icon(IconsaxPlusLinear.export_1, size: 18),
                        label: const Text('Share details'),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
