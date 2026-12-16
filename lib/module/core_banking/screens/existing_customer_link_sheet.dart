import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/app_router.dart';
import '../../../app/response_handler.dart';
import '../../../app/support_contacts.dart';
import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../../component/text_fields.dart';
import '../../home/screens/home_notices.dart';
import '../model/customer_bank_account_models.dart';
import '../provider/core_account_providers.dart';
import '../provider/existing_customer_flow_provider.dart';
import 'existing_customer_widgets.dart';

/// True while the link sheet is on screen, so a Home rebuild or a notice tap
/// never stacks a second one.
bool _existingCustomerSheetOpen = false;

/// Starts [action] in the flow and shows the link sheet, unless it is
/// already open. The sheet closes only through its own buttons.
Future<void> showExistingCustomerLinkSheet(
  BuildContext context,
  ExistingCustomerAction action,
) async {
  if (_existingCustomerSheetOpen) return;
  _existingCustomerSheetOpen = true;
  try {
    unawaited(
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(existingCustomerFlowProvider.notifier).open(action),
    );
    await AppActionSheet.show<void>(
      context: context,
      emphasis: BocModalEmphasis.consequential,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => const ExistingCustomerLinkSheet(),
    );
  } finally {
    _existingCustomerSheetOpen = false;
  }
}

/// Opens the sheet once for [action] when Home shows it, unless Home already
/// prompted for it this session. Call from Home's build; the work happens
/// after the frame.
void promptExistingCustomerIfNeeded(
  BuildContext context,
  WidgetRef ref,
  ExistingCustomerAction? homeAction,
) {
  final action = ref
      .read(existingCustomerFlowProvider)
      .effectiveAction(homeAction);
  if (action == null) return;
  // Waits until Home is on screen: its route is on top and, inside the
  // section shell (where hubs stay mounted offstage), the Home tab is the
  // active one. Both lookups depend on their scopes, so Home rebuilds and
  // prompts once it is showing again.
  if (!_homeShowing(context)) return;
  if (ref.read(existingCustomerFlowProvider).promptedAction == action) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    final flow = ref.read(existingCustomerFlowProvider);
    if (flow.promptedAction == action || !_homeShowing(context)) return;
    ref.read(existingCustomerFlowProvider.notifier).markPrompted(action);
    // An open sheet already follows the flow; it just stays.
    if (_existingCustomerSheetOpen) return;
    unawaited(showExistingCustomerLinkSheet(context, action));
  });
}

/// The Home notice that stays while Core still wants the link resolved;
/// tapping it reopens the sheet.
HomeNotice? existingCustomerNotice(
  BuildContext context,
  ExistingCustomerAction? action,
) => switch (action) {
  null => null,
  ExistingCustomerAction.confirmAccounts ||
  ExistingCustomerAction.verifyOtp => HomeNotice(
    icon: IconsaxPlusLinear.bank,
    title: 'Link your BOCTrust accounts',
    tone: ApiStateTone.info,
    actionLabel: 'Continue',
    actionColor: context.bocColors.goldStrong,
    onTap: () => unawaited(showExistingCustomerLinkSheet(context, action)),
  ),
  ExistingCustomerAction.visitBranch => HomeNotice(
    icon: IconsaxPlusLinear.building,
    title: 'Visit a branch to finish setup',
    tone: ApiStateTone.warning,
    onTap: () => unawaited(showExistingCustomerLinkSheet(context, action)),
  ),
};

bool _homeShowing(BuildContext context) =>
    (ModalRoute.of(context)?.isCurrent ?? true) &&
    (currentShellSection(context) ?? AppSection.home) == AppSection.home;

const _otpLength = 6;

/// One sheet for the whole link, switching on the flow's step.
class ExistingCustomerLinkSheet extends ConsumerStatefulWidget {
  const ExistingCustomerLinkSheet({super.key});

  @override
  ConsumerState<ExistingCustomerLinkSheet> createState() =>
      _ExistingCustomerLinkSheetState();
}

