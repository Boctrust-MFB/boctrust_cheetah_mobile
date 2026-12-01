import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// The cheetah from the app icon, without its blue square.
const _silhouette =
    '<svg xmlns="http://www.w3.org/2000/svg" '
    'viewBox="-277 104 739.583 300.028"><path fill="#4F7EB4" d="'
    'M212.131 146.506C209.774 146.211 208.006 145.916 206.238 '
    '146.211C169.7 147.391 133.163 148.866 96.6252 150.046C50.0694 '
    '151.815 3.51355 153.585 -42.7476 155.06C-47.1675 155.355 -51.882 '
    '154.47 -56.3018 153.88C-57.4805 153.585 -58.6591 152.11 -59.5431 '
    '151.226C-58.6591 150.046 -57.7751 148.571 -56.5965 148.276C-49.5247 '
    '146.211 -42.1583 144.146 -34.7919 142.671C45.0602 127.922 125.796 '
    '117.302 206.827 109.338C242.48 105.798 278.134 103.733 313.787 '
    '104.028C353.566 104.323 393.345 104.028 433.418 104.323C437.838 '
    '104.323 442.553 104.913 446.678 106.093C459.053 109.338 464.947 '
    '119.072 461.705 131.462C459.937 137.656 457.58 143.851 454.928 '
    '150.046C445.794 172.169 436.365 193.998 427.23 215.827C423.695 '
    '224.087 418.685 231.167 409.551 234.116C397.175 238.246 385.094 '
    '232.346 380.675 220.252C376.255 206.978 372.13 193.703 367.71 '
    '180.429C365.647 174.234 361.522 170.99 355.039 170.695C314.082 '
    '168.925 275.777 178.954 241.596 201.078C206.238 223.792 190.621 '
    '257.42 190.326 298.423C190.032 317.007 200.344 328.217 218.613 '
    '330.872C241.007 334.116 262.812 331.167 284.027 323.202C297.581 '
    '318.187 307.305 308.158 316.439 297.538C319.681 293.998 322.627 '
    '290.164 325.574 286.624C331.762 279.249 340.012 275.709 349.736 '
    '275.119C352.977 274.824 356.218 274.529 359.165 275.119C363.879 '
    '276.004 368.888 276.889 373.308 278.954C381.853 283.379 384.21 '
    '289.869 381.264 299.013C373.014 323.202 364.763 347.096 356.513 '
    '370.99C353.566 379.544 348.557 386.919 341.485 392.818C333.235 '
    '399.898 323.511 404.028 312.609 404.028C273.419 404.028 233.935 '
    '403.733 194.746 403.143C180.013 402.848 165.575 399.898 151.726 '
    '394.588C149.663 393.703 147.306 393.703 144.949 393.703C86.9015 '
    '393.998 28.5594 394.588 -29.488 395.178C-44.5156 395.178 -59.5431 '
    '394.883 -74.5706 394.293C-77.5172 394.293 -80.7584 393.408 -83.705 '
    '392.523C-84.5889 392.229 -86.0622 391.049 -85.7675 390.459C-85.7675 '
    '389.574 -84.5889 388.099 -83.705 387.804C-79.8744 386.624 -76.3385 '
    '385.149 -72.2133 384.559C-44.8102 380.429 -17.4071 376.594 9.99601 '
    '373.054C40.935 368.925 72.1686 365.09 103.108 361.255C105.465 360.96 '
    '107.822 359.78 110.474 358.895C108.411 353.88 106.644 349.456 '
    '104.581 345.031C102.813 341.491 99.2771 340.901 95.7412 '
    '341.196C81.5977 341.786 67.4541 342.376 53.6052 342.966C-8.5674 '
    '345.326 -70.4454 347.391 -132.618 349.456C-143.226 349.751 -153.833 '
    '349.751 -164.736 349.456C-168.272 349.456 -172.102 348.571 -175.638 '
    '347.686C-176.522 347.391 -177.995 346.211 -177.995 345.326C-177.995 '
    '344.441 -177.111 342.966 -176.227 342.671C-171.807 340.901 -167.388 '
    '339.131 -162.673 338.246C-106.688 327.332 -50.4087 318.482 5.8708 '
    '311.403C33.8632 307.863 62.1503 304.323 90.1427 301.078C97.2145 '
    '300.193 101.34 298.423 101.634 290.459C101.634 289.279 101.929 '
    '288.099 102.224 286.919C103.402 281.019 102.224 279.249 95.7412 '
    '279.544C77.7671 280.134 59.4984 281.019 41.5243 281.904C13.5319 '
    '283.084 -14.1659 284.559 -42.1583 285.739C-95.4912 287.804 -148.53 '
    '290.164 -201.862 292.228C-221.015 293.113 -240.168 293.703 -259.321 '
    '294.293C-263.74 294.293 -268.455 293.998 -272.875 293.113C-274.348 '
    '292.818 -275.527 291.344 -277 290.164C-275.821 288.984 -275.232 '
    '287.214 -273.759 286.919C-269.044 285.149 -264.33 283.379 -259.321 '
    '282.789C-213.943 275.414 -168.566 269.22 -123.189 263.32C-61.9003 '
    '255.65 -0.611654 248.571 60.677 241.196C76.5885 239.426 92.7946 '
    '237.656 108.706 235.886C116.662 235.001 123.439 232.346 127.27 '
    '224.382C129.037 220.547 131.689 217.302 134.931 212.582C131.1 '
    '212.582 128.448 212.582 125.796 212.582C101.045 213.467 76.2938 '
    '214.647 51.5427 215.532C4.98683 217.302 -41.569 219.367 -87.8302 '
    '221.137C-111.697 222.022 -135.565 222.907 -159.137 223.792C-163.262 '
    '223.792 -167.388 223.497 -171.218 222.907C-172.691 222.612 -173.87 '
    '221.137 -175.049 220.252C-173.87 219.072 -172.986 217.597 -171.807 '
    '217.007C-168.272 215.532 -164.441 214.352 -160.905 213.762C-126.43 '
    '208.748 -92.25 203.733 -57.7751 199.013C-25.0682 194.588 7.93341 '
    '190.164 40.6403 186.034C73.6419 181.904 106.938 178.069 139.94 '
    '174.234C150.547 173.054 161.45 171.874 172.057 170.695C174.415 170.4 '
    '177.361 169.515 179.424 168.335C190.031 161.55 200.344 154.47 '
    '210.952 147.391C210.952 147.686 211.247 147.391 212.131 146.506Z"/></svg>';

