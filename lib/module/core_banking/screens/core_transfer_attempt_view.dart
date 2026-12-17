import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/feature_capability.dart';
import '../../../app/security/security_catalog.dart';
import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../model/beneficiary_models.dart';
import '../model/core_submission_models.dart';
import '../model/core_transfer_requery_models.dart';
import '../model/interbank_models.dart';
import '../model/intrabank_models.dart';
import '../provider/biometric_transfer_provider.dart';
import '../provider/core_account_providers.dart';
import '../provider/core_payments_providers.dart';
import '../provider/core_transfer_attempt_provider.dart';
import '../service/transaction_authorizer.dart';
import 'biometric_approval_sheet.dart';
import 'core_flow_widgets.dart';
import 'transaction_pin_sheet.dart';
import 'transfer_identity_panel.dart';
import 'transfer_otp_sheet.dart';

/// Starts the reviewed [draft]: initiate, then the PIN sheet (PIN verify),
/// then — only when Core sends an OTP — the OTP sheet (OTP verify), then one
/// bodyless finalize.
///
/// While biometric approval is on, the biometric sheet stands in for the PIN
/// sheet until the customer chooses "Use PIN instead" or biometrics cannot be
/// used for this attempt; an approval sends the saved PIN to the same PIN
/// verification.
///
/// Closing a sheet sends nothing more and releases the attempt. A wrong PIN
/// reopens the PIN sheet on the same initiation; a wrong OTP stays on the OTP
/// sheet. The PIN and OTP live only in local variables and sheet fields.
Future<void> authorizeStagedTransfer(
  BuildContext context,
  WidgetRef ref, {
  required Object draft,
  required TransactionSummary summary,
}) async {
  // Held directly: the screen, and its `ref`, may be gone by the time a
  // reply arrives.
  final notifier = ref.read(coreTransferAttemptProvider.notifier);
  // The route the customer started from names the flow's own permission.
  final id = notifier.beginReview(
    draft,
    flowPermission: routePermissions[ModalRoute.of(context)?.settings.name],
  );
  if (id == null) {
    if (!ref.read(transferAuthorizationReadyProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transfers are not available yet.')),
      );
    }
    return;
  }
  await notifier.initiate(id);
  bool at(CoreTransferPhase phase) =>
      notifier.current?.id == id && notifier.current?.phase == phase;

  String? error;
  String? biometricError;
  // "Use PIN instead", or biometrics stopped working, for this attempt only.
  var usePin = false;
  while (at(CoreTransferPhase.awaitingPin)) {
    // The customer left while it started: release it so it can't block the
    // next transfer. Nothing was finalized, so no money moved.
    if (!context.mounted) return notifier.cancelReview(id);
    if (!usePin) {
      final approval = ref.read(biometricApprovalProvider.notifier);
      if (ref.read(biometricApprovalProvider).phase ==
          BiometricApprovalPhase.hydrating) {
        await approval.hydrate();
        if (!context.mounted) return notifier.cancelReview(id);
      }
      final biometric = ref.read(biometricApprovalProvider);
      if (biometric.enabled) {
        final choice = await collectBiometricApproval(
          context,
          summary,
          presentation: biometric.presentation,
          errorMessage: biometricError,
        );
        if (choice == null || !context.mounted) {
          return notifier.cancelReview(id);
        }
        biometricError = null;
        if (choice == BiometricApprovalChoice.usePin) {
          usePin = true;
          continue;
        }
        // The attempt view shows its verifying state while Core checks the
        // saved PIN; a pass or a stop leaves the PIN step on its own.
        final result = await approval.approve(id);
        // A pass or a stop leaves the PIN step on its own; the loop then
        // finalizes or ends without touching this screen's `ref`.
        if (result == ApprovalResult.passed ||
            result == ApprovalResult.stopped) {
          continue;
        }
        if (!context.mounted) return notifier.cancelReview(id);
        final message = ref.read(biometricApprovalProvider).message;
        switch (result) {
          case ApprovalResult.passed || ApprovalResult.stopped:
            break;
          case ApprovalResult.cancelled:
            biometricError = message;
          case ApprovalResult.unavailable:
            usePin = true;
            error = message ?? biometricUnavailableMessage;
          case ApprovalResult.wiped:
            usePin = true;
            error = biometricTurnedOffMessage;
        }
        continue;
      }
    }
    final needsOtp = notifier.current?.initiation?.needsOtp ?? false;
    final pin = await collectCoreTransactionPin(
      context,
      summary,
      errorMessage: error,
      confirmLabel: needsOtp ? 'Verify PIN' : 'Confirm transfer',
    );
    if (pin == null || !context.mounted) return notifier.cancelReview(id);
    final step = await notifier.verifyPin(id, pin);
    error = step is CheckRetry ? step.message : null;
  }

  if (at(CoreTransferPhase.awaitingOtp)) {
    if (!context.mounted) return notifier.cancelReview(id);
    final verified = await collectTransferOtp(
      context,
      verifyCode: (code) => notifier.verifyOtp(id, code),
      resendCode: () => notifier.resendOtp(id),
    );
    // Closed without a verified code — possibly while a verify is still in
    // flight: release the attempt so it can't block the next transfer. A
    // late reply is dropped; finalize was never sent.
    if (!verified && !at(CoreTransferPhase.settled)) {
      return notifier.cancelReview(id);
    }
  }

  // Core asked for liveness: the attempt view's identity step takes over,
  // and leaving the screen no longer cancels the attempt.
  if (at(CoreTransferPhase.awaitingIdentity)) return;

  if (at(CoreTransferPhase.readyToFinalize)) await notifier.finalize(id);
}

