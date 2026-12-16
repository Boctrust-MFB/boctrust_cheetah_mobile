part of '../app_flow/app_ui.dart';

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.decorativeEdge = false,
    this.elevation = BocSurfaceElevation.flat,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Draws the faint [bocDecorativeEdge] instead of the solid divider edge.
  final bool decorativeEdge;

  /// Shadows from [bocSurfaceShadows], painted outside the card's bounds.
  final BocSurfaceElevation elevation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    // One radius for the fill, edge, shadow and ink.
    final radius = BorderRadius.circular(BocRadius.md);
    final shadows = bocSurfaceShadows(
      elevation,
      brightness: theme.brightness,
      highContrast: highContrast,
    );
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: radius,
        border: Border.all(
          width: decorativeEdge && highContrast ? 2 : 1,
          color: decorativeEdge
              ? bocDecorativeEdge(
                  brightness: theme.brightness,
                  highContrast: highContrast,
                  border: theme.dividerColor,
                )
              : theme.dividerColor,
        ),
        // Null rather than empty, so a flat card's decoration is unchanged.
        boxShadow: shadows.isEmpty ? null : shadows,
      ),
      child: child,
    );
    if (onTap == null) return card;
    return InkWell(borderRadius: radius, onTap: onTap, child: card);
  }
}

/// Displays an API-supplied balance.
///
/// This widget renders values only. It never parses money, derives a balance,
/// or supplies a placeholder amount — [balance] must already be formatted by
/// the screen or view model. While [loading] with no balance yet, it shows a
/// neutral placeholder rather than inventing a number.
/// The navy wallet card (Figma "Main Wallet"). Renders only the values it is
/// given; a missing balance shows as unavailable, never as a sample amount.
class BalanceCard extends StatelessWidget {
  const BalanceCard({
    required this.label,
    required this.balance,
    required this.hidden,
    required this.onToggle,
    this.accountNumber,
    this.accountName,
    this.bankName,
    this.onCopyAccountNumber,
    this.tier,
    this.note,
    this.statusLabel,
    this.loading = false,
    this.frozenLabel,
    this.summary,
    this.goldTreatment = false,
    super.key,
  });

  final String label;

  /// Home opts in; the tier check keeps the premium treatment exclusive.
  final bool goldTreatment;

  /// The exact last-30-days in/out, shown under the account details. Null
  /// hides the line.
  final HomeFlowSummary? summary;

  /// Set when the account is frozen: the card takes a cool frost tint and
  /// edge and shows this label with a lock. Null leaves the card unchanged.
  final String? frozenLabel;

  /// Preformatted display balance, or null when none has been returned yet.
  final String? balance;
  final bool hidden;
  final VoidCallback onToggle;

  /// Shown under the balance with a copy button, when the server supplied
  /// it.
  final String? accountNumber;

  /// The name on the funding account, when the server provides it.
  final String? accountName;

  /// The funding bank, shown under [accountNumber] when supplied.
  final String? bankName;

  /// Resolves true only when the number reached the clipboard.
  final Future<bool> Function()? onCopyAccountNumber;

  /// The customer's current KYC tier, shown as a badge.
  final int? tier;

