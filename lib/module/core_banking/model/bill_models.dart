import 'package:equatable/equatable.dart';

import 'beneficiary_models.dart';
import 'core_json.dart';

/// A bill category from `GET /me/bills/billers/categories`.
class BillerCategory extends Equatable {
  const BillerCategory({
    required this.id,
    required this.name,
    this.description,
  });

  final String id;
  final String name;
  final String? description;

  static List<BillerCategory> listFromJson(Object? json) => List.unmodifiable([
    for (final row in coreRows(json, const ['categories', 'items', 'data']))
      if (row is Map)
        if ((coreId(row['id']), coreText(row['name'])) case (
          final String id,
          final String name,
        ))
          BillerCategory(
            id: id,
            name: name,
            description: coreText(row['description']),
          ),
  ]);

  @override
  List<Object?> get props => [id, name, description];
}

/// A biller from `GET /me/bills/billers`. Only active billers are kept.
class Biller extends Equatable {
  const Biller({
    required this.id,
    required this.categoryId,
    required this.name,
    this.categoryName,
    this.customerFieldLabel = 'Customer ID',
  });

  /// Sent as text even though the list publishes a number.
  final String id;
  final String categoryId;
  final String? categoryName;
  final String name;

  /// What the biller calls the customer's identifier (e.g. "SmartCard No").
  final String customerFieldLabel;

  static List<Biller> listFromJson(Object? json) => List.unmodifiable([
    for (final row in coreRows(json, const ['billers', 'items', 'data']))
      if (row is Map && row['isActive'] != false)
        if ((
              coreId(row['billerId']) ?? coreId(row['id']),
              coreId(row['billerCategoryId']) ?? coreId(row['categoryId']),
              coreText(row['name']),
            )
            case (final String id, final String categoryId, final String name)
            when name.toLowerCase() != 'null')
          Biller(
            id: id,
            categoryId: categoryId,
            categoryName: coreText(row['categoryName']),
            name: name,
            customerFieldLabel:
                coreText(row['customerField1']) ?? 'Customer ID',
          ),
  ]);

  @override
  List<Object?> get props => [
    id,
    categoryId,
    categoryName,
    name,
    customerFieldLabel,
  ];
}

/// The Payments tiles. Core's categories are broad (electricity sits under
/// Utility Bills, and some under Airlines), so a tile matches billers by
/// name, category and identifier label across every category.
enum BillerGroup {
  airtime('Airtime'),
  data('Data'),
  electricity('Electricity'),
  water('Water'),
  cableTv('Cable TV'),
  internet('Internet'),
  education('Education'),

  /// Every category, chosen by the customer.
  all('Pay bills');

  const BillerGroup(this.title);
  final String title;

  static final _data = RegExp(r'\bdata\b');
  static final _electricity = RegExp(
    r'electric|\bdisco\b|\b(ekedc|ikedc|aedc|phed|kedco|ibedc|eedc|bedc|'
    r'jed|yedc)\b',
  );
  static final _cable = RegExp(
    r'cable|\btv\b|dstv|gotv|startimes|multichoice|decoder|hitv|daarsat',
  );
  static final _internet = RegExp(
    r'internet|ipnx|spectranet|smile|swift|broadband|wifi|fib(re|er)|\bisp\b',
  );
  static final _education = RegExp(
    r'school|universit|polytechnic|college|\bfees?\b|waec|jamb|neco|exam|'
    r'education',
  );

  /// The specific tile a biller belongs to, or null when none fits.
  static BillerGroup? of(Biller biller) =>
      values.where((g) => g != all && g.matches(biller)).firstOrNull;

  /// The tile a category's name suggests, e.g. for its icon.
  static BillerGroup? ofCategory(String name) =>
      of(Biller(id: '', categoryId: '', name: name, categoryName: name));

  /// What a saved customer of this tile is stored as; null for tiles Core
  /// cannot save (airtime, data, education).
  BeneficiaryType? get beneficiaryType => switch (this) {
    electricity => BeneficiaryType.electricity,
    water => BeneficiaryType.water,
    cableTv => BeneficiaryType.cableTv,
    internet => BeneficiaryType.internet,
    _ => null,
  };

  bool matches(Biller biller) {
    final name = biller.name.toLowerCase();
    final category = biller.categoryName?.toLowerCase() ?? '';
    return switch (this) {
      airtime =>
        (category.contains('recharge') || category.contains('airtime')) &&
            !_data.hasMatch(name) &&
            !_education.hasMatch(name),
      data => _data.hasMatch(name),
      electricity =>
        _electricity.hasMatch(name) ||
            biller.customerFieldLabel.toLowerCase().contains('meter'),
      water => name.contains('water'),
      cableTv => category.contains('cable') || _cable.hasMatch(name),
      internet => _internet.hasMatch(name),
      education => _education.hasMatch(name),
      all => true,
    };
  }
}

final _kobo = RegExp(r'^\d+$');

/// A two-decimal Naira string from a whole number of kobo, or null when
/// [value] is zero or not a whole kobo amount. Payment items publish their
/// prices in kobo (`DoMore_1.5GB_N1000` has `amount: 100000`), while
/// `POST /me/bills/payments` takes Naira.
String? _nairaFromKobo(Object? value) {
  final text = switch (value) {
    final int number => '$number',
    final double number when number == number.truncateToDouble() =>
      number.toStringAsFixed(0),
    final String text => text.trim(),
    _ => null,
  };
  if (text == null || !_kobo.hasMatch(text)) return null;
  final kobo = BigInt.parse(text);
  if (kobo == BigInt.zero) return null;
  final hundred = BigInt.from(100);
  final fraction = (kobo % hundred).toString().padLeft(2, '0');
  return '${kobo ~/ hundred}.$fraction';
}

/// A plan or package from `GET /me/bills/payment-items`.
class PaymentItem extends Equatable {
  const PaymentItem({
    required this.id,
    required this.billerId,
    required this.name,
    this.code,
    this.amountNaira,
  });

  final String id;
  final String billerId;
  final String name;
  final String? code;

  /// The fixed price in Naira, converted from the published kobo, or null
  /// when the customer enters the amount.
  final String? amountNaira;

  static List<PaymentItem> listFromJson(Object? json) => List.unmodifiable([
    for (final row in coreRows(json, const ['paymentItems', 'items', 'data']))
      if (row is Map)
        if ((
              coreId(row['id']) ?? coreId(row['paymentItemId']),
              coreId(row['billerId']),
              coreText(row['name']),
            )
            case (final String id, final String billerId, final String name))
          PaymentItem(
            id: id,
            billerId: billerId,
            name: name,
            code: coreId(row['code']),
            amountNaira: _nairaFromKobo(row['amount']),
          ),
  ]);

  @override
  List<Object?> get props => [id, billerId, name, code, amountNaira];
}

/// One bill, airtime or data payment, as reviewed. Core resolves names,
/// category and the customer's contact details itself.
class BillPaymentDraft extends Equatable {
  const BillPaymentDraft({
    required this.billerId,
    required this.paymentItemId,
    required this.customerId,
    required this.amountNaira,
  });

  final String billerId;
  final String paymentItemId;

  /// The customer's identifier with the biller (meter, smartcard, phone).
  final String customerId;

  /// Two-decimal Naira string; bills are not sent in Kobo.
  final String amountNaira;

  Map<String, Object?> toJson() => {
    'billerId': billerId,
    'paymentItemId': paymentItemId,
    'customerId': customerId,
    'amount': amountNaira,
  };

  @override
  List<Object?> get props => [billerId, paymentItemId, customerId, amountNaira];
}
