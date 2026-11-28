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

/// The Payments hub and its bill, airtime and data destinations.
class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen.hub({super.key})
    : _page = _PaymentsPage.hub,
      _category = null,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.airtime({super.key})
    : _page = _PaymentsPage.bills,
      _category = BillCategoryCode.airtime,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.data({super.key})
    : _page = _PaymentsPage.bills,
      _category = BillCategoryCode.data,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.electricity({super.key})
    : _page = _PaymentsPage.bills,
      _category = BillCategoryCode.electricity,
      _searchFirst = false,
      _categoryRoute = false;
  const PaymentsScreen.cableTv({super.key})
    : _page = _PaymentsPage.bills,
      _category = BillCategoryCode.cableTv,
      _searchFirst = false,
      _categoryRoute = false;

  /// More: every category, chosen by the customer.
  const PaymentsScreen.billers({super.key})
    : _page = _PaymentsPage.bills,
      _category = null,
      _searchFirst = false,
      _categoryRoute = false;

  /// More, opened from the hub's search with its search field focused.
  const PaymentsScreen.search({super.key})
    : _page = _PaymentsPage.bills,
      _category = null,
      _searchFirst = true,
      _categoryRoute = false;

  /// One category from the hub; its wire value (e.g. `cable_tv`) is the
  /// route's `entityId`.
  const PaymentsScreen.category({super.key})
    : _page = _PaymentsPage.bills,
      _category = null,
      _searchFirst = false,
      _categoryRoute = true;

  final _PaymentsPage _page;

  final bool _categoryRoute;

  /// The category this page opens; null for the hub and the category list.
  final BillCategoryCode? _category;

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
    _PaymentsPage.bills => _billsPage(),
  });

  Widget _billsPage() {
    final category = widget._categoryRoute
        ? BillCategoryCode.fromWire(routeArguments.entityId)
        : widget._category;
    final capability = switch (category) {
      BillCategoryCode.airtime => FeatureCapability.airtime,
      BillCategoryCode.data => FeatureCapability.data,
      _ => FeatureCapability.bills,
    };
    if (!_available(capability)) {
      return switch (category) {
        BillCategoryCode.airtime => _airtimeScreen(),
        BillCategoryCode.data => _dataScreen(),
        _ => _billerListScreen(),
      };
    }
    if (widget._categoryRoute && category == null) {
      return unavailablePage(
        const UnavailableDestination(
          title: 'Pay bills',
          heading: 'Category unavailable',
          message: 'This bill category is no longer available.',
          section: AppSection.payments,
        ),
      );
    }
    return BillPaymentFlow(
      category: category,
      searchFirst: widget._searchFirst,
      onExit: back,
      onSectionSelected: goSection,
    );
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

  /// The hub's grid: the categories `GET /me/bills/categories` returns, in
  /// its order.
  List<Widget> _categoryGrid() {
    if (!ref
        .watch(featureAvailabilityProvider(FeatureCapability.bills))
        .isAvailable) {
      return const [];
    }
    final state = ref.watch(billCategoriesProvider);
    if (state.status == ServiceStatus.idle) {
      Future<void>.microtask(
        ref.read(billCategoriesProvider.notifier).ensureLoaded,
      );
    }
    final categories = state.data;
    if (categories == null && state.status != ServiceStatus.empty) {
      return [
        if (state.isLoading || state.status == ServiceStatus.idle)
          const ApiLoadingSection(label: 'Loading bill categories')
        else
          ApiStateCard(
            title: 'Bill categories unavailable',
            message: state.message ?? 'We could not load them.',
            tone: ApiStateTone.error,
            actionLabel: 'Retry',
            onAction: ref.read(billCategoriesProvider.notifier).load,
          ),
      ];
    }
    if (categories == null || categories.isEmpty) {
      return const [
        ApiStateCard(
          title: 'No bill categories',
          message: 'There are no bills to pay right now.',
          tone: ApiStateTone.info,
        ),
      ];
    }
    return [
      _BillGrid(
        tiles: [
          for (final category in categories)
            (
              billCategoryIcon(category.code),
              category.name,
              () => go(
                AppRoutes.billerCategory,
                arguments: AppRouteArguments(entityId: category.code.wireValue),
              ),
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
        'Paying electricity and cable TV bills is not available yet.',
  );
}

/// Category grid: four columns, three on narrow screens. Its search field
/// opens More, where every provider can be searched.
class _BillGrid extends StatelessWidget {
  const _BillGrid({required this.tiles, required this.onSearch});

  final List<(IconData, String, VoidCallback)> tiles;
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
            hintText: 'Search providers',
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
                for (final (icon, label, onTap) in tiles)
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
