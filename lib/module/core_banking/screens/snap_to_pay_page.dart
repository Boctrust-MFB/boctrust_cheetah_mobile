import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/app_router.dart';
import '../../../app/feature_capability.dart';
import '../../../app/theme.dart';
import '../../../utils/utils.dart';
import '../../app_flow/app_ui.dart';
import '../model/interbank_models.dart';
import '../model/scan_text_models.dart';
import '../provider/core_account_providers.dart';
import '../provider/core_payments_providers.dart';
import '../service/scan_account_reader.dart';
import '../service/scan_camera_access.dart';
import '../service/scan_candidate_extractor.dart';
import '../service/scan_frame_stabilizer.dart';
import '../service/scan_text_recognizer.dart';
import 'core_flow_widgets.dart';
import 'scan_to_pay_widgets.dart';
import 'snap_number_button.dart';

bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Asks for the camera as Scan to pay is tapped, so the system prompt shows
/// over the Send screen and the scanner opens already reading. A refusal
/// still opens the page, which offers typing, a photo and Settings.
Future<void> prepareScanCamera() async {
  await requestScanCamera();
}

/// Send → Scan to pay.
///
/// The camera reads continuously; a number that holds steady (and passes a
/// bank's check digit, or repeats long enough) fills the account field. The
/// banks that number can belong to are offered as chips. When the printed
/// text names the bank, it's looked up straight away; otherwise one tap on a
/// chip does it. The bank's confirmed account name is shown before anything
/// else happens, and Continue opens the amount step with that recipient.
/// Scanning alone never moves money.
class SnapToPayPage extends ConsumerStatefulWidget {
  const SnapToPayPage({required this.onExit, required this.onSend, super.key});

  final VoidCallback onExit;

  /// Opens [route] for the confirmed recipient.
  final void Function(
    String route,
    String number,
    String? bankCode,
    String accountName,
  )
  onSend;

  @override
  ConsumerState<SnapToPayPage> createState() => _SnapToPayPageState();
}

enum _Camera { starting, ready, askable, blocked, unavailable }

/// Where the field's number came from.
enum _Source { none, scan, photo, typed }

final _tenDigits = RegExp(r'^\d{10}$');

