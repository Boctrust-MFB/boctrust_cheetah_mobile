import 'package:flutter/services.dart';

import '../../app_flow/flow_page.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/user_home_model.dart';
import '../provider/home_provider.dart';

extension FundingAccountCopy on FlowPageState {
  /// Copies the funding account number only while the session and the Home
  /// data it came from are still current. True only once the clipboard
  /// holds the number and the same session is still current.
  Future<bool> copyFundingAccountNumber(
    DedicatedVirtualAccountData account,
  ) async {
    final current = ref.read(userHomeProvider);
    final session = ref.read(authSessionProvider);
    final number = account.accountNumber?.trim();
    if (number == null ||
        session == null ||
        session.isExpired ||
        !current.isDone ||
        current.data?.dedicatedVirtualAccount != account) {
      return false;
    }
    await Clipboard.setData(ClipboardData(text: number));
    if (mounted && ref.read(authSessionProvider) == session) {
      showSuccessMessage('Account number copied.');
      return true;
    }
    return false;
  }
}
