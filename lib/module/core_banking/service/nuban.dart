import '../model/interbank_models.dart';

/// An institution whose CBN NUBAN code is known, with the names Core's bank
/// list and printed account details use for it.
///
/// Core's bank list carries NIP codes, not CBN codes, and nothing maps one
/// to the other, so banks are matched to this list by name ([cbnCodeFor]).
///
/// Source: the commercial, merchant and non-interest bank codes in the CBN
/// NUBAN scheme (compiled December 2026). Microfinance banks and mobile-money
/// operators are left out: their codes are not reliably published and many
/// of their account numbers don't follow NUBAN. Add rows as codes are
/// confirmed against a real account.
class CbnInstitution {
  const CbnInstitution(this.code, this.names);

  /// Three digits for commercial banks; six for other institutions.
  final String code;

  /// The official name first, then other names in use.
  final List<String> names;
}

const cbnInstitutions = <CbnInstitution>[
  CbnInstitution('044', ['Access Bank', 'Access Bank Diamond']),
  CbnInstitution('023', ['Citibank Nigeria', 'Citi Bank', 'Citibank']),
  CbnInstitution('063', ['Diamond Bank']),
  CbnInstitution('050', ['Ecobank Nigeria', 'Ecobank Bank', 'Ecobank']),
  CbnInstitution('084', ['Enterprise Bank']),
  CbnInstitution('070', ['Fidelity Bank']),
  CbnInstitution('011', [
    'First Bank of Nigeria',
    'First Bank',
    'FirstBank',
    'FBN',
  ]),
  CbnInstitution('214', ['First City Monument Bank', 'FCMB']),
  CbnInstitution('058', ['Guaranty Trust Bank', 'GTBank', 'GTB', 'GTCO']),
  CbnInstitution('030', ['Heritage Bank']),
  CbnInstitution('301', ['Jaiz Bank']),
  CbnInstitution('082', ['Keystone Bank']),
  CbnInstitution('076', ['Polaris Bank', 'Skye Bank']),
  CbnInstitution('101', ['Providus Bank']),
  CbnInstitution('221', [
    'Stanbic IBTC Bank',
    'StanbicIBTC Bank',
    'Stanbic IBTC',
  ]),
  CbnInstitution('068', ['Standard Chartered Bank', 'Standard Chartered']),
  CbnInstitution('232', ['Sterling Bank']),
  CbnInstitution('100', ['SunTrust Bank']),
  CbnInstitution('032', ['Union Bank of Nigeria', 'Union Bank']),
  CbnInstitution('033', ['United Bank for Africa', 'UBA']),
  CbnInstitution('215', ['Unity Bank']),
  CbnInstitution('035', ['Wema Bank', 'ALAT by Wema']),
  CbnInstitution('057', ['Zenith Bank']),
  CbnInstitution('102', ['Titan Trust Bank']),
  CbnInstitution('103', ['Globus Bank']),
  CbnInstitution('104', ['Parallex Bank']),
  CbnInstitution('105', ['PremiumTrust Bank', 'Premium Trust Bank']),
  CbnInstitution('106', ['Signature Bank']),
  CbnInstitution('107', ['Optimus Bank']),
  CbnInstitution('302', ['TAJ Bank', 'TAJBank']),
  CbnInstitution('303', ['Lotus Bank']),
  CbnInstitution('501', ['FSDH Merchant Bank']),
  CbnInstitution('502', ['Rand Merchant Bank']),
  CbnInstitution('559', ['Coronation Merchant Bank']),
];

final _filler = RegExp(r'\b(plc|limited|ltd|of nigeria|nigeria|bank)\b');
final _microfinance = RegExp(
  r'\b(microfinance bank|microfinance|mfbank|mfb)\b',
);
final _notAlnum = RegExp('[^a-z0-9]');

/// Lowercase letters and digits only, without "plc", "bank" and similar
/// filler: "ZENITH BANK PLC" → "zenith". Words that tell institutions apart
/// stay: "FCMB MFB" → "fcmbmfb", so it is never taken for FCMB itself.
String normalizeBankName(String name) => name
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(_microfinance, ' mfb ')
    .replaceAll(_filler, ' ')
    .replaceAll(_notAlnum, '');

final Map<String, String?> _codeByName = () {
  final map = <String, String?>{};
  for (final institution in cbnInstitutions) {
    for (final name in institution.names) {
      final key = normalizeBankName(name);
      if (key.isEmpty) continue;
      // A name shared by two institutions identifies neither.
      map[key] = map.containsKey(key) && map[key] != institution.code
          ? null
          : institution.code;
    }
  }
  return map;
}();

/// The CBN code for [bank], matched by exact normalised name. Null when the
/// name is unknown or ambiguous: a near match is never treated as the bank.
String? cbnCodeFor(CommercialBank bank) =>
    _codeByName[normalizeBankName(bank.name)];

final _tenDigits = RegExp(r'^\d{10}$');
final _institutionCode = RegExp(r'^\d{3}$|^\d{6}$');

/// Whether [accountNumber] is a valid NUBAN for the institution [cbnCode].
///
/// CBN's NUBAN standard (revised 2020): the institution code is six digits
/// (three-digit bank codes padded with zeros). The code and the first nine
/// account digits are weighted 3,7,3,3,7,3… and the tenth digit is
/// `(10 − sum mod 10) mod 10`. Padding adds nothing to the sum.
bool isValidNuban(String accountNumber, String cbnCode) {
  if (!_tenDigits.hasMatch(accountNumber) ||
      !_institutionCode.hasMatch(cbnCode)) {
    return false;
  }
  final digits = '${cbnCode.padLeft(6, '0')}${accountNumber.substring(0, 9)}';
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    sum += (digits.codeUnitAt(i) - 48) * const [3, 7, 3][i % 3];
  }
  return (10 - sum % 10) % 10 == accountNumber.codeUnitAt(9) - 48;
}

/// The banks in [banks] with a known CBN code whose check digit accepts
/// [accountNumber], in list order. Empty for anything but ten digits.
List<CommercialBank> nubanBanks(
  String accountNumber,
  List<CommercialBank> banks,
) {
  if (!_tenDigits.hasMatch(accountNumber)) return const [];
  return [
    for (final bank in banks)
      if (cbnCodeFor(bank) case final code?)
        if (isValidNuban(accountNumber, code)) bank,
  ];
}

/// Whether [accountNumber] passes the check digit of any known bank.
bool passesAnyNuban(String accountNumber) =>
    _tenDigits.hasMatch(accountNumber) &&
    cbnInstitutions.any((i) => isValidNuban(accountNumber, i.code));
