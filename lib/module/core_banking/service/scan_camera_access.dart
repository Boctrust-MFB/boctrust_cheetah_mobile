import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Camera permission for Scan to Pay.
enum ScanCameraAccess {
  granted,

  /// Not granted, but the system will still ask.
  askable,

  /// Refused for good or restricted: only Settings can change it.
  blocked,
}

const _channel = MethodChannel('boctrust/scan_text');

bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// The current camera permission, without asking.
///
/// Android goes through permission_handler. iOS asks AVFoundation directly
/// over the scan channel: the app builds without permission_handler's iOS
/// camera macro, and opening a throwaway camera just to raise the prompt
/// costs a full session start.
Future<ScanCameraAccess> checkScanCamera() async {
  if (_isAndroid) {
    final status = await Permission.camera.status;
    if (status.isGranted || status.isLimited) return ScanCameraAccess.granted;
    return status.isPermanentlyDenied || status.isRestricted
        ? ScanCameraAccess.blocked
        : ScanCameraAccess.askable;
  }
  if (_isIOS) return _native('cameraAccess');
  return ScanCameraAccess.blocked;
}

/// Asks for the camera if the system still allows asking, and returns the
/// result. Safe to call when already granted or blocked: it never prompts
/// then.
Future<ScanCameraAccess> requestScanCamera() async {
  if (_isAndroid) {
    final status = await Permission.camera.status;
    if (status.isGranted || status.isLimited) return ScanCameraAccess.granted;
    if (status.isRestricted) return ScanCameraAccess.blocked;
    final asked = await Permission.camera.request();
    if (asked.isGranted || asked.isLimited) return ScanCameraAccess.granted;
    // Android reports a second refusal as permanently denied.
    return asked.isPermanentlyDenied || asked.isRestricted
        ? ScanCameraAccess.blocked
        : ScanCameraAccess.askable;
  }
  if (_isIOS) return _native('requestCameraAccess');
  return ScanCameraAccess.blocked;
}

Future<ScanCameraAccess> _native(String method) async {
  try {
    return switch (await _channel.invokeMethod<String>(method)) {
      'granted' => ScanCameraAccess.granted,
      'askable' => ScanCameraAccess.askable,
      _ => ScanCameraAccess.blocked,
    };
  } on MissingPluginException {
    // An older native build: let the camera plugin raise its own prompt.
    return ScanCameraAccess.granted;
  } on PlatformException {
    return ScanCameraAccess.granted;
  }
}

/// Opens this app's page in the system Settings.
Future<void> openScanCameraSettings() => openAppSettings();
