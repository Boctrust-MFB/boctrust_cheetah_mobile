import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_router.dart';
import '../../../app/feature_capability.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../app_flow/flow_page.dart';
import '../../home/provider/home_provider.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../../../utils/input_formatters.dart';
import '../../core_banking/model/core_money.dart';
import '../../core_banking/provider/core_transfer_attempt_provider.dart';
import '../../core_banking/screens/core_flow_widgets.dart';
import '../../core_banking/screens/transaction_pin_sheet.dart';
import '../../core_banking/screens/transfer_otp_sheet.dart';
import '../../core_banking/service/transaction_authorizer.dart';
import '../model/transaction_limit_models.dart';
import '../model/transaction_limit_update_models.dart';
import '../provider/transaction_limit_provider.dart';
import '../provider/transaction_limit_update_provider.dart';
import '../provider/user_providers.dart';

/// The three limits a customer can change.
enum _LimitField {
  single('Single transfer'),
  daily('Daily transfers'),
  bill('Single bill payment');

  const _LimitField(this.label);
  final String label;

  TransactionLimit of(TransactionLimits limits) => switch (this) {
    single => limits.singleTransfer,
    daily => limits.dailyTransfer,
    bill => limits.singleBillPayment,
  };
}

/// An entry's Kobo as the Naira decimal Core takes.
String? _naira(String? kobo) => kobo == null ? null : koboToNaira(kobo);

/// One field's checked entry: the changed value in Kobo (converted to Naira
/// when sent), or why it can't be sent. Unchanged and empty fields have
/// neither.
typedef _Entry = ({String? kobo, String? error});

/// The customer's effective transfer and bill-payment limits. Viewing needs
/// only `transactionLimitsView`; changing them is `transactionLimitsEdit`.
class TransactionLimitsScreen extends ConsumerStatefulWidget {
  const TransactionLimitsScreen({super.key});

  @override
  ConsumerState<TransactionLimitsScreen> createState() =>
      _TransactionLimitsScreenState();
}

