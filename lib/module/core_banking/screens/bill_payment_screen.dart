import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/feature_capability.dart';
import '../../../app/services.dart';
import '../../../app/session_scoped_notifier.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../model/beneficiary_models.dart';
import '../model/bill_models.dart';
import '../model/bill_phone_number.dart';
import '../model/core_money.dart';
import '../provider/biometric_transfer_provider.dart';
import '../provider/core_account_providers.dart';
import '../provider/core_payments_providers.dart';
import '../service/transaction_authorizer.dart';
import 'biometric_approval_sheet.dart';
import 'core_flow_widgets.dart';
import 'transaction_pin_sheet.dart';

enum _Step { category, provider, product, details, review, result }

/// Pays airtime, data or a bill from BocFlex: provider, product, the
/// customer's identifier with the provider, then the amount for a product
/// priced from a minimum. A tile's [category] opens its providers directly;
/// null starts from Core's category list, whose search also finds providers
/// in every category.
class BillPaymentFlow extends ConsumerStatefulWidget {
  const BillPaymentFlow({
    required this.category,
    required this.onExit,
    required this.onSectionSelected,
    this.searchFirst = false,
    super.key,
  });

  /// The category opened; back from its providers leaves the flow.
  final BillCategoryCode? category;

  /// Focuses the first step's search field on open.
  final bool searchFirst;
  final VoidCallback onExit;
  final ValueChanged<AppSection> onSectionSelected;

  @override
  ConsumerState<BillPaymentFlow> createState() => _BillPaymentFlowState();
}

class _BillPaymentFlowState extends ConsumerState<BillPaymentFlow> {
  final _customerId = TextEditingController();
  final _amount = TextEditingController();
  late _Step _step = widget.category == null ? _Step.category : _Step.provider;
  late BillCategoryCode? _category = widget.category;
  BillProvider? _provider;
  BillProduct? _product;
  BillPaymentDraft? _draft;

  /// A payment confirmation is running; a second "Pay" tap is ignored.
  bool _confirming = false;