/// Every transfer screen shows the session's current attempt in place of its
/// own steps, so re-entering any transfer flow resumes it. While the PIN or
/// OTP sheet is open, the review stays underneath.
bool showsAttempt(CoreTransferAttempt? attempt) => switch (attempt?.phase) {
  CoreTransferPhase.initiating ||
  CoreTransferPhase.verifyingPin ||
  CoreTransferPhase.awaitingIdentity ||
  CoreTransferPhase.checkingIdentity ||
  CoreTransferPhase.readyToFinalize ||
  CoreTransferPhase.finalizing ||
  CoreTransferPhase.settled => true,
  _ => false,
};

/// The result of a sent transfer, whichever flow sent it.
class CoreTransferAttemptView extends ConsumerStatefulWidget {
  const CoreTransferAttemptView({
    required this.attempt,
    required this.onExit,
    required this.onEditDetails,
    required this.onStartDifferent,
    super.key,
  });

  final CoreTransferAttempt attempt;
  final VoidCallback onExit;

  /// Back to the form with its details kept, after a definite rejection.
  final VoidCallback onEditDetails;

  /// Back to an empty form, after an unresolved transfer is set aside.
  final VoidCallback onStartDifferent;

  @override
  ConsumerState<CoreTransferAttemptView> createState() =>
      _CoreTransferAttemptViewState();
}

