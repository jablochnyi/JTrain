import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  static var isScreenCaptureProtected: Bool = false
  private static let overlayTag = 904210
  private var captureObserver: NSObjectProtocol?
  private var channel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    captureObserver = NotificationCenter.default.addObserver(
      forName: UIScreen.capturedDidChangeNotification,
      object: nil,
      queue: .main
    ) { _ in
      AppDelegate.updateCaptureProtectionState()
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let methodChannel = FlutterMethodChannel(
      name: "jtrain/screen_capture",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    methodChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "setProtected":
        let args = call.arguments as? [String: Any]
        let enabled = args?["enabled"] as? Bool ?? false
        AppDelegate.isScreenCaptureProtected = enabled
        AppDelegate.updateCaptureProtectionState()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = methodChannel
  }

  override func applicationWillResignActive(_ application: UIApplication) {
    super.applicationWillResignActive(application)
    if AppDelegate.isScreenCaptureProtected {
      AppDelegate.showPrivacyOverlay()
    }
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    AppDelegate.updateCaptureProtectionState()
  }

  static func updateCaptureProtectionState() {
    guard isScreenCaptureProtected else {
      hidePrivacyOverlay()
      return
    }
    let captured = activeWindow()?.windowScene?.screen.isCaptured ?? UIScreen.main.isCaptured
    if captured {
      showPrivacyOverlay()
    } else {
      hidePrivacyOverlay()
    }
  }

  static func activeWindow() -> UIWindow? {
    return UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }

  static func showPrivacyOverlay() {
    guard let window = activeWindow(), window.viewWithTag(overlayTag) == nil else {
      return
    }
    let overlay = UIView(frame: window.bounds)
    overlay.tag = overlayTag
    overlay.backgroundColor = .black
    overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(overlay)
  }

  static func hidePrivacyOverlay() {
    activeWindow()?.viewWithTag(overlayTag)?.removeFromSuperview()
  }

  deinit {
    if let observer = captureObserver {
      NotificationCenter.default.removeObserver(observer)
    }
  }
}
