import '../model/interbank_models.dart';
import '../model/scan_text_models.dart';
import 'nuban.dart';
import 'scan_bank_matcher.dart';

final _tenDigits = RegExp(r'^\d{10}$');

/// The number to fill from a scan, or why there's none.
typedef ScanPick = ({String? number, bool ambiguous});

/// The one number to fill: the only one read, or the only one beside an
/// "Account number" label. Two equally likely numbers fill nothing, so a
/// recipient is never picked by guesswork.
ScanPick pickScannedNumber(ScanCandidates candidates) {
  final numbers = candidates.accountNumbers.toSet();
  if (numbers.isEmpty) return (number: null, ambiguous: false);
  if (numbers.length == 1) return (number: numbers.single, ambiguous: false);
  final labelled = numbers.where(candidates.labelledNumbers.contains).toList();
  if (labelled.length == 1) return (number: labelled.single, ambiguous: false);
  return (number: null, ambiguous: true);
}

/// Drops numbers the bank named in the same frame would reject: the text
/// names exactly one bank with a known CBN code and its check digit fails,
/// which is almost always a misread digit.
ScanCandidates withoutContradictions(
  ScanCandidates frame,
  List<CommercialBank> banks,
) {
  if (frame.accountNumbers.isEmpty || banks.isEmpty) return frame;
  final match = matchScanBanks(frame.bankTextLines, banks);
  if (match.status != BankMatchStatus.unique) return frame;
  final code = cbnCodeFor(match.candidates.first);
  if (code == null) return frame;
  final kept = [
    for (final n in frame.accountNumbers)
      if (isValidNuban(n, code)) n,
  ];
  if (kept.length == frame.accountNumbers.length) return frame;
  return ScanCandidates(
    accountNumbers: kept,
    bankTextLines: frame.bankTextLines,
    labelledNumbers: frame.labelledNumbers.intersection(kept.toSet()),
  );
}

/// The banks to offer for a number, best first, and the one (if any) that
/// is certain enough to verify without asking.
class ScanBankSuggestions {
  const ScanBankSuggestions(this.banks, {this.sure});

  static const none = ScanBankSuggestions([]);

  final List<CommercialBank> banks;

  /// Named in the scanned text as the only bank, and its check digit (when
  /// known) accepts the number. Name enquiry still confirms it.
  final CommercialBank? sure;
}

/// Wallets and microfinance banks whose numbers often skip NUBAN, so they're
/// offered with every number. Matched against [normalizeBankName].
const _alwaysOffered = ['opay', 'paycom', 'moniepoint', 'palmpay', 'kuda'];

bool _offeredAlways(CommercialBank bank) {
  if (bank.isBoctrust) return true;
  final name = normalizeBankName(bank.name);
  return _alwaysOffered.any(name.startsWith);
}

/// Suggests banks for [accountNumber] from [banks] (the scan's sendable list):
///
/// 1. banks named in [bankTextLines] that the check digit doesn't rule out;
/// 2. banks whose NUBAN check digit accepts the number, alphabetically;
/// 3. BOCTRUST and the big wallets, whose numbers can't be checked.
///
/// Every other bank stays reachable through the full picker.
ScanBankSuggestions suggestScanBanks(
  String accountNumber,
  List<String> bankTextLines,
  List<CommercialBank> banks,
) {
  if (!_tenDigits.hasMatch(accountNumber) || banks.isEmpty) {
    return ScanBankSuggestions.none;
  }
  final match = matchScanBanks(bankTextLines, banks);
  bool fits(CommercialBank bank) {
    final code = cbnCodeFor(bank);
    return code == null || isValidNuban(accountNumber, code);
  }

  final named = [
    if (match.status != BankMatchStatus.none)
      for (final bank in match.candidates)
        if (fits(bank)) bank,
  ];
  final checked = [...nubanBanks(accountNumber, banks)]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final ordered = <CommercialBank>{
    ...named,
    ...checked,
    ...banks.where(_offeredAlways),
  }.toList();
  final first = match.candidates.firstOrNull;
  return ScanBankSuggestions(
    List.unmodifiable(ordered),
    sure:
        match.status == BankMatchStatus.unique &&
            first != null &&
            named.contains(first)
        ? first
        : null,
  );
}