class _ExistingCustomerLinkSheetState
    extends ConsumerState<ExistingCustomerLinkSheet> {
  final _codeController = TextEditingController();
  Timer? _resendTimer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_changed);
    _syncResendTimer(ref.read(existingCustomerFlowProvider).resendAvailableAt);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController
      ..removeListener(_changed)
      ..clear()
      ..dispose();
    super.dispose();
  }

  ExistingCustomerFlowController get _flow =>
      ref.read(existingCustomerFlowProvider.notifier);

  Duration _resendLeft(DateTime? availableAt) {
    if (availableAt == null) return Duration.zero;
    final left = availableAt.toUtc().difference(DateTime.now().toUtc());
    return left.isNegative ? Duration.zero : left;
  }

  /// Whole seconds left, rounded up, so a fresh 60 s wait reads "60s".
  static int _wholeSeconds(Duration left) =>
      (left.inMilliseconds + 999) ~/ 1000;

  /// Ticks once a second while a resend is still waiting.
  void _syncResendTimer(DateTime? availableAt) {
    _resendTimer?.cancel();
    _resendTimer = null;
    if (_resendLeft(availableAt) == Duration.zero) return;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() {});
      if (!mounted || _resendLeft(availableAt) == Duration.zero) {
        timer.cancel();
      }
    });
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    _codeController.clear();
    Navigator.of(context).pop();
  }

  void _done() {
    unawaited(ref.read(customerBankAccountsProvider.notifier).load());
    _close();
  }

  Future<void> _notMine() async {
    final confirmed = await AppConfirmSheet.show(
      context,
      emphasis: BocModalEmphasis.consequential,
      title: "These aren't your accounts?",
      message:
          "We'll refer you to a branch to sort this out. You can't link "
          'these accounts in the app after this.',
      confirmLabel: "They aren't mine",
      cancelLabel: 'Go back',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _flow.confirm(false);
  }

  Future<void> _verify() async {
    final code = _codeController.text;
    if (!RegExp('^\\d{$_otpLength}\$').hasMatch(code)) return;
    // The code lives only in the field and the request.
    _codeController.clear();
    await _flow.verify(code);
  }

  Future<void> _copy(String number) async {
    await Clipboard.setData(ClipboardData(text: number));
    if (mounted) ResponseHandler.showSuccess('Account number copied.');
  }

  /// Goes through the KYC tiers screen, which checks contacts and whether a
  /// BVN check is already pending before it opens the capture screen.
  void _verifyBvn() {
    final navigator = Navigator.of(context);
    _close();
    unawaited(navigator.pushNamed(AppRoutes.tierOverview));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      existingCustomerFlowProvider.select((flow) => flow.resendAvailableAt),
      (_, next) => _syncResendTimer(next),
    );
    final flow = ref.watch(existingCustomerFlowProvider);
    if (flow.step == ExistingCustomerStep.closed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            ref.read(existingCustomerFlowProvider).step ==
                ExistingCustomerStep.closed) {
          _close();
        }
      });
    }
    return PopScope(
      canPop: !flow.inFlight,
      child: AnimatedSwitcher(
        duration: BocMotion.normal,
        switchInCurve: BocMotion.curve,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.bottomCenter,
          children: [...previous, ?current],
        ),
        child: KeyedSubtree(
          key: ValueKey(_viewKey(flow.step)),
          child: _sheetFor(flow),
        ),
      ),
    );
  }

  /// Steps that share a screen share a key, so they do not animate.
  static ExistingCustomerStep _viewKey(ExistingCustomerStep step) =>
      switch (step) {
        ExistingCustomerStep.idle ||
        ExistingCustomerStep.closed => ExistingCustomerStep.loading,
        ExistingCustomerStep.unmatched => ExistingCustomerStep.visitBranch,
        _ => step,
      };

  Widget _sheetFor(ExistingCustomerFlowState flow) {
    final colors = context.bocColors;
    final busy = flow.inFlight;
    final notNow = BocTextButton(
      label: 'Not now',
      onPressed: busy ? null : _close,
    );
    switch (flow.step) {
      case ExistingCustomerStep.idle:
      case ExistingCustomerStep.loading:
      case ExistingCustomerStep.closed:
        return AppActionSheet(
          icon: IconsaxPlusLinear.bank,
          iconBackground: colors.goldPale,
          iconColor: colors.goldStrong,
          title: 'Checking your BOCTrust records',
          // Only reachable when nothing is running, so never a dead end.
          footer: busy ? null : notNow,
          child: const ApiLoadingSection(
            label: 'Checking your BOCTrust records',
            compact: true,
          ),
        );
      case ExistingCustomerStep.confirmAccounts:
        return AppActionSheet(
          icon: IconsaxPlusLinear.bank,
          iconBackground: colors.goldPale,
          iconColor: colors.goldStrong,
          title: 'You already bank with BOCTrust',
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                label: 'Yes, link my accounts',
                isLoading: busy,
                onPressed: busy ? null : () => _flow.confirm(true),
              ),
              const SizedBox(height: BocSpace.xs),
              SecondaryButton(
                label: "These aren't mine",
                onPressed: busy ? null : _notMine,
              ),
              const SizedBox(height: BocSpace.xxs),
              notNow,
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _body(
                'We found these accounts under your BVN. Link them to this '
                "app and we'll open your BocFlex under the same profile. "
                "Your existing accounts won't change.",
              ),
              ..._previewTiles(flow),
            ],
          ),
        );
      case ExistingCustomerStep.otp:
        return _otpSheet(flow, notNow);
      case ExistingCustomerStep.linked:
        return _linkedSheet(flow);
      case ExistingCustomerStep.visitBranch:
      case ExistingCustomerStep.unmatched:
        return AppActionSheet(
          icon: IconsaxPlusLinear.building,
          iconBackground: colors.warningContainer,
          iconColor: colors.warningText,
          title: flow.step == ExistingCustomerStep.visitBranch
              ? 'Visit a branch to finish'
              : "We couldn't match your details",
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                label: 'Call support',
                icon: IconsaxPlusLinear.call,
                onPressed: busy
                    ? null
                    : () => openSupportContact(
                        context,
                        Uri(scheme: 'tel', path: supportPhone),
                        'Unable to open your phone app.',
                      ),
              ),
              const SizedBox(height: BocSpace.xxs),
              BocTextButton(label: 'Close', onPressed: busy ? null : _close),
            ],
          ),
          child: const BranchReferralBody(),
        );
      case ExistingCustomerStep.alreadySetUp:
        return AppActionSheet(
          icon: IconsaxPlusLinear.tick_circle,
          iconBackground: colors.successContainer,
          iconColor: colors.success,
          title: 'Your accounts are already set up',
          footer: PrimaryButton(label: 'Done', onPressed: busy ? null : _done),
          child: _body("There's nothing more to do here."),
        );
      case ExistingCustomerStep.verifyBvn:
        return AppActionSheet(
          icon: IconsaxPlusLinear.finger_scan,
          iconBackground: colors.warningContainer,
          iconColor: colors.warningText,
          title: 'Finish verifying your BVN',
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                label: 'Verify BVN',
                onPressed: busy ? null : _verifyBvn,
              ),
              const SizedBox(height: BocSpace.xxs),
              BocTextButton(label: 'Close', onPressed: busy ? null : _close),
            ],
          ),
          child: _body(
            'We need your verified BVN before we can link your accounts.',
          ),
        );
      case ExistingCustomerStep.uncertain:
        return AppActionSheet(
          icon: IconsaxPlusLinear.refresh,
          iconBackground: colors.infoContainer,
          iconColor: colors.info,
          title: "We're still checking",
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                label: 'Check again',
                isLoading: busy,
                onPressed: busy ? null : _flow.recover,
              ),
              const SizedBox(height: BocSpace.xxs),
              notNow,
            ],
          ),
          child: _body(
            'Your request may have gone through. Check again before trying '
            'anything else.',
          ),
        );
    }
  }

  Widget _body(String text) =>
      Text(text, style: Theme.of(context).textTheme.bodyMedium);

  List<Widget> _previewTiles(ExistingCustomerFlowState flow) => [
    for (final account in flow.preview) ...[
      const SizedBox(height: BocSpace.xs),
      ExistingAccountTile(
        productName: account.productName,
        maskedNumber: account.maskedAccountNumber,
        status: account.status,
      ),
    ],
  ];

  Widget _otpSheet(ExistingCustomerFlowState flow, Widget notNow) {
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final busy = flow.inFlight;
    final destination = flow.otpDestination;
    final complete = RegExp(
      '^\\d{$_otpLength}\$',
    ).hasMatch(_codeController.text);
    final resendLeft = _resendLeft(flow.resendAvailableAt);
    final waiting = resendLeft > Duration.zero;
    final resendLabel = destination == null ? 'Send me a code' : 'Resend code';
    final contact = flow.otpChannel?.toLowerCase() == 'email'
        ? 'email'
        : 'phone';
    final (noticeText, noticeColor) = switch (flow.notice) {
      ExistingCustomerNotice.wrongCode => (
        'That code is wrong or has expired',
        colors.errorText,
      ),
      ExistingCustomerNotice.waitToResend => (
        'Please wait before asking for a new code',
        colors.warningText,
      ),
      null => (null, null),
    };

    return AppActionSheet(
      icon: IconsaxPlusLinear.shield_tick,
      iconBackground: colors.bluePale,
      iconColor: colors.blueStrong,
      title: "Confirm it's you",
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PrimaryButton(
            label: 'Verify',
            isLoading: busy,
            onPressed: complete && !busy ? _verify : null,
          ),
          const SizedBox(height: BocSpace.xxs),
          BocTextButton(
            label: waiting
                ? '$resendLabel in ${_wholeSeconds(resendLeft)}s'
                : resendLabel,
            onPressed: busy || waiting ? null : _flow.resend,
          ),
          const SizedBox(height: BocSpace.xxs),
          notNow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _body(
            destination == null
                ? "We'll send a 6-digit code to the phone or email BOCTrust "
                      'has on file.'
                : 'We sent a 6-digit code to the $contact BOCTrust has on '
                      'file: $destination.',
          ),
          const SizedBox(height: BocSpace.md),
          PinInputField(
            pinLength: _otpLength,
            pinCtrl: _codeController,
            autofocus: destination != null,
            isActive: !busy && !_closing,
          ),
          if (flow.otpExpiresAt != null) ...[
            const SizedBox(height: BocSpace.xs),
            OtpExpiryLabel(expiresAt: flow.otpExpiresAt),
          ],
          if (noticeText != null) ...[
            const SizedBox(height: BocSpace.xs),
            Semantics(
              liveRegion: true,
              child: Text(
                noticeText,
                style: theme.textTheme.bodySmall?.copyWith(color: noticeColor),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _linkedSheet(ExistingCustomerFlowState flow) {
    final theme = Theme.of(context);
    final colors = context.bocColors;
    final flexNumber = flow.flexAccountNumber?.trim();
    final hasFlex = flexNumber != null && flexNumber.isNotEmpty;

    return AppActionSheet(
      icon: IconsaxPlusLinear.tick_circle,
      iconBackground: colors.successContainer,
      iconColor: colors.success,
      title: 'Your accounts are linked',
      footer: PrimaryButton(
        label: 'Done',
        onPressed: flow.inFlight ? null : _done,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasFlex)
            Container(
              padding: const EdgeInsets.fromLTRB(
                BocSpace.md,
                BocSpace.sm,
                BocSpace.xxs,
                BocSpace.sm,
              ),
              decoration: BoxDecoration(
                color: colors.flexContainer,
                borderRadius: BorderRadius.circular(BocRadius.sm),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'BocFlex',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.goldStrong,
                            ),
                          ),
                          const SizedBox(height: BocSpace.xxs),
                          // The one full number the link shows: the new
                          // BocFlex account, for the customer to copy.
                          Text(
                            flexNumber,
                            style: theme.textTheme.titleMedium?.figures
                                .copyWith(color: colors.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy account number',
                    onPressed: () => _copy(flexNumber),
                    icon: Icon(
                      IconsaxPlusLinear.copy,
                      size: 20,
                      color: colors.goldStrong,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(BocSpace.sm),
              decoration: BoxDecoration(
                color: colors.warningContainer,
                borderRadius: BorderRadius.circular(BocRadius.sm),
              ),
              child: Row(
                children: [
                  Icon(
                    IconsaxPlusLinear.clock,
                    size: 20,
                    color: colors.warningText,
                  ),
                  const SizedBox(width: BocSpace.xs),
                  Expanded(
                    child: Text(
                      "We're finishing your BocFlex account",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.warningText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (flow.preview.isNotEmpty) ...[
            const SizedBox(height: BocSpace.md),
            Semantics(
              header: true,
              child: Text(
                'Your other BOCTrust accounts',
                style: theme.textTheme.titleSmall,
              ),
            ),
            ..._previewTiles(flow),
          ],
        ],
      ),
    );
  }
}
