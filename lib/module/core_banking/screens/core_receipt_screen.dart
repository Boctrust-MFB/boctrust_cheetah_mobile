import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../app/support_contacts.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../../app_flow/flow_page.dart';
import '../model/core_account_transactions.dart';

/// A posted row that was not reversed is a completed transaction.
bool hasReceipt(CoreAccountTransaction row) =>
    !row.reversed && row.reference != null && row.date != null;

final _dateFormat = DateFormat('d MMM yyyy, h:mm a');

/// Local time with its zone, e.g. "30 Nov 2026, 10:41 AM WAT".
String _zoned(DateTime time) {
  final local = time.toLocal();
  return '${_dateFormat.format(local)} ${local.timeZoneName}';
}

/// The last four digits only: the receipt is shared as an image.
String _masked(String account) => account.length > 4
    ? '•••• ${account.substring(account.length - 4)}'
    : account;

/// What kind of money movement this was, as far as Core's narration says.
String _typeLabel(CoreAccountTransaction row) {
  if (row.type == CoreTransactionType.credit) return 'Money received';
  final narration = row.narration?.toLowerCase() ?? '';
  bool has(List<String> words) => words.any(narration.contains);
  if (has(['airtime', 'top-up', 'topup', 'recharge'])) return 'Airtime';
  if (has(['data bundle', 'data plan', 'data subscription'])) return 'Data';
  if (has(['bill', 'electricity', 'cable', 'dstv', 'gotv'])) {
    return 'Bill payment';
  }
  if (has(['transfer', 'trf'])) return 'Transfer';
  return 'Money sent';
}

class CoreReceiptScreen extends ConsumerStatefulWidget {
  const CoreReceiptScreen({required this.row, this.accountNumber, super.key});

  final CoreAccountTransaction row;
  final String? accountNumber;

  @override
  ConsumerState<CoreReceiptScreen> createState() => _CoreReceiptScreenState();
}

enum _ShareFormat { image, pdf }

class _CoreReceiptScreenState extends FlowPageState<CoreReceiptScreen> {
  static const _pixelRatio = 3.0;

  final _boundary = GlobalKey();
  late final DateTime _generatedAt;
  _ShareFormat? _sharing;

  @override
  void initState() {
    super.initState();
    _generatedAt = DateTime.now();
  }

  Future<Uint8List> _capture() async {
    final boundary =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawRect(Offset.zero & size, Paint()..color = Colors.white)
      ..drawImage(image, Offset.zero, Paint());
    final flattened = await recorder.endRecording().toImage(
      image.width,
      image.height,
    );
    final data = await flattened.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  /// One page the size of the receipt image, so the PDF looks the same.
  Future<Uint8List> _pdf(Uint8List png) async {
    final image = pw.MemoryImage(png);
    final page = PdfPageFormat(
      image.width! / _pixelRatio,
      image.height! / _pixelRatio,
    );
    final doc = pw.Document()
      ..addPage(pw.Page(pageFormat: page, build: (_) => pw.Image(image)));
    return doc.save();
  }

  Future<void> _share(BuildContext buttonContext, _ShareFormat format) async {
    if (_sharing != null) return;
    final box = buttonContext.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = format);
    try {
      final png = await _capture();
      final file = switch (format) {
        _ShareFormat.image => XFile.fromData(
          png,
          mimeType: 'image/png',
          name: 'cheetah-receipt.png',
        ),
        _ShareFormat.pdf => XFile.fromData(
          await _pdf(png),
          mimeType: 'application/pdf',
          name: 'cheetah-receipt.pdf',
        ),
      };
      await SharePlus.instance.share(
        ShareParams(files: [file], sharePositionOrigin: origin),
      );
    } catch (_) {
      showErrorMessage("Couldn't share the receipt. Try again.");
    } finally {
      if (mounted) setState(() => _sharing = null);
    }
  }

  Future<void> _copyReference(String reference) async {
    await Clipboard.setData(ClipboardData(text: reference));
    if (mounted) showSuccessMessage('Reference copied.');
  }

