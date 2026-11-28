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

/// The categories of `GET /me/bills/categories`.
enum BillCategoryCode {
  cableTv('cable_tv', 'Cable TV'),
  electricity('electricity', 'Electricity'),
  airtime('airtime', 'Airtime'),
  data('data', 'Data');

  const BillCategoryCode(this.wireValue, this.title);
  final String wireValue;
  final String title;

  static BillCategoryCode? fromWire(Object? value) =>
      values.where((c) => c.wireValue == value).firstOrNull;

  /// What a saved customer of this category is stored as; null for the
  /// categories Core cannot save (airtime, data).
  BeneficiaryType? get beneficiaryType => switch (this) {
    electricity => BeneficiaryType.electricity,
    cableTv => BeneficiaryType.cableTv,
    airtime || data => null,
  };
}

/// A category from `GET /me/bills/categories`. Unknown categories are dropped.
class BillCategory extends Equatable {
  const BillCategory({required this.code, required this.name});

  final BillCategoryCode code;
  final String name;

  static List<BillCategory> listFromJson(Object? json) => List.unmodifiable([
    for (final row in coreRows(json, const ['data', 'categories', 'items']))
      if (row is Map)
        if ((BillCategoryCode.fromWire(row['category']), coreText(row['name']))
            case (final BillCategoryCode code, final String name))
          BillCategory(code: code, name: name),
  ]);

  @override
  List<Object?> get props => [code, name];
}

/// A provider from `GET /me/bills/categories/{category}/providers`.
class BillProvider extends Equatable {
  const BillProvider({
    required this.providerId,
    required this.name,
    required this.customerIdLabel,
    this.logoUrl,
  });

  final String providerId;
  final String name;

  /// What the provider calls the customer's identifier (e.g. "Meter No").
  final String customerIdLabel;
  final String? logoUrl;

  static List<BillProvider> listFromJson(Object? json) => List.unmodifiable([
    for (final row in coreRows(json, const ['data', 'providers', 'items']))
      if (row is Map)
        if ((coreId(row['providerId']), coreText(row['name'])) case (
          final String providerId,
          final String name,
        ))
          BillProvider(
            providerId: providerId,
            name: name,
            customerIdLabel: coreText(row['customerIdLabel']) ?? 'Customer ID',
            logoUrl: coreText(row['logoUrl']),
          ),
  ]);

  @override
  List<Object?> get props => [providerId, name, customerIdLabel, logoUrl];
}

/// How a product is priced: `fixed` is paid at its price, `minimum` is paid
/// at an amount the customer enters, at least the price.
enum BillAmountType {
  fixed,
  minimum;

  static BillAmountType? fromWire(Object? value) =>
      values.where((t) => t.name == value).firstOrNull;
}

/// The least Core accepts for a bill payment, in kobo (₦50).
final _minimumBillKobo = BigInt.from(5000);

final _nairaPattern = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$');

/// Whole kobo for a Naira string with at most two decimals, else null.
BigInt? _koboFromNaira(String? naira) {
  final match = naira == null ? null : _nairaPattern.firstMatch(naira.trim());
  if (match == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0');
  return BigInt.parse(match.group(1)!) * BigInt.from(100) +
      BigInt.parse(fraction);
}

String _nairaFromKoboValue(BigInt kobo) {
  final hundred = BigInt.from(100);
  return '${kobo ~/ hundred}.${(kobo % hundred).toString().padLeft(2, '0')}';
}

/// A product from `GET /me/bills/providers/{providerId}/products`.
class BillProduct extends Equatable {
  const BillProduct({
    required this.productId,
    required this.name,
    required this.amountType,
    required this.amountNaira,
  });

  final String productId;
  final String name;
  final BillAmountType amountType;

  /// Two-decimal Naira: the price for `fixed`, the least for `minimum`.
  final String amountNaira;

  static List<BillProduct> listFromJson(Object? json) => List.unmodifiable([
    for (final row in coreRows(json, const ['data', 'products', 'items']))
      if (row is Map)
        if ((
              coreId(row['productId']),
              coreText(row['name']),
              BillAmountType.fromWire(row['amountType']),
              _koboFromNaira(coreNaira(row['amount'])),
            )
            case (
              final String productId,
              final String name,
              final BillAmountType amountType,
              final BigInt kobo,
            ))
          BillProduct(
            productId: productId,
            name: name,
            amountType: amountType,
            amountNaira: _nairaFromKoboValue(kobo),
          ),
  ]);

  @override
  List<Object?> get props => [productId, name, amountType, amountNaira];
}

/// One bill, airtime or data payment, as reviewed. The PIN is added when
/// submitting and is never part of the draft.
class BillProductDraft extends Equatable {
  const BillProductDraft({
    required this.providerId,
    required this.productId,
    required this.customerId,
    this.amountNaira,
  });

  final String providerId;
  final String productId;

  /// The customer's identifier with the provider (meter, smartcard, phone).
  final String customerId;

  /// Two-decimal Naira string; null leaves the amount to Core.
  final String? amountNaira;

  /// The draft for [product], or null when a `minimum` amount is below the
  /// product's amount or ₦50. A `fixed` product always sends its own price.
  static BillProductDraft? forProduct(
    BillProvider provider,
    BillProduct product, {
    required String customerId,
    String? enteredNaira,
  }) {
    final price = _koboFromNaira(product.amountNaira);
    final amount = switch (product.amountType) {
      BillAmountType.fixed => price,
      BillAmountType.minimum => _koboFromNaira(enteredNaira),
    };
    if (amount == null || price == null || amount < _minimumBillKobo) {
      return null;
    }
    if (product.amountType == BillAmountType.minimum && amount < price) {
      return null;
    }
    return BillProductDraft(
      providerId: provider.providerId,
      productId: product.productId,
      customerId: customerId,
      amountNaira: _nairaFromKoboValue(amount),
    );
  }

  Map<String, Object?> toJson() => {
    'providerId': providerId,
    'productId': productId,
    'customerId': customerId,
    if (amountNaira != null) 'amount': amountNaira,
  };

  @override
  List<Object?> get props => [providerId, productId, customerId, amountNaira];
}
