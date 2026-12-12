import 'dart:convert';

import '../../core_banking/model/customer_bank_account_models.dart';

/// Stable presentation identity; Flex is reserved even while unavailable.
class HomeAccountCarouselItem {
  const HomeAccountCarouselItem.flex() : id = 'flex', account = null;
  const HomeAccountCarouselItem.existing({
    required this.id,
    required ExistingBankAccount this.account,
  });

  final String id;
  final ExistingBankAccount? account;
  bool get isFlex => account == null;
  bool get retainSelectionOnRefresh => isFlex || account!.hasFullNumber;
}

class HomeAccountCarouselProjection {
  const HomeAccountCarouselProjection({
    required this.items,
    required this.hasConflictingAccounts,
  });
  final List<HomeAccountCarouselItem> items;
  final bool hasConflictingAccounts;
}

HomeAccountCarouselProjection buildHomeAccountCarouselItems(
  CustomerBankAccountsData? data,
) {
  final rows = data?.existingAccounts ?? const <ExistingBankAccount>[];
  final full = <String, ExistingBankAccount>{};
  final conflicts = <String>{};
  for (final row in rows.where((row) => row.hasFullNumber)) {
    final prior = full[row.accountNumber];
    if (prior != null && prior != row) conflicts.add(row.accountNumber);
    full[row.accountNumber] = row;
  }
  final seen = <String>{};
  final occurrences = <String, int>{};
  final items = <HomeAccountCarouselItem>[const HomeAccountCarouselItem.flex()];
  for (final row in rows) {
    final number = row.accountNumber;
    String id;
    if (row.hasFullNumber) {
      if (number == data?.flexAccount?.accountNumber ||
          conflicts.contains(number) ||
          !seen.add(number)) {
        continue;
      }
      id = 'existing:$number';
    } else {
      final tuple = jsonEncode([row.productCode, row.productName, number]);
      final ordinal = occurrences.update(
        tuple,
        (n) => n + 1,
        ifAbsent: () => 0,
      );
      id = 'masked:$tuple:$ordinal';
    }
    items.add(HomeAccountCarouselItem.existing(id: id, account: row));
  }
  return HomeAccountCarouselProjection(
    items: List.unmodifiable(items),
    hasConflictingAccounts: conflicts.isNotEmpty,
  );
}
