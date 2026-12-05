import '../../core_banking/model/core_account_transactions.dart';
import '../../core_banking/model/core_money.dart';

/// What came in and went out of an account over the last 30 days, as Naira
/// decimal strings ready for `formatApiAmount`.
class HomeFlowSummary {
  const HomeFlowSummary({required this.moneyIn, required this.moneyOut});

  final String moneyIn;
  final String moneyOut;
}

final _reversalNarration = RegExp('reversal|rvsl', caseSensitive: false);

/// The exact in/out totals of [rows], or null when they cannot be trusted:
/// the window is not fully read ([total] unknown or not equal to the row
/// count), a row is a reversal, or an amount is unreadable. Every movement
/// counts, own-account and savings moves included.
HomeFlowSummary? summarizeFlows(
  List<CoreAccountTransaction> rows, {
  required int? total,
}) {
  if (total == null || rows.length != total) return null;
  var moneyIn = BigInt.zero;
  var moneyOut = BigInt.zero;
  for (final row in rows) {
    if (row.reversed) return null;
    if (_reversalNarration.hasMatch(row.narration ?? '')) return null;
    final kobo = balanceToKobo(row.amount);
    if (kobo == null) return null;
    switch (row.type) {
      case CoreTransactionType.credit:
        moneyIn += BigInt.parse(kobo);
      case CoreTransactionType.debit:
        moneyOut += BigInt.parse(kobo);
    }
  }
  return HomeFlowSummary(
    moneyIn: koboToNaira(moneyIn.toString()),
    moneyOut: koboToNaira(moneyOut.toString()),
  );
}
