import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/services.dart';
import '../../account/provider/user_providers.dart';
import '../../home/provider/home_provider.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/customer_bank_account_models.dart';
import '../model/existing_customer_models.dart';
import '../service/core_existing_customer_service.dart';
import 'core_account_providers.dart';

/// Which screen of the existing-customer sheet to show.
enum ExistingCustomerStep {
  /// Nothing started this session.
  idle,
  loading,
  confirmAccounts,
  otp,
  linked,
  visitBranch,
  unmatched,
  alreadySetUp,
  verifyBvn,

  /// The answer was lost or unreadable. Offer "Check again" ([recover]).
  uncertain,

  /// Core already has the customer sorted (a stale prompt for a new
  /// customer). The sheet closes itself with no message.
  closed,
}

/// A short message to show on the current step; cleared by the next action.
enum ExistingCustomerNotice { wrongCode, waitToResend }

/// How long Core makes the customer wait before a new code.
const kExistingCustomerResendDelay = Duration(seconds: 60);

/// Where the existing-customer link stands. It never holds an OTP code.
class ExistingCustomerFlowState extends Equatable {
  const ExistingCustomerFlowState({
    this.step = ExistingCustomerStep.idle,
    this.inFlight = false,
    this.preview = const [],
    this.otpChannel,
    this.otpDestination,
    this.otpExpiresAt,
    this.resendAvailableAt,
    this.flexAccountNumber,
    this.notice,
    this.promptedAction,
  });

  final ExistingCustomerStep step;
  final bool inFlight;

  /// Masked accounts to confirm; kept for the linked screen.
  final List<ExistingAccountPreview> preview;
  final String? otpChannel;

  /// Masked by Core. Null on the code step means no code was sent this
  /// session, so the sheet offers "Send me a code".
  final String? otpDestination;
  final DateTime? otpExpiresAt;
  final DateTime? resendAvailableAt;

  /// The new BocFlex number, when Core gave one.
  final String? flexAccountNumber;
  final ExistingCustomerNotice? notice;

  /// The last action Home prompted for this session, so a reopened Home does
  /// not prompt for the same action again.
  final ExistingCustomerAction? promptedAction;

  /// The action Home should show: Home's own, unless this session's flow has
  /// already moved past it (a code was sent, or the customer was sent to a
  /// branch), so a dismissed sheet reopens where the customer left off. Once
  /// the link is done this session, Home's action is stale until its
  /// accounts refresh lands, so there is nothing to show. A branch referral
  /// from Core always wins over this session's code step.
  ExistingCustomerAction? effectiveAction(ExistingCustomerAction? homeAction) {
    if (homeAction == null) return null;
    return switch (step) {
      ExistingCustomerStep.linked || ExistingCustomerStep.alreadySetUp => null,
      ExistingCustomerStep.visitBranch ||
      ExistingCustomerStep.unmatched => ExistingCustomerAction.visitBranch,
      ExistingCustomerStep.otp
          when otpDestination != null &&
              homeAction != ExistingCustomerAction.visitBranch =>
        ExistingCustomerAction.verifyOtp,
      _ => homeAction,
    };
  }

  ExistingCustomerFlowState copyWith({
    ExistingCustomerStep? step,
    bool? inFlight,
    List<ExistingAccountPreview>? preview,
    String? otpChannel,
    String? otpDestination,
    DateTime? otpExpiresAt,
    DateTime? resendAvailableAt,
    String? flexAccountNumber,
    ExistingCustomerNotice? notice,
    bool clearNotice = false,
    ExistingCustomerAction? promptedAction,
  }) => ExistingCustomerFlowState(
    step: step ?? this.step,
    inFlight: inFlight ?? this.inFlight,
    preview: preview ?? this.preview,
    otpChannel: otpChannel ?? this.otpChannel,
    otpDestination: otpDestination ?? this.otpDestination,
    otpExpiresAt: otpExpiresAt ?? this.otpExpiresAt,
    resendAvailableAt: resendAvailableAt ?? this.resendAvailableAt,
    flexAccountNumber: flexAccountNumber ?? this.flexAccountNumber,
    notice: clearNotice ? null : (notice ?? this.notice),
    promptedAction: promptedAction ?? this.promptedAction,
  );

  @override
  List<Object?> get props => [
    step,
    inFlight,
    preview,
    otpChannel,
    otpDestination,
    otpExpiresAt,
    resendAvailableAt,
    flexAccountNumber,
    notice,
    promptedAction,
  ];
}

final existingCustomerFlowProvider =
    NotifierProvider<ExistingCustomerFlowController, ExistingCustomerFlowState>(
      ExistingCustomerFlowController.new,
    );

enum _Call { lookup, confirm, resend, verify }

/// What a verified reload does when it finds neither a BocFlex nor an action.
enum _Fallback { uncertain, alreadySetUp, closed }

