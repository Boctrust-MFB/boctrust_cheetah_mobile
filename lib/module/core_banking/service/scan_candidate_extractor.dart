import '../model/scan_text_models.dart';
import 'nuban.dart';

const _accountLength = 10;

// A token of digits and the letters OCR confuses with them, not attached to
// other letters or digits.
final _token = RegExp(r'(?<![A-Za-z0-9|])[0-9OoIl|]+(?![A-Za-z0-9|])');
final _lookAlikes = RegExp(r'[OoIl|]');
final _separators = RegExp(r'^[ \-]+$');
final _digitRun = RegExp(r'\d+');
final _spaces = RegExp(r'\s+');

/// Lines naming a phone number: their digits are never an account number.
final _phoneLabel = RegExp(
  r'\b(phone|tel|telephone|mobile|whatsapp|call|contact|hotline|customer care)\b',
  caseSensitive: false,
);

/// An "Account number" label, on the number's line or the one above it.
final _accountLabel = RegExp(
  r'\b(account|acct|acc|a/c|nuban)\b',
  caseSensitive: false,
);

/// Pulls ten-digit account numbers and bank-name text out of OCR lines.
///
/// When [region] is given, only lines whose centre falls inside it count, so
/// text around the scan frame (a receipt's footer, a phone number on a sign)
/// is ignored. Phone-labelled lines are skipped. Letters OCR mistakes for
/// digits (`O`→`0`, `I`/`l`→`1`) are corrected only when the corrected
/// number passes a bank's NUBAN check digit.
ScanCandidates extractScanCandidates(
  List<RecognizedLine> lines, {
  ScanTextBox? region,
}) {
  final ordered =
      [
        for (final line in lines)
          if (region == null || _centreIn(line.box, region)) line,
      ]..sort((a, b) {
        final byTop = a.box.top.compareTo(b.box.top);
        return byTop != 0 ? byTop : a.box.left.compareTo(b.box.left);
      });

  final accounts = <String>{};
  final labelled = <String>{};
  final bankText = <String>[];
  for (final (i, line) in ordered.indexed) {
    final text = line.text;
    if (!_phoneLabel.hasMatch(text)) {
      final nearLabel =
          _accountLabel.hasMatch(text) ||
          (i > 0 && _accountLabel.hasMatch(ordered[i - 1].text));
      for (final number in _accountsIn(text)) {
        accounts.add(number);
        if (nearLabel) labelled.add(number);
      }
    }
    final words = text.replaceAll(_digitRun, ' ').replaceAll(_spaces, ' ');
    if (words.trim().isNotEmpty) bankText.add(words.trim());
  }
  return ScanCandidates(
    accountNumbers: List.unmodifiable(accounts),
    bankTextLines: List.unmodifiable(bankText),
    labelledNumbers: Set.unmodifiable(labelled),
  );
}

bool _centreIn(ScanTextBox box, ScanTextBox region) {
  final x = box.left + box.width / 2;
  final y = box.top + box.height / 2;
  return x >= region.left &&
      x <= region.left + region.width &&
      y >= region.top &&
      y <= region.top + region.height;
}

Iterable<String> _accountsIn(String text) sync* {
  final runs = <({StringBuffer digits, bool corrected})>[];
  var previousEnd = -1;
  for (final match in _token.allMatches(text)) {
    final token = match[0]!;
    final letters = _lookAlikes.allMatches(token).length;
    // Only a token with real digits and at most two look-alikes is a number.
    if (letters > 2 || letters == token.length) {
      previousEnd = -1;
      continue;
    }
    final joined =
        previousEnd >= 0 &&
        _separators.hasMatch(text.substring(previousEnd, match.start));
    if (!joined) runs.add((digits: StringBuffer(), corrected: false));
    if (letters > 0 && !runs.last.corrected) {
      runs.last = (digits: runs.last.digits, corrected: true);
    }
    runs.last.digits.write(
      token.replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp(r'[Il|]'), '1'),
    );
    previousEnd = match.end;
  }
  for (final run in runs) {
    final number = run.digits.toString();
    if (number.length != _accountLength) continue;
    if (run.corrected && !passesAnyNuban(number)) continue;
    yield number;
  }
}
