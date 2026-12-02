part of '../app_flow/app_ui.dart';

/// Semantic tone of an [ApiStateCard].
///
/// [blocked] means the backend contract for the feature is not published yet.
/// It is distinct from [error]: there is nothing for the user to retry.
enum ApiStateTone { info, success, warning, error, blocked }

/// The text/glyph colour for [tone], from the status text roles.
Color apiToneColor(BuildContext context, ApiStateTone tone) {
  final colors = context.bocColors;
  return switch (tone) {
    ApiStateTone.info => colors.info,
    ApiStateTone.success => colors.successText,
    ApiStateTone.warning => colors.warningText,
    ApiStateTone.error => colors.errorText,
    ApiStateTone.blocked => colors.textTertiary,
  };
}

/// Shared card for the non-data states of an API-driven section:
/// empty, error, informational, and contract-blocked.
///
/// Renders at most one action. Colour is never the only signal — every tone
/// pairs its colour with an icon and explicit text.
class ApiStateCard extends StatelessWidget {
  const ApiStateCard({
    required this.title,
    required this.message,
    required this.tone,
    this.actionLabel,
    this.onAction,
    super.key,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'Provide both actionLabel and onAction, or neither.',
       );

  final String title;
  final String message;
  final ApiStateTone tone;
  final String? actionLabel;
  final FutureOr<void> Function()? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = apiToneColor(context, tone);
    final label = actionLabel;
    final action = onAction;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RoundedIcon(icon: _icon, color: color, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    MoneyAwareText(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.bocColors.textMain,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (label != null && action != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: _ApiRetryButton(
                label: label,
                color: color,
                onPressed: action,
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData get _icon => switch (tone) {
    ApiStateTone.info => IconsaxPlusLinear.info_circle,
    ApiStateTone.success => IconsaxPlusLinear.tick_circle,
    ApiStateTone.warning => IconsaxPlusLinear.danger,
    ApiStateTone.error => IconsaxPlusLinear.warning_2,
    ApiStateTone.blocked => IconsaxPlusLinear.lock,
  };
}

class _ApiRetryButton extends StatefulWidget {
  const _ApiRetryButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final FutureOr<void> Function() onPressed;

  @override
  State<_ApiRetryButton> createState() => _ApiRetryButtonState();
}

class _ApiRetryButtonState extends State<_ApiRetryButton> {
  bool _loading = false;

  Future<void> _run() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _loading ? null : _run,
    style: TextButton.styleFrom(
      foregroundColor: widget.color,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    child: Semantics(
      label: _loading ? '${widget.label}, in progress' : null,
      child: _loading
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: widget.color,
                  ),
                ),
                const SizedBox(width: BocSpace.xs),
                Text(widget.label),
              ],
            )
          : Text(widget.label),
    ),
  );
}

/// Section-level loading state with a descriptive semantics label.
///
/// Never expose a bare indeterminate spinner — screen readers need to know
/// what is loading.
class ApiLoadingSection extends StatelessWidget {
  const ApiLoadingSection({
    required this.label,
    this.compact = false,
    super.key,
  });

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 12 : 28),
        child: Column(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            if (!compact) ...[
              const SizedBox(height: 12),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.bocColors.textMain,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