  /// A server-supplied line under the balance, e.g. interest earned today.
  final String? note;
  final String? statusLabel;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final value = balance;
    final account = accountNumber;
    final name = accountName;
    final tier = this.tier;
    final note = this.note;
    final status = statusLabel;
    final frozen = frozenLabel;
    final gold = goldTreatment && tier == 3;
    final accent = colors.onNavy;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: gold ? BocColors.goldLight : colors.onNavyMuted,
    );
    final bank = bankName;
    final flow = summary;
    final moneyIn = flow == null
        ? null
        : formatApiAmount(flow.moneyIn, currency: 'NGN');
    final moneyOut = flow == null
        ? null
        : formatApiAmount(flow.moneyOut, currency: 'NGN');
    final identityStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onNavy,
    );

    return NavyCardBackground(
      goldTreatment: gold,
      minHeight: 126,
      foregroundDecoration: frozen == null
          ? null
          : BoxDecoration(
              // A translucent frost edge and tint over the navy; the content
              // underneath stays fully visible and tappable.
              color: colors.info.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(BocRadius.md),
              border: Border.all(
                color: colors.onNavyMuted.withValues(alpha: 0.55),
                width: 1.5,
              ),
            ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BocSpace.md,
          BocSpace.xs,
          BocSpace.xs,
          BocSpace.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(child: Text(label, style: muted)),
                      const SizedBox(height: BocSpace.minTouch),
                      if (loading)
                        Padding(
                          padding: const EdgeInsets.only(left: BocSpace.xs),
                          child: SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.onNavyMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (tier != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: BocSpace.xs),
                    child: BocTierPill(tier: tier, goldTreatment: gold),
                  ),
                ],
              ],
            ),
            if (frozen != null)
              Semantics(
                container: true,
                label: frozen,
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      IconsaxPlusLinear.lock,
                      size: 16,
                      color: colors.onNavyMuted,
                    ),
                    const SizedBox(width: BocSpace.xxs),
                    Flexible(
                      child: Text(
                        frozen,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onNavyMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Flexible(
                  child: value == null
                      ? Semantics(
                          label: '$label unavailable',
                          excludeSemantics: true,
                          child: Text(
                            '—',
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: colors.onNavy,
                            ),
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: BocMoneyText(
                            value,
                            hidden: hidden,
                            // The visible label is read just before this.
                            semanticsLabel: 'Available',
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: colors.onNavy,
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: BocSpace.xs),
                IconButton(
                  tooltip: hidden ? 'Show balance' : 'Hide balance',
                  onPressed: onToggle,
                  icon: BocAnimatedIcon(
                    state: hidden,
                    child: SvgPicture.asset(
                      hidden
                          ? 'assets/svg/eye_slash.svg'
                          : 'assets/svg/eye.svg',
                      width: 20,
                      height: 20,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: BocSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (account != null)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            account,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(
                                  color: accent,
                                  fontWeight: FontWeight.w700,
                                )
                                .figures,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (onCopyAccountNumber != null)
                          IconTheme.merge(
                            data: IconThemeData(color: accent),
                            child: BocCopyFeedback(
                              onCopy: onCopyAccountNumber,
                              builder: (_, onPressed, copied) => IconButton(
                                tooltip: 'Copy account number',
                                onPressed: onPressed,
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: BocAnimatedIcon(
                                  state: copied,
                                  child: copied
                                      ? Icon(
                                          IconsaxPlusLinear.tick_circle,
                                          size: 18,
                                          color: accent,
                                        )
                                      : SvgPicture.asset(
                                          'assets/svg/copy.svg',
                                          width: 18,
                                          height: 18,
                                          colorFilter: gold
                                              ? ColorFilter.mode(
                                                  accent,
                                                  BlendMode.srcIn,
                                                )
                                              : null,
                                        ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  if (note != null)
                    Text(
                      note,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onNavyMuted,
                      ),
                    ),
                  if (status != null)
                    Text(
                      status,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: BocColors.goldLight,
                      ),
                    ),
                ],
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                // One line when "Name · Bank" fits, else two as before.
                final joined = account != null && name != null && bank != null
                    ? '$name · $bank'
                    : null;
                var fits = false;
                if (joined != null) {
                  final painter = TextPainter(
                    text: TextSpan(text: joined, style: identityStyle),
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                    maxLines: 1,
                  );
                  try {
                    painter.layout(maxWidth: constraints.maxWidth);
                    fits = !painter.didExceedMaxLines;
                  } finally {
                    painter.dispose();
                  }
                }
                if (fits && joined != null) {
                  return Text(
                    joined,
                    style: identityStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (account != null && name != null)
                      Text(name, style: identityStyle),
                    if (account != null && bank != null)
                      Text(
                        bank,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onNavyMuted,
                        ),
                      ),
                  ],
                );
              },
            ),
            if (moneyIn != null && moneyOut != null) ...[
              const SizedBox(height: BocSpace.xs),
              Padding(
                padding: const EdgeInsets.only(right: BocSpace.xs),
                child: Semantics(
                  container: true,
                  excludeSemantics: true,
                  label: hidden
                      ? 'Last 30 days: amounts hidden'
                      : 'Last 30 days: money in $moneyIn, money out '
                            '$moneyOut',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: colors.onNavyMuted.withValues(alpha: 0.25),
                      ),
                      const SizedBox(height: BocSpace.xs),
                      Wrap(
                        spacing: BocSpace.sm,
                        runSpacing: BocSpace.xxs,
                        children: [
                          Text(
                            'Last 30 days',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onNavyMuted,
                            ),
                          ),
                          Text(
                            '↓ In ${hidden ? '₦ ••••••' : moneyIn}',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: colors.onNavy)
                                .figures,
                          ),
                          Text(
                            '↑ Out ${hidden ? '₦ ••••••' : moneyOut}',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: colors.onNavy)
                                .figures,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The navy wallet-card surface (Figma "Main Wallet"): gradient, wave art,
/// noise and cheetah watermark, with [child] drawn on top. Shared by the Home
/// balance card and the Account identity card.
class NavyCardBackground extends StatelessWidget {
  const NavyCardBackground({
    required this.child,
    this.padding,
    this.foregroundDecoration,
    this.minHeight,
    this.goldTreatment = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Decoration? foregroundDecoration;
  final double? minHeight;
  final bool goldTreatment;

  /// Figma frame size the decorative layer is laid out against.
  static const _designSize = Size(358, 126);

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    return Container(
      width: double.infinity,
      constraints: minHeight == null
          ? null
          : BoxConstraints(minHeight: minHeight!),
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: foregroundDecoration,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: goldTreatment
              ? const [Color(0xFF07111E), Color(0xFF030A12)]
              : const [BocColors.navy2, BocColors.navy],
        ),
        borderRadius: BorderRadius.circular(BocRadius.md),
        border: goldTreatment
            ? Border.all(
                color: BocColors.goldLight.withValues(alpha: 0.42),
                width: 0.8,
              )
            : dark
            ? Border.all(color: colors.onNavyMuted.withValues(alpha: 0.20))
            : null,
      ),
      child: Stack(
        children: [
          // Decorative art from the Figma frame, scaled with the card.
          Positioned.fill(
            child: ExcludeSemantics(
              child: goldTreatment
                  ? const CustomPaint(painter: _GoldFlexArt())
                  : FittedBox(
                      fit: BoxFit.cover,
                      alignment: Alignment.topLeft,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox.fromSize(
                        size: _designSize,
                        child: const _WalletCardArt(),
                      ),
                    ),
            ),
          ),
          Positioned.fill(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: 0.1,
                child: Image.asset(
                  'assets/img/wallet_noise.png',
                  repeat: ImageRepeat.repeat,
                  filterQuality: FilterQuality.none,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) => Align(
                  alignment: Alignment.bottomRight,
                  child: SvgPicture.asset(
                    goldTreatment
                        ? 'assets/svg/cheetah_card_watermark.svg'
                        : 'assets/svg/cheetah_silhouette.svg',
                    height: box.maxHeight * (goldTreatment ? 0.55 : 0.45),
                    colorFilter: ColorFilter.mode(
                      goldTreatment
                          ? const Color(0xFFD4E2EF).withValues(alpha: 0.12)
                          : colors.onNavy,
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
            ),
          ),
          content,
        ],
      ),
    );
  }
}

/// Wave lines and the soft rounded highlight from the Figma wallet frame,
/// positioned in the frame's 358×126 coordinate space.
class _WalletCardArt extends StatelessWidget {
  const _WalletCardArt();

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 239.22,
          top: 83.89,
          width: 183.367,
          height: 132.292,
          child: Center(
            child: Transform.rotate(
              angle: -167.62 * math.pi / 180,
              child: Container(
                width: 166,
                height: 99,
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F9).withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(58.5),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: -192,
          top: -179,
          width: 709.933,
          height: 535.65,
          child: Center(
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(1, -1, 1)
                ..rotateZ(-6.56 * math.pi / 180),
              child: SvgPicture.asset(
                'assets/svg/wallet_waves.svg',
                width: 662.338,
                height: 464.099,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared Home/Account capsule. The original seal and green lapels are
/// drawn at full opacity; only the capsule gets the very subtle relief.
class BocTierPill extends StatelessWidget {
  const BocTierPill({
    required this.tier,
    this.goldTreatment = false,
    this.verified = false,
    super.key,
  });

  final int tier;
  final bool goldTreatment;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final gold = goldTreatment && tier == 3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: gold ? null : colors.onNavy.withValues(alpha: 0.10),
        gradient: gold
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFFFFE9AB).withValues(alpha: 0.09),
                  BocColors.goldLight.withValues(alpha: 0.035),
                  const Color(0xFF000000).withValues(alpha: 0.08),
                ],
              )
            : null,
        border: gold
            ? Border.all(
                color: BocColors.goldLight.withValues(alpha: 0.55),
                width: 0.7,
              )
            : null,
        borderRadius: BorderRadius.circular(
          gold ? BocRadius.pill : BocRadius.sm,
        ),
        boxShadow: gold
            ? const [
                BoxShadow(
                  color: Color(0x18000000),
                  offset: Offset(0, 0.5),
                  blurRadius: 1,
                ),
              ]
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BocSpace.xs,
          vertical: BocSpace.xxs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: BocTierBadge(tier: tier, isActive: true, size: 16),
            ),
            const SizedBox(width: BocSpace.xxs),
            Text(
              'Tier $tier',
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: BocColors.goldLight),
            ),
            if (verified) ...[
              const SizedBox(width: BocSpace.xxs),
              const Icon(
                IconsaxPlusLinear.tick_circle,
                size: 14,
                color: BocColors.goldLight,
                semanticLabel: 'Verified',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The scalloped KYC tier badge with the tier number.
class BocTierBadge extends StatelessWidget {
  const BocTierBadge({
    required this.tier,
    this.size = 24,
    this.isActive = false,
    super.key,
  });

  final int tier;
  final double size;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final asset = switch (tier) {
      1 => 'assets/svg/tier_1.svg',
      2 => 'assets/svg/tier_2.svg',
      3 => 'assets/svg/tier_3.svg',
      _ => null,
    };
    final activeColor = switch (tier) {
      1 => const Color(0xFF4F7EB4),
      2 => const Color(0xFFB47AEA),
      3 => const Color(0xFF30BE83),
      _ => null,
    };
    final showLapels = isActive && activeColor != null;
    final badge = asset != null
        ? SvgPicture.asset(
            asset,
            width: size,
            height: size,
            excludeFromSemantics: true,
          )
        : Stack(
            alignment: Alignment.center,
            children: [
              SvgPicture.asset(
                'assets/svg/tier_badge.svg',
                width: size,
                height: size,
              ),
              Text(
                '$tier',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: kFigureFontFamily,
                  fontFamilyFallback: kFigureFontFallback,
                  fontFeatures: kFigureFeatures,
                  fontSize: size * 0.5,
                  fontWeight: FontWeight.w600,
                  color: BocColors.blue,
                  height: 1,
                ),
              ),
            ],
          );
    return Semantics(
      label: 'Tier $tier${showLapels ? ', current tier' : ''}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: showLapels ? size * 31 / 25 : size,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            SizedBox.square(dimension: size, child: badge),
            if (showLapels)
              Positioned.fill(
                child: SvgPicture.asset(
                  'assets/svg/tier_active_lapels.svg',
                  colorFilter: ColorFilter.mode(activeColor, BlendMode.srcIn),
                  excludeFromSemantics: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of the Home quick actions: a tinted icon tile over a label, tappable
/// across the whole column.
class QuickAction extends StatelessWidget {
  const QuickAction({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.semanticLabel,
    super.key,
  });

  final IconData icon;
  final String label;
  final String? semanticLabel;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(BocRadius.md),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72, minWidth: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: BocSpace.xxs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(BocRadius.md),
                    border: Theme.of(context).brightness == Brightness.dark
                        ? Border.all(color: context.bocColors.border)
                        : null,
                  ),
                  child: SizedBox.square(
                    dimension: 56,
                    child: Icon(icon, color: foreground, size: 26),
                  ),
                ),
                const SizedBox(height: BocSpace.xs),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  softWrap: true,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sparse contours and stable matte gold grain, shared by Tier 3 cards.
class _GoldFlexArt extends CustomPainter {
  const _GoldFlexArt();
  @override
  void paint(Canvas canvas, Size size) {
    // Fixed seed prevents the texture from shimmering on rebuild. Tiny,
    // low-opacity particles keep the balance's central region quiet.
    final random = math.Random(703);
    final dust = Paint();
    final count = (size.width * size.height / 95).round().clamp(0, 1800);
    for (var i = 0; i < count; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final quiet =
          x < size.width * 0.65 &&
          y > size.height * 0.22 &&
          y < size.height * 0.66;
      final alpha = (0.035 + random.nextDouble() * 0.14) * (quiet ? 0.30 : 1);
      dust.color = BocColors.goldLight.withValues(alpha: alpha);
      canvas.drawCircle(Offset(x, y), 0.13 + random.nextDouble() * 0.26, dust);
    }
    final line = Paint()
      ..color = BocColors.goldLight.withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.55;
    for (var i = 0; i < 3; i++) {
      final d = i * 18.0;
      canvas.drawPath(
        Path()
          ..moveTo(-30, 68 + d)
          ..cubicTo(24 + d, 42 + d, 104 + d, 40, 130 + d, -30),
        line,
      );
      canvas.drawPath(
        Path()
          ..moveTo(size.width - 140 + d, size.height + 25)
          ..cubicTo(
            size.width - 100 + d,
            size.height - 70,
            size.width + 5,
            size.height - 28 - d,
            size.width + 30,
            8 - d,
          ),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_GoldFlexArt oldDelegate) => false;
}