  @override
  Widget build(BuildContext context) => popScope(
    AppScaffold(
      title: 'Receipt',
      activeSection: AppSection.home,
      onBack: back,
      onSectionSelected: goSection,
      showBottomNavigation: false,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          BocSpace.gutter,
          BocSpace.xxs,
          BocSpace.gutter,
          BocSpace.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RepaintBoundary(
              key: _boundary,
              child: CoreReceiptDocument(
                row: widget.row,
                generatedAt: _generatedAt,
                accountNumber: widget.accountNumber,
              ),
            ),
            const SizedBox(height: BocSpace.lg),
            Builder(
              builder: (buttonContext) => PrimaryButton(
                label: 'Share image',
                icon: IconsaxPlusLinear.export_1,
                isLoading: _sharing == _ShareFormat.image,
                onPressed: () => _share(buttonContext, _ShareFormat.image),
              ),
            ),
            const SizedBox(height: BocSpace.sm),
            Builder(
              builder: (buttonContext) => SecondaryButton(
                label: 'Share PDF',
                icon: IconsaxPlusLinear.document_text,
                isLoading: _sharing == _ShareFormat.pdf,
                onPressed: () => _share(buttonContext, _ShareFormat.pdf),
              ),
            ),
            if (widget.row.reference case final reference?) ...[
              const SizedBox(height: BocSpace.xs),
              Center(
                child: BocTextButton(
                  label: 'Copy reference',
                  onPressed: () => _copyReference(reference),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The receipt itself: always a light paper document, whatever the app theme.
class CoreReceiptDocument extends StatelessWidget {
  const CoreReceiptDocument({
    required this.row,
    required this.generatedAt,
    this.accountNumber,
    super.key,
  });

  final CoreAccountTransaction row;
  final DateTime generatedAt;
  final String? accountNumber;

  @override
  Widget build(BuildContext context) => Theme(
    data: CheetahTheme.lightTheme,
    child: Builder(builder: _document),
  );

  Widget _document(BuildContext context) {
    final colors = context.bocColors;
    final text = Theme.of(context).textTheme;
    final date = row.date;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        formatApiAmount(row.amount, currency: 'NGN') ?? row.amount,
        style: text.displayMedium?.copyWith(
          fontSize: 44,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BocRadius.md),
        side: BorderSide(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _ReceiptHeader(),
          Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: SvgPicture.asset('assets/svg/cheetah_silhouette.svg'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  BocSpace.lg,
                  BocSpace.lg,
                  BocSpace.lg,
                  BocSpace.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'TRANSACTION AMOUNT',
                      style: text.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: BocSpace.xs),
                    if (largeText) ...[
                      amount,
                      const SizedBox(height: BocSpace.sm),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: _SuccessBadge(),
                      ),
                    ] else
                      Row(
                        children: [
                          Expanded(child: amount),
                          const SizedBox(width: BocSpace.md),
                          const _SuccessBadge(),
                        ],
                      ),
                    const SizedBox(height: BocSpace.xs),
                    Wrap(
                      spacing: BocSpace.md,
                      runSpacing: BocSpace.xxs,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          _typeLabel(row),
                          style: text.bodyMedium?.copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (date != null)
                          Text(
                            _zoned(date),
                            style: text.bodyMedium
                                ?.copyWith(color: colors.textTertiary)
                                .figures,
                          ),
                      ],
                    ),
                    const SizedBox(height: BocSpace.lg),
                    const _AccentRule(color: BocColors.blue),
                    const SizedBox(height: BocSpace.xs),
                    if (row.narration case final narration?)
                      _DetailRow(
                        label: 'Description',
                        value: narration,
                        accent: BocColors.blue,
                      ),
                    if (row.reference case final reference?)
                      _DetailRow(
                        label: 'Transaction reference',
                        value: reference,
                        accent: BocColors.gold,
                        figures: true,
                        selectable: true,
                      ),
                    if (row.coreBankingReference case final bankReference?
                        when bankReference != row.reference)
                      _DetailRow(
                        label: 'Bank reference',
                        value: bankReference,
                        accent: BocColors.gold,
                        figures: true,
                        selectable: true,
                      ),
                    if (accountNumber case final account?)
                      _DetailRow(
                        label: 'Your account',
                        value: _masked(account),
                        accent: colors.fixedAccent,
                        figures: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BocSpace.lg,
              0,
              BocSpace.lg,
              BocSpace.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SupportStrip(),
                Divider(height: BocSpace.lg, color: colors.border),
                Semantics(
                  label:
                      'Generated by Cheetah by BocTrust at '
                      '${_zoned(generatedAt)}',
                  excludeSemantics: true,
                  // Maker on the left, time on the right; the time drops
                  // under it whole when the line is too narrow.
                  child: Wrap(
                    spacing: BocSpace.sm,
                    runSpacing: BocSpace.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: BocSpace.xs,
                        runSpacing: BocSpace.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('Generated by', style: text.bodySmall),
                          const _MiniLockup(),
                        ],
                      ),
                      // Date over time, mirroring the lockup's two lines.
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            DateFormat(
                              'd MMM yyyy',
                            ).format(generatedAt.toLocal()),
                            style: text.bodySmall
                                ?.copyWith(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  height: 1.05,
                                )
                                .figures,
                          ),
                          Text(
                            '${DateFormat('h:mm a').format(generatedAt.toLocal())} '
                            '${generatedAt.toLocal().timeZoneName}',
                            style: text.bodySmall
                                ?.copyWith(fontSize: 9, height: 1.1)
                                .figures,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: BocSpace.md),
                Row(
                  children: [
                    _bar(34, 4, BocColors.blue),
                    const SizedBox(width: BocSpace.xs),
                    _bar(22, 4, BocColors.goldLight),
                    const SizedBox(width: BocSpace.xs),
                    _bar(14, 4, colors.fixedAccent),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _bar(double width, double height, Color color) => Container(
  width: width,
  height: height,
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(2),
  ),
);

/// The app's Cheetah lockup in miniature: the mark beside "Cheetah", with
/// "by BocTrust" under it, aligned to its right edge.
class _MiniLockup extends StatelessWidget {
  const _MiniLockup();

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final small = Theme.of(context).textTheme.bodySmall;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BocBrandMark(size: MediaQuery.textScalerOf(context).scale(22)),
        const SizedBox(width: BocSpace.xxs),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'Cheetah',
              style: small?.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
            Text(
              'by BocTrust',
              style: small?.copyWith(fontSize: 9, height: 1.1),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReceiptHeader extends StatelessWidget {
  const _ReceiptHeader();

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BocColors.navy,
        border: Border(
          bottom: BorderSide(color: BocColors.goldLight, width: 3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(BocSpace.lg),
        child: Wrap(
          spacing: BocSpace.sm,
          runSpacing: BocSpace.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BocBrandMark(size: 36),
                const SizedBox(width: BocSpace.sm),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cheetah',
                        style: text.titleLarge?.copyWith(
                          color: colors.onNavy,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'by BocTrust',
                        style: text.bodySmall?.copyWith(
                          color: colors.onNavy.withValues(alpha: 0.86),
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Text(
              'Transaction receipt',
              style: text.titleSmall?.copyWith(
                color: colors.onNavy,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.successContainer,
        borderRadius: BorderRadius.circular(BocRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BocSpace.sm,
          vertical: BocSpace.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_rounded, size: 18, color: colors.successText),
            const SizedBox(width: BocSpace.xxs),
            Flexible(
              child: Text(
                'Successful',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: colors.successText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentRule extends StatelessWidget {
  const _AccentRule({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 4,
    child: Stack(
      alignment: Alignment.centerLeft,
      children: [
        Divider(height: 1, color: context.bocColors.border),
        _bar(104, 4, color),
      ],
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    required this.accent,
    this.figures = false,
    this.selectable = false,
  });

  final String label;
  final String value;
  final Color accent;
  final bool figures;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final text = Theme.of(context).textTheme;
    final valueStyle = text.titleMedium?.copyWith(color: colors.textPrimary);
    final style = figures ? valueStyle?.figures : valueStyle;
    // Long text reads better under its label than squeezed beside it.
    final stacked =
        value.length > 16 || MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final align = stacked ? TextAlign.start : TextAlign.end;
    final valueText = selectable
        ? SelectableText(value, textAlign: align, style: style)
        : Text(value, textAlign: align, style: style);
    final labelText = Row(
      children: [
        _bar(4, 20, accent),
        const SizedBox(width: BocSpace.xs),
        Flexible(
          child: Text(
            label,
            style: text.bodyMedium?.copyWith(color: colors.textTertiary),
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: BocSpace.md),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  labelText,
                  const SizedBox(height: BocSpace.xxs),
                  valueText,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: labelText),
                  const SizedBox(width: BocSpace.md),
                  valueText,
                ],
              ),
      ),
    );
  }
}

class _SupportStrip extends StatelessWidget {
  const _SupportStrip();

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final text = Theme.of(context).textTheme;
    final link = text.bodyMedium?.copyWith(
      color: colors.blueStrong,
      fontWeight: FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: BocSpace.md),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Need help? ',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.textSecondary,
                ),
              ),
              const TextSpan(text: 'Quote the reference when contacting us.'),
            ],
          ),
          style: text.bodySmall,
        ),
        Wrap(
          spacing: BocSpace.md,
          alignment: WrapAlignment.spaceBetween,
          children: [
            _ContactLink(
              label: supportPhone,
              style: link?.figures,
              uri: Uri(scheme: 'tel', path: supportPhone),
              failureMessage: 'Unable to open your phone app.',
            ),
            _ContactLink(
              label: supportEmail,
              style: link,
              uri: Uri(scheme: 'mailto', path: supportEmail),
              failureMessage: 'Unable to open your email app.',
            ),
          ],
        ),
      ],
    );
  }
}

class _ContactLink extends StatelessWidget {
  const _ContactLink({
    required this.label,
    required this.style,
    required this.uri,
    required this.failureMessage,
  });

  final String label;
  final TextStyle? style;
  final Uri uri;
  final String failureMessage;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: () => openSupportContact(context, uri, failureMessage),
      borderRadius: BorderRadius.circular(BocRadius.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BocSpace.minTouch),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          alignment: Alignment.centerLeft,
          // A long address shrinks a little rather than break mid-word.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(label, style: style),
          ),
        ),
      ),
    ),
  );
}
