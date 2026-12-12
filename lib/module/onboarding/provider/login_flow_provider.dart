import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/auth_navigation_provider.dart';
import '../../../app/bootstrap_provider.dart';
import '../../../app/security/security_access_controller.dart';
import '../../../app/services.dart';
import '../../../helper/device_identity_service.dart';
import '../../../helper/fcm_service.dart';
import '../../../utils/auth_input.dart';
import '../model/auth_enums.dart';
import '../model/auth_flow_models.dart';
import '../model/auth_requests.dart';
import '../model/auth_responses.dart';
import '../model/auth_session.dart';
import '../service/auth_service.dart';
import 'auth_session_provider.dart';
import 'test_otp_provider.dart';

final loginFlowProvider =
    NotifierProvider<LoginFlowNotifier, NotifierState<LoginFlowData>>(
      LoginFlowNotifier.new,
    );

class LoginFlowNotifier extends Notifier<NotifierState<LoginFlowData>> {
  String? _pendingPassword;
  bool _retriedAfterApproval = false;
  bool _newDeviceScreenOpened = false;
  Completer<LoginAttemptResult>? _attempt;
  String _attemptIdentifier = '';

  @override
  NotifierState<LoginFlowData> build() {
    ref.onDispose(() {
      _clearSecrets();
      _finish(LoginAttemptOutcome.cancelled);
    });
    return const NotifierState.idle(data: LoginFlowData());
  }

  /// Resolves once the attempt ends: after session establishment, a terminal
  /// failure, cancellation, or replacement by a newer attempt. New-device
  /// verification keeps it pending.
  Future<LoginAttemptResult> login(String rawIdentifier, String password) {
    final identifier = normalizeIdentifier(rawIdentifier);
    // A newer attempt supersedes one left waiting on new-device verification,
    // so an abandoned OTP step can never lock sign-in.
    if (_attempt != null) {
      ref.read(testOtpProvider.notifier).clear(TestOtpFlow.newDeviceLogin);
      _finish(LoginAttemptOutcome.cancelled);
    }
    final attempt = Completer<LoginAttemptResult>();
    _attempt = attempt;
    _attemptIdentifier = identifier;
    unawaited(_start(identifier, password));
    return attempt.future;
  }

  Future<void> _start(String identifier, String password) async {
    final type = identifierTypeFor(identifier);
    _pendingPassword = password;
    _retriedAfterApproval = false;
    _newDeviceScreenOpened = false;
    final context = LoginFlowData(
      stage: LoginFlowStage.submitting,
      identifier: identifier,
      identifierType: type,
    );
    if (!isValidIdentifier(identifier, type) || password.isEmpty) {
      _clearSecrets();
      state = NotifierState.error(
        'Enter a valid email or Nigerian phone number and password.',
        data: context.copyWith(stage: LoginFlowStage.idle),
      );
      _finish(LoginAttemptOutcome.invalidInput);
      return;
    }
    state = NotifierState.loading(data: context);
    await _submitLogin(context);
  }

  Future<void> _submitLogin(LoginFlowData context) async {
    final attempt = _attempt;
    final password = _pendingPassword;
    if (password == null) {
      _localError('Login credentials are no longer available.');
      _finish(LoginAttemptOutcome.requestFailure);
      return;
    }
    late final String deviceToken;
    try {
      deviceToken = await _deviceTokenFor(context.identifier);
    } catch (_) {
      if (!_isActive(attempt)) return;
      _clearSecrets();
      _localError('Unable to create a secure device identity. Please retry.');
      _finish(LoginAttemptOutcome.deviceIdentityFailure);
      return;
    }
    if (!_isActive(attempt)) return;
    final response = await ref
        .read(authServiceProvider)
        .login(
          LoginRequest(
            identifier: context.identifier,
            password: password,
            deviceToken: deviceToken,
          ),
        );
    if (!_isActive(attempt)) return;

    if (response.errorCode == 'NEW_DEVICE_VERIFICATION_REQUIRED' &&
        !_retriedAfterApproval) {
      if (context.identifierType == IdentifierType.phoneNumber) {
        state = NotifierState.done(
          context.copyWith(stage: LoginFlowStage.choosingNewDeviceChannel),
          message: response.message,
          statusCode: response.statusCode,
        );
        _openNewDeviceScreen();
      } else {
        await _requestNewDeviceOtp(
          context.copyWith(stage: LoginFlowStage.requestingNewDeviceOtp),
          failureContext: context.copyWith(stage: LoginFlowStage.idle),
          clearPasswordOnFailure: true,
        );
      }
      return;
    }

    final dto = response.data;
    if (!response.isDone || dto == null) {
      _clearSecrets();
      state = response.failureWith(
        context.copyWith(stage: LoginFlowStage.idle),
      );
      _finish(
        response.noAuth || response.statusCode == 401
            ? LoginAttemptOutcome.invalidCredentials
            : LoginAttemptOutcome.requestFailure,
      );
      return;
    }
    await _establishSession(dto, context);
  }

