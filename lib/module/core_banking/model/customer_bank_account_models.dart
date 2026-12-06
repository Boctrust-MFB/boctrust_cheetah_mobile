import 'package:equatable/equatable.dart';

import 'core_json.dart';

/// Core product code of the customer's main Flex account.
///
/// The same code the User Service catalogue used for the Flex wallet.
/// The Core contract publishes no example, so an account with any other code
/// is never treated as Flex: a wrong constant shows the balance as
/// unavailable rather than showing another account's balance.
const kFlexProductCode = 'bocFlex';

final _decimal = RegExp(r'^-?\d+(\.\d+)?$');

/// Thousands grouped by commas in threes, as Core formats balances
/// (`"100,000.00"`).
final _groupedDecimal = RegExp(r'^-?\d{1,3}(,\d{3})+(\.\d+)?$');

/// A money value kept as the exact decimal string the server sent, with any
/// thousands commas removed, or null when it is missing or not a decimal
/// string. Never parsed to double.
String? _decimalString(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  if (_decimal.hasMatch(text)) return text;
  if (_groupedDecimal.hasMatch(text)) return text.replaceAll(',', '');
  return null;
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

/// What Core wants the customer to do about an account that already exists
/// at the bank, from `existingCustomer.action`.
enum ExistingCustomerAction {
  confirmAccounts('confirm_accounts'),
  verifyOtp('verify_otp'),
  visitBranch('visit_branch');

  const ExistingCustomerAction(this.wireValue);
  final String wireValue;

  /// Null, missing and unknown values are all null: no prompt.
  static ExistingCustomerAction? parse(Object? value) {
    for (final action in values) {
      if (action.wireValue == value) return action;
    }
    return null;
  }
}

/// An account the customer already holds at the bank, from
/// `existingAccounts`. The schema is not published, so only the product
/// name and a number are required. The number is kept exactly as sent (full
/// or already masked); the UI masks it.
class ExistingBankAccount extends Equatable {
  const ExistingBankAccount({
    required this.productName,
    required this.accountNumber,
    this.status,
    this.productCode,
    this.balance,
    this.tier,
    this.openedOn,
  });

  final String productName;
  final String accountNumber;
  final String? status;
  final String? productCode;

  /// The exact decimal string Core sent; never parsed to double.
  final String? balance;
  final String? tier;

  /// The date the account was opened (UTC midnight), from `dateCreated`.
  final DateTime? openedOn;

  /// [status] read case-insensitively; anything unrecognised is unknown.
  CoreAccountStatus get coreStatus =>
      CoreAccountStatus.parse(status?.toLowerCase());

  /// Whether [accountNumber] is a full Core number rather than a masked one.
  bool get hasFullNumber => isCoreAccountNumber(accountNumber);

  /// ISO 8601 first, then Core's `M/D/YYYY h:mm:ss AM` form. Date only.
  static DateTime? _parseOpenedOn(Object? value) {
    final text = _text(value);
    if (text == null) return null;
    // The ISO date parts as written, before any zone conversion.
    final isoMatch = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:$|[T ])',
    ).firstMatch(text);
    if (isoMatch != null && DateTime.tryParse(text) != null) {
      return _validDate(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
    }
    final match = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(text);
    if (match == null) return null;
    return _validDate(
      int.parse(match.group(3)!),
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
    );
  }

  /// UTC midnight of the date, or null when it would roll over.
  static DateTime? _validDate(int year, int month, int day) {
    final date = DateTime.utc(year, month, day);
    return date.year == year && date.month == month && date.day == day
        ? date
        : null;
  }

  /// A row without a product name or any number is dropped (null).
  static ExistingBankAccount? tryParse(Object? json) {
    if (json is! Map) return null;
    final productName = _text(json['productName']);
    final number =
        _text(json['accountNumber']) ?? _text(json['maskedAccountNumber']);
    if (productName == null || number == null) return null;
    return ExistingBankAccount(
      productName: productName,
      accountNumber: number,
      status: _text(json['status']),
      productCode: _text(json['productCode']),
      balance: _decimalString(json['balance']),
      tier: _text(json['tier']),
      openedOn: _parseOpenedOn(json['dateCreated']),
    );
  }

  @override
  List<Object?> get props => [
    productName,
    accountNumber,
    status,
    productCode,
    balance,
    tier,
    openedOn,
  ];
}

enum CoreAccountStatus {
  active('active'),
  frozen('frozen'),
  closed('closed'),

  /// A status this build does not know. Never treated as usable.
  unknown('unknown');

  const CoreAccountStatus(this.wireValue);
  final String wireValue;

  static CoreAccountStatus parse(Object? value) {
    for (final status in values) {
      if (status != unknown && status.wireValue == value) return status;
    }
    return unknown;
  }
}

/// One of the customer's Core bank accounts.
class CustomerBankAccount extends Equatable {
  const CustomerBankAccount({
    required this.productCode,
    required this.productName,
    required this.accountNumber,
    required this.status,
    this.openedAt,
    this.availableBalance,
    this.ledgerBalance,
  });

  final String productCode;
  final String productName;
  final String accountNumber;
  final CoreAccountStatus status;
  final DateTime? openedAt;

  /// Exact decimal strings in Naira, or null when not published.
  final String? availableBalance;
  final String? ledgerBalance;

  bool get isActive => status == CoreAccountStatus.active;

  /// The account a row describes, or null for a row missing its identity.
  static CustomerBankAccount? tryParse(Object? json) {
    if (json is! Map) return null;
    final productCode = _text(json['productCode']);
    final productName = _text(json['productName']);
    final accountNumber = _text(json['accountNumber']);
    if (productCode == null || productName == null || accountNumber == null) {
      return null;
    }
    final openedAt = json['openedAt'];
    return CustomerBankAccount(
      productCode: productCode,
      productName: productName,
      accountNumber: accountNumber,
      status: CoreAccountStatus.parse(json['status']),
      openedAt: openedAt is String
          ? DateTime.tryParse(openedAt)?.toUtc()
          : null,
      availableBalance: _decimalString(json['availableBalance']),
      ledgerBalance: _decimalString(json['ledgerBalance']),
    );
  }

