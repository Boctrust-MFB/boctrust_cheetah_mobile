part of '../app_flow/app_ui.dart';

class AppTextField extends StatelessWidget {
  const AppTextField({
    required this.label,
    this.controller,
    this.initialValue,
    this.hintText,
    this.keyboardType = TextInputType.text,
    this.obscureText = false,
    this.maxLines = 1,
    this.onChanged,
    this.onTap,
    this.validator,
    this.focusNode,
    this.enabled = true,
    this.textInputAction,
    this.autovalidateMode,
    this.autofillHints,
    this.inputFormatters,
    this.suffix,
    this.money = false,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final String? hintText;
  final TextInputType keyboardType;
  final bool obscureText;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final String? Function(String?)? validator;
  final FocusNode? focusNode;
  final bool enabled;
  final TextInputAction? textInputAction;
  final AutovalidateMode? autovalidateMode;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? suffix;

  /// A naira amount: a fixed ₦ before the value, both in the money font.
  final bool money;

  @override
  Widget build(BuildContext context) {
    final valueStyle = Theme.of(
      context,
    ).textTheme.bodyLarge?.copyWith(color: context.bocColors.textPrimary);
    // Currency glyphs may fall back to the text font, whose metrics differ
    // from the figure font, so the prefix and digits could sit on different
    // baselines. One forced strut gives both the same line box.
    final moneyStrut = money
        ? StrutStyle(
            fontFamily: kFontFamily,
            fontSize: valueStyle?.fontSize,
            height: valueStyle?.height,
            leadingDistribution: TextLeadingDistribution.even,
            forceStrutHeight: true,
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sentence case: uppercase labels are harder to read and are spelled
        // out letter by letter by some screen readers.
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: BocSpace.xs),
        TextFormField(
          controller: controller,
          initialValue: controller == null ? initialValue : null,
          focusNode: focusNode,
          enabled: enabled,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          inputFormatters: inputFormatters,
          obscureText: obscureText,
          maxLines: obscureText ? 1 : maxLines,
          onChanged: onChanged,
          onTap: onTap,
          validator: validator,
          autovalidateMode: autovalidateMode,
          style: money ? valueStyle?.figures : valueStyle,
          strutStyle: moneyStrut,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: money
                ? Theme.of(context).inputDecorationTheme.hintStyle?.figures
                : null,
            // Always shown, unlike prefixText, so an empty field still
            // reads as naira.
            prefixIcon: money
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: BocSpace.md,
                      end: BocSpace.xxs,
                    ),
                    child: Text(
                      '₦',
                      style: valueStyle?.figures,
                      strutStyle: moneyStrut,
                    ),
                  )
                : null,
            prefixIconConstraints: money
                ? const BoxConstraints(minWidth: 0, minHeight: 0)
                : null,
            suffixIcon: suffix,
          ),
        ),
      ],
    );
  }
}

class AppPasswordField extends StatefulWidget {
  const AppPasswordField({
    required this.label,
    this.controller,
    this.initialValue,
    this.hintText,
    this.validator,
    this.focusNode,
    this.enabled = true,
    this.textInputAction,
    this.autovalidateMode,
    this.autofillHints,
    this.onChanged,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final String? hintText;
  final String? Function(String?)? validator;
  final FocusNode? focusNode;
  final bool enabled;
  final TextInputAction? textInputAction;
  final AutovalidateMode? autovalidateMode;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;

  @override
  State<AppPasswordField> createState() => _AppPasswordFieldState();
}

class _AppPasswordFieldState extends State<AppPasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final label = _hidden ? 'Show password' : 'Hide password';
    return AppTextField(
      label: widget.label,
      controller: widget.controller,
      initialValue: widget.initialValue,
      hintText: widget.hintText,
      validator: widget.validator,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      textInputAction: widget.textInputAction,
      autovalidateMode: widget.autovalidateMode,
      autofillHints: widget.autofillHints,
      onChanged: widget.onChanged,
      obscureText: _hidden,
      suffix: IconButton(
        tooltip: label,
        onPressed: widget.enabled
            ? () => setState(() => _hidden = !_hidden)
            : null,
        icon: BocAnimatedIcon(
          state: _hidden,
          child: Icon(
            _hidden ? IconsaxPlusLinear.eye : IconsaxPlusLinear.eye_slash,
          ),
        ),
      ),
    );
  }
}

class SelectableMethodTile extends StatelessWidget {
  const SelectableMethodTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected
              ? context.bocColors.bluePale
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? BocColors.navy : Theme.of(context).dividerColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            RoundedIcon(icon: icon, color: BocColors.gold),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? BocColors.navy
                      : Theme.of(context).dividerColor,
                  width: 2,
                ),
              ),
              child: selected
                  ? const Center(
                      child: CircleAvatar(
                        radius: 5,
                        backgroundColor: BocColors.navy,
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class OtpExpiryLabel extends StatefulWidget {
  const OtpExpiryLabel({required this.expiresAt, this.onExpired, super.key});

  final DateTime? expiresAt;
  final VoidCallback? onExpired;

  @override
  State<OtpExpiryLabel> createState() => _OtpExpiryLabelState();
}

class _OtpExpiryLabelState extends State<OtpExpiryLabel> {
  Timer? _timer;
  bool _didNotifyExpired = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant OtpExpiryLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) {
      _didNotifyExpired = false;
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.expiresAt == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_remaining == Duration.zero) {
        _timer?.cancel();
        if (!_didNotifyExpired) {
          _didNotifyExpired = true;
          widget.onExpired?.call();
        }
      }
    });
  }

  Duration get _remaining {
    final expiresAt = widget.expiresAt;
    if (expiresAt == null) return Duration.zero;
    final remaining = expiresAt.toUtc().difference(DateTime.now().toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.expiresAt == null) return const SizedBox.shrink();
    final remaining = _remaining;
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return Text(
      remaining == Duration.zero
          ? 'Code expired'
          : 'Code expires in $minutes:$seconds',
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}

class TestOtpBanner extends ConsumerWidget {
  const TestOtpBanner({
    required this.flow,
    required this.controller,
    super.key,
  });

  final TestOtpFlow flow;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(stagingModeProvider)) return const SizedBox.shrink();
    final hint = ref.watch(testOtpProvider.select((codes) => codes[flow]));
    if (hint == null || hint.isExpired) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.tertiary),
      ),
      child: Row(
        children: [
          Icon(
            IconsaxPlusLinear.code_circle,
            color: colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TEST MODE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'OTP code: ${hint.code}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                OtpExpiryLabel(expiresAt: hint.expiresAt),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              controller.text = hint.code;
              controller.selection = TextSelection.collapsed(
                offset: controller.text.length,
              );
            },
            child: const Text('Use code'),
          ),
        ],
      ),
    );
  }
}

class PinSecurityWarningBox extends StatelessWidget {
  const PinSecurityWarningBox({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            IconsaxPlusLinear.info_circle,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Choose a PIN that is hard to guess. Avoid repeated digits (1111), sequences (1234), and personal dates.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