  Future<void> chooseNewDeviceChannel(PhoneVerificationChannel channel) async {
    final context = state.data;
    if (context == null ||
        context.stage != LoginFlowStage.choosingNewDeviceChannel) {
      _localError('A delivery channel cannot be selected from this step.');
      return;
    }
    await _requestNewDeviceOtp(
      context.copyWith(
        stage: LoginFlowStage.requestingNewDeviceOtp,
        phoneVerificationChannel: channel,
      ),
      failureContext: context,
    );
  }

  Future<void> resendNewDeviceOtp() async {
    final context = state.data;
    if (context == null ||
        context.stage != LoginFlowStage.awaitingNewDeviceOtp) {
      _localError('A new-device code cannot be resent from this step.');
      return;
    }
    await _requestNewDeviceOtp(
      context.copyWith(stage: LoginFlowStage.requestingNewDeviceOtp),
      failureContext: context,
    );
  }

  Future<void> _requestNewDeviceOtp(
    LoginFlowData context, {
    required LoginFlowData failureContext,
    bool clearPasswordOnFailure = false,
  }) async {
    final attempt = _attempt;
    // The OTP endpoint is shared with signup, so this flow's own switch is
    // checked here: signup being on must not issue a new-device code.
    if (!ref.read(securityAccessProvider).allows('auth.login.newDeviceOtp')) {
      state = NotifierState.error(securityDeniedMessage, data: failureContext);
      if (clearPasswordOnFailure) {
        _clearSecrets();
        _finish(LoginAttemptOutcome.requestFailure);
      }
      return;
    }
    state = NotifierState.loading(data: context);
    final request = context.identifierType == IdentifierType.phoneNumber
        ? RequestOtpRequest.phone(
            context.identifier,
            OtpPurpose.newDeviceLogin,
            context.phoneVerificationChannel!,
          )
        : RequestOtpRequest.email(
            context.identifier,
            OtpPurpose.newDeviceLogin,
          );
    final response = await ref.read(authServiceProvider).requestOtp(request);
    if (!_isActive(attempt)) return;
    final dto = response.data;
    if (!response.isDone || dto == null) {
      state = response.failureWith(failureContext);
      // Without the password the attempt cannot continue.
      if (clearPasswordOnFailure) {
        _clearSecrets();
        _finish(LoginAttemptOutcome.requestFailure);
      }
      return;
    }
    ref
        .read(testOtpProvider.notifier)
        .show(TestOtpFlow.newDeviceLogin, dto.otp);
    state = NotifierState.done(
      context.copyWith(
        stage: LoginFlowStage.awaitingNewDeviceOtp,
        verificationId: dto.otp.verificationId,
        otpExpiresAt: dto.otp.expiresAt,
      ),
      message: response.message,
      statusCode: response.statusCode,
      meta: response.meta,
    );
    _openNewDeviceScreen();
  }

  Future<void> verifyNewDevice(String otpCode) async {
    final context = state.data;
    if (context == null ||
        context.stage != LoginFlowStage.awaitingNewDeviceOtp ||
        _retriedAfterApproval) {
      _localError('New-device verification cannot run from this step.');
      return;
    }
    if (!isValidOtpCode(otpCode)) {
      _localError('Enter a valid 6-digit code.');
      return;
    }
    final attempt = _attempt;
    ref.read(testOtpProvider.notifier).clear(TestOtpFlow.newDeviceLogin);
    state = NotifierState.loading(
      data: context.copyWith(stage: LoginFlowStage.verifyingNewDevice),
    );
    late final String deviceToken;
    try {
      deviceToken = await _deviceTokenFor(context.identifier);
    } catch (_) {
      if (!_isActive(attempt)) return;
      state = NotifierState.error(
        'Unable to read the secure device identity. Please retry.',
        data: context,
      );
      return;
    }
    String? fcmToken;
    try {
      fcmToken = await ref.read(fcmServiceProvider).getToken();
    } catch (_) {
      fcmToken = null;
    }
    if (!_isActive(attempt)) return;
    final response = await ref
        .read(authServiceProvider)
        .verifyNewDevice(
          VerifyNewDeviceRequest(
            identifier: context.identifier,
            otpCode: otpCode,
            deviceToken: deviceToken,
            fcmToken: fcmToken,
          ),
        );
    if (!_isActive(attempt)) return;
    if (!response.isDone) {
      state = response.failureWith(context);
      return;
    }
    _retriedAfterApproval = true;
    final retryContext = context.copyWith(
      stage: LoginFlowStage.retryingAfterDeviceApproval,
    );
    state = NotifierState.loading(data: retryContext);
    await _submitLogin(retryContext);
  }