/// Drives the four `/me/existing-customer/*` calls for one session. Each
/// method runs only while nothing else is in flight, and `confirm` and
/// `verify` are sent once per tap and never repeated by the app.
class ExistingCustomerFlowController extends Notifier<ExistingCustomerFlowState>
    with StaleResultGuard<ExistingCustomerFlowState> {
  @override
  ExistingCustomerFlowState build() {
    trackDisposal();
    // A rebuild keeps this object, so old tokens must be dropped by hand.
    beginRequest();
    ref.watch(authSessionProvider.select((session) => session?.userId));
    return const ExistingCustomerFlowState();
  }

  CoreExistingCustomerService get _service =>
      ref.read(coreExistingCustomerServiceProvider);

  /// Records that Home prompted for [action]; sends nothing.
  void markPrompted(ExistingCustomerAction action) =>
      state = state.copyWith(promptedAction: action);

  /// Starts the step for [action]. `confirmAccounts` asks Core; the other two
  /// send nothing, and `verifyOtp` never sends a code by itself.
  Future<void> open(ExistingCustomerAction action) async {
    if (state.inFlight || state.step == _stepFor(action)) return;
    // Already further along this session: never look up again.
    if (action == ExistingCustomerAction.confirmAccounts &&
        (state.step == ExistingCustomerStep.visitBranch ||
            state.step == ExistingCustomerStep.unmatched ||
            (state.step == ExistingCustomerStep.otp &&
                state.otpDestination != null))) {
      return;
    }
    final token = beginRequest();
    await _run(token, () => _enter(token, action));
  }

  /// Answers "are these your accounts?".
  Future<void> confirm(bool mine) async {
    if (state.inFlight || state.step != ExistingCustomerStep.confirmAccounts) {
      return;
    }
    final token = beginRequest();
    await _run(token, () async {
      final outcome = await _service.confirm(confirmed: mine);
      if (!isCurrent(token)) return;
      await _apply(token, outcome, _Call.confirm);
    });
  }

  /// Sends [code] once. The code is used for this request only.
  Future<void> verify(String code) async {
    if (state.inFlight || state.step != ExistingCustomerStep.otp) return;
    final token = beginRequest();
    await _run(token, () async {
      final outcome = await _service.verifyOtp(code);
      if (!isCurrent(token)) return;
      await _apply(token, outcome, _Call.verify);
    });
  }

  /// Asks for a code, or a new one.
  Future<void> resend() async {
    if (state.inFlight || state.step != ExistingCustomerStep.otp) return;
    final token = beginRequest();
    await _run(token, () async {
      final outcome = await _service.resendOtp();
      if (!isCurrent(token)) return;
      await _apply(token, outcome, _Call.resend);
    });
  }

  /// "Check again" after [ExistingCustomerStep.uncertain]. It reads the
  /// accounts and sends nothing else.
  Future<void> recover() async {
    if (state.inFlight || state.step != ExistingCustomerStep.uncertain) return;
    final token = beginRequest();
    await _run(token, () => _reload(token, _Fallback.uncertain, true));
  }

  /// Drops everything, including a late reply.
  void clear() {
    beginRequest();
    state = const ExistingCustomerFlowState();
  }

  static ExistingCustomerStep _stepFor(ExistingCustomerAction action) =>
      switch (action) {
        ExistingCustomerAction.confirmAccounts =>
          ExistingCustomerStep.confirmAccounts,
        ExistingCustomerAction.verifyOtp => ExistingCustomerStep.otp,
        ExistingCustomerAction.visitBranch => ExistingCustomerStep.visitBranch,
      };

  /// Whether this user action already followed an action found by a reload.
  /// A second follow would loop, so it ends in `uncertain`.
  bool _followed = false;

  /// Holds [inFlight] for the whole of [work], reloads included.
  Future<void> _run(int token, Future<void> Function() work) async {
    _followed = false;
    state = state.copyWith(inFlight: true, clearNotice: true);
    try {
      await work();
    } finally {
      if (isCurrent(token)) state = state.copyWith(inFlight: false);
    }
  }

  Future<void> _enter(int token, ExistingCustomerAction action) async {
    switch (action) {
      case ExistingCustomerAction.confirmAccounts:
        state = state.copyWith(step: ExistingCustomerStep.loading);
        final outcome = await _service.lookup(isExistingCustomer: true);
        if (!isCurrent(token)) return;
        await _apply(token, outcome, _Call.lookup);
      case ExistingCustomerAction.verifyOtp:
        state = state.copyWith(step: ExistingCustomerStep.otp);
      case ExistingCustomerAction.visitBranch:
        state = state.copyWith(step: ExistingCustomerStep.visitBranch);
    }
  }

  Future<void> _apply(
    int token,
    ExistingCustomerOutcome outcome,
    _Call call,
  ) async {
    switch (outcome) {
      case ExistingCustomerReply(:final result):
        await _applyResult(token, result);
      case ExistingCustomerWrongCode():
        state = call == _Call.verify
            ? state.copyWith(
                step: ExistingCustomerStep.otp,
                notice: ExistingCustomerNotice.wrongCode,
              )
            : state.copyWith(step: ExistingCustomerStep.uncertain);
      case ExistingCustomerConflict():
        switch (call) {
          case _Call.resend:
            state = state.copyWith(
              step: ExistingCustomerStep.otp,
              notice: ExistingCustomerNotice.waitToResend,
              resendAvailableAt:
                  state.resendAvailableAt ??
                  DateTime.now().add(kExistingCustomerResendDelay),
            );
          case _Call.confirm || _Call.verify:
            // The server step is gone; start again from lookup.
            state = state.copyWith(step: ExistingCustomerStep.loading);
            final next = await _service.lookup(isExistingCustomer: true);
            if (!isCurrent(token)) return;
            await _apply(token, next, _Call.lookup);
          case _Call.lookup:
            state = state.copyWith(step: ExistingCustomerStep.uncertain);
        }
      case ExistingCustomerNoBvn():
        state = state.copyWith(step: ExistingCustomerStep.verifyBvn);
      case ExistingCustomerUncertain():
        state = state.copyWith(step: ExistingCustomerStep.uncertain);
    }
  }

  Future<void> _applyResult(int token, ExistingCustomerResult result) async {
    switch (result.status) {
      case ExistingCustomerStatus.confirmAccounts:
        state = state.copyWith(
          step: ExistingCustomerStep.confirmAccounts,
          preview: result.accounts,
        );
      case ExistingCustomerStatus.otpRequired:
        final now = DateTime.now();
        final expiresIn = result.otpExpiresIn;
        state = ExistingCustomerFlowState(
          step: ExistingCustomerStep.otp,
          inFlight: state.inFlight,
          preview: state.preview,
          otpChannel: result.otpChannel,
          otpDestination: result.otpDestination,
          otpExpiresAt: expiresIn == null ? null : now.add(expiresIn),
          resendAvailableAt: now.add(kExistingCustomerResendDelay),
          flexAccountNumber: state.flexAccountNumber,
          notice: state.notice,
          promptedAction: ExistingCustomerAction.verifyOtp,
        );
      case ExistingCustomerStatus.linked:
        state = state.copyWith(
          step: ExistingCustomerStep.linked,
          flexAccountNumber: result.flexAccountNumber,
        );
        _refreshAfterLink(token, accounts: true);
      case ExistingCustomerStatus.visitBranch:
        state = state.copyWith(
          step: ExistingCustomerStep.visitBranch,
          promptedAction: ExistingCustomerAction.visitBranch,
        );
      case ExistingCustomerStatus.unmatched:
        state = state.copyWith(
          step: ExistingCustomerStep.unmatched,
          promptedAction: ExistingCustomerAction.visitBranch,
        );
      case ExistingCustomerStatus.alreadyOnboarded:
        await _reload(token, _Fallback.alreadySetUp, false);
      case ExistingCustomerStatus.newCustomer:
        // Home showed a stale action. Never offer a new-customer path.
        await _reload(token, _Fallback.closed, true);
    }
  }

  /// Reads the accounts and uses only that read. A failed or stale read
  /// counts as unknown, never as a new customer.
  Future<void> _reload(int token, _Fallback fallback, bool followAction) async {
    state = state.copyWith(step: ExistingCustomerStep.loading);
    final loaded = await ref.read(customerBankAccountsProvider.notifier).load();
    if (!isCurrent(token)) return;
    final data = loaded.data;
    if (data == null || loaded.isError) {
      state = state.copyWith(step: ExistingCustomerStep.uncertain);
      return;
    }
    final flex = data.flexAccount;
    if (flex != null) {
      state = state.copyWith(
        step: ExistingCustomerStep.linked,
        flexAccountNumber: flex.accountNumber,
      );
      _refreshAfterLink(token, accounts: false);
      return;
    }
    final action = data.existingCustomerAction;
    if (followAction && action != null) {
      if (_followed) {
        state = state.copyWith(step: ExistingCustomerStep.uncertain);
        return;
      }
      _followed = true;
      await _enter(token, action);
      return;
    }
    state = state.copyWith(
      step: switch (fallback) {
        _Fallback.uncertain => ExistingCustomerStep.uncertain,
        _Fallback.alreadySetUp => ExistingCustomerStep.alreadySetUp,
        _Fallback.closed => ExistingCustomerStep.closed,
      },
    );
  }

  /// Fire-and-forget refresh of what the link changed.
  void _refreshAfterLink(int token, {required bool accounts}) {
    if (!isCurrent(token)) return;
    if (accounts) {
      unawaited(ref.read(customerBankAccountsProvider.notifier).load());
    }
    unawaited(ref.read(userProfileProvider.notifier).load());
    unawaited(ref.read(userHomeProvider.notifier).load());
  }
}
