import 'package:flutter/services.dart';

import '../../app_flow/flow_page.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../provider/core_account_providers.dart';

extension BankAccountCopy on FlowPageState {
  /// Copies [accountNumber] only while the session is current and the number
  /// belongs to the customer's loaded Core accounts or linked accounts. True
  /// only once the clipboard holds the number and the same session is still
  /// current.
  Future<bool> copyBankAccountNumber(String accountNumber) async {
    final current = ref.read(customerBankAccountsProvider);
    final session = ref.read(authSessionProvider);
    final data = current.data;
    if (session == null ||
        session.isExpired ||
        data == null ||
        !(data.accounts.any((a) => a.accountNumber == accountNumber) ||
            data.linkedAccount(accountNumber) != null)) {
      return false;
    }
    await Clipboard.setData(ClipboardData(text: accountNumber));
    if (mounted && ref.read(authSessionProvider) == session) {
      showSuccessMessage('Account number copied.');
      return true;
    }
    return false;
  }
}