class _CoreTransferAttemptViewState
    extends ConsumerState<CoreTransferAttemptView> {
  Timer? _autoCheckTimer;
  int? _checkedAttemptId;
  CoreTransferAttempt get attempt => widget.attempt;

  @override
  void initState() {
    super.initState();
    _schedulePendingCheck();
  }

  @override
  void didUpdateWidget(covariant CoreTransferAttemptView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attempt.id != widget.attempt.id) _checkedAttemptId = null;
    _schedulePendingCheck();
  }

  @override
  void dispose() {
    _autoCheckTimer?.cancel();
    super.dispose();
  }

  void _schedulePendingCheck() {
    final attempt = widget.attempt;
    // An existing live result means the customer already checked. Never
    // poll repeatedly: one automatic check is enough for a new result.
    if (attempt.checking) _checkedAttemptId = attempt.id;
    if (attempt.phase != CoreTransferPhase.settled ||
        attempt.outcome is! AcceptedSubmission ||
        attempt.tracking == null ||
        attempt.live != null ||
        attempt.checkError != null ||
        _checkedAttemptId == attempt.id) {
      _autoCheckTimer?.cancel();
      _autoCheckTimer = null;
      return;
    }
    if (_autoCheckTimer?.isActive ?? false) return;
    _autoCheckTimer = Timer(const Duration(seconds: 1), () {
      _autoCheckTimer = null;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final current = ref.read(coreTransferAttemptProvider).current;
      if (current?.id != widget.attempt.id ||
          current?.phase != CoreTransferPhase.settled ||
          current?.outcome is! AcceptedSubmission ||
          current?.tracking == null ||
          current?.live != null ||
          current?.checking != false) {
        return;
      }
      _checkedAttemptId = current!.id;
      unawaited(
        ref.read(coreTransferAttemptProvider.notifier).check(current.id),
      );
    });
  }

  void _checkNow() {
    _autoCheckTimer?.cancel();
    _autoCheckTimer = null;
    _checkedAttemptId = widget.attempt.id;
    unawaited(
      ref.read(coreTransferAttemptProvider.notifier).check(widget.attempt.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attempt = widget.attempt;
    switch (attempt.phase) {
      case CoreTransferPhase.initiating:
        return const ApiLoadingSection(label: 'Starting your transfer');
      case CoreTransferPhase.verifyingPin:
        return const ApiLoadingSection(label: 'Verifying your PIN');
      case CoreTransferPhase.readyToFinalize || CoreTransferPhase.finalizing:
        return const ApiLoadingSection(label: 'Sending your transfer');
      case CoreTransferPhase.awaitingIdentity ||
          CoreTransferPhase.checkingIdentity:
        return TransferIdentityPanel(attempt: attempt, onExit: widget.onExit);
      case CoreTransferPhase.settled:
        break;
      case _:
        return const ApiLoadingSection(label: 'Checking your details');
    }
    final notifier = ref.read(coreTransferAttemptProvider.notifier);
    final (:amount, :details) = _describe(ref, attempt.draft);
    switch (attempt.outcome) {
      case RejectedSubmission(:final message):
        return TransactionResultView(
          kind: BocStatusKind.failed,
          title: 'Transfer declined',
          message: '$message No money has left your account.',
          amount: amount,
          details: details,
          primaryLabel: 'Change details',
          onPrimary: () {
            notifier.startNewTransfer();
            widget.onEditDetails();
          },
          secondaryLabel: 'Close',
          onSecondary: () {
            notifier.startNewTransfer();
            widget.onExit();
          },
        );
      case AcceptedSubmission(:final ack):
        final reference = ack.displayReference;
        final reason = ack.reason;
        final (kind, title, message) = switch (attempt.liveState) {
          CoreLiveState.completed => (
            BocStatusKind.success,
            'Transfer successful',
            'Your balance will update shortly.',
          ),
          CoreLiveState.failed => (
            BocStatusKind.failed,
            'Transfer failed',
            '${reason ?? 'This transfer did not go through.'} '
                '${reference != null ? 'If your balance changed, contact '
                          'support with the reference below.' : 'If your '
                          'balance changed, contact support with the amount, '
                          'date and recipient.'}',
          ),
          CoreLiveState.reversed => (
            BocStatusKind.failed,
            'Transfer reversed',
            'This transfer was reversed and the money returned to your '
                'account.',
          ),
          CoreLiveState.unknown => (
            BocStatusKind.pending,
            'Transfer not confirmed',
            "We couldn't confirm this transfer. Check your balance before "
                'trying again.',
          ),
          CoreLiveState.pending || null => (
            BocStatusKind.pending,
            'Transfer processing',
            "We're waiting for confirmation. Check your balance shortly "
                'before trying again.',
          ),
        };
        return TransactionResultView(
          kind: kind,
          title: title,
          message: message,
          amount: amount,
          details: [
            ...details,
            if (reference != null) (label: 'Reference', value: reference),
          ],
          extra: [
            ..._checkStatus(ref),
            ..._saveBeneficiary(ref),
            if (attempt.unresolved) ...[
              const SizedBox(height: BocSpace.sm),
              _startDifferent(context, ref),
            ],
          ],
          primaryLabel: 'Done',
          onPrimary: () {
            notifier.startNewTransfer();
            widget.onExit();
          },
        );
      case UnknownSubmission(:final message):
        return TransactionResultView(
          kind: BocStatusKind.pending,
          title: 'Transfer not confirmed',
          message: message,
          amount: amount,
          details: details,
          extra: [_startDifferent(context, ref)],
          primaryLabel: 'Done',
          onPrimary: widget.onExit,
        );
      case null:
        return const SizedBox.shrink();
    }
  }

  /// Check status while the outcome is open; nothing without a tracking
  /// reference, which is never substituted by a receipt reference.
  List<Widget> _checkStatus(WidgetRef ref) {
    if (!attempt.unresolved) return const [];
    if (attempt.tracking == null) {
      return const [
        SizedBox(height: BocSpace.md),
        ApiStateCard(
          title: 'Status unavailable',
          message:
              'No tracking reference was returned, so this transfer cannot '
              'be checked here. Check your balance shortly.',
          tone: ApiStateTone.info,
        ),
      ];
    }
    final error = attempt.checkError;
    return [
      const SizedBox(height: BocSpace.md),
      if (error != null) FieldError(error),
      SecondaryButton(
        label: attempt.live == null && error == null
            ? 'Check status'
            : 'Check again',
        isLoading: attempt.checking,
        onPressed: attempt.checking ? null : _checkNow,
      ),
    ];
  }

  Widget _startDifferent(BuildContext context, WidgetRef ref) => BocTextButton(
    label: 'Start a different transfer',
    onPressed: () async {
      final start = await showDialog<bool>(
        context: context,
        barrierColor: BocStagedFocus.barrierColor(
          BocModalEmphasis.consequential,
        ),
        builder: (dialog) => AlertDialog(
          title: const Text('Start a different transfer?'),
          content: const Text(
            'This transfer may still go through. Check your balance first '
            '— sending it again could pay twice.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('Start anyway'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: const Text('Check balance'),
            ),
          ],
        ),
      );
      if (start == null) return;
      if (!start) {
        unawaited(ref.read(customerBankAccountsProvider.notifier).load());
        widget.onExit();
        return;
      }
      ref
          .read(coreTransferAttemptProvider.notifier)
          .acknowledgeUnresolved(attempt.id);
      widget.onStartDifferent();
    },
  );

  List<Widget> _saveBeneficiary(WidgetRef ref) {
    final draft = attempt.draft;
    if (draft is! InterbankTransferDraft ||
        !ref
            .watch(featureAvailabilityProvider(FeatureCapability.beneficiaries))
            .isAvailable) {
      return const [];
    }
    final saved = (ref.watch(beneficiariesProvider).data ?? const []).any(
      (b) => b.bankCode == draft.bankCode && b.number == draft.accountNumber,
    );
    if (saved) return const [];
    return [
      const SizedBox(height: BocSpace.md),
      SaveBeneficiaryButton(
        body: bankBeneficiaryRequest(
          bankCode: draft.bankCode,
          number: draft.accountNumber,
        ),
      ),
    ];
  }
}