class _SnapToPayPageState extends ConsumerState<SnapToPayPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  CameraController? _camera;
  _Camera _cameraState = _Camera.starting;

  /// Camera opens and closes run one at a time: CameraX acts on whichever
  /// camera is bound, so overlapping calls can close the wrong one.
  Future<void> _cameraOps = Future.value();

  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  final _number = TextEditingController();
  final _focus = FocusNode();

  /// Accepts a live-read number only once it holds steady.
  final _stabilizer = ScanFrameStabilizer();

  /// Bumped whenever live reading stops being wanted, so a frame result that
  /// was in flight is dropped.
  int _scan = 0;
  bool _reading = true;
  bool _frameBusy = false;
  bool _forming = false;
  bool _ambiguous = false;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);

  /// Set for the session when this build can't read live frames.
  bool _liveOff = false;
  bool _torch = false;
  bool _picking = false;

  _Source _source = _Source.none;
  List<String> _bankText = const [];
  CommercialBank? _bank;

  /// The scan frame, normalised to the upright camera image, so text around
  /// it is ignored. Null until the preview is laid out.
  ScanTextBox? _region;

  int _lookup = 0;
  CancelToken? _lookupToken;
  bool _verifying = false;
  String? _verifyError;

  /// Number and bank code last looked up automatically, so a failed lookup
  /// isn't repeated by itself.
  String? _autoTried;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_onFocus);
    unawaited(_openCamera());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      unawaited(ref.read(customerBankAccountsProvider.notifier).ensureLoaded());
      if (_available(FeatureCapability.interbankTransfers, watch: false) ||
          _available(FeatureCapability.boctrustTransfers, watch: false)) {
        await ref.read(interbankBanksProvider.notifier).ensureLoaded();
        // A number read before the banks arrived can now be matched.
        if (mounted) setState(_maybeAutoVerify);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scan++;
    _lookupToken?.cancel();
    _sweep.dispose();
    _number.dispose();
    _focus.dispose();
    final camera = _camera;
    _camera = null;
    if (camera != null) _queue(camera.dispose);
    super.dispose();
  }

  // ── Camera ────────────────────────────────────────────────────────────

  Future<void> _queue(Future<void> Function() op) =>
      _cameraOps = _cameraOps.then((_) => op()).catchError((Object _) {});

  /// The camera is released only once the app is out of sight, so pulling
  /// down the notification shade doesn't blank the preview. On return,
  /// access is checked again: it may have changed in Settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _scan++;
        final camera = _camera;
        _camera = null;
        _torch = false;
        if (camera != null) unawaited(_queue(camera.dispose));
      case AppLifecycleState.resumed when _camera == null:
        unawaited(_openCamera());
      default:
    }
  }

  Future<void> _openCamera({bool ask = false}) async {
    if (mounted && _cameraState != _Camera.starting) {
      setState(() => _cameraState = _Camera.starting);
    }
    final access = ask ? await requestScanCamera() : await checkScanCamera();
    if (!mounted) return;
    if (access != ScanCameraAccess.granted) {
      setState(
        () => _cameraState = access == ScanCameraAccess.blocked
            ? _Camera.blocked
            : _Camera.askable,
      );
      return;
    }
    await _queue(() async {
      if (!mounted || _camera != null) return;
      try {
        final cameras = await availableCameras();
        final back = cameras
            .where((c) => c.lensDirection == CameraLensDirection.back)
            .followedBy(cameras)
            .firstOrNull;
        if (back == null) {
          if (mounted) setState(() => _cameraState = _Camera.unavailable);
          return;
        }
        // 720p is plenty for printed digits and keeps each frame small, so
        // reads come back fast.
        final camera = CameraController(
          back,
          ResolutionPreset.high,
          enableAudio: false,
          imageFormatGroup: _isAndroid
              ? ImageFormatGroup.nv21
              : ImageFormatGroup.bgra8888,
        );
        await camera.initialize();
        if (!mounted) {
          await camera.dispose();
          return;
        }
        unawaited(
          camera.setFocusMode(FocusMode.auto).catchError((Object _) {}),
        );
        setState(() {
          _camera = camera;
          _cameraState = _Camera.ready;
        });
        if (_reading) await _startStream(camera);
      } on CameraException catch (error) {
        if (!mounted) return;
        final denied =
            error.code.contains('AccessDenied') ||
            error.code.contains('AccessRestricted');
        setState(
          () => _cameraState = denied ? _Camera.blocked : _Camera.unavailable,
        );
      }
    });
  }

  Future<void> _startStream(CameraController camera) async {
    if (_liveOff ||
        !camera.value.isInitialized ||
        camera.value.isStreamingImages) {
      return;
    }
    _stabilizer.reset();
    try {
      await camera.startImageStream((image) => _onFrame(image, camera));
    } on CameraException {
      // Typing and photos still work without live reading.
    }
  }

  Future<void> _stopStream() async {
    final camera = _camera;
    if (camera == null || !camera.value.isStreamingImages) return;
    try {
      await camera.stopImageStream();
    } on CameraException {
      // Already stopped or disposed.
    }
  }

  Future<void> _toggleTorch() async {
    final camera = _camera;
    if (camera == null) return;
    final on = !_torch;
    try {
      await camera.setFlashMode(on ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torch = on);
    } on CameraException {
      _say('The torch is not available on this camera.');
    }
  }

  // ── Live reading ──────────────────────────────────────────────────────

  Future<void> _onFrame(CameraImage image, CameraController camera) async {
    final now = DateTime.now();
    if (!mounted ||
        !_reading ||
        _frameBusy ||
        camera != _camera ||
        // Another screen or sheet is over this one.
        !(ModalRoute.of(context)?.isCurrent ?? false) ||
        now.difference(_lastFrame) < const Duration(milliseconds: 120)) {
      return;
    }
    _frameBusy = true;
    _lastFrame = now;
    final scan = _scan;
    try {
      final plane = image.planes.first;
      final lines = await ref
          .read(scanTextRecognizerProvider)
          .recognizeFrame(
            ScanFrame(
              bytes: plane.bytes,
              width: image.width,
              height: image.height,
              bytesPerRow: plane.bytesPerRow,
              // iOS frames arrive upright; only Android's need turning.
              rotation: _isAndroid ? camera.description.sensorOrientation : 0,
              format: _isAndroid
                  ? ScanFrameFormat.nv21
                  : ScanFrameFormat.bgra8888,
            ),
          );
      if (!mounted || scan != _scan || !_reading) return;
      final frame = withoutContradictions(
        extractScanCandidates(lines, region: _region),
        _sendableBanks(watch: false),
      );
      final accepted = _stabilizer.add(frame);
      if (accepted == null) {
        if (_forming != _stabilizer.forming) {
          setState(() => _forming = _stabilizer.forming);
        }
        return;
      }
      final pick = pickScannedNumber(accepted);
      final number = pick.number;
      if (number == null) {
        if (!_ambiguous) setState(() => _ambiguous = pick.ambiguous);
        _stabilizer.reset();
        return;
      }
      HapticFeedback.mediumImpact();
      _fill(number, accepted.bankTextLines, _Source.scan);
    } on ScanRecognitionFailure catch (failure) {
      if (failure.message != ScanRecognitionFailure.unreadable) {
        _liveOff = true;
        unawaited(_stopStream());
        if (mounted) setState(() {});
      }
    } catch (_) {
      // A frame that fails to read is skipped; the next one retries.
    } finally {
      _frameBusy = false;
    }
  }

  /// Stops live reading; anything already in flight is dropped.
  void _pauseReading() {
    if (!_reading) return;
    _scan++;
    _reading = false;
    _forming = false;
    _ambiguous = false;
    unawaited(_stopStream());
  }

  void _resumeReading() {
    if (_reading) return;
    _reading = true;
    _forming = false;
    _ambiguous = false;
    final camera = _camera;
    if (camera != null) unawaited(_queue(() => _startStream(camera)));
  }

  /// Clears the number and bank and goes back to reading.
  void _scanAgain() {
    _focus.unfocus();
    _number.clear();
    setState(() {
      _source = _Source.none;
      _bankText = const [];
      _changeRecipient(() => _bank = null);
      _resumeReading();
    });
  }

  // ── Field, banks and lookup ───────────────────────────────────────────

  void _fill(String number, List<String> bankText, _Source source) {
    _pauseReading();
    _number.value = TextEditingValue(
      text: AccountNumberGroupingFormatter.group(number),
      selection: TextSelection.collapsed(
        offset: AccountNumberGroupingFormatter.group(number).length,
      ),
    );
    setState(() {
      _source = source;
      _bankText = bankText;
      _changeRecipient(() => _bank = null);
      _maybeAutoVerify();
    });
  }

  /// Focusing the field stops live reading at once, so a late frame never
  /// overwrites what the customer types.
  void _onFocus() {
    if (_focus.hasFocus && _reading) setState(_pauseReading);
  }

  void _onTyped(String text) {
    final digits = accountDigits(text);
    setState(() {
      if (digits.isEmpty && _cameraState == _Camera.ready) {
        // Clearing the field hands it back to the camera.
        _source = _Source.none;
        _bankText = const [];
        _changeRecipient(() => _bank = null);
        _focus.unfocus();
        _resumeReading();
        return;
      }
      if (_source != _Source.typed) {
        // Edited by hand: the printed bank text no longer describes it.
        _source = _Source.typed;
        _bankText = const [];
      }
      _changeRecipient(() => _bank = null);
      if (_tenDigits.hasMatch(digits)) _maybeAutoVerify();
    });
  }

  /// Any change to the number or bank discards a lookup and its result.
  void _changeRecipient(VoidCallback change) {
    _lookupToken?.cancel();
    _lookupToken = null;
    _lookup++;
    change();
    _verifying = false;
    _verifyError = null;
  }

  String get _digits => accountDigits(_number.text);

  ScanBankSuggestions get _suggestions =>
      suggestScanBanks(_digits, _bankText, _sendableBanks(watch: false));

  /// Looks the recipient up without a tap when the printed text named the
  /// bank and its check digit agrees. Name enquiry only reads; Continue
  /// still waits for the customer.
  void _maybeAutoVerify() {
    final sure = _suggestions.sure;
    final digits = _digits;
    if (sure == null || _bank != null || _verifying) return;
    final key = '$digits|${sure.code}';
    if (_autoTried == key) return;
    _autoTried = key;
    unawaited(_choose(sure));
  }

  Future<void> _choose(CommercialBank bank) async {
    final number = _digits;
    if (!_tenDigits.hasMatch(number)) return;
    _focus.unfocus();
    setState(() => _changeRecipient(() => _bank = bank));
    if (bank.isBoctrust && _ownNumbers.contains(number)) {
      setState(
        () => _verifyError =
            'This is your own account. Choose a different recipient.',
      );
      return;
    }
    final lookup = _lookup;
    final token = _lookupToken = CancelToken();
    setState(() => _verifying = true);
    final result = await lookUpAccountName(
      ref,
      bankCode: bank.code,
      accountNumber: number,
      cancelToken: token,
    );
    if (!mounted || lookup != _lookup) return;
    _lookupToken = null;
    final name = result.name;
    setState(() {
      _verifying = false;
      _verifyError = name == null
          ? result.error ?? "We couldn't confirm this account."
          : null;
    });
    if (name == null) {
      HapticFeedback.heavyImpact();
      return;
    }
    final recipient = ResolvedRecipient(
      bankCode: bank.code,
      bankName: bank.name,
      accountNumber: number,
      name: name,
    );
    final go = await confirmScannedRecipient(context, recipient);
    if (!mounted || lookup != _lookup) return;
    if (!go) {
      // Back to the bank choice with the number kept.
      setState(() => _changeRecipient(() => _bank = null));
      return;
    }
    _torchOff();
    widget.onSend(
      bank.isBoctrust ? AppRoutes.sendBeneficiary : AppRoutes.sendOtherBank,
      number,
      bank.isBoctrust ? null : bank.code,
      name,
    );
  }

  Future<void> _pickBank() async {
    final banks = _sendableBanks(watch: false);
    if (banks.isEmpty) return;
    _focus.unfocus();
    final picked = await showBankPicker(context, banks);
    if (picked != null && mounted) await _choose(picked);
  }

  Future<void> _pickPhoto() async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _pauseReading();
    });
    try {
      final photo = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (photo == null || !mounted) return;
      final read = withoutContradictions(
        await readScanFile(ref.read(scanTextRecognizerProvider), photo.path),
        _sendableBanks(watch: false),
      );
      if (!mounted) return;
      final pick = pickScannedNumber(read);
      var number = pick.number;
      if (number == null && pick.ambiguous) {
        number = await chooseScannedNumber(context, read.accountNumbers);
      }
      if (!mounted) return;
      if (number == null) {
        if (!pick.ambiguous) {
          _say("We couldn't find a 10-digit account number in that photo.");
        }
        return;
      }
      _fill(number, read.bankTextLines, _Source.photo);
    } on ScanRecognitionFailure catch (failure) {
      _say(failure.message);
    } finally {
      if (mounted) {
        setState(() {
          _picking = false;
          if (_digits.isEmpty && _cameraState == _Camera.ready) {
            _resumeReading();
          }
        });
      }
    }
  }

  void _torchOff() {
    if (!_torch) return;
    _torch = false;
    unawaited(_camera?.setFlashMode(FlashMode.off).catchError((Object _) {}));
  }

  void _exit() {
    _scan++;
    _torchOff();
    widget.onExit();
  }

  // ── Data ──────────────────────────────────────────────────────────────

  bool _available(FeatureCapability capability, {bool watch = true}) =>
      (watch
              ? ref.watch(featureAvailabilityProvider(capability))
              : ref.read(featureAvailabilityProvider(capability)))
          .isAvailable;

  List<CommercialBank> _sendableBanks({bool watch = true}) => scanToPayBanks(
    canBoctrust: _available(FeatureCapability.boctrustTransfers, watch: watch),
    canInterbank: _available(
      FeatureCapability.interbankTransfers,
      watch: watch,
    ),
    fetched:
        (watch
                ? ref.watch(interbankBanksProvider)
                : ref.read(interbankBanksProvider))
            .data ??
        const [],
  );

  Set<String> get _ownNumbers => {
    for (final account
        in ref.read(customerBankAccountsProvider).data?.accounts ?? const [])
      account.accountNumber,
  };

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Layout ────────────────────────────────────────────────────────────

  /// The scan frame inside the camera area: wide and short, the shape of a
  /// printed account line, centred a little above the middle.
  static Rect _frameIn(Size area) {
    final width = math.min(area.width - 48, 420.0);
    final height = math.min(width * 0.56, area.height - 140);
    final top = math.max(72.0, (area.height - height) / 2 - 12);
    return Rect.fromLTWH((area.width - width) / 2, top, width, height);
  }

  /// [frame] (in a [screen]-sized cover-fit preview) as a part of the
  /// upright camera image, with a margin so a line on the edge still counts.
  ScanTextBox? _regionFor(Rect frame, Size screen) {
    final preview = _camera?.value.previewSize;
    if (preview == null) return null;
    // previewSize is landscape; the page is portrait.
    final image = Size(preview.height, preview.width);
    final scale = math.max(
      screen.width / image.width,
      screen.height / image.height,
    );
    final shown = image * scale;
    final dx = (screen.width - shown.width) / 2;
    final dy = (screen.height - shown.height) / 2;
    const margin = 0.06;
    final left = ((frame.left - dx) / shown.width - margin).clamp(0.0, 1.0);
    final top = ((frame.top - dy) / shown.height - margin).clamp(0.0, 1.0);
    final right = ((frame.right - dx) / shown.width + margin).clamp(0.0, 1.0);
    final bottom = ((frame.bottom - dy) / shown.height + margin).clamp(
      0.0,
      1.0,
    );
    return ScanTextBox(
      left: left,
      top: top,
      width: right - left,
      height: bottom - top,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kOverlayDark(statusColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: const Color(0xFF0B121B),
        body: Stack(
          fit: StackFit.expand,
          children: [
            _preview(screen),
            Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) =>
                        _cameraArea(Size(box.maxWidth, box.maxHeight), screen),
                  ),
                ),
                _panel(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview(Size screen) {
    final camera = _camera;
    if (_cameraState != _Camera.ready || camera == null) {
      return const SizedBox.shrink();
    }
    final size = camera.value.previewSize;
    if (size == null) return CameraPreview(camera);
    return ClipRect(
      child: OverflowBox(
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: size.height,
            height: size.width,
            child: CameraPreview(camera),
          ),
        ),
      ),
    );
  }

  Widget _cameraArea(Size area, Size screen) {
    final live = _cameraState == _Camera.ready && _camera != null;
    final frame = _frameIn(area);
    if (live) {
      final region = _regionFor(frame, screen);
      if (region != _region) _region = region;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (live)
          CustomPaint(
            painter: ScanFramePainter(
              frame: frame,
              locked: _source == _Source.scan,
              scanning: _reading && !_liveOff,
              sweep: _sweep,
              scrim: BocColors.scrim,
              accent: BocColors.goldLight,
              lockedAccent: BocSemanticColors.dark.success,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 64),
            child: _cameraMessage(),
          ),
        if (live)
          Positioned(
            left: BocSpace.lg,
            right: BocSpace.lg,
            top: frame.bottom + BocSpace.md,
            child: Center(child: _hint()),
          ),
        Positioned(left: 0, right: 0, top: 0, child: _topBar(live)),
      ],
    );
  }

  Widget _hint() {
    if (_liveOff) {
      return const ScanHintPill(
        text:
            'Live reading is off on this device. Type the number or '
            'choose a photo.',
        icon: IconsaxPlusLinear.info_circle,
      );
    }
    if (_source == _Source.scan) {
      return ScanHintPill(
        text: 'Account number read',
        icon: IconsaxPlusBold.tick_circle,
        tone: BocSemanticColors.dark.success,
      );
    }
    if (!_reading) {
      return const ScanHintPill(
        text: 'Scanning paused',
        icon: IconsaxPlusLinear.pause_circle,
      );
    }
    if (_ambiguous) {
      return ScanHintPill(
        text: 'More than one number in view. Move closer to one.',
        icon: IconsaxPlusLinear.danger,
        tone: BocSemanticColors.dark.warning,
      );
    }
    if (_forming) {
      return const ScanHintPill(
        text: 'Hold steady…',
        icon: IconsaxPlusLinear.scan,
        tone: BocColors.goldLight,
      );
    }
    return const ScanHintPill(text: 'Fit the account number inside the frame');
  }

  Widget _cameraMessage() => switch (_cameraState) {
    _Camera.starting || _Camera.ready => const Center(
      child: SizedBox.square(
        dimension: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: BocColors.goldLight,
        ),
      ),
    ),
    _Camera.askable => ScanCameraMessage(
      icon: IconsaxPlusLinear.camera,
      title: 'Scan an account number in seconds',
      message:
          "Point your camera at printed account details and we'll read the "
          'number for you. Nothing leaves your phone.',
      actionLabel: 'Allow camera',
      onAction: () => _openCamera(ask: true),
    ),
    _Camera.blocked => const ScanCameraMessage(
      icon: IconsaxPlusLinear.camera_slash,
      title: 'Camera access is off',
      message:
          'Turn on Camera for BOCTRUST in Settings, or type the number '
          'below.',
      actionLabel: 'Open Settings',
      onAction: openScanCameraSettings,
    ),
    _Camera.unavailable => const ScanCameraMessage(
      icon: IconsaxPlusLinear.camera_slash,
      title: 'Camera unavailable',
      message: 'Type the account number below, or choose a photo of it.',
    ),
  };

  Widget _topBar(bool live) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BocSpace.sm,
        vertical: BocSpace.xs,
      ),
      child: Row(
        children: [
          ScanBarButton(
            icon: IconsaxPlusLinear.arrow_left_2,
            tooltip: 'Back',
            onPressed: _exit,
          ),
          const Expanded(
            child: Text(
              'Scan to pay',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ScanBarButton(
            icon: _torch ? IconsaxPlusBold.flash_1 : IconsaxPlusLinear.flash_1,
            tooltip: _torch ? 'Turn torch off' : 'Turn torch on',
            active: _torch,
            iconState: _torch,
            onPressed: live ? _toggleTorch : null,
          ),
          const SizedBox(width: BocSpace.xs),
          ScanBarButton(
            icon: IconsaxPlusLinear.gallery,
            tooltip: 'Choose a photo',
            busy: _picking,
            onPressed: _pickPhoto,
          ),
        ],
      ),
    ),
  );

  Widget _panel() {
    final c = context.bocColors;
    final theme = Theme.of(context);
    final digits = _digits;
    final complete = _tenDigits.hasMatch(digits);
    final banksState = ref.watch(interbankBanksProvider);
    final banks = _sendableBanks();
    final suggestions = suggestScanBanks(digits, _bankText, banks);
    final shown = suggestions.banks.take(8).toList();
    final available = ref
        .watch(customerBankAccountsProvider)
        .data
        ?.activeFlexAccount
        ?.availableBalance;
    final bank = _bank;
    final canInterbank = _available(FeatureCapability.interbankTransfers);

    return Material(
      color: theme.cardColor,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(BocRadius.lg),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: AnimatedSize(
          duration: BocMotion.normal,
          curve: BocMotion.curve,
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              BocSpace.lg,
              BocSpace.md,
              BocSpace.lg,
              BocSpace.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Account number',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: c.textTertiary,
                      ),
                    ),
                    const Spacer(),
                    _readingState(),
                  ],
                ),
                const SizedBox(height: BocSpace.xs),
                _numberField(),
                const SizedBox(height: BocSpace.sm),
                if (!complete)
                  Text(
                    digits.isEmpty
                        ? 'Scan it, or tap above to type it.'
                        : '${10 - digits.length} more '
                              '${10 - digits.length == 1 ? 'digit' : 'digits'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.textHint,
                    ),
                  )
                else if (banksState.isError && banks.isEmpty)
                  ApiStateCard(
                    title: 'Banks unavailable',
                    message: banksState.message ?? 'We could not load banks.',
                    tone: ApiStateTone.error,
                    actionLabel: canInterbank ? 'Retry' : null,
                    onAction: canInterbank
                        ? ref.read(interbankBanksProvider.notifier).load
                        : null,
                  )
                else if (banks.isEmpty && banksState.isLoading)
                  _note(IconsaxPlusLinear.bank, 'Loading banks…')
                else if (banks.isEmpty)
                  const FieldError(kNoScanBanks)
                else ...[
                  Text(
                    _verifying && bank != null
                        ? 'Checking with ${bank.name}…'
                        : suggestions.sure != null && bank == null
                        ? 'Bank found on the scan'
                        : 'Which bank is it?',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: BocSpace.xs),
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      children: [
                        for (final b in {?bank, ...shown})
                          Padding(
                            padding: const EdgeInsets.only(right: BocSpace.xs),
                            child: ScanBankChip(
                              label: b.name,
                              selected: b == bank,
                              busy: b == bank && _verifying,
                              onTap: _verifying ? null : () => _choose(b),
                            ),
                          ),
                        ScanBankChip(
                          label: 'Other banks',
                          icon: IconsaxPlusLinear.search_normal_1,
                          onTap: _verifying ? null : _pickBank,
                        ),
                      ],
                    ),
                  ),
                  if (_verifyError case final error?) ...[
                    const SizedBox(height: BocSpace.sm),
                    FieldError(error),
                  ],
                ],
                const SizedBox(height: BocSpace.md),
                Divider(height: 1, color: c.border),
                const SizedBox(height: BocSpace.sm),
                _balance(available),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _readingState() {
    final c = context.bocColors;
    if (_reading && _cameraState == _Camera.ready && !_liveOff) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: _sweep,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                color: BocColors.gold,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: 8),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'Scanning',
            style: TextStyle(
              color: c.goldStrong,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    }
    if (_cameraState != _Camera.ready || _liveOff) {
      return const SizedBox(height: 32);
    }
    return TextButton.icon(
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: BocSpace.xs),
      ),
      onPressed: _scanAgain,
      icon: const Icon(IconsaxPlusLinear.scan, size: 16),
      label: const Text('Scan again'),
    );
  }

  Widget _numberField() {
    final c = context.bocColors;
    final style = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
          color: c.textPrimary,
        )
        .figures;
    return TextField(
      controller: _number,
      focusNode: _focus,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      style: style,
      inputFormatters: const [AccountNumberGroupingFormatter()],
      onChanged: _onTyped,
      onTapOutside: (_) => _focus.unfocus(),
      decoration: InputDecoration(
        hintText: '0000 000 000',
        hintStyle: style?.copyWith(color: c.textDisabled),
        filled: true,
        fillColor: c.surfaceMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: BocSpace.md,
          vertical: BocSpace.md,
        ),
        prefixIcon: Icon(IconsaxPlusLinear.card, color: c.textTertiary),
        suffixIcon: _number.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                onPressed: () {
                  _number.clear();
                  _onTyped('');
                },
                icon: Icon(IconsaxPlusBold.close_circle, color: c.textHint),
              ),
      ),
    );
  }

  Widget _note(IconData icon, String text) {
    final c = context.bocColors;
    return Row(
      children: [
        Icon(icon, size: 16, color: c.textTertiary),
        const SizedBox(width: BocSpace.xs),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: c.textTertiary),
          ),
        ),
      ],
    );
  }

  Widget _balance(String? available) {
    final c = context.bocColors;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.goldPale,
            borderRadius: BorderRadius.circular(BocRadius.sm),
          ),
          child: SizedBox.square(
            dimension: 36,
            child: Icon(
              IconsaxPlusLinear.wallet_3,
              size: 18,
              color: c.goldStrong,
            ),
          ),
        ),
        const SizedBox(width: BocSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paying from BocFlex',
                style: text.bodySmall?.copyWith(color: c.textTertiary),
              ),
              Text(
                formatApiAmount(available, currency: 'NGN') ?? '—',
                style: text.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)
                    .figures,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shown when neither transfer flow can take a scanned number.
const kNoScanBanks =
    'Transfers to a scanned account are unavailable right now.';

/// The banks a scanned number can be sent to: BOCTRUST first (its fetched
/// entry, so the lookup uses its real code), then the other fetched banks.
List<CommercialBank> scanToPayBanks({
  required bool canBoctrust,
  required bool canInterbank,
  required List<CommercialBank> fetched,
}) => [
  if (canBoctrust) ?CommercialBank.boctrustIn(fetched),
  if (canInterbank)
    for (final bank in fetched)
      if (!bank.isBoctrust) bank,
];