  /// Always this phone's own token: no Remote Config value can stand in for
  /// it, so new-device verification applies to every account.
  Future<String> _deviceTokenFor(String identifier) =>
      ref.read(deviceIdentityServiceProvider).getOrCreate();

  Future<void> _establishSession(LoginData dto, LoginFlowData context) async {
    final attempt = _attempt;
    if (dto.expiresInSeconds <= 0 ||
        dto.user.identifierType == IdentifierType.unknown) {
      _clearSecrets();
      _localError('The login session returned by the server was invalid.');
      _finish(LoginAttemptOutcome.requestFailure);
      return;
    }
    final expiresAt = DateTime.now().toUtc().add(
      Duration(milliseconds: (dto.expiresInSeconds * 1000).round()),
    );
    final established = await ref
        .read(authSessionProvider.notifier)
        .establish(
          AuthSession(
            accessToken: dto.accessToken,
            expiresAt: expiresAt,
            userId: dto.user.userId,
            email: dto.user.email,
            phoneNumber: dto.user.phoneNumber,
            identifierType: dto.user.identifierType,
          ),
        );
    // Cancelled while the session was being saved: undo it rather than sign
    // in from an attempt the user has already abandoned.
    if (!_isActive(attempt)) {
      if (established) await ref.read(authSessionProvider.notifier).clear();
      return;
    }
    if (!established) {
      _clearSecrets();
      _localError('Unable to save your login session. Please try again.');
      _finish(LoginAttemptOutcome.requestFailure);
      return;
    }

    _clearSecrets();
    state = NotifierState.done(
      context.copyWith(stage: LoginFlowStage.completed),
    );
    try {
      await ref.read(startupGateProvider.notifier).startAfterLogin();
    } finally {
      _finish(LoginAttemptOutcome.completed);
    }
  }

  void cancel() {
    _clearSecrets();
    _finish(LoginAttemptOutcome.cancelled);
    ref.read(testOtpProvider.notifier).clear(TestOtpFlow.newDeviceLogin);
    _newDeviceScreenOpened = false;
    state = const NotifierState.idle(data: LoginFlowData());
  }

  void _openNewDeviceScreen() {
    if (_newDeviceScreenOpened) return;
    final alreadyQueued = ref
        .read(authNavigationProvider)
        .any((intent) => intent.destination == AuthDestination.newDeviceOtp);
    _newDeviceScreenOpened = true;
    if (alreadyQueued) return;
    ref
        .read(authNavigationProvider.notifier)
        .publish(AuthDestination.newDeviceOtp, mode: AuthNavigationMode.push);
  }

  void _localError(String message) {
    state = NotifierState.error(message, data: state.data);
  }

  /// Whether [attempt] is still the one in progress. A cancelled or replaced
  /// attempt stops at its next await and writes nothing.
  bool _isActive(Completer<LoginAttemptResult>? attempt) =>
      attempt != null && identical(_attempt, attempt);

  void _clearSecrets() {
    _pendingPassword = null;
  }

  /// Resolves the active attempt exactly once; later calls are ignored.
  void _finish(LoginAttemptOutcome outcome) {
    final attempt = _attempt;
    if (attempt == null) return;
    _attempt = null;
    final message =
        outcome == LoginAttemptOutcome.completed ||
            outcome == LoginAttemptOutcome.cancelled
        ? null
        : state.message;
    attempt.complete(
      LoginAttemptResult(
        outcome: outcome,
        identifier: _attemptIdentifier,
        message: message,
      ),
    );
  }
}