/// Transfers the customer set aside while unresolved, shown above each
/// transfer form so they stay visible and can still be checked.
class SetAsideTransfers extends ConsumerWidget {
  const SetAsideTransfers({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempts = ref.watch(coreTransferAttemptProvider).acknowledged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final attempt in attempts)
          Padding(
            padding: const EdgeInsets.only(bottom: BocSpace.sm),
            child: ApiStateCard(
              title: switch (attempt.live?.state) {
                CoreLiveState.completed => 'Earlier transfer successful',
                CoreLiveState.failed => 'Earlier transfer failed',
                CoreLiveState.reversed => 'Earlier transfer reversed',
                _ => 'Earlier transfer not confirmed',
              },
              message: [
                _describe(ref, attempt.draft).amount ?? '',
                ?attempt.checkError,
              ].where((line) => line.isNotEmpty).join(' · '),
              tone: attempt.unresolved
                  ? ApiStateTone.warning
                  : ApiStateTone.info,
              actionLabel: attempt.unresolved && attempt.tracking != null
                  ? (attempt.checking ? 'Checking…' : 'Check status')
                  : null,
              onAction: attempt.checking
                  ? null
                  : () => ref
                        .read(coreTransferAttemptProvider.notifier)
                        .check(attempt.id),
            ),
          ),
      ],
    );
  }
}

/// Amount and receipt rows for any transfer draft.
({String? amount, List<({String label, String value})> details}) _describe(
  WidgetRef ref,
  Object draft,
) => switch (draft) {
  BoctrustTransferDraft() => (
    amount: nairaFromKobo(draft.amountKobo),
    details: [
      (label: 'Bank', value: 'BOCTRUST'),
      (label: 'Account number', value: maskNumber(draft.toAccountNumber)),
    ],
  ),
  InterbankTransferDraft() => (
    amount: nairaFromKobo(draft.amountKobo),
    details: [
      (label: 'To', value: draft.accountName),
      (label: 'Bank', value: draft.bankName),
      (label: 'Account number', value: draft.accountNumber),
    ],
  ),
  _ => (amount: null, details: const []),
};
