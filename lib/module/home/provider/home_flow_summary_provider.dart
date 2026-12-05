import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core_banking/model/core_account_transactions.dart';
import '../../core_banking/service/core_account_service.dart';
import '../../onboarding/provider/auth_session_provider.dart';
import '../model/home_flow_summary.dart';

const _pageSize = 100;
const _maxPages = 10;

/// The last 30 days of one account as an exact in/out summary, or null when
/// the window cannot be read in full. Re-read when the session changes and
/// dropped when no screen shows it.
final homeFlowSummaryProvider = FutureProvider.autoDispose
    .family<HomeFlowSummary?, String>((ref, accountNumber) async {
      ref.watch(authSessionProvider);
      final service = ref.read(coreAccountServiceProvider);
      final rows = <CoreAccountTransaction>[];
      for (var page = 1; page <= _maxPages; page++) {
        final result = await service.getAccountTransactions(
          accountNumber,
          CoreHistoryRange.last30Days,
          page: page,
          pageSize: _pageSize,
        );
        final data = result.data;
        final info = data?.page;
        if (!result.isDone || data == null || info == null) return null;
        rows.addAll(data.rows);
        if (!info.hasMore) return summarizeFlows(rows, total: info.total);
      }
      return null;
    });
