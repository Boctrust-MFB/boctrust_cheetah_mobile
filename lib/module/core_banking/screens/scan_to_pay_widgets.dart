import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import '../../../app/theme.dart';
import '../../app_flow/app_ui.dart';
import '../model/interbank_models.dart';

/// Shows ten digits grouped as `0200 193 764`, the way they're printed on
/// most account slips. The field's value keeps the spaces; read it through
/// [accountDigits]. The caret stays after the digit it followed.
class AccountNumberGroupingFormatter extends TextInputFormatter {
  const AccountNumberGroupingFormatter();

  static String group(String digits) {
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 4 || i == 7) b.write(' ');
      b.write(digits[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final caret = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final before = accountDigits(newValue.text.substring(0, caret));
    var digits = accountDigits(newValue.text);
    if (digits.length > 10) digits = digits.substring(0, 10);
    final text = group(digits);
    final keep = math.min(before.length, digits.length);
    final offset = keep == 0 ? 0 : group(digits.substring(0, keep)).length;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

final _nonDigits = RegExp(r'\D');

/// The plain digits of a grouped account number.
String accountDigits(String text) => text.replaceAll(_nonDigits, '');

/// Dims everything outside the scan frame and draws its corners. Gold while
/// reading, green once a number has locked.
class ScanFramePainter extends CustomPainter {
  ScanFramePainter({
    required this.frame,
    required this.locked,
    required this.sweep,
    required this.scanning,
    required this.scrim,
    required this.accent,
    required this.lockedAccent,
  }) : super(repaint: sweep);

  final Rect frame;
  final bool locked;
  final bool scanning;
  final Animation<double> sweep;
  final Color scrim;
  final Color accent;
  final Color lockedAccent;

  static const _radius = 20.0;
  static const _arm = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(frame, const Radius.circular(_radius));
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(hole),
      ),
      Paint()..color = scrim,
    );

    final color = locked ? lockedAccent : accent;
    final corner = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final f = frame;
    const r = _radius;
    for (final (origin, dx, dy) in [
      (f.topLeft, 1.0, 1.0),
      (f.topRight, -1.0, 1.0),
      (f.bottomLeft, 1.0, -1.0),
      (f.bottomRight, -1.0, -1.0),
    ]) {
      final path = Path()
        ..moveTo(origin.dx, origin.dy + dy * (r + _arm))
        ..lineTo(origin.dx, origin.dy + dy * r)
        ..arcToPoint(
          Offset(origin.dx + dx * r, origin.dy),
          radius: const Radius.circular(r),
          clockwise: dx * dy > 0,
        )
        ..lineTo(origin.dx + dx * (r + _arm), origin.dy);
      canvas.drawPath(path, corner);
    }

    if (scanning && !locked) {
      final y = f.top + 12 + (f.height - 24) * sweep.value;
      final line = Rect.fromLTWH(f.left + 16, y - 1, f.width - 32, 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(line, const Radius.circular(1)),
        Paint()
          ..shader = LinearGradient(
            colors: [
              accent.withValues(alpha: 0),
              accent,
              accent.withValues(alpha: 0),
            ],
          ).createShader(line),
      );
      final glow = Rect.fromLTWH(f.left + 16, y - 18, f.width - 32, 18);
      canvas.drawRect(
        glow,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: 0.18),
            ],
          ).createShader(glow),
      );
    }
  }

  @override
  bool shouldRepaint(ScanFramePainter old) =>
      old.frame != frame ||
      old.locked != locked ||
      old.scanning != scanning ||
      old.scrim != scrim;
}

/// A round translucent control for the dark camera bar.
class ScanBarButton extends StatelessWidget {
  const ScanBarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.busy = false,
    this.iconState,
    super.key,
  });

  final IconData icon;

  /// When set, glyph changes crossfade; the button still owns semantics.
  final Object? iconState;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final bool busy;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: busy ? null : onPressed,
    style: IconButton.styleFrom(
      backgroundColor: active ? BocColors.goldLight : const Color(0x33FFFFFF),
      foregroundColor: active ? BocColors.navy : Colors.white,
      disabledForegroundColor: Colors.white54,
      disabledBackgroundColor: const Color(0x1AFFFFFF),
      fixedSize: const Size.square(44),
    ),
    icon: busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : iconState == null
        ? Icon(icon, size: 22)
        : BocAnimatedIcon(state: iconState!, child: Icon(icon, size: 22)),
  );
}

/// A short status line in a pill under the scan frame.
class ScanHintPill extends StatelessWidget {
  const ScanHintPill({required this.text, this.icon, this.tone, super.key});

