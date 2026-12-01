import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/preferences.dart';
import '../../../app/services.dart';
import '../../core_banking/model/bank_product_models.dart';
import '../../core_banking/provider/core_account_providers.dart';

final productDescriptionCacheProvider =
    NotifierProvider<ProductDescriptionCache, Map<String, String>>(
      ProductDescriptionCache.new,
    );

/// The last Core descriptions by product code. The catalogue is public, so the
/// cache is shared across users and survives sign-out.
class ProductDescriptionCache extends Notifier<Map<String, String>> {
  static const _maxAge = Duration(days: 7);
  static final _key = 'boctrust.product_descriptions.${Env.environment}';

  @override
  Map<String, String> build() {
    ref.listen(coreBankProductsProvider, (_, next) {
      final descriptions = _descriptionsOf(next);
      if (descriptions != null) state = descriptions;
    });
    final current = _descriptionsOf(ref.read(coreBankProductsProvider));
    return current ?? _read();
  }

  Map<String, String>? _descriptionsOf(NotifierState<List<CoreBankProduct>> s) {
    if (!s.isDone) return null;
    final descriptions = <String, String>{
      for (final product in s.data ?? const <CoreBankProduct>[])
        if (product.description?.trim() case final text? when text.isNotEmpty)
          product.code: text,
    };
    _write(descriptions);
    return descriptions;
  }

  Map<String, String> _read() {
    try {
      final raw = ref.read(sharedPreferencesProvider).getString(_key);
      if (raw == null) return {};
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.parse(json['savedAt'] as String);
      if (DateTime.now().toUtc().difference(savedAt) > _maxAge) return {};
      return (json['descriptions'] as Map<String, dynamic>).map(
        (code, text) => MapEntry(code, text as String),
      );
    } catch (_) {
      return {};
    }
  }

  void _write(Map<String, String> descriptions) {
    try {
      ref
          .read(sharedPreferencesProvider)
          .setString(
            _key,
            jsonEncode({
              'v': 1,
              'savedAt': DateTime.now().toUtc().toIso8601String(),
              'descriptions': descriptions,
            }),
          );
    } catch (_) {}
  }
}