class CoreReceiptScreen extends ConsumerStatefulWidget {
  const CoreReceiptScreen({required this.row, this.accountNumber, super.key});

  final CoreAccountTransaction row;
  final String? accountNumber;

  @override
  ConsumerState<CoreReceiptScreen> createState() => _CoreReceiptScreenState();
}

class _CoreReceiptScreenState extends FlowPageState<CoreReceiptScreen> {
  final _boundary = GlobalKey();
  late final DateTime _generatedAt;

  @override
  void initState() {
    super.initState();
    _generatedAt = DateTime.now();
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
            const PrimaryButton(
              label: 'Share',
              icon: IconsaxPlusLinear.export_1,
              onPressed: null,
            ),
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
    final credit = row.type == CoreTransactionType.credit;
    final date = row.date;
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
                  child: Opacity(
                    opacity: 0.045,
                    child: SvgPicture.string(_silhouette),
                  ),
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
                    Wrap(
                      spacing: BocSpace.md,
                      runSpacing: BocSpace.sm,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          formatApiAmount(row.amount, currency: 'NGN') ??
                              row.amount,
                          style: text.displayMedium
                              ?.copyWith(fontWeight: FontWeight.w700)
                              .figures,
                        ),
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
                          credit ? 'Money received' : 'Money sent',
                          style: text.bodyMedium?.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                        if (date != null)
                          Text(
                            _dateFormat.format(date.toLocal()),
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
                    if (accountNumber case final account?)
                      _DetailRow(
                        label: 'Account',
                        value: account,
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
                Wrap(
                  spacing: BocSpace.md,
                  runSpacing: BocSpace.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const _GeneratedBy(),
                    Text(
                      'Generated ${_dateFormat.format(generatedAt)}',
                      style: text.bodySmall?.copyWith(fontSize: 11).figures,
                    ),
                  ],
                ),
                const SizedBox(height: BocSpace.md),
                Row(
                  children: [
                    _dash(34, BocColors.blue),
                    const SizedBox(width: BocSpace.xs),
                    _dash(22, BocColors.goldLight),
                    const SizedBox(width: BocSpace.xs),
                    _dash(14, colors.fixedAccent),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dash(double width, Color color) => Container(
    width: width,
    height: 4,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );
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
        child: Row(
          children: [
            const BocBrandMark(size: 40),
            const SizedBox(width: BocSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cheetah',
                    style: text.titleLarge?.copyWith(
                      color: colors.onNavy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'by BocTrust',
                    style: text.bodySmall?.copyWith(color: colors.onNavyMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: BocSpace.sm),
            Flexible(
              child: Text(
                'Transaction receipt',
                textAlign: TextAlign.end,
                style: text.titleSmall?.copyWith(
                  color: colors.onNavy,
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

/// A neutral hairline led by a short brand-colour stroke.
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
        Container(
          width: 104,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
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
    final stackLarge = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: BocSpace.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked = stackLarge || constraints.maxWidth < 360;
            final align = stacked ? TextAlign.start : TextAlign.end;
            final valueText = selectable
                ? SelectableText(value, textAlign: align, style: style)
                : Text(value, textAlign: align, style: style);
            final labelText = Row(
              children: [
                Container(
                  width: 4,
                  height: 20,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: BocSpace.xs),
                Flexible(
                  child: Text(
                    label,
                    style: text.bodyMedium?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ),
              ],
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  labelText,
                  const SizedBox(height: BocSpace.xxs),
                  Padding(
                    padding: const EdgeInsets.only(left: BocSpace.sm),
                    child: valueText,
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: labelText),
                const SizedBox(width: BocSpace.md),
                Expanded(flex: 3, child: valueText),
              ],
            );
          },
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
      crossAxisAlignment: CrossAxisAlignment.start,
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

  Future<void> _open(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // A device may have no app registered for phone or email links.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failureMessage)));
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(BocRadius.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BocSpace.minTouch),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          alignment: Alignment.centerLeft,
          child: Text(label, style: style),
        ),
      ),
    ),
  );
}

class _GeneratedBy extends StatelessWidget {
  const _GeneratedBy();

  @override
  Widget build(BuildContext context) {
    final colors = context.bocColors;
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11);
    return Semantics(
      label: 'Generated by Cheetah by BocTrust',
      excludeSemantics: true,
      child: Wrap(
        spacing: BocSpace.xs,
        runSpacing: BocSpace.xxs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Generated by', style: small),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BocBrandMark(size: 22),
              const SizedBox(width: BocSpace.xs),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cheetah',
                    style: small?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    'by BocTrust',
                    style: small?.copyWith(fontSize: 9, height: 1.1),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