  final String text;
  final IconData? icon;
  final Color? tone;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: BocMotion.fast,
    child: DecoratedBox(
      key: ValueKey(text),
      decoration: BoxDecoration(
        color: BocColors.scrimStrong,
        borderRadius: BorderRadius.circular(BocRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BocSpace.md,
          vertical: BocSpace.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: tone ?? Colors.white),
              const SizedBox(width: BocSpace.xs),
            ],
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What fills the camera area when there's no live preview: asking for
/// access, access turned off, or no usable camera.
class ScanCameraMessage extends StatelessWidget {
  const ScanCameraMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: BocSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              color: Color(0x26E5C367),
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 72,
              child: Icon(icon, size: 32, color: BocColors.goldLight),
            ),
          ),
          const SizedBox(height: BocSpace.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: BocSpace.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFDCE5F0), height: 1.4),
          ),
          if (actionLabel case final label?) ...[
            const SizedBox(height: BocSpace.lg),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: BocColors.goldLight,
                foregroundColor: BocColors.navy,
                minimumSize: const Size(200, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(BocRadius.sm),
                ),
              ),
              onPressed: onAction,
              child: Text(label),
            ),
          ],
        ],
      ),
    ),
  );
}

/// A bank suggestion chip with the bank's initial.
class ScanBankChip extends StatelessWidget {
  const ScanBankChip({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.busy = false,
    this.icon,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.bocColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = selected
        ? (dark ? BocColors.goldLight : BocColors.navy)
        : c.surfaceMuted;
    final ink = selected
        ? (dark ? BocColors.navy : BocColors.goldLight)
        : c.textPrimary;
    final initial = label.trim().isEmpty ? '?' : label.trim()[0].toUpperCase();
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BocRadius.pill),
          side: BorderSide(color: selected ? fill : c.border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: selected
                      ? ink.withValues(alpha: 0.18)
                      : c.goldPale,
                  child: busy
                      ? SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ink,
                          ),
                        )
                      : icon != null
                      ? Icon(
                          icon,
                          size: 15,
                          color: selected ? ink : c.goldStrong,
                        )
                      : Text(
                          initial,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? ink : c.goldStrong,
                          ),
                        ),
                ),
                const SizedBox(width: BocSpace.xs),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The recipient as the bank confirmed it, for the customer to check before
/// any amount is entered. Returns true to continue.
Future<bool> confirmScannedRecipient(
  BuildContext context,
  ResolvedRecipient recipient,
) async {
  HapticFeedback.lightImpact();
  final go = await AppActionSheet.show<bool>(
    context: context,
    emphasis: BocModalEmphasis.consequential,
    builder: (sheet) => AppActionSheet(
      icon: IconsaxPlusLinear.user_tick,
      title: 'Confirm recipient',
      subtitle:
          'The bank confirmed this account. Check the name before you '
          'continue.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RecipientCard(recipient: recipient),
          const SizedBox(height: BocSpace.lg),
          PrimaryButton(
            label: 'Continue',
            icon: IconsaxPlusLinear.arrow_right_3,
            onPressed: () => Navigator.of(sheet).pop(true),
          ),
          const SizedBox(height: BocSpace.xs),
          SecondaryButton(
            label: 'Not this account',
            onPressed: () => Navigator.of(sheet).pop(false),
          ),
        ],
      ),
    ),
  );
  return go ?? false;
}

class _RecipientCard extends StatelessWidget {
  const _RecipientCard({required this.recipient});

  final ResolvedRecipient recipient;

  static String _initials(String name) {
    final words = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && RegExp('[A-Za-z]').hasMatch(w[0]))
        .take(2);
    final s = words.map((w) => w[0].toUpperCase()).join();
    return s.isEmpty ? '#' : s;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bocColors;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(BocRadius.md),
        border: Border.all(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(BocSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: c.goldPale,
                  child: Text(
                    _initials(recipient.name),
                    style: TextStyle(
                      color: c.goldStrong,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: BocSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recipient.name,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            IconsaxPlusBold.verify,
                            size: 14,
                            color: c.successText,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Name confirmed by the bank',
                              style: text.bodySmall?.copyWith(
                                color: c.successText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: BocSpace.md),
            Divider(height: 1, color: c.border),
            const SizedBox(height: BocSpace.sm),
            _Row(label: 'Bank', value: recipient.bankName),
            const SizedBox(height: BocSpace.xs),
            _Row(
              label: 'Account number',
              value: AccountNumberGroupingFormatter.group(
                recipient.accountNumber,
              ),
              figures: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.figures = false});

  final String label;
  final String value;
  final bool figures;

  @override
  Widget build(BuildContext context) {
    final c = context.bocColors;
    final text = Theme.of(context).textTheme;
    final style = text.bodyMedium?.copyWith(
      color: c.textPrimary,
      fontWeight: FontWeight.w600,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.bodyMedium?.copyWith(color: c.textTertiary)),
        const SizedBox(width: BocSpace.md),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: figures ? style?.figures : style,
          ),
        ),
      ],
    );
  }
}