  bool get _beneficiaries => ref
      .watch(featureAvailabilityProvider(FeatureCapability.beneficiaries))
      .isAvailable;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(billPaymentProvider.notifier).clear();
      final category = widget.category;
      for (final notifier in <SessionScopedNotifier<Object?>>[
        ref.read(billCategoriesProvider.notifier),
        if (category != null)
          ref.read(billProvidersProvider(category).notifier),
        ref.read(customerBankAccountsProvider.notifier),
        if (ref
            .read(featureAvailabilityProvider(FeatureCapability.beneficiaries))
            .isAvailable)
          ref.read(beneficiariesProvider.notifier),
      ]) {
        unawaited(notifier.ensureLoaded());
      }
    });
  }

  @override
  void dispose() {
    _customerId.dispose();
    _amount.dispose();
    super.dispose();
  }

  /// Moves to [step]. The reviewed draft is dropped first, so a [change]
  /// that builds a new draft keeps it. Products are live-priced, so they
  /// load again each time their step opens.
  void _go(_Step step, [VoidCallback? change]) {
    setState(() {
      if (step != _step) _query = '';
      _draft = null;
      change?.call();
      _step = step;
    });
    final (category, provider) = (_category, _provider);
    if (step == _Step.provider && category != null) {
      unawaited(
        ref.read(billProvidersProvider(category).notifier).ensureLoaded(),
      );
    } else if (step == _Step.product && provider != null) {
      unawaited(
        ref.read(billProductsProvider(provider.providerId).notifier).load(),
      );
    }
  }

  /// Picks [provider], dropping a customer number that belonged to another.
  void _selectProvider(BillProvider provider) {
    if (_provider?.providerId != provider.providerId) _customerId.clear();
    _provider = provider;
  }

  VoidCallback get _back => switch (_step) {
    _Step.category || _Step.result => widget.onExit,
    _Step.provider =>
      widget.category == null ? () => _go(_Step.category) : widget.onExit,
    _Step.product => () => _go(_Step.provider),
    _Step.details => () => _go(_Step.product),
    _Step.review => () => _go(_Step.details),
  };

  /// Core's name for [code], or ours until the categories load.
  String _categoryName(BillCategoryCode code) =>
      ref
          .watch(billCategoriesProvider)
          .data
          ?.where((c) => c.code == code)
          .firstOrNull
          ?.name ??
      code.title;

  /// The amount a draft sends; [BillPaymentDraft.forProduct] always sets it.
  String _nairaOf(BillPaymentDraft draft) =>
      draft.amountNaira ?? _product?.amountNaira ?? '';

  @override
  Widget build(BuildContext context) {
    final submission = ref.watch(billPaymentProvider);
    // The review stays up under the biometric prompt; the result step opens
    // once the payment is actually sent.
    ref.listen(billPaymentProvider.select((state) => state.inFlight), (
      _,
      inFlight,
    ) {
      if (inFlight && _step == _Step.review) {
        setState(() => _step = _Step.result);
      }
    });
    final opened = widget.category;
    return AppScaffold(
      title: opened == null ? 'Pay bills' : _categoryName(opened),
      activeSection: AppSection.payments,
      onBack: _back,
      onSectionSelected: widget.onSectionSelected,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          BocSpace.gutter,
          BocSpace.xxs,
          BocSpace.gutter,
          BocSpace.lg,
        ).clearOfNav(context),
        children: switch (_step) {
          _Step.category => _categories(),
          _Step.provider => _providers(),
          _Step.product => _products(),
          _Step.details => _details(),
          _Step.review => _review(),
          _Step.result => [
            CoreSubmissionResult(
              inFlight: submission.inFlight,
              outcome: submission.outcome,
              noun: 'Payment',
              codeConfirmsCompletion: true,
              amount: _draft == null
                  ? null
                  : formatApiAmount(_nairaOf(_draft!), currency: 'NGN'),
              details: [
                if ((_provider, _product, _draft) case (
                  final provider?,
                  final product?,
                  final draft?,
                )) ...[
                  (label: 'Provider', value: provider.name),
                  (label: 'Plan', value: product.name),
                  (label: provider.customerIdLabel, value: draft.customerId),
                ],
              ],
              onDone: widget.onExit,
              onChangeDetails: () {
                ref.read(billPaymentProvider.notifier).reset();
                _go(_Step.product);
              },
              acceptedExtra: _saveBeneficiary(),
            ),
          ],
        },
      ),
    );
  }

  /// A loading, error or empty card for a catalogue read, or null when its
  /// rows are ready.
  Widget? _catalogueState<T>(
    NotifierState<List<T>> state,
    Future<Object?> Function() retry,
    String empty,
  ) {
    final rows = state.data;
    if (rows == null) {
      if (state.isLoading || state.status == ServiceStatus.idle) {
        return const ApiLoadingSection(label: 'Loading');
      }
      if (state.status != ServiceStatus.empty) {
        return ApiStateCard(
          title: 'Unavailable',
          message: state.message ?? 'We could not load this list.',
          tone: ApiStateTone.error,
          actionLabel: 'Retry',
          onAction: retry,
        );
      }
    }
    return rows == null || rows.isEmpty
        ? ApiStateCard(
            title: 'Nothing here',
            message: empty,
            tone: ApiStateTone.info,
          )
        : null;
  }

  String _query = '';

  bool _matchesQuery(String text) =>
      _query.isEmpty || text.toLowerCase().contains(_query);

  Widget _search(String hint, {bool autofocus = false}) => CoreSearchField(
    key: ValueKey(_step),
    hintText: hint,
    autofocus: autofocus,
    onChanged: (value) {
      setState(() => _query = value.trim().toLowerCase());
      // The category list's search also finds providers in every category.
      if (_step == _Step.category && _query.isNotEmpty) {
        for (final category in ref.read(billCategoriesProvider).data ?? []) {
          unawaited(
            ref
                .read(billProvidersProvider(category.code).notifier)
                .ensureLoaded(),
          );
        }
      }
    },
  );

  /// Tappable rows in one grouped card, as on the Account settings.
  Widget _group(List<Widget> tiles) =>
      SettingsGroup(padding: EdgeInsets.zero, children: tiles);

  Widget _tile(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => SettingsTile(icon: icon, title: title, subtitle: subtitle, onTap: onTap);

  /// A provider row with its logo, or its category's icon without one.
  Widget _providerTile(
    BillCategoryCode category,
    BillProvider provider,
    VoidCallback onTap,
  ) => SettingsTile(
    icon: billCategoryIcon(category),
    iconUrl: provider.logoUrl,
    title: provider.name,
    subtitle: provider.customerIdLabel,
    onTap: onTap,
  );

  List<Widget> _categories() {
    final state = ref.watch(billCategoriesProvider);
    final notice = _catalogueState(
      state,
      ref.read(billCategoriesProvider.notifier).load,
      'No bill categories are available.',
    );
    if (notice != null) return [notice];
    final categories = [
      for (final category in state.data!)
        if (_matchesQuery(category.name)) category,
    ];
    final providers = _query.isEmpty
        ? const <(BillCategoryCode, BillProvider)>[]
        : [
            for (final category in state.data!)
              for (final provider
                  in ref.watch(billProvidersProvider(category.code)).data ??
                      const <BillProvider>[])
                if (_matchesQuery(provider.name)) (category.code, provider),
          ];
    return [
      const FlowHeading('What would you like to pay?'),
      _search('Search categories or providers', autofocus: widget.searchFirst),
      if (categories.isEmpty && providers.isEmpty)
        const ApiStateCard(
          title: 'No matches',
          message: 'No category or provider matches your search.',
          tone: ApiStateTone.info,
        ),
      if (categories.isNotEmpty)
        _group([
          for (final category in categories)
            _tile(
              billCategoryIcon(category.code),
              category.name,
              'See providers',
              () => _go(_Step.provider, () => _category = category.code),
            ),
        ]),
      if (providers.isNotEmpty) ...[
        if (categories.isNotEmpty) const SizedBox(height: BocSpace.md),
        _group([
          for (final (category, provider) in providers)
            _providerTile(
              category,
              provider,
              () => _go(_Step.product, () {
                _category = category;
                _selectProvider(provider);
              }),
            ),
        ]),
      ],
    ];
  }

  List<Widget> _providers() {
    final category = _category;
    if (category == null) return const [];
    final state = ref.watch(billProvidersProvider(category));
    final notice = _catalogueState(
      state,
      ref.read(billProvidersProvider(category).notifier).load,
      'No providers are available.',
    );
    if (notice != null) return [notice];
    final all = state.data!;
    final providers = [
      for (final provider in all)
        if (_matchesQuery(provider.name)) provider,
    ];
    return [
      FlowHeading(
        widget.category == null ? _categoryName(category) : 'Choose a provider',
      ),
      ..._savedCustomers(category, all),
      if (all.length > 6) _search('Search providers'),
      if (providers.isEmpty)
        const ApiStateCard(
          title: 'No matches',
          message: 'No provider matches your search.',
          tone: ApiStateTone.info,
        )
      else
        _group([
          for (final provider in providers)
            _providerTile(
              category,
              provider,
              () => _go(_Step.product, () => _selectProvider(provider)),
            ),
        ]),
    ];
  }

  /// The category's saved customers. One whose biller is a current provider
  /// prefills the payment; any other, e.g. saved before Core's providers,
  /// is listed read-only.
  List<Widget> _savedCustomers(
    BillCategoryCode category,
    List<BillProvider> providers,
  ) {
    final type = category.beneficiaryType;
    if (!_beneficiaries || type == null) return const [];
    final saved = [
      for (final b
          in ref.watch(beneficiariesProvider).data ?? const <Beneficiary>[])
        if (b.type == type) b,
    ];
    if (saved.isEmpty) return const [];
    final byId = {for (final p in providers) p.providerId: p};
    return [
      SettingsGroup(
        caption: 'Saved',
        padding: const EdgeInsets.only(bottom: BocSpace.md),
        children: [
          for (final b in saved)
            if (byId[b.billerId] case final provider?)
              _tile(
                IconsaxPlusLinear.profile,
                b.nickname ?? b.maskedNumber,
                provider.name,
                () {
                  _go(_Step.product, () {
                    _provider = provider;
                    _customerId.text = b.number;
                  });
                },
              )
            else
              SettingsTile(
                icon: IconsaxPlusLinear.profile,
                title: b.nickname ?? b.maskedNumber,
                subtitle: '${b.name} · Pick the provider again',
              ),
        ],
      ),
    ];
  }

  List<Widget> _products() {
    final provider = _provider;
    if (provider == null) return const [];
    final state = ref.watch(billProductsProvider(provider.providerId));
    final retry = ref
        .read(billProductsProvider(provider.providerId).notifier)
        .load;
    final heading = FlowHeading(provider.name);
    // Prices are live: a list held from an earlier load may be stale, so it
    // is never shown while a load runs or after one fails.
    if (state.isLoading || state.status == ServiceStatus.idle) {
      return [heading, const ApiLoadingSection(label: 'Loading prices')];
    }
    final products = state.data;
    if (state.isError ||
        (products == null && state.status != ServiceStatus.empty)) {
      return [
        heading,
        switch (state.statusCode) {
          404 => const ApiStateCard(
            title: "This provider isn't available",
            message: 'Choose another provider.',
            tone: ApiStateTone.info,
          ),
          500 => ApiStateCard(
            title: "Prices aren't available right now",
            message: 'Please try again in a moment.',
            tone: ApiStateTone.error,
            actionLabel: 'Retry',
            onAction: retry,
          ),
          _ => ApiStateCard(
            title: 'Unavailable',
            message: state.message ?? 'We could not load the plans.',
            tone: ApiStateTone.error,
            actionLabel: 'Retry',
            onAction: retry,
          ),
        },
      ];
    }
    final all = products ?? const <BillProduct>[];
    final shown = [
      for (final product in all)
        if (_matchesQuery(product.name)) product,
    ];
    return [
      heading,
      if (all.length > 6) _search('Search plans'),
      if (all.isEmpty)
        const ApiStateCard(
          title: 'No plans',
          message: 'This provider has no plans available.',
          tone: ApiStateTone.info,
        )
      else if (shown.isEmpty)
        const ApiStateCard(
          title: 'No matches',
          message: 'No plan matches your search.',
          tone: ApiStateTone.info,
        )
      else
        _group([
          for (final product in shown)
            _tile(
              IconsaxPlusLinear.receipt_item,
              product.name,
              _priceOf(product),
              () => _go(_Step.details, () {
                _product = product;
                _amount.clear();
              }),
            ),
        ]),
    ];
  }

  static String _priceOf(BillProduct product) => switch (product.amountType) {
    BillAmountType.fixed =>
      formatApiAmount(product.amountNaira, currency: 'NGN') ??
          product.amountNaira,
    BillAmountType.minimum => 'From ${_leastOf(product)}',
  };

  List<Widget> _details() {
    final (category, provider, product) = (_category, _provider, _product);
    if (category == null || provider == null || product == null) {
      return const [];
    }
    final available = ref
        .watch(customerBankAccountsProvider)
        .data
        ?.activeFlexAccount
        ?.availableBalance;
    final entered = product.amountType == BillAmountType.minimum;
    final amount = amountWithin(
      entered ? _amount.text : product.amountNaira,
      available,
      naira: true,
    );
    final customerId = _customerId.text.trim();
    final phone =
        category == BillCategoryCode.airtime ||
        category == BillCategoryCode.data;
    final customerIdValid =
        customerId.isNotEmpty &&
        (!phone || isValidBillMobileNumber(customerId));
    final priced = amount is ValidMoney
        ? BillPaymentDraft.forProduct(
            provider,
            product,
            customerId: customerId,
            enteredNaira: amount.minorUnits,
          )
        : null;
    final type = category.beneficiaryType;
    final saved = _beneficiaries && type != null
        ? [
            for (final b
                in ref.watch(beneficiariesProvider).data ??
                    const <Beneficiary>[])
              if (b.type == type && b.billerId == provider.providerId) b,
          ]
        : const <Beneficiary>[];
    return [
      FlowHeading(product.name),
      if (saved.isNotEmpty) ...[
        SettingsGroup(
          caption: 'Saved',
          padding: const EdgeInsets.only(bottom: BocSpace.md),
          children: [
            for (final b in saved)
              _tile(
                IconsaxPlusLinear.profile,
                b.nickname ?? b.maskedNumber,
                b.paymentItemName ?? b.maskedNumber,
                () {
                  _customerId.text = b.number;
                  _go(_Step.details);
                },
              ),
          ],
        ),
      ],
      AppTextField(
        label: provider.customerIdLabel,
        controller: _customerId,
        keyboardType: phone ? TextInputType.phone : TextInputType.text,
        inputFormatters: phone
            ? [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ]
            : null,
        onChanged: (_) => _go(_Step.details),
      ),
      if (phone &&
          !customerIdValid &&
          (customerId.length >= 11 || customerId.contains(RegExp(r'[^0-9]'))))
        const FieldError('Enter an 11-digit Nigerian mobile number'),
      const SizedBox(height: BocSpace.sm),
      CoreAmountFields(
        input: amount,
        available: available,
        amount: entered ? _amount : null,
        fixedAmount: entered ? null : product.amountNaira,
        onChanged: () => _go(_Step.details),
      ),
      if (amount is ValidMoney && priced == null)
        FieldError(
          entered
              ? 'Enter at least ${_leastOf(product)}'
              : "This plan can't be paid below "
                    '${formatApiAmount(minimumBillNaira, currency: 'NGN') ?? minimumBillNaira}',
        ),
      const SizedBox(height: BocSpace.lg),
      PrimaryButton(
        label: 'Review',
        onPressed: customerIdValid && priced != null
            ? () => _go(_Step.review, () => _draft = priced)
            : null,
      ),
    ];
  }

  /// The least a `minimum` product accepts: its amount, but never under ₦100.
  static String _leastOf(BillProduct product) {
    final least = product.leastNaira;
    return formatApiAmount(least, currency: 'NGN') ?? least;
  }

  List<Widget> _review() {
    final (draft, provider, product) = (_draft, _provider, _product);
    if (draft == null || provider == null || product == null) return const [];
    final amount =
        formatApiAmount(_nairaOf(draft), currency: 'NGN') ?? _nairaOf(draft);
    return [
      CoreReviewCard(
        caption: "You're paying",
        amount: amount,
        rows: [
          (label: 'Provider', value: provider.name),
          (label: 'Plan', value: product.name),
          (label: provider.customerIdLabel, value: draft.customerId),
        ],
      ),
      const SizedBox(height: BocSpace.lg),
      PrimaryButton(label: 'Pay $amount', onPressed: () => _confirm(draft)),
    ];
  }

  Future<void> _confirm(BillPaymentDraft draft) async {
    if (_confirming) return;
    _confirming = true;
    try {
      await _approve(draft);
    } finally {
      _confirming = false;
    }
  }

  Future<void> _approve(BillPaymentDraft draft) async {
    final provider = _provider;
    final product = _product;
    if (provider == null || product == null) return;
    final summary = TransactionSummary(
      title: 'Pay ${provider.name}',
      amountDisplay:
          formatApiAmount(_nairaOf(draft), currency: 'NGN') ?? _nairaOf(draft),
      lines: [
        ('Plan', product.name),
        (provider.customerIdLabel, draft.customerId),
      ],
    );
    // Held directly: `ref` is gone once the screen is.
    final approval = ref.read(biometricApprovalProvider.notifier);
    final payments = ref.read(billPaymentProvider.notifier);
    String? error;
    String? biometricError;
    // "Use PIN instead", or biometrics stopped working, for this payment only.
    var usePin = false;
    while (true) {
      if (!mounted) return;
      if (!usePin) {
        if (ref.read(biometricApprovalProvider).phase ==
            BiometricApprovalPhase.hydrating) {
          await approval.hydrate();
          if (!mounted) return;
        }
        final biometric = ref.read(biometricApprovalProvider);
        if (biometric.enabled) {
          final choice = await collectBiometricApproval(
            context,
            summary,
            title: 'Confirm payment',
            presentation: biometric.presentation,
            errorMessage: biometricError,
          );
          if (choice == null || !mounted) return;
          biometricError = null;
          if (choice == BiometricApprovalChoice.usePin) {
            usePin = true;
            continue;
          }
          final result = await approval.approveBill(draft);
          // The result is recorded by the provider; nothing is left to do
          // for a screen that has gone.
          if (!mounted) return;
          final message = ref.read(biometricApprovalProvider).message;
          switch (result) {
            case ApprovalResult.passed || ApprovalResult.stopped:
              setState(() => _step = _Step.result);
              return;
            case ApprovalResult.cancelled:
              biometricError = message;
            case ApprovalResult.unavailable:
              usePin = true;
              error = message ?? biometricUnavailableMessage;
            case ApprovalResult.wiped:
              payments.reset();
              setState(() => _step = _Step.review);
              usePin = true;
              error = biometricTurnedOffMessage;
          }
          continue;
        }
      }
      final pin = await collectCoreTransactionPin(
        context,
        summary,
        errorMessage: error,
        confirmLabel: 'Confirm payment',
      );
      if (pin == null || !mounted) return;
      setState(() => _step = _Step.result);
      await payments.submit(draft, transactionPin: pin);
      return;
    }
  }

  List<Widget> _saveBeneficiary() {
    final (category, provider, product, draft) = (
      _category,
      _provider,
      _product,
      _draft,
    );
    final type = category?.beneficiaryType;
    if (!_beneficiaries ||
        category == null ||
        provider == null ||
        product == null ||
        draft == null ||
        type == null) {
      return const [];
    }
    final saved = (ref.watch(beneficiariesProvider).data ?? const []).any(
      (b) => b.billerId == provider.providerId && b.number == draft.customerId,
    );
    if (saved) return const [];
    return [
      const SizedBox(height: BocSpace.sm),
      SaveBeneficiaryButton(
        body: billBeneficiaryRequest(
          type: type,
          billerId: provider.providerId,
          billerName: provider.name,
          categoryId: category.wireValue,
          categoryName: _categoryName(category),
          paymentItemId: product.productId,
          paymentItemName: product.name,
          number: draft.customerId,
        ),
      ),
    ];
  }
}

/// The icon for a bill category.
IconData billCategoryIcon(BillCategoryCode? category) => switch (category) {
  BillCategoryCode.airtime => IconsaxPlusLinear.mobile,
  BillCategoryCode.data => IconsaxPlusLinear.chart,
  BillCategoryCode.electricity => IconsaxPlusLinear.flash,
  BillCategoryCode.cableTv => IconsaxPlusLinear.monitor,
  null => IconsaxPlusLinear.receipt_item,
};
