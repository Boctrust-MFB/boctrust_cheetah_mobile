import 'package:equatable/equatable.dart';

/// An amount the customer typed, checked without floating point.
sealed class MoneyInput extends Equatable {
  const MoneyInput();
}

/// [minorUnits] is what Core expects: integer Kobo for transfers and
/// withdrawals, or a two-decimal Naira string for bill payments.
final class ValidMoney extends MoneyInput {
  const ValidMoney(this.minorUnits);
  final String minorUnits;

  @override
  List<Object?> get props => [minorUnits];
}

final class InvalidMoney extends MoneyInput {
  const InvalidMoney(this.message);
  final String message;

  @override
  List<Object?> get props => [message];
}

final _amount = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

/// The amount in Kobo, or null when [text] is not a plain positive Naira
/// amount with at most two decimals. Accepts a leading ₦, spaces and
/// thousands separators.
BigInt? _kobo(String text) {
  final cleaned = text.replaceAll(RegExp(r'[₦,\s]'), '');
  final match = _amount.firstMatch(cleaned);
  if (match == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0');
  final kobo =
      BigInt.parse(match.group(1)!) * BigInt.from(100) + BigInt.parse(fraction);
  return kobo > BigInt.zero ? kobo : null;
}

const _invalidAmount = InvalidMoney('Enter a valid amount.');
const _overLimit = InvalidMoney('This amount exceeds your limit.');

/// Naira text → integer Kobo string, for transfers and withdrawals.
/// [maxKobo] is the inclusive upper bound, also in Kobo; [tooHigh] replaces
/// the message shown above it, e.g. when the bound is a balance.
MoneyInput parseNairaToKobo(
  String text, {
  required String maxKobo,
  String? tooHigh,
}) {
  final kobo = _kobo(text);
  if (kobo == null) return _invalidAmount;
  if (kobo > BigInt.parse(maxKobo)) {
    return tooHigh == null ? _overLimit : InvalidMoney(tooHigh);
  }
  return ValidMoney(kobo.toString());
}

/// Naira text → two-decimal Naira string, for bill payments. [maxKobo] is
/// the inclusive upper bound in Kobo; [tooHigh] as in [parseNairaToKobo].
MoneyInput parseNairaAmount(
  String text, {
  required String maxKobo,
  String? tooHigh,
}) {
  final kobo = parseNairaToKobo(text, maxKobo: maxKobo, tooHigh: tooHigh);
  return switch (kobo) {
    ValidMoney(:final minorUnits) => ValidMoney(koboToNaira(minorUnits)),
    InvalidMoney() => kobo,
  };
}

/// Integer Kobo string → two-decimal Naira string (`'5'` → `'0.05'`).
String koboToNaira(String kobo) {
  final digits = kobo.padLeft(3, '0');
  return '${BigInt.parse(digits.substring(0, digits.length - 2))}.'
      '${digits.substring(digits.length - 2)}';
}

final _decimal = RegExp(r'^(\d+)(?:\.(\d+))?$');

/// A server decimal Naira balance (e.g. `2500.0000`) as whole Kobo, rounded
/// down so a limit derived from it is never above the real balance. Null when
/// the balance is missing or not a plain non-negative decimal.
String? balanceToKobo(String? amount) {
  final match = _decimal.firstMatch(amount?.trim() ?? '');
  if (match == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0').substring(0, 2);
  return (BigInt.parse(match.group(1)!) * BigInt.from(100) +
          BigInt.parse(fraction))
      .toString();
}