  @override
  List<Object?> get props => [
    productCode,
    productName,
    accountNumber,
    status,
    openedAt,
    availableBalance,
    ledgerBalance,
  ];
}

/// An active catalogue product the customer has no account for yet.
class MissingBankProduct extends Equatable {
  const MissingBankProduct({
    required this.productCode,
    required this.productName,
  });

  final String productCode;
  final String productName;

  static MissingBankProduct? tryParse(Object? json) {
    if (json is! Map) return null;
    final code = _text(json['productCode']);
    final name = _text(json['productName']);
    if (code == null || name == null) return null;
    return MissingBankProduct(productCode: code, productName: name);
  }

  @override
  List<Object?> get props => [productCode, productName];
}

/// `GET /me/bank-accounts`.
///
/// The numeric `totalAvailableBalance` is deliberately ignored: money is only
/// ever displayed from exact decimal strings.
class CustomerBankAccountsData extends Equatable {
  const CustomerBankAccountsData({
    required this.accounts,
    this.missingProducts = const [],
    this.existingCustomerAction,
    this.existingAccounts,
    this.existingAccountsStale = false,
  });

  factory CustomerBankAccountsData.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Missing bank accounts.');
    final rows = json['products'];
    if (rows is! List) throw const FormatException('Missing products.');
    final parsed = rows
        .map(CustomerBankAccount.tryParse)
        .whereType<CustomerBankAccount>()
        .toList();
    // An account number claimed by two rows is ambiguous; neither is trusted.
    final counts = <String, int>{};
    for (final account in parsed) {
      counts.update(account.accountNumber, (n) => n + 1, ifAbsent: () => 1);
    }
    final missing = json['missingProducts'];
    final existingCustomer = json['existingCustomer'];
    final existing = json['existingAccounts'];
    return CustomerBankAccountsData(
      accounts: List.unmodifiable(
        parsed.where((account) => counts[account.accountNumber] == 1),
      ),
      missingProducts: List.unmodifiable(
        (missing is List ? missing : const [])
            .map(MissingBankProduct.tryParse)
            .whereType<MissingBankProduct>(),
      ),
      existingCustomerAction: existingCustomer is Map
          ? ExistingCustomerAction.parse(existingCustomer['action'])
          : null,
      // An explicit null (or any non-list) means BankOne was unreachable; an
      // absent key means there is nothing to report.
      existingAccounts: !json.containsKey('existingAccounts')
          ? const []
          : existing is List
          ? List.unmodifiable(
              existing
                  .map(ExistingBankAccount.tryParse)
                  .whereType<ExistingBankAccount>(),
            )
          : null,
    );
  }

  final List<CustomerBankAccount> accounts;
  final List<MissingBankProduct> missingProducts;

  /// The step Core wants taken to link an existing bank customer, or null
  /// when there is nothing to prompt.
  final ExistingCustomerAction? existingCustomerAction;

  /// Accounts held at the bank before linking. Null means BankOne could not
  /// be reached; an empty list means there are none.
  final List<ExistingBankAccount>? existingAccounts;

  /// True when [existingAccounts] was kept from an earlier load because this
  /// one could not reach BankOne.
  final bool existingAccountsStale;

  /// This data, keeping [previous]'s linked accounts (marked stale) when this
  /// load has none because BankOne was unreachable.
  CustomerBankAccountsData carryExistingFrom(
    CustomerBankAccountsData? previous,
  ) {
    final kept = previous?.existingAccounts;
    if (existingAccounts != null || kept == null) return this;
    return CustomerBankAccountsData(
      accounts: accounts,
      missingProducts: missingProducts,
      existingCustomerAction: existingCustomerAction,
      existingAccounts: kept,
      existingAccountsStale: true,
    );
  }

  /// The linked account with [accountNumber], only when Core sent its full
  /// number; null otherwise.
  ExistingBankAccount? linkedAccount(String accountNumber) {
    for (final account in existingAccounts ?? const <ExistingBankAccount>[]) {
      if (account.accountNumber == accountNumber && account.hasFullNumber) {
        return account;
      }
    }
    return null;
  }

  /// This data with [account] replacing the row that has its account number;
  /// unchanged when no row matches.
  CustomerBankAccountsData withAccount(CustomerBankAccount account) =>
      CustomerBankAccountsData(
        accounts: List.unmodifiable([
          for (final existing in accounts)
            existing.accountNumber == account.accountNumber
                ? account
                : existing,
        ]),
        missingProducts: missingProducts,
        existingCustomerAction: existingCustomerAction,
        existingAccounts: existingAccounts,
        existingAccountsStale: existingAccountsStale,
      );

  /// The single Flex account in any status, or null when it is absent or
  /// ambiguous. Use for display and history; spending needs
  /// [activeFlexAccount].
  CustomerBankAccount? get flexAccount {
    final flex = accounts
        .where((account) => account.productCode == kFlexProductCode)
        .toList(growable: false);
    return flex.length == 1 ? flex.single : null;
  }

  /// The single active Flex account, or null when it is absent, not active,
  /// or ambiguous.
  CustomerBankAccount? get activeFlexAccount {
    final flex = flexAccount;
    return flex != null && flex.isActive ? flex : null;
  }

  @override
  List<Object?> get props => [
    accounts,
    missingProducts,
    existingCustomerAction,
    existingAccounts,
    existingAccountsStale,
  ];
}
