import 'package:equatable/equatable.dart';

Map<String, Object?> _map(Object? value) =>
    Map<String, Object?>.from(value! as Map);

/// Whether the account, or only transactions, are restricted, and why.
class UserRestrictionsData extends Equatable {
  const UserRestrictionsData({
    required this.isAccountRestricted,
    required this.isTransactionRestricted,
    this.accountStatus,
    this.accountReason,
    this.lockedUntil,
    this.transactionStatus,
    this.transactionReason,
  });

  factory UserRestrictionsData.fromJson(Object? value) {
    final json = _map(value);
    final account = _map(json['account']);
    final transaction = _map(json['transaction']);
    final locked = account['lockedUntil'] as String?;
    return UserRestrictionsData(
      isAccountRestricted: json['isAccountRestricted']! as bool,
      isTransactionRestricted: json['isTransactionRestricted']! as bool,
      accountStatus: account['restrictionType'] as String?,
      accountReason: account['reason'] as String?,
      lockedUntil: locked == null ? null : DateTime.parse(locked).toLocal(),
      transactionStatus: transaction['restrictionType'] as String?,
      transactionReason: transaction['reason'] as String?,
    );
  }

  final bool isAccountRestricted;
  final bool isTransactionRestricted;

  /// inactive, suspended, deactivated or locked.
  final String? accountStatus;
  final String? accountReason;
  final DateTime? lockedUntil;

  /// inactive, pnd (post-no-debit) or blacklist.
  final String? transactionStatus;
  final String? transactionReason;

  bool get hasAnyRestriction => isAccountRestricted || isTransactionRestricted;

  @override
  List<Object?> get props => [
    isAccountRestricted,
    isTransactionRestricted,
    accountStatus,
    accountReason,
    lockedUntil,
    transactionStatus,
    transactionReason,
  ];
}
