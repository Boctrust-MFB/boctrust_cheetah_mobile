part of 'account_screens.dart';

/// Security Center, delete account and statement request. Remaining
/// unavailable controls explain themselves without sample data.
extension _AccountControlScreens on _AccountPageState {
  Widget _notAvailableTag() => const SmallPill(text: 'Not available yet');

  Widget _securityCenterScreen() {
    final profile = ref.watch(userProfileProvider).data;
    final canFreeze = ref
        .watch(featureAvailabilityProvider(FeatureCapability.freezeAccount))
        .isAvailable;
    return AppScaffold(
      title: 'Security Center',
      activeSection: AppSection.account,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: ListView(
        padding: const EdgeInsets.only(top: BocSpace.xs, bottom: BocSpace.lg),
        children: [
          SettingsGroup(
            caption: 'Sign-in and approvals',
            children: [
              _biometricLoginTile(),
              _biometricApprovalTile(profile),
              SettingsTile(
                icon: IconsaxPlusLinear.password_check,
                tone: SettingsTileTone.gold,
                title: 'Password',
                subtitle: 'Change your account password',
                onTap: _showChangePasswordDialog,
              ),
              SettingsTile(
                icon: IconsaxPlusLinear.lock,
                tone: SettingsTileTone.gold,
                title: 'Transaction PIN',
                subtitle: profile?.isCreatedPin == true
                    ? 'Change your 4-digit PIN'
                    : 'Create your 4-digit PIN',
                onTap: profile?.isCreatedPin == true
                    ? _showChangePinDialog
                    : () =>
                          _openAuthDestination(AuthDestination.createFirstPin),
              ),
              SettingsTile(
                icon: IconsaxPlusLinear.key,
                tone: SettingsTileTone.gold,
                title: 'Forgot transaction PIN',
                subtitle: 'Verify your account and choose a new PIN',
                onTap: _showPinRecoverySheet,
              ),
              SettingsTile(
                icon: IconsaxPlusLinear.shield_tick,
                tone: SettingsTileTone.gold,
                title: 'Security checks',
                subtitle: 'Verify your current password or PIN',
                onTap: _showSecurityCheckChooser,
              ),
            ],
          ),
          SettingsGroup(
            caption: 'Account protection',
            children: [
              SettingsTile(
                icon: IconsaxPlusLinear.pause_circle,
                tone: SettingsTileTone.gold,
                title: 'Freeze an account',
                subtitle: 'Stop money leaving an account until you unfreeze it',
                trailing: canFreeze ? null : _notAvailableTag(),
                onTap: canFreeze ? () => go(AppRoutes.accountFreeze) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _biometricLoginTile() {
    final biometric = ref.watch(biometricLoginProvider);
    final (icon, title) = switch (biometric.presentation) {
      BiometricPresentation.faceId => (IconsaxPlusLinear.scan, 'Face ID login'),
      BiometricPresentation.touchId => (
        IconsaxPlusLinear.finger_scan,
        'Touch ID login',
      ),
      BiometricPresentation.fingerprint => (
        IconsaxPlusLinear.finger_scan,
        'Fingerprint login',
      ),
      null => (IconsaxPlusLinear.finger_scan, 'Biometric login'),
    };
    final hydrating = biometric.phase == BiometricLoginPhase.hydrating;
    final unavailable = biometric.phase == BiometricLoginPhase.unavailable;
    final subtitle = unavailable
        ? biometric.message ?? 'Not available on this device'
        : hydrating
        ? 'Checking this device…'
        : biometric.isBusy
        ? 'Please wait…'
        : 'Sign in without typing your password';
    return SettingsTile.toggle(
      icon: icon,
      tone: SettingsTileTone.gold,
      title: title,
      subtitle: subtitle,
      value: biometric.isEnabled,
      onChanged: hydrating || unavailable || biometric.isBusy
          ? null
          : (enable) => enable
                ? _showBiometricEnrollmentDialog()
                : _disableBiometricLogin(),
      trailing: unavailable ? _notAvailableTag() : null,
    );
  }

  /// Confirms the current password, then the device biometric, before
  /// remembering this account for biometric login.
  Future<void> _showBiometricEnrollmentDialog() async {
    _currentSecretController.clear();
    final formKey = GlobalKey<FormState>();
    String? credentialError;
    await showDialog<void>(
      context: context,
      barrierColor: BocStagedFocus.barrierColor(BocModalEmphasis.consequential),
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Consumer(
          builder: (dialogContext, ref, _) {
            final busy = ref.watch(biometricLoginProvider).isBusy;
            return AlertDialog(
              scrollable: true,
              title: const Text('Turn on biometric login'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Enter your current BOCTRUST password to continue.',
                    ),
                    const SizedBox(height: 12),
                    AppPasswordField(
                      label: 'Current password',
                      controller: _currentSecretController,
                      validator: (value) => value == null || value.isEmpty
                          ? 'Enter your current password'
                          : null,
                      autofillHints: const [AutofillHints.password],
                      onChanged: (_) {
                        if (credentialError != null) {
                          setDialogState(() => credentialError = null);
                        }
                      },
                    ),
                    if (credentialError != null) FieldError(credentialError!),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (formKey.currentState?.validate() != true) return;
                          final result = await ref
                              .read(biometricLoginProvider.notifier)
                              .enable(_currentSecretController.text);
                          if (!mounted || !dialogContext.mounted) return;
                          if (result.succeeded) {
                            Navigator.pop(dialogContext);
                            showSuccessMessage('Biometric login is on.');
                          } else if (result.cancelled) {
                            Navigator.pop(dialogContext);
                          } else if (result.credentialRejected) {
                            _currentSecretController.clear();
                            setDialogState(
                              () => credentialError = result.message,
                            );
                          } else {
                            showErrorMessage(
                              result.message ??
                                  'We could not turn on biometric login.',
                            );
                          }
                        },
                  child: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continue'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (!mounted) return;
    _currentSecretController.clear();
  }

  Future<void> _disableBiometricLogin() async {
    final result = await ref.read(biometricLoginProvider.notifier).disable();
    if (!mounted) return;
    if (result.succeeded) {
      showSuccessMessage('Biometric login is off.');
    } else if (!result.cancelled && result.message != null) {
      showErrorMessage(result.message!);
    }
  }

  /// One saved transaction PIN approves both transfers and bill payments.
  Widget _biometricApprovalTile(UserOwnProfileData? profile) {
    final approval = ref.watch(biometricApprovalProvider);
    final (icon, title) = switch (approval.presentation) {
      BiometricPresentation.faceId => (
        IconsaxPlusLinear.scan,
        'Face ID for transfers',
      ),
      BiometricPresentation.touchId => (
        IconsaxPlusLinear.finger_scan,
        'Touch ID for transfers',
      ),
      BiometricPresentation.fingerprint => (
        IconsaxPlusLinear.finger_scan,
        'Fingerprint for transfers',
      ),
      null => (IconsaxPlusLinear.finger_scan, 'Biometrics for transfers'),
    };
    final hydrating = approval.phase == BiometricApprovalPhase.hydrating;
    // The shared capability reason speaks of login, so this tile keeps its
    // own wording.
    final unavailable = !hydrating && !approval.isAvailable;
    final pinMissing = profile != null && profile.isCreatedPin != true;
    final subtitle = hydrating || profile == null
        ? 'Checking this device…'
        : unavailable
        ? 'Biometrics are not available on this device'
        : pinMissing && !approval.enabled
        ? 'Create a transaction PIN first'
        : approval.isBusy
        ? 'Please wait…'
        : 'Approve transfers and bill payments with your saved transaction '
              'PIN';
    final locked =
        hydrating ||
        unavailable ||
        approval.isBusy ||
        profile == null ||
        (pinMissing && !approval.enabled);
    return SettingsTile.toggle(
      icon: icon,
      tone: SettingsTileTone.gold,
      title: title,
      subtitle: subtitle,
      value: approval.enabled,
      onChanged: locked
          ? null
          : (enable) => enable
                ? _showBiometricApprovalDialog()
                : _disableBiometricApproval(),
      trailing: unavailable ? _notAvailableTag() : null,
    );
  }

  /// Confirms the current transaction PIN with the server, then the device
  /// biometric, before saving the PIN on this device.
  Future<void> _showBiometricApprovalDialog() async {
    _currentSecretController.clear();
    final formKey = GlobalKey<FormState>();
    String? credentialError;
    await showDialog<void>(
      context: context,
      barrierColor: BocStagedFocus.barrierColor(BocModalEmphasis.consequential),
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Consumer(
          builder: (dialogContext, ref, _) {
            final approval = ref.watch(biometricApprovalProvider);
            final busy = approval.isBusy;
            final progress = switch (approval.phase) {
              BiometricApprovalPhase.verifyingPin => 'Verifying your PIN…',
              BiometricApprovalPhase.confirmingBiometric =>
                'Confirm with biometrics…',
              BiometricApprovalPhase.enabling => 'Saving…',
              _ => null,
            };
            return AlertDialog(
              scrollable: true,
              title: const Text('Turn on biometric approval'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Enter your current 4-digit transaction PIN. After we verify '
                      'it and you confirm with biometrics, the PIN is saved '
                      'securely on this device to approve transfers and bill '
                      'payments.',
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Current PIN',
                      controller: _currentSecretController,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      enabled: !busy,
                      validator: validators.transactionPin,
                      onChanged: (_) {
                        if (credentialError != null) {
                          setDialogState(() => credentialError = null);
                        }
                      },
                    ),
                    if (credentialError != null) FieldError(credentialError!),
                    if (progress != null) ...[
                      const SizedBox(height: 12),
                      Text(progress),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (formKey.currentState?.validate() != true) return;
                          final result = await ref
                              .read(biometricApprovalProvider.notifier)
                              .enable(_currentSecretController.text);
                          if (!mounted || !dialogContext.mounted) return;
                          if (result.succeeded) {
                            Navigator.pop(dialogContext);
                            showSuccessMessage('Biometric approval is on.');
                          } else if (result.cancelled) {
                            Navigator.pop(dialogContext);
                          } else if (result.credentialRejected) {
                            _currentSecretController.clear();
                            setDialogState(
                              () => credentialError = result.message,
                            );
                          } else {
                            showErrorMessage(
                              result.message ??
                                  'We could not turn on biometric approval.',
                            );
                          }
                        },
                  child: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continue'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (!mounted) return;
    _currentSecretController.clear();
  }

  Future<void> _disableBiometricApproval() async {
    final result = await ref.read(biometricApprovalProvider.notifier).disable();
    if (!mounted) return;
    if (result.succeeded) {
      showSuccessMessage('Biometric approval is off.');
    } else if (!result.cancelled && result.message != null) {
      showErrorMessage(result.message!);
    }
  }

  Widget _deleteAccountScreen() {
    final theme = Theme.of(context);
    final eligibility = ref.watch(accountDeletionEligibilityProvider);
    return AppScaffold(
      title: 'Delete account',
      activeSection: AppSection.account,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(BocSpace.gutter),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Before you delete your account',
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: BocSpace.sm),
                for (final line in const [
                  'Your balance across all accounts must be zero.',
                  'Your savings plans and linked banks will be closed.',
                  'You will be signed out on every device.',
                  'This cannot be undone.',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: BocSpace.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 6,
                          color: context.bocColors.textTertiary,
                        ),
                        const SizedBox(width: BocSpace.xs),
                        Expanded(
                          child: Text(line, style: theme.textTheme.bodyMedium),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BocSpace.gutter,
              0,
              BocSpace.gutter,
              BocSpace.md,
            ),
            child: PrimaryButton(
              label: 'Continue',
              isLoading: eligibility.isLoading,
              onPressed: _startAccountDeletion,
            ),
          ),
        ],
      ),
    );
  }

  /// Server eligibility → destructive confirmation → current-PIN check →
  /// delete. Each step only proceeds on an explicit, successful result.
  Future<void> _startAccountDeletion() async {
    if (!ref
        .read(featureAvailabilityProvider(FeatureCapability.accountDeletion))
        .isAvailable) {
      await BocUnavailableSheet.show(
        context,
        title: 'Account deletion is not available yet',
      );
      return;
    }
    await ref.read(accountDeletionEligibilityProvider.notifier).load();
    if (!mounted) return;
    final result = ref.read(accountDeletionEligibilityProvider);
    final eligibility = result.data;
    if (!result.isDone || eligibility == null) {
      showErrorMessage(result.message ?? 'We could not check your account.');
      return;
    }
    if (!eligibility.canDelete) {
      final moveMoney = await AppConfirmSheet.show(
        context,
        emphasis: BocModalEmphasis.consequential,
        title: 'Delete account',
        message:
            'You currently have ${eligibility.blockingBalance ?? 'money'} '
            "across your accounts. You'll need to withdraw or move this out "
            'before you can delete your account.',
        confirmLabel: 'Move money out',
      );
      if (moveMoney && mounted) {
        Navigator.of(context).pushNamed(AppRoutes.sendHub);
      }
      return;
    }
    final confirmed = await AppConfirmSheet.show(
      context,
      emphasis: BocModalEmphasis.consequential,
      title: 'Delete your account?',
      message:
          'Your account will be closed and you will be signed out. This '
          'cannot be undone.',
      confirmLabel: 'Delete account',
      cancelLabel: 'Keep my account',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final verified = await _verifyPinForDeletion();
    if (!verified || !mounted) return;
    await ref.read(accountDeletionProvider.notifier).delete();
    if (!mounted) return;
    final deletion = ref.read(accountDeletionProvider);
    if (!deletion.isDone) {
      showErrorMessage(deletion.message ?? 'We could not delete your account.');
      return;
    }
    // A deleted account must not stay remembered on this device. The
    // deletion notifier is still a stub, so this is its only success path.
    final approval = ref.read(biometricApprovalProvider.notifier);
    final remembered = ref.read(rememberedLoginProvider.notifier);
    await remembered.forget();
    await ref.read(biometricLoginProvider.notifier).forgetEnrollment();
    await approval.wipe();
    if (!mounted) return;
    await ref.read(logoutProvider.notifier).logout();
  }

  /// Resolves true only after the server accepts the current PIN. A rejected
  /// PIN keeps the sheet open with the server's message.
  Future<bool> _verifyPinForDeletion() async {
    ref.invalidate(verifyCurrentPinProvider);
    final verified = await showModalBottomSheet<bool>(
      context: context,
      barrierColor: BocStagedFocus.barrierColor(BocModalEmphasis.consequential),
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => const _DeletionPinSheet(),
    );
    return verified ?? false;
  }

  Widget _preferencesScreen() {
    final themeMode = ref.watch(themeControllerProvider).mode;
    return AppScaffold(
      title: 'Preferences',
      activeSection: AppSection.account,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: ListView(
        padding: const EdgeInsets.only(top: BocSpace.xs, bottom: BocSpace.lg),
        children: [
          SettingsGroup(
            children: [
              SettingsTile(
                icon: IconsaxPlusLinear.notification,
                tone: SettingsTileTone.blue,
                title: 'Notifications',
                subtitle: 'Choose what we tell you about',
                onTap: () => go(AppRoutes.notificationPreferences),
              ),
              SettingsTile(
                icon: Icons.accessibility_new_rounded,
                tone: SettingsTileTone.blue,
                title: 'Accessibility',
                subtitle: 'Text size, contrast and bold text',
                onTap: () => go(AppRoutes.accessibilityPreferences),
              ),
            ],
          ),
          const SectionHeader(title: 'Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: BocSpace.gutter),
            child: ThemeSelector(
              value: themeMode,
              onChanged: (mode) =>
                  ref.read(themeControllerProvider.notifier).selectMode(mode),
            ),
          ),
        ],
      ),
    );
  }

  Widget _notificationPreferencesScreen() {
    final prefs = ref.watch(notificationPreferencesProvider);
    final notifier = ref.read(notificationPreferencesProvider.notifier);
    return AppScaffold(
      title: 'Notifications',
      activeSection: AppSection.account,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: ListView(
        padding: const EdgeInsets.only(top: BocSpace.xs, bottom: BocSpace.lg),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BocSpace.gutter,
              0,
              BocSpace.gutter,
              BocSpace.md,
            ),
            child: Text(
              'These choices are saved on this device.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          SettingsGroup(
            children: [
              SettingsTile.toggle(
                icon: IconsaxPlusLinear.arrow_swap,
                tone: SettingsTileTone.blue,
                title: 'Transactions',
                subtitle: 'Money in and out of your accounts',
                value: prefs.transactions,
                squashMotion: true,
                onChanged: (value) =>
                    notifier.update(prefs.copyWith(transactions: value)),
              ),
              SettingsTile.toggle(
                icon: BocIcons.savings,
                tone: SettingsTileTone.blue,
                title: 'Savings reminders',
                subtitle: 'Upcoming auto-saves and goal progress',
                value: prefs.savingsReminders,
                squashMotion: true,
                onChanged: (value) =>
                    notifier.update(prefs.copyWith(savingsReminders: value)),
              ),
              SettingsTile.toggle(
                icon: IconsaxPlusLinear.notification_bing,
                tone: SettingsTileTone.blue,
                title: 'Offers and news',
                subtitle: 'New products and promotions',
                value: prefs.marketing,
                squashMotion: true,
                onChanged: (value) =>
                    notifier.update(prefs.copyWith(marketing: value)),
              ),
              const SettingsTile.toggle(
                icon: IconsaxPlusLinear.shield,
                tone: SettingsTileTone.blue,
                title: 'Security alerts',
                subtitle: 'Sign-ins and account changes are always sent',
                value: true,
                onChanged: null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _accessibilityPreferencesScreen() {
    final prefs = ref.watch(accessibilityPreferencesProvider);
    final notifier = ref.read(accessibilityPreferencesProvider.notifier);
    return AppScaffold(
      title: 'Accessibility',
      activeSection: AppSection.account,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: ListView(
        padding: const EdgeInsets.only(top: BocSpace.xs, bottom: BocSpace.lg),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BocSpace.gutter,
              0,
              BocSpace.gutter,
              BocSpace.xs,
            ),
            child: Text(
              'Text size',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BocSpace.gutter,
              0,
              BocSpace.gutter,
              BocSpace.lg,
            ),
            child: BocSegmentedControl<TextSizePreference>(
              segments: [
                for (final size in TextSizePreference.values)
                  (value: size, label: size.label),
              ],
              selected: prefs.textSize,
              onChanged: (size) =>
                  notifier.update(prefs.copyWith(textSize: size)),
            ),
          ),
          SettingsGroup(
            children: [
              SettingsTile.toggle(
                icon: IconsaxPlusLinear.colorfilter,
                tone: SettingsTileTone.blue,
                title: 'High contrast',
                subtitle: 'Darker text and borders',
                value: prefs.highContrast,
                squashMotion: true,
                onChanged: (value) =>
                    notifier.update(prefs.copyWith(highContrast: value)),
              ),
              SettingsTile.toggle(
                icon: IconsaxPlusLinear.text_bold,
                tone: SettingsTileTone.blue,
                title: 'Bold text',
                subtitle: 'Make all text bold',
                value: prefs.boldText,
                squashMotion: true,
                onChanged: (value) =>
                    notifier.update(prefs.copyWith(boldText: value)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _accountStatementScreen() {
    return AppScaffold(
      title: 'Account statement',
      activeSection: AppSection.account,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: _StatementRequestForm(initialAccount: routeArguments.entityId),
    );
  }
}

/// An account the statement form can request for.
typedef StatementAccount = ({String number, String name});

/// Chooses an account and period, asks Core for the PDF statement and saves
/// it. The account and period stay selected after a failure or a cancelled
/// save so the customer can retry.
class _StatementRequestForm extends ConsumerStatefulWidget {
  const _StatementRequestForm({this.initialAccount});

  /// The account number to preselect when it is eligible.
  final String? initialAccount;

  @override
  ConsumerState<_StatementRequestForm> createState() =>
      _StatementRequestFormState();
}

class _StatementRequestFormState extends ConsumerState<_StatementRequestForm> {
  String? _selectedAccount;
  DateTimeRange? _range;

  /// True from the tap until the save dialog closes.
  bool _busy = false;

  /// The customer's own open accounts, then, when [includeLinked], their
  /// linked BOCTrust accounts that have a full number and are not closed.
  List<StatementAccount> _eligible(
    CustomerBankAccountsData? data, {
    required bool includeLinked,
  }) => [
    for (final account in data?.accounts ?? const <CustomerBankAccount>[])
      if (isCoreAccountNumber(account.accountNumber) &&
          account.status != CoreAccountStatus.closed)
        (number: account.accountNumber, name: account.productName),
    if (includeLinked)
      for (final account
          in data?.existingAccounts ?? const <ExistingBankAccount>[])
        if (account.hasFullNumber &&
            account.coreStatus != CoreAccountStatus.closed)
          (number: account.accountNumber, name: account.productName),
  ];

  /// The chosen account, else the one opened from, else BocFlex, else the
  /// first eligible one.
  StatementAccount? _current(
    List<StatementAccount> accounts,
    CustomerBankAccountsData? data,
  ) {
    for (final account in accounts) {
      if (account.number == _selectedAccount) return account;
    }
    for (final account in accounts) {
      if (account.number == widget.initialAccount) return account;
    }
    for (final own in data?.accounts ?? const <CustomerBankAccount>[]) {
      if (own.productCode != kFlexProductCode) continue;
      for (final account in accounts) {
        if (account.number == own.accountNumber) return account;
      }
    }
    return accounts.isEmpty ? null : accounts.first;
  }

  Future<void> _request(String accountNumber, DateTimeRange range) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _requestAndSave(accountNumber, range);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestAndSave(
    String accountNumber,
    DateTimeRange range,
  ) async {
    final result = await ref
        .read(coreAccountStatementProvider.notifier)
        .request(accountNumber, range.start, range.end);
    if (!mounted) return;
    final statement = result.data;
    if (!result.isDone || statement == null) {
      ResponseHandler.showError(
        result.message ?? 'We could not get your statement.',
      );
      return;
    }
    try {
      final saved = await FilePicker.platform.saveFile(
        fileName: statement.fileName,
        bytes: statement.bytes,
      );
      // A null result is the customer closing the save dialog.
      if (saved == null) return;
      ResponseHandler.showSuccess('Statement saved.');
      _notifySaved(statement.fileName);
    } on Object {
      ResponseHandler.showError('We could not save your statement.');
    }
  }

  /// Also reports the save as a local notification when the app has a
  /// notification service; the snackbar alone covers the rest.
  void _notifySaved(String fileName) {
    ref
        .read(localNotificationServiceProvider)
        ?.showAppNotification(title: 'Statement saved', body: fileName)
        .ignore();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accountsState = ref.watch(customerBankAccountsProvider);
    if (accountsState.status == ServiceStatus.idle &&
        ref.read(authSessionProvider) != null) {
      Future<void>.microtask(
        ref.read(customerBankAccountsProvider.notifier).load,
      );
    }
    final available = ref
        .watch(featureAvailabilityProvider(FeatureCapability.accountStatement))
        .isAvailable;
    final linkedAvailable = ref
        .watch(
          featureAvailabilityProvider(FeatureCapability.linkedAccountStatement),
        )
        .isAvailable;
    final requesting = _busy;
    // Keeps the autoDispose notifier alive while a request is running.
    ref.watch(coreAccountStatementProvider);
    final accounts = _eligible(
      accountsState.data,
      includeLinked: linkedAvailable,
    );
    final account = _current(accounts, accountsState.data);
    final range = _range;
    final canRequest =
        !requesting && available && account != null && range != null;

    final Widget accountField;
    if (accounts.length > 1) {
      accountField = DropdownButtonFormField<String>(
        // initialValue is read once; a new key rebuilds the field whenever
        // the account the request uses changes.
        key: ValueKey(account?.number),
        initialValue: account?.number,
        decoration: const InputDecoration(labelText: 'Account'),
        items: [
          for (final item in accounts)
            DropdownMenuItem(
              value: item.number,
              child: Text('${item.name} · ${item.number}'),
            ),
        ],
        onChanged: requesting
            ? null
            : (value) => setState(() => _selectedAccount = value),
      );
    } else if (account != null) {
      accountField = Text(
        '${account.name} · ${account.number}',
        key: const Key('statement-account'),
        style: theme.textTheme.bodyLarge,
      );
    } else if (accountsState.isLoading ||
        accountsState.status == ServiceStatus.idle) {
      accountField = const Center(child: CircularProgressIndicator());
    } else {
      accountField = Text(
        accountsState.isError
            ? accountsState.message ?? 'Unable to load your accounts.'
            : 'You have no account to request a statement for.',
        style: theme.textTheme.bodyMedium,
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(BocSpace.gutter),
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Request statement of account',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: BocSpace.xs),
              Text(
                'Choose an account and a period of up to 12 months. '
                'Your statement is saved as a PDF.',
                style: theme.textTheme.bodyMedium,
              ),
              if (!available) ...[
                const SizedBox(height: BocSpace.xs),
                Text(
                  'Statements are not available yet.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: BocSpace.lg),
              accountField,
              const SizedBox(height: BocSpace.md),
              _StatementPeriodField(
                key: const Key('statement-period'),
                onChanged: (value) => setState(() => _range = value),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            BocSpace.gutter,
            0,
            BocSpace.gutter,
            BocSpace.md,
          ),
          child: PrimaryButton(
            label: 'Request statement',
            isLoading: requesting,
            onPressed: canRequest
                ? () => _request(account.number, range)
                : null,
          ),
        ),
      ],
    );
  }
}

/// Picks a statement period of up to 12 months, ending no later than today.
class _StatementPeriodField extends StatefulWidget {
  const _StatementPeriodField({required this.onChanged, super.key});

  final ValueChanged<DateTimeRange> onChanged;

  @override
  State<_StatementPeriodField> createState() => _StatementPeriodFieldState();
}

class _StatementPeriodFieldState extends State<_StatementPeriodField> {
  DateTimeRange? _range;

  Future<void> _pick() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 5, today.month, today.day),
      lastDate: today,
      initialDateRange: _range,
      helpText: 'Statement period (up to 12 months)',
    );
    if (picked == null || !mounted) return;
    final latestStart = DateTime(
      picked.end.year - 1,
      picked.end.month,
      picked.end.day,
    );
    final range = picked.start.isBefore(latestStart)
        ? DateTimeRange(start: latestStart, end: picked.end)
        : picked;
    setState(() => _range = range);
    widget.onChanged(range);
  }

  @override
  Widget build(BuildContext context) {
    final format = DateFormat('d MMM yyyy');
    final range = _range;
    return InkWell(
      borderRadius: BorderRadius.circular(BocRadius.sm),
      onTap: _pick,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Statement period',
          suffixIcon: Icon(IconsaxPlusLinear.calendar),
        ),
        child: Text(
          range == null
              ? 'Choose dates'
              : '${format.format(range.start)} – ${format.format(range.end)}',
        ),
      ),
    );
  }
}

/// Collects the current PIN for account deletion and pops `true` only once
/// the server verifies it. Owns its controller so it outlives the close
/// animation.
class _DeletionPinSheet extends ConsumerStatefulWidget {
  const _DeletionPinSheet();

  @override
  ConsumerState<_DeletionPinSheet> createState() => _DeletionPinSheetState();
}

class _DeletionPinSheetState extends ConsumerState<_DeletionPinSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    await ref.read(verifyCurrentPinProvider.notifier).submit(_controller.text);
    if (!mounted) return;
    if (ref.read(verifyCurrentPinProvider).isDone) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final check = ref.watch(verifyCurrentPinProvider);
    final theme = Theme.of(context);
    final message = check.message;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        BocSpace.gutter,
        0,
        BocSpace.gutter,
        BocSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enter your transaction PIN',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: BocSpace.xs),
          Text(
            'We need to confirm it is you before deleting your account.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: BocSpace.lg),
          AppTextField(
            label: 'Current PIN',
            controller: _controller,
            obscureText: true,
            keyboardType: TextInputType.number,
          ),
          if (check.isError && message != null) ...[
            const SizedBox(height: BocSpace.xs),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.bocColors.errorText,
                ),
              ),
            ),
          ],
          const SizedBox(height: BocSpace.lg),
          PrimaryButton(
            label: 'Verify and delete',
            isLoading: check.isLoading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
