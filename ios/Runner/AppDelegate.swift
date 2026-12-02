import Flutter
import UIKit
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets flutter_local_notifications register plugins in a background
    // isolate.
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // FlutterAppDelegate forwards notification-center callbacks to every
    // plugin, so local notifications and firebase_messaging (taps,
    // getInitialMessage) both receive them. Do not override the delegate
    // methods here without calling super.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ScanTextRecognizer") {
      ScanTextRecognizer.register(with: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ClipboardNumberProbe") {
      let channel = FlutterMethodChannel(
        name: "boctrust/clipboard",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        guard call.method == "hasNumber" else {
          result(FlutterMethodNotImplemented)
          return
        }
        UIPasteboard.general.detectPatterns(for: [.number]) { outcome in
          let hasNumber: Bool
          switch outcome {
          case .success(let patterns):
            hasNumber = patterns.contains(.number)
          case .failure:
            hasNumber = false
          }
          // The pasteboard answers on a background queue; Flutter replies
          // must be sent from the main thread.
          DispatchQueue.main.async { result(hasNumber) }
        }
      }
    }
  }
}
