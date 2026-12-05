import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';

const _cardHeight = 96.0;
const _viewportFraction = 0.88;

/// One tappable offer in [HomePromoStrip].
class HomePromo {
  const HomePromo({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String title;

  /// Empty when the promo has no supporting line.
  final String subtitle;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
}

/// Home's promo strip: nothing for no promos, a full-width card for one, and
/// a swipeable row with page dots for two or three. Optional: no error UI,
/// and it never advances on its own.
class HomePromoStrip extends StatefulWidget {
  const HomePromoStrip({required this.promos, super.key});

  final List<HomePromo> promos;

  @override
  State<HomePromoStrip> createState() => _HomePromoStripState();
}

class _HomePromoStripState extends State<HomePromoStrip> {
  final _controller = PageController(viewportFraction: _viewportFraction);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final promos = widget.promos;
    if (promos.isEmpty) return const SizedBox.shrink();
    if (promos.length == 1) {
      return Padding(
        padding: const EdgeInsets.only(top: BocSpace.md),
        child: _PromoCard(promo: promos.first),
      );
    }
    final colors = context.bocColors;
    final page = _page.clamp(0, promos.length - 1);
    return Padding(
      padding: const EdgeInsets.only(top: BocSpace.md),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final pageWidth =
                  constraints.maxWidth * _viewportFraction - BocSpace.xs;
              // Hidden copies of every card set the height to the tallest
              // one, so full text fits at any width or text scale.
              return Stack(
                children: [
                  SizedBox(width: constraints.maxWidth),
                  for (final promo in promos)
                    Visibility(
                      visible: false,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: SizedBox(
                        width: pageWidth,
                        child: _PromoCard(promo: promo),
                      ),
                    ),
                  Positioned.fill(
                    child: PageView.builder(
                      controller: _controller,
                      padEnds: false,
                      itemCount: promos.length,
                      onPageChanged: (value) => setState(() => _page = value),
                      itemBuilder: (context, index) => Padding(
                        padding: EdgeInsets.only(
                          right: index == promos.length - 1 ? 0 : BocSpace.xs,
                        ),
                        child: _PromoCard(promo: promos[index]),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: BocSpace.xs),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < promos.length; i++)
                  Container(
                    width: BocSpace.xs,
                    height: BocSpace.xs,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == page
                          ? colors.textSecondary
                          : colors.textDisabled,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo});

  final HomePromo promo;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final hasSubtitle = promo.subtitle.isNotEmpty;
    return Semantics(
      button: true,
      label: hasSubtitle ? '${promo.title}. ${promo.subtitle}' : promo.title,
      excludeSemantics: true,
      onTap: promo.onTap,
      child: Material(
        color: promo.background,
        borderRadius: BorderRadius.circular(BocRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: promo.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: _cardHeight,
              minWidth: double.infinity,
            ),
            child: Padding(
              padding: const EdgeInsets.all(BocSpace.md),
              child: Row(
                children: [
                  Icon(promo.icon, size: 28, color: promo.foreground),
                  const SizedBox(width: BocSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          promo.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        if (hasSubtitle) ...[
                          const SizedBox(height: BocSpace.xxs),
                          Text(
                            promo.subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: BocSpace.xs),
                  Icon(
                    IconsaxPlusLinear.arrow_right_3,
                    color: colors.textTertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
