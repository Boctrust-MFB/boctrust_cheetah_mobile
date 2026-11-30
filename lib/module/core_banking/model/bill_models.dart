import 'package:equatable/equatable.dart';

import 'beneficiary_models.dart';
import 'core_json.dart';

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

/// The least any bill payment may be, in kobo (₦100), whatever a product's
/// own minimum says.
final _minimumBillKobo = BigInt.from(10000);

/// [_minimumBillKobo] as two-decimal Naira, for messages.
final minimumBillNaira = _nairaFromKobo(_minimumBillKobo);

final _nairaPattern = RegExp(r'^(\d+)(?:\.(\d{1,2})0*)?$');

/// Whole kobo for a Naira string with at most two significant decimals
/// (further decimals must be zeros), else null.
BigInt? _koboFromNaira(String? naira) {
  final match = naira == null ? null : _nairaPattern.firstMatch(naira.trim());
  if (match == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0');
  return BigInt.parse(match.group(1)!) * BigInt.from(100) +
      BigInt.parse(fraction);
}

String _nairaFromKobo(BigInt kobo) {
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

  /// The least this product accepts, in Naira: its amount, never under ₦100.
  /// Compared in kobo.
  String get leastNaira {
    final price = _koboFromNaira(amountNaira);
    return price == null || price < _minimumBillKobo
        ? _nairaFromKobo(_minimumBillKobo)
        : _nairaFromKobo(price);
  }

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
            amountNaira: _nairaFromKobo(kobo),
          ),
  ]);

  @override
  List<Object?> get props => [productId, name, amountType, amountNaira];
}

/// One bill, airtime or data payment, as reviewed. The PIN is added when
/// submitting and is never part of the draft.
class BillPaymentDraft extends Equatable {
  const BillPaymentDraft({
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
  /// product's amount or ₦100. A `fixed` product always sends its own price,
  /// and is refused when that price is under ₦100.
  static BillPaymentDraft? forProduct(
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
    return BillPaymentDraft(
      providerId: provider.providerId,
      productId: product.productId,
      customerId: customerId,
      amountNaira: _nairaFromKobo(amount),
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