class _TransactionLimitsScreenState
    extends FlowPageState<TransactionLimitsScreen> {
  final _fields = {
    for (final field in _LimitField.values) field: TextEditingController(),
  };
  bool _editing = false;
  bool _reviewing = false;

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// [field]'s entry against the current limits. The Swagger states no unit
  /// for limit inputs; they are sent in Naira, and editing
  /// stays staging-only until staging confirms it.
  _Entry _entry(_LimitField field, TransactionLimits limits) {
    final text = _fields[field]!.text.trim();
    if (text.isEmpty) return (kobo: null, error: null);
    final limit = field.of(limits);
    final parsed = parseNairaToKobo(text, maxKobo: '99999999999999');
    if (parsed is! ValidMoney) {
      return (kobo: null, error: 'Enter a valid amount.');
    }
    final kobo = parsed.minorUnits;
    final ceiling = balanceToKobo(limit.business);
    if (ceiling != null && BigInt.parse(kobo) > BigInt.parse(ceiling)) {
      return (
        kobo: null,
        error: 'This is above your tier maximum of ${nairaFromKobo(ceiling)}.',
      );
    }
    return kobo == balanceToKobo(limit.effective)
        ? (kobo: null, error: null)
        : (kobo: kobo, error: null);
  }

  void _startEditing(TransactionLimits limits) {
    for (final field in _LimitField.values) {
      final kobo = balanceToKobo(field.of(limits).effective);
      final text = kobo == null
          ? ''
          : koboToNaira(kobo).replaceFirst(RegExp(r'\.00$'), '');
      _fields[field]!.value = ThousandsAmountFormatter().formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(text: text),
      );
    }
    setState(() {
      _editing = true;
      _reviewing = false;
    });
  }

  /// Initiate, then the PIN sheet (Core sends the OTP), the OTP sheet, and
  /// one finalize. The PIN and OTP live only in local variables.
  Future<void> _confirm(
    TransactionLimitDraft draft,
    List<(String, String)> lines,
  ) async {
    final notifier = ref.read(transactionLimitUpdateProvider.notifier);
    LimitUpdatePhase phase() => ref.read(transactionLimitUpdateProvider).phase;
    await notifier.start(draft);
    String? error;
    while (phase() == LimitUpdatePhase.awaitingPin) {
      if (!mounted) return notifier.reset();
      final pin = await collectCoreTransactionPin(
        context,
        TransactionSummary(
          title: 'Change your limits',
          amountDisplay: 'Limit change',
          lines: lines,
        ),
        errorMessage: error,
        confirmLabel: 'Verify PIN',
      );
      if (pin == null || !mounted) return notifier.reset();
      final step = await notifier.verifyPin(pin);
      error = step is CheckRetry ? step.message : null;
    }
    if (phase() == LimitUpdatePhase.awaitingOtp) {
      if (!mounted) return notifier.reset();
      final verified = await collectTransferOtp(
        context,
        verifyCode: notifier.verifyOtp,
        resendCode: notifier.resendOtp,
      );
      // Closed without a verified code, possibly mid-verify: drop the change
      // (a late reply is ignored) so it can't block the next one.
      if (!verified && phase() != LimitUpdatePhase.failed) {
        return notifier.reset();
      }
    }
    if (phase() == LimitUpdatePhase.readyToFinalize) await notifier.finalize();
    if (mounted) {
      setState(() {
        _editing = false;
        _reviewing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref
        .watch(
          featureAvailabilityProvider(FeatureCapability.transactionLimitsView),
        )
        .isAvailable) {
      return popScope(
        unavailablePage(
          const UnavailableDestination(
            title: 'Transaction limits',
            heading: 'Unavailable',
            message: 'Transaction limits are not available yet.',
            section: AppSection.account,
            capability: FeatureCapability.transactionLimitsView,
          ),
        ),
      );
    }
    final limits = ref.watch(transactionLimitsProvider);
    return popScope(
      AppScaffold(
        title: 'Transaction limits',
        activeSection: AppSection.account,
        onBack: back,
        onSectionSelected: goSection,
        body: RefreshIndicator(
          onRefresh: () => ref.refresh(transactionLimitsProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              BocSpace.gutter,
              BocSpace.xxs,
              BocSpace.gutter,
              BocSpace.lg,
            ).clearOfNav(context),
            children: [
              ..._updateResult(),
              BocSkeletonHandoff(
                identity: (
                  ref.watch(authSessionProvider)?.userId,
                  ref.watch(homeBalanceHiddenProvider),
                ),
                // Only with nothing loaded yet: a refresh, reload or failed
                // refresh keeps the shown limits, card or open editor.
                loading: limits.value == null,
                skeleton: _limits(null),
                loadingLabel: 'Loading your limits',
                // Only the limits fade in; the other cards appear at once.
                animateContent: limits.value?.data != null && !_editing,
                child: switch (limits.value) {
                  final value? when value.data != null && _editing => _editor(
                    value.data!,
                  ),
                  final value? when value.data != null => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _limits(value.data!),
                      ..._changeAction(value.data!),
                    ],
                  ),
                  // Tier 0 has no limits to show until BVN and liveness.
                  // Core's tier can lag the User Service's, so a customer
                  // the User Service already verified sees Core's own
                  // reason instead.
                  final value?
                      when value.statusCode == 403 &&
                          ref.watch(userTierProvider).data?.currentTier == 0 =>
                    ApiStateCard(
                      title: 'Verify your identity',
                      message:
                          'Verify your BVN and complete a liveness check to '
                          'see your limits.',
                      tone: ApiStateTone.info,
                      actionLabel: 'Verify now',
                      onAction: () => go(AppRoutes.tier1Bvn),
                    ),
                  final value? => ApiStateCard(
                    title: 'Limits unavailable',
                    message: value.message ?? "We couldn't load your limits.",
                    tone: ApiStateTone.error,
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(transactionLimitsProvider),
                  ),
                  // Loading: the skeleton shows instead.
                  null => const SizedBox.shrink(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The limits, or with null [limits] their loading shape: the same
  /// heading, intro and cards, with bars where the server's values go.
  Widget _limits(TransactionLimits? limits) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (limits == null)
          AppShimmerLine(style: text.titleLarge, width: 72)
        else
          Text('Tier ${limits.tier}', style: text.titleLarge),
        const SizedBox(height: BocSpace.xxs),
        Text(
          'Your current limit is the lower of your set limit and your tier '
          'maximum.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: BocSpace.md),
        for (final field in _LimitField.values) ...[
          _TransactionLimitCard(
            label: field.label,
            limit: limits == null ? null : field.of(limits),
          ),
          if (field != _LimitField.values.last)
            const SizedBox(height: BocSpace.sm),
        ],
      ],
    );
  }

  List<Widget> _updateResult() {
    final update = ref.watch(transactionLimitUpdateProvider);
    final card = switch (update.phase) {
      LimitUpdatePhase.updated => const ApiStateCard(
        title: 'Limits updated',
        message: 'Your limits were updated.',
        tone: ApiStateTone.info,
      ),
      LimitUpdatePhase.failed => ApiStateCard(
        title: 'Limits not changed',
        message: update.message ?? 'Your limits were not changed.',
        tone: ApiStateTone.error,
      ),
      LimitUpdatePhase.unknown => ApiStateCard(
        title: 'Change not confirmed',
        message: update.message ?? "We couldn't confirm the change.",
        tone: ApiStateTone.warning,
      ),
      _ => null,
    };
    return card == null
        ? const []
        : [card, const SizedBox(height: BocSpace.md)];
  }

  /// "Change limits", only under its own capability and never while a change
  /// is open or unresolved.
  List<Widget> _changeAction(TransactionLimits limits) {
    final phase = ref.watch(transactionLimitUpdateProvider).phase;
    final canEdit = ref
        .watch(
          featureAvailabilityProvider(FeatureCapability.transactionLimitsEdit),
        )
        .isAvailable;
    if (!canEdit ||
        !{
          LimitUpdatePhase.idle,
          LimitUpdatePhase.updated,
          LimitUpdatePhase.failed,
        }.contains(phase)) {
      return const [];
    }
    return [
      const SizedBox(height: BocSpace.lg),
      SecondaryButton(
        label: 'Change limits',
        onPressed: () => _startEditing(limits),
      ),
    ];
  }

  Widget _editor(TransactionLimits limits) {
    final entries = {
      for (final field in _LimitField.values) field: _entry(field, limits),
    };
    final changed = [
      for (final MapEntry(key: field, value: entry) in entries.entries)
        if (entry.kobo != null) (field, entry.kobo!),
    ];
    final valid = entries.values.every((e) => e.error == null);
    final lines = [
      for (final (field, kobo) in changed) (field.label, nairaFromKobo(kobo)),
    ];
    final draft = TransactionLimitDraft(
      singleTransferLimit: _naira(entries[_LimitField.single]!.kobo),
      dailyTransferLimit: _naira(entries[_LimitField.daily]!.kobo),
      singleBillPaymentLimit: _naira(entries[_LimitField.bill]!.kobo),
    );
    final busy =
        ref.watch(transactionLimitUpdateProvider).phase !=
            LimitUpdatePhase.idle &&
        !{
          LimitUpdatePhase.updated,
          LimitUpdatePhase.failed,
        }.contains(ref.watch(transactionLimitUpdateProvider).phase);
    if (_reviewing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BocSummaryGrid(
            items: [
              for (final (label, value) in lines) (label: label, value: value),
            ],
          ),
          const SizedBox(height: BocSpace.lg),
          PrimaryButton(
            label: 'Confirm changes',
            isLoading: busy,
            onPressed: () => _confirm(draft, lines),
          ),
          BocTextButton(
            label: 'Edit',
            onPressed: () => setState(() => _reviewing = false),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in _LimitField.values) ...[
          AppTextField(
            label: field.label,
            controller: _fields[field]!,
            money: true,
            hintText: '0.00',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [ThousandsAmountFormatter()],
            onChanged: (_) => setState(() {}),
          ),
          if (entries[field]!.error case final error?)
            FieldError(error)
          else if (balanceToKobo(field.of(limits).business) case final ceiling?)
            MoneyAwareText(
              'Tier maximum ${nairaFromKobo(ceiling)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: BocSpace.md),
        ],
        PrimaryButton(
          label: 'Review changes',
          onPressed: valid && changed.isNotEmpty
              ? () => setState(() => _reviewing = true)
              : null,
        ),
        BocTextButton(
          label: 'Cancel',
          onPressed: () => setState(() => _editing = false),
        ),
      ],
    );
  }
}

class _TransactionLimitCard extends StatelessWidget {
  const _TransactionLimitCard({required this.label, required this.limit});

  final String label;

  /// Null while the limits load: bars stand in for the amounts.
  final TransactionLimit? limit;

  String _money(String? naira) =>
      formatApiAmount(naira, currency: 'NGN') ?? 'Unavailable';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final limit = this.limit;
    final amountStyle = theme.textTheme.headlineSmall?.figures;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.titleMedium),
          const SizedBox(height: BocSpace.sm),
          Text('Current limit', style: theme.textTheme.bodySmall),
          const SizedBox(height: BocSpace.xxs),
          if (limit == null)
            AppShimmerLine(style: amountStyle, width: 150)
          else
            Text(_money(limit.effective), style: amountStyle),
          const Divider(height: BocSpace.xl),
          if (limit?.custom != null) ...[
            _TransactionLimitRow(
              label: 'Your set limit',
              value: _money(limit!.custom),
            ),
            const SizedBox(height: BocSpace.sm),
          ],
          _TransactionLimitRow(
            label: 'Tier maximum',
            value: limit == null ? null : _money(limit.business),
          ),
        ],
      ),
    );
  }
}

class _TransactionLimitRow extends StatelessWidget {
  const _TransactionLimitRow({required this.label, required this.value});

  final String label;

  /// Null while the limits load: a bar stands in for it.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stack = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final labelText = Text(label, style: theme.textTheme.bodySmall);
    final valueStyle = theme.textTheme.titleSmall?.figures;
    final value = this.value;
    final valueText = value == null
        ? AppShimmerLine(
            style: valueStyle,
            width: 96,
            alignment: stack
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
          )
        : Text(
            value,
            textAlign: stack ? TextAlign.left : TextAlign.right,
            style: valueStyle,
          );
    if (stack) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          labelText,
          const SizedBox(height: BocSpace.xxs),
          valueText,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: labelText),
        const SizedBox(width: BocSpace.sm),
        Flexible(child: valueText),
      ],
    );
  }
}
