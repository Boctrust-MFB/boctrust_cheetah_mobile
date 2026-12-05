import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/app_router.dart';
import '../../../app/feature_capability.dart';
import '../../../app/route_arguments.dart';
import '../../../app/services.dart';
import '../../../app/theme.dart';
import '../../core_banking/model/beneficiary_models.dart';
import '../../core_banking/model/interbank_models.dart';
import '../../core_banking/provider/core_payments_providers.dart';
import '../../core_banking/screens/core_flow_widgets.dart';

const _maxRecipients = 6;
const _itemWidth = 64.0;
const _avatarSize = 52.0;

/// Home's "Send to" row: saved bank-account recipients, one tap from a
/// prefilled transfer. Optional: it never shows an error, it disappears.
class HomeSendToRow extends ConsumerWidget {
  const HomeSendToRow({required this.onNavigate, super.key});

  final void Function(String route, {AppRouteArguments? arguments}) onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    bool available(FeatureCapability capability) =>
        ref.watch(featureAvailabilityProvider(capability)).isAvailable;
    if (!available(FeatureCapability.transfers) ||
        !available(FeatureCapability.beneficiaries)) {
      return const SizedBox.shrink();
    }

    final state = ref.watch(beneficiariesProvider);
    if (state.data == null && state.status == ServiceStatus.idle) {
      Future<void>.microtask(
        ref.read(beneficiariesProvider.notifier).ensureLoaded,
      );
    }
    final recipients = [
      for (final row in state.data ?? const <Beneficiary>[])
        if (row.type == BeneficiaryType.bankAccount) row,
    ].take(_maxRecipients).toList();
    if (recipients.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: BocSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Send to', style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: BocSpace.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final recipient in recipients)
                  _RecipientItem(
                    recipient: recipient,
                    onTap: () => _send(context, ref, recipient),
                  ),
                _NewRecipientItem(
                  onTap: () {
                    if (transfersPaused(context, ref)) return;
                    onNavigate(AppRoutes.sendHub);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _send(BuildContext context, WidgetRef ref, Beneficiary recipient) {
    if (transfersPaused(context, ref)) return;
    final isBoctrust = CommercialBank(
      code: recipient.bankCode ?? '',
      name: recipient.bankName ?? '',
    ).isBoctrust;
    onNavigate(
      isBoctrust ? AppRoutes.sendBeneficiary : AppRoutes.sendOtherBank,
      arguments: AppRouteArguments(
        entityId: recipient.number,
        bankCode: isBoctrust ? null : recipient.bankCode,
        accountName: recipient.name,
      ),
    );
  }
}

String _initials(String name) {
  final letters = RegExp('[A-Za-z]');
  final initials = name
      .trim()
      .split(RegExp(r'\s+'))
      .where(
        (word) => word.isNotEmpty && letters.hasMatch(word.characters.first),
      )
      .take(2)
      .map((word) => word.characters.first.toUpperCase())
      .join();
  return initials.isEmpty ? '#' : initials;
}

String _firstWord(String name) => name.trim().split(RegExp(r'\s+')).first;

class _RecipientItem extends StatelessWidget {
  const _RecipientItem({required this.recipient, required this.onTap});

  final Beneficiary recipient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final label = recipient.nickname ?? recipient.name;
    // A sum of code units, so a recipient keeps their colour across runs.
    final pick = recipient.id.codeUnits.fold<int>(0, (sum, c) => sum + c) % 6;
    final (background, foreground) = switch (pick) {
      0 => (colors.flexContainer, colors.flexAccent),
      1 => (colors.smartSaveContainer, colors.smartSaveAccent),
      2 => (colors.fixedContainer, colors.fixedAccent),
      3 => (colors.padiContainer, colors.padiAccent),
      4 => (colors.bluePale, colors.blueStrong),
      _ => (colors.purplePale, colors.textPrimary),
    };
    final bank = recipient.bankName;
    return _Item(
      semanticLabel: bank == null || bank.isEmpty
          ? 'Send to $label'
          : 'Send to $label, $bank',
      text: _firstWord(label),
      onTap: onTap,
      avatar: Container(
        width: _avatarSize,
        height: _avatarSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Text(
          _initials(label),
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: foreground),
        ),
      ),
    );
  }
}

class _NewRecipientItem extends StatelessWidget {
  const _NewRecipientItem({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    return _Item(
      semanticLabel: 'Send to someone new',
      text: 'New',
      onTap: onTap,
      avatar: Container(
        width: _avatarSize,
        height: _avatarSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
        ),
        child: Icon(IconsaxPlusLinear.add, color: colors.textPrimary),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.semanticLabel,
    required this.text,
    required this.onTap,
    required this.avatar,
  });

  final String semanticLabel;
  final String text;
  final VoidCallback onTap;
  final Widget avatar;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _itemWidth,
    child: Semantics(
      button: true,
      excludeSemantics: true,
      label: semanticLabel,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(BocRadius.sm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: BocSpace.xxs),
          child: Column(
            children: [
              avatar,
              const SizedBox(height: BocSpace.xxs),
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
