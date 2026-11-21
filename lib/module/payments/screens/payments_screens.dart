import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/app_router.dart';
import '../../../app/feature_capability.dart';
import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../../app_flow/flow_page.dart';
import '../../../app/route_arguments.dart';
import '../../../app/services.dart';
import '../../core_banking/model/bill_models.dart';
import '../../core_banking/provider/core_payments_providers.dart';
import '../../core_banking/screens/bill_payment_screen.dart';
import '../../send/screens/send_screens.dart';

enum _PaymentsPage { hub, bills }

/// The Payments hub and its bill, airtime, data and QR destinations.
class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen.hub({super.key})
    : _page = _PaymentsPage.hub,
      _group = null,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.airtime({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.airtime,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.data({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.data,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.electricity({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.electricity,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.water({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.water,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.cableTv({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.cableTv,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.internet({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.internet,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.education({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.education,
      _searchFirst = false,
      _categoryRoute = false;

  /// More: every category, chosen by the customer.
  const PaymentsScreen.billers({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.all,
      _searchFirst = false,
      _categoryRoute = false;

  /// More, opened from the hub's search with its search field focused.
  const PaymentsScreen.search({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.all,
      _searchFirst = true,
      _categoryRoute = false;

  /// One category from the hub; its id is the route's `entityId`.
  const PaymentsScreen.category({super.key})
    : _page = _PaymentsPage.bills,
      _group = BillerGroup.all,
      _searchFirst = false,
      _categoryRoute = true;

  final _PaymentsPage _page;

  final bool _categoryRoute;

  /// The bill tile this page opens; null for the hub.
  final BillerGroup? _group;

  final bool _searchFirst;

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends FlowPageState<PaymentsScreen> {
  bool _available(FeatureCapability capability) =>
      ref.watch(featureAvailabilityProvider(capability)).isAvailable;

  @override
  Widget build(BuildContext context) => popScope(switch (widget._page) {
    _PaymentsPage.hub => _paymentsScreen(),
    _PaymentsPage.bills => _billsPage(widget._group ?? BillerGroup.all),
  });

  Widget _billsPage(BillerGroup group) {
    final capability = switch (group) {
      BillerGroup.airtime => FeatureCapability.airtime,
      BillerGroup.data => FeatureCapability.data,
      _ => FeatureCapability.bills,
    };
    if (_available(capability)) {
      return BillPaymentFlow(
        group: group,
        searchFirst: widget._searchFirst,
        categoryId: widget._categoryRoute ? routeArguments.entityId : null,
        onExit: back,
        onSectionSelected: goSection,
      );
    }
    return switch (group) {
      BillerGroup.airtime => _airtimeScreen(),
      BillerGroup.data => _dataScreen(),
      _ => _billerListScreen(),
    };
  }
}

/// Bill payments use Core where available; unavailable routes stay explicit.
extension PaymentsScreens on FlowPageState {
  Widget _paymentsScreen() {
    return AppScaffold(
      title: 'Payments',
      activeSection: AppSection.payments,
      onSectionSelected: goSection,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          BocSpace.gutter,
          BocSpace.xxs,
          BocSpace.gutter,
          BocSpace.lg,
        ).clearOfNav(context),
        children: [
          PaymentActionCard(
            icon: IconsaxPlusLinear.card_add,
            title: 'Add money',
            subtitle: 'Top up your wallet by bank transfer',
            color: BocColors.goldLight,
            onTap: () => Navigator.of(context).pushNamed(AppRoutes.addMoney),
          ),
          const SizedBox(height: BocSpace.lg),
          Padding(
            padding: const EdgeInsets.only(bottom: BocSpace.sm),
            child: Semantics(
              header: true,
              child: Text(
                'Bill payments',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          if (!ref
              .watch(featureAvailabilityProvider(FeatureCapability.bills))
              .isAvailable) ...[
            const ApiStateCard(
              title: 'Bill payments are unavailable',
              message:
                  'Airtime, data, and bill payments are not available yet.',
              tone: ApiStateTone.blocked,
            ),
            const SizedBox(height: BocSpace.md),
          ],
          ..._categoryGrid(),
          const SizedBox(height: BocSpace.lg),
          const RegulatoryBadge(),
        ],
      ),
    );
  }

  /// The hub's grid: the categories `GET /me/bills/billers/categories`
  /// returns, in its order, leaving out any with no billers once those are
  /// known. The first seven show here; More lists them all.
  List<Widget> _categoryGrid() {
    if (!ref
        .watch(featureAvailabilityProvider(FeatureCapability.bills))
        .isAvailable) {
      return const [];
    }
    final categoriesState = ref.watch(billerCategoriesProvider);
    final billers = ref.watch(billersProvider).data;
    if (categoriesState.status == ServiceStatus.idle ||
        ref.read(billersProvider).status == ServiceStatus.idle) {
      Future<void>.microtask(() {
        ref.read(billerCategoriesProvider.notifier).ensureLoaded();
        ref.read(billersProvider.notifier).ensureLoaded();
      });
    }
    final categories = categoriesState.data;
    if (categories == null) {
      return [
        if (categoriesState.isError)
          ApiStateCard(
            title: 'Bill categories unavailable',
            message: categoriesState.message ?? 'We could not load them.',
            tone: ApiStateTone.error,
            actionLabel: 'Retry',
            onAction: ref.read(billerCategoriesProvider.notifier).load,
          )
        else
          const ApiLoadingSection(label: 'Loading bill categories'),
      ];
    }
    final withBillers = billers == null
        ? null
        : {for (final biller in billers) biller.categoryId};
    final shown = [
      for (final category in categories)
        if (withBillers == null || withBillers.contains(category.id)) category,
    ];
    if (shown.isEmpty) {
      return const [
        ApiStateCard(
          title: 'No bill categories',
          message: 'There are no bills to pay right now.',
          tone: ApiStateTone.info,
        ),
      ];
    }
    const visible = 7;
    final overflow = shown.length > visible + 1;
    return [
      _BillerGrid(
        billers: [
          for (final category in overflow ? shown.take(visible) : shown)
            (
              billCategoryIcon(category.name),
              category.name,
              () => go(
                AppRoutes.billerCategory,
                arguments: AppRouteArguments(entityId: category.id),
              ),
            ),
          if (overflow)
            (
              IconsaxPlusLinear.more,
              'More',
              () => go(AppRoutes.billerListMore),
            ),
        ],
        onSearch: () => go(AppRoutes.billerSearch),
      ),
    ];
  }

  Widget _airtimeScreen() => transactionUnavailablePage(
    capability: FeatureCapability.airtime,
    title: 'Airtime',
    section: AppSection.payments,
    heading: 'Airtime purchases are unavailable',
    message: 'Buying airtime is not available yet.',
  );

  Widget _dataScreen() => transactionUnavailablePage(
    capability: FeatureCapability.data,
    title: 'Data',
    section: AppSection.payments,
    heading: 'Data purchases are unavailable',
    message: 'Buying data bundles is not available yet.',
  );

  Widget _billerListScreen() => transactionUnavailablePage(
    capability: FeatureCapability.bills,
    title: 'Bill payments',
    section: AppSection.payments,
    heading: 'Bill payments are unavailable',
    message:
        'Paying electricity, water, TV, internet, and other bills is '
        'not available yet.',
  );
}

/// Category grid: four columns, three on narrow screens. Its search field
/// opens More, where every biller can be searched.
class _BillerGrid extends StatelessWidget {
  const _BillerGrid({required this.billers, required this.onSearch});

  final List<(IconData, String, VoidCallback)> billers;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final iconColor = Theme.of(context).brightness == Brightness.dark
        ? context.bocColors.textPrimary
        : BocColors.navy2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          readOnly: true,
          onTap: onSearch,
          decoration: const InputDecoration(
            hintText: 'Search billers',
            prefixIcon: Icon(IconsaxPlusLinear.search_normal_1),
          ),
        ),
        const SizedBox(height: BocSpace.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 328 ? 3 : 4;
            const gap = BocSpace.xs;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (icon, label, onTap) in billers)
                  SizedBox(
                    width: width,
                    child: BillGridItem(
                      icon: icon,
                      label: label,
                      color: iconColor,
                      onTap: onTap,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

final _categoryIcons = <(RegExp, IconData)>[
  (RegExp(r'government|state|tax|ministry|lagos|cbs'), IconsaxPlusLinear.bank),
  (RegExp(r'betting|lottery|gaming'), IconsaxPlusLinear.game),
  (RegExp(r'insur|financ|loan|credit|invest'), IconsaxPlusLinear.shield_tick),
  (RegExp(r'travel|hotel|airline|transport|toll'), IconsaxPlusLinear.airplane),
  (RegExp(r'donation|religious|aid|grant'), IconsaxPlusLinear.heart),
  (
    RegExp(r'shop|merchant|retail|commerce|dealer|distribut'),
    IconsaxPlusLinear.shop,
  ),
  (RegExp(r'wallet|money|card'), IconsaxPlusLinear.wallet_2),
  (RegExp(r'event|ticket'), IconsaxPlusLinear.ticket),
  (RegExp(r'association|societ|dues'), IconsaxPlusLinear.people),
];

/// An icon for a category from its name: a bill tile's icon when the name
/// suggests one, otherwise a keyword match, otherwise a receipt.
IconData billCategoryIcon(String name) {
  final group = BillerGroup.ofCategory(name);
  if (group != null) return billerGroupIcon(group);
  final lower = name.toLowerCase();
  for (final (pattern, icon) in _categoryIcons) {
    if (pattern.hasMatch(lower)) return icon;
  }
  return billerGroupIcon(null);
}
