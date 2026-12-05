import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/core_api_endpoints.dart';
import '../../../app/core_network.dart';
import '../../../app/error_reporting.dart';
import '../../../app/interceptors.dart';
import '../../../app/network.dart';
import '../../../app/services.dart';
import '../model/existing_customer_models.dart';

final coreExistingCustomerServiceProvider =
    Provider<CoreExistingCustomerService>(
      (ref) => CoreExistingCustomerService(ref.watch(coreApiServiceProvider)),
    );

enum _Call { lookup, confirm, resend, verify }

/// The four `/me/existing-customer/*` writes. Each sends exactly one POST
/// and never retries; the app sends no BVN, phone or account number.
class CoreExistingCustomerService {
  const CoreExistingCustomerService(this._api);
  final ApiService? _api;

  static const _lookupLabel = ApiCallLabel(
    feature: 'existing_customer',
    action: 'lookup',
    stage: 'submit',
    endpoint: CoreApiEndpoints.existingCustomerLookup,
  );
  static const _confirmLabel = ApiCallLabel(
    feature: 'existing_customer',
    action: 'confirm',
    stage: 'submit',
    endpoint: CoreApiEndpoints.existingCustomerConfirm,
  );
  static const _resendLabel = ApiCallLabel(
    feature: 'existing_customer',
    action: 'resend_otp',
    stage: 'submit',
    endpoint: CoreApiEndpoints.existingCustomerOtpResend,
  );
  static const _verifyLabel = ApiCallLabel(
    feature: 'existing_customer',
    action: 'verify_otp',
    stage: 'submit',
    endpoint: CoreApiEndpoints.existingCustomerOtpVerify,
  );

  Future<ExistingCustomerOutcome> lookup({required bool isExistingCustomer}) =>
      _write(
        _Call.lookup,
        CoreApiEndpoints.existingCustomerLookup,
        _lookupLabel,
        {'isExistingCustomer': isExistingCustomer},
      );

  Future<ExistingCustomerOutcome> confirm({required bool confirmed}) => _write(
    _Call.confirm,
    CoreApiEndpoints.existingCustomerConfirm,
    _confirmLabel,
    {'confirmed': confirmed},
  );

  Future<ExistingCustomerOutcome> resendOtp() => _write(
    _Call.resend,
    CoreApiEndpoints.existingCustomerOtpResend,
    _resendLabel,
    null,
  );

  /// The code goes only in this request's body.
  Future<ExistingCustomerOutcome> verifyOtp(String otpCode) => _write(
    _Call.verify,
    CoreApiEndpoints.existingCustomerOtpVerify,
    _verifyLabel,
    {'otpCode': otpCode},
  );

  /// The paths carry no identifier, but the template is still passed so
  /// production logs never show a request body (or the OTP code). Debug and
  /// staging builds log everything, including the body and the token.
  Future<ExistingCustomerOutcome> _write(
    _Call call,
    String path,
    ApiCallLabel label,
    Map<String, Object?>? body,
  ) async {
    final api = _api;
    if (api == null) return const ExistingCustomerUncertain();
    final response = await api.postData<ExistingCustomerResult>(
      path,
      data: body,
      parser: (json) =>
          ExistingCustomerResult.tryParse(json) ??
          (throw const FormatException('Invalid existing-customer reply.')),
      requestExtra: {
        LoggingInterceptor.privacySensitivePathKey: path,
        apiCallLabelKey: label,
      },
    );
    return _outcomeFor(response, call);
  }

  static ExistingCustomerOutcome _outcomeFor(
    ServiceResponse<ExistingCustomerResult> response,
    _Call call,
  ) {
    final data = response.data;
    if (response.status == ServiceStatus.success && data != null) {
      return ExistingCustomerReply(data);
    }
    // A 401 the client produced for an expired session was never sent.
    if (response.errorCode == kLocalSessionExpiredCode) {
      return const ExistingCustomerUncertain();
    }
    return switch ((response.statusCode, call)) {
      (400, _Call.lookup) => const ExistingCustomerNoBvn(),
      (400, _Call.verify) => const ExistingCustomerWrongCode(),
      (409, _) => const ExistingCustomerConflict(),
      _ => const ExistingCustomerUncertain(),
    };
  }
}
