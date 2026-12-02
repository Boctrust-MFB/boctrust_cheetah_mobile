import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/preferences.dart';
import '../../../app/update/update_policy_service.dart';
import '../../onboarding/provider/auth_session_provider.dart';

const int scanPromotionThreshold = 6;

String _scanUsesKey(String userId) => 'boctrust.scan_uses.$userId';

final scanPromotionFeaturedProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(updatePolicyServiceProvider);
  final sub = service.updates.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);

  final session = ref.watch(authSessionProvider);
  if (session == null) return false;
  if (!await service.scanPromoEnabled()) return false;
  final uses =
      ref
          .read(sharedPreferencesProvider)
          .getInt(_scanUsesKey(session.userId)) ??
      0;
  return uses < scanPromotionThreshold;
});

Future<void> recordScanUse(WidgetRef ref) async {
  try {
    final session = ref.read(authSessionProvider);
    if (session == null) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final key = _scanUsesKey(session.userId);
    final next = ((prefs.getInt(key) ?? 0) + 1).clamp(
      0,
      scanPromotionThreshold,
    );
    await prefs.setInt(key, next);
    ref.invalidate(scanPromotionFeaturedProvider);
  } catch (_) {}
}
