import 'dart:async';

import 'package:flutter/material.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';

/// One compact heads-up on Home: what needs attention and how to act.
class HomeNotice {
  const HomeNotice({
    required this.icon,
    required this.title,
    required this.tone,
    required this.onTap,
    this.actionLabel,
    this.actionColor,
  });

  final IconData icon;
  final String title;
  final ApiStateTone tone;

  /// Shown in the tone colour at the row's end; a chevron when null.
  final String? actionLabel;

  /// Overrides the tone colour for [actionLabel], e.g. the brand gold.
  final Color? actionColor;
  final FutureOr<void> Function() onTap;
}

/// Every [HomeNotice] in one grouped card; nothing at all when there are none.
class HomeNoticeList extends StatelessWidget {
  const HomeNoticeList({required this.notices, super.key});

  final List<HomeNotice> notices;

  @override
  Widget build(BuildContext context) {
    if (notices.isEmpty) return const SizedBox.shrink();
    final colors = context.bocColors;
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (index, notice) in notices.indexed) ...[
            if (index > 0)
              Divider(
                height: 1,
                indent: BocSpace.md,
                endIndent: BocSpace.md,
                color: colors.border,
              ),
            _HomeNoticeRow(key: ValueKey(notice.title), notice: notice),
          ],
        ],
      ),
    );
  }
}

class _HomeNoticeRow extends StatefulWidget {
  const _HomeNoticeRow({required this.notice, super.key});

  final HomeNotice notice;

  @override
  State<_HomeNoticeRow> createState() => _HomeNoticeRowState();
}

class _HomeNoticeRowState extends State<_HomeNoticeRow> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.notice.onTap();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final colors = context.bocColors;
    final theme = Theme.of(context);
    final color = apiToneColor(context, notice.tone);
    final label = notice.actionLabel;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget trailing = _busy
        ? SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          )
        : label != null
        ? Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: notice.actionColor ?? color,
              fontWeight: FontWeight.w700,
            ),
          )
        : Icon(
            IconsaxPlusLinear.arrow_right_3,
            size: 18,
            color: colors.textTertiary,
          );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: _run,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BocSpace.md,
                vertical: BocSpace.sm,
              ),
              child: Row(
                children: [
                  RoundedIcon(icon: notice.icon, color: color, size: 40),
                  const SizedBox(width: BocSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          notice.title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        if (stacked) ...[
                          const SizedBox(height: BocSpace.xxs),
                          trailing,
                        ],
                      ],
                    ),
                  ),
                  if (!stacked) ...[
                    const SizedBox(width: BocSpace.sm),
                    trailing,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
