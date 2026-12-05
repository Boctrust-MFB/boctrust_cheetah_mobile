/// What a transaction is, read from its narration, for the Home list.
enum HomeTransactionKind {
  charge,
  transfer,
  airtime,
  data,
  bill,
  interest,
  reversal,
  other,
}

// Order matters: the first group with a matching keyword wins, so a
// "RVSL charge" is a reversal and a "transfer fee" is a charge.
const _keywordsByKind = <(HomeTransactionKind, List<String>)>[
  (HomeTransactionKind.reversal, ['reversal', 'rvsl']),
  (
    HomeTransactionKind.charge,
    ['charge', 'fee', 'vat', 'stamp duty', 'sms alert'],
  ),
  (HomeTransactionKind.airtime, ['airtime', 'vtu', 'recharge']),
  (HomeTransactionKind.data, ['data', 'bundle']),
  (
    HomeTransactionKind.bill,
    [
      'bill',
      'dstv',
      'gotv',
      'electric',
      'ikedc',
      'ekedc',
      'startimes',
      'token',
    ],
  ),
  (HomeTransactionKind.interest, ['interest']),
  (HomeTransactionKind.transfer, ['trf', 'transfer', 'nip', 'from', 'to']),
];

/// Whole-word, case-insensitive matchers, so "data" is not found in
/// "update" nor "fee" in "coffee".
final _matchersByKind = [
  for (final (kind, words) in _keywordsByKind)
    (
      kind,
      RegExp(
        '\\b(?:${words.map(RegExp.escape).join('|')})s?\\b',
        caseSensitive: false,
      ),
    ),
];

HomeTransactionKind classifyTransaction(
  String? narration, {
  required bool reversed,
}) {
  if (reversed) return HomeTransactionKind.reversal;
  if (narration == null) return HomeTransactionKind.other;
  for (final (kind, matcher) in _matchersByKind) {
    if (matcher.hasMatch(narration)) return kind;
  }
  return HomeTransactionKind.other;
}

final _trailingGroup = RegExp(r'\(([^()]*)\)\s*$');

/// Drops one trailing parenthesised group that is mostly digits (an account
/// or reference number), e.g. 'Self Service Charge (0200993331…)'.
String cleanNarration(String narration) {
  final match = _trailingGroup.firstMatch(narration);
  if (match != null) {
    final inner = match.group(1)!;
    final digits = RegExp(r'\d').allMatches(inner).length;
    if (inner.isNotEmpty && digits * 2 >= inner.length) {
      final cleaned = narration.substring(0, match.start).trim();
      // A narration that is only the group keeps its text.
      return cleaned.isEmpty ? narration.trim() : cleaned;
    }
  }
  return narration.trim();
}
