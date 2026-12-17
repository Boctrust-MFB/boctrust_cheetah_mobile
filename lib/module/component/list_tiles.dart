part of '../app_flow/app_ui.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.action,
    this.onAction,
    super.key,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BocSpace.gutter,
        BocSpace.xxs,
        BocSpace.xs,
        BocSpace.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          if (action != null) BocTextButton(label: action, onPressed: onAction),
        ],
      ),
    );
  }
}

/// One transaction in a list. The sign and tint follow [direction] from the
/// server, never the amount text, so a withdrawal can never read as money in.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.direction,
    this.pending = false,
    this.onTap,
    super.key,
  });

  final String title;
  final String subtitle;

  /// Server-formatted, unsigned amount.
  final String amount;
  final TransactionDirection direction;
  final bool pending;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final (icon, tint, container, sign, amountColor) = switch (direction) {
      TransactionDirection.credit => (
        IconsaxPlusLinear.arrow_down_1,
        colors.successText,
        colors.successContainer,
        '+',
        colors.successText,
      ),
      TransactionDirection.debit => (
        IconsaxPlusLinear.arrow_up,
        colors.errorText,
        colors.errorContainer,
        '−',
        colors.textPrimary,
      ),
      TransactionDirection.internal => (
        IconsaxPlusLinear.arrow_swap_horizontal,
        colors.smartSaveAccent,
        colors.smartSaveContainer,
        '',
        colors.textPrimary,
      ),
    };
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BocSpace.md,
            vertical: BocSpace.sm,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: container,
                  borderRadius: BorderRadius.circular(BocRadius.sm),
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(icon, color: tint, size: 20),
                ),
              ),
              const SizedBox(width: BocSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          moneySpan(subtitle),
                          if (pending)
                            TextSpan(
                              text: '  Pending',
                              style: TextStyle(color: colors.warningText),
                            ),
                        ],
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: BocSpace.xs),
              Text(
                '$sign$amount',
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: amountColor)
                    .figures,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReceiptRow extends StatelessWidget {
  const ReceiptRow({required this.label, required this.value, super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: MoneyAwareText(
              value,
              textAlign: TextAlign.left,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// A grouped card of [SettingsTile]s with an optional caption above it.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    required this.children,
    this.caption,
    this.padding = const EdgeInsets.fromLTRB(
      BocSpace.gutter,
      0,
      BocSpace.gutter,
      BocSpace.md,
    ),
    super.key,
  });

  final List<Widget> children;
  final String? caption;

  /// Outer padding; pass [EdgeInsets.zero] inside an already padded list.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final caption = this.caption;
    final toned = children.any(
      (child) => child is SettingsTile && child.tone != null,
    );
    final leadingWidth = toned ? settingsToneSize : 24.0;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(
                left: BocSpace.xxs,
                bottom: BocSpace.xs,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  caption,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(BocRadius.md),
              border: Theme.of(context).brightness == Brightness.dark
                  ? Border.all(color: colors.border)
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(BocRadius.md),
              child: Column(
                children: [
                  for (var index = 0; index < children.length; index++) ...[
                    children[index],
                    if (index != children.length - 1)
                      Divider(
                        height: 1,
                        indent: BocSpace.md + leadingWidth + BocSpace.sm,
                        color: colors.border,
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Width and height of the coloured square behind a toned [SettingsTile] icon.
const double settingsToneSize = 40;

/// A [SettingsTile]'s frame, shared with [SettingsTileSkeleton].
const double _settingsRowMinHeight = 56;
const _settingsRowPadding = EdgeInsets.symmetric(
  horizontal: BocSpace.md,
  vertical: BocSpace.sm,
);
const double _settingsSubtitleGap = 2;

/// The coloured square behind a [SettingsTile] icon.
enum SettingsTileTone { blue, gold, green, neutral }

/// One settings row: icon, title, subtitle and a trailing chevron, switch or
/// tag. Rows are at least 56px tall and tappable across their full width.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.iconUrl,
    this.tone,
    super.key,
  }) : _toggleValue = null,
       _onToggle = null,
       squashMotion = false;

  /// A row whose whole surface toggles [value]. A null [onChanged] disables
  /// the row, e.g. for a capability that is not available yet. [squashMotion]
  /// swaps the Material switch for [BocSquashSwitch].
  const SettingsTile.toggle({
    required this.icon,
    required this.title,
    required this.subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    this.trailing,
    this.titleColor,
    this.tone,
    this.squashMotion = false,
    super.key,
  }) : onTap = null,
       iconUrl = null,
       _toggleValue = value,
       _onToggle = onChanged;

  final IconData icon;

  /// An https image shown in place of [icon], e.g. a provider logo; [icon]
  /// stays while it loads and when it fails.
  final String? iconUrl;

  /// Draws the icon on a coloured square; ignored when [iconUrl] is set.
  final SettingsTileTone? tone;
  final String title;
  final String subtitle;

  /// Shown before the chevron or switch, e.g. a "Not available yet" tag.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Overrides the title colour, e.g. error text for "Delete account".
  final Color? titleColor;
  final bool? _toggleValue;
  final ValueChanged<bool>? _onToggle;

  /// Draws the toggle as a [BocSquashSwitch]; only device preferences opt in.
  final bool squashMotion;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final toggleValue = _toggleValue;
    final onToggle = _onToggle;
    final isToggle = toggleValue != null;
    final enabled = isToggle ? onToggle != null : true;
    // At large text sizes a tag beside the chevron or switch would squeeze
    // the title, so it moves under the subtitle instead.
    final stackTrailing = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget end = isToggle
        ? ExcludeSemantics(
            child: squashMotion
                ? BocSquashSwitch(value: toggleValue, onChanged: onToggle)
                : Switch(value: toggleValue, onChanged: onToggle),
          )
        : onTap == null
        ? const SizedBox.shrink()
        : Icon(IconsaxPlusLinear.arrow_right_3, color: colors.textTertiary);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _settingsRowMinHeight),
      child: Padding(
        padding: _settingsRowPadding,
        child: Row(
          children: [
            _leading(context, theme, colors),
            const SizedBox(width: BocSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color:
                          titleColor ?? (enabled ? null : colors.textDisabled),
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: _settingsSubtitleGap),
                    MoneyAwareText(subtitle, style: theme.textTheme.bodySmall),
                  ],
                  if (trailing != null && stackTrailing) ...[
                    const SizedBox(height: BocSpace.xxs),
                    trailing!,
                  ],
                ],
              ),
            ),
            if (trailing != null && !stackTrailing) ...[
              const SizedBox(width: BocSpace.xs),
              trailing!,
            ],
            const SizedBox(width: BocSpace.xs),
            end,
          ],
        ),
      ),
    );
    if (isToggle) {
      return MergeSemantics(
        child: Semantics(
          toggled: toggleValue,
          enabled: enabled,
          child: InkWell(
            onTap: onToggle == null ? null : () => onToggle(!toggleValue),
            child: row,
          ),
        ),
      );
    }
    return InkWell(onTap: onTap, child: row);
  }

  Widget _leading(
    BuildContext context,
    ThemeData theme,
    BocSemanticColors colors,
  ) {
    final url = iconUrl;
    final hasImage = url != null && Uri.tryParse(url)?.scheme == 'https';
    final tone = this.tone;
    if (tone != null && !hasImage) {
      final (background, foreground) = switch (tone) {
        SettingsTileTone.blue => (colors.bluePale, colors.blueStrong),
        SettingsTileTone.gold => (colors.goldPale, colors.goldStrong),
        SettingsTileTone.green => (colors.successContainer, colors.successText),
        SettingsTileTone.neutral => (colors.surfaceMuted, colors.textPrimary),
      };
      return Container(
        width: settingsToneSize,
        height: settingsToneSize,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(BocRadius.sm),
        ),
        child: Icon(icon, size: 24, color: titleColor ?? foreground),
      );
    }
    final fallback = Icon(
      icon,
      size: 24,
      color:
          titleColor ??
          (theme.brightness == Brightness.dark
              ? colors.textPrimary
              : BocColors.navy),
    );
    if (!hasImage) return fallback;
    return CachedNetworkImage(
      imageUrl: url,
      width: 24,
      height: 24,
      fit: BoxFit.contain,
      memCacheWidth: (24 * MediaQuery.devicePixelRatioOf(context)).round(),
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}

/// An untoned [SettingsTile]'s shape while its value loads: icon, title and
/// subtitle bars in the tile's frame. Meant for a [SettingsGroup] inside a
/// skeleton whose handoff owns the loading announcement.
class SettingsTileSkeleton extends StatelessWidget {
  const SettingsTileSkeleton({
    this.titleWidth = 96,
    this.subtitleWidth = 160,
    super.key,
  });

  final double titleWidth;
  final double subtitleWidth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _settingsRowMinHeight),
      child: Padding(
        padding: _settingsRowPadding,
        child: Row(
          children: [
            // The untoned icon's 24 px box.
            const AppShimmerBlock(width: 24, height: 24),
            const SizedBox(width: BocSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppShimmerLine(style: text.titleSmall, width: titleWidth),
                  const SizedBox(height: _settingsSubtitleGap),
                  AppShimmerLine(style: text.bodySmall, width: subtitleWidth),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
