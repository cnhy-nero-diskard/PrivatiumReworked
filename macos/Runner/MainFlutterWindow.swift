import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Anything smaller has no room for the search and the buttons next to it.
    self.contentMinSize = NSSize(width: 360, height: 400)

    // Keeps the window out of screenshots and screen sharing, where macOS allows it.
    self.sharingType = .none

    RegisterGeneratedPlugins(registry: flutterViewController)
    let messenger = flutterViewController.engine.binaryMessenger
    BiometricSeal.register(with: messenger)
    ImportFile.register(with: messenger, window: self)
    GoogleAccount.register(with: messenger)
    // The Dart side is lib/sync/this_device.dart.
    FlutterMethodChannel(name: "privatium/device", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "name":
          result(Host.current().localizedName)
        case "version":
          let app = Bundle.main.infoDictionary
          let version = app?["CFBundleShortVersionString"] as? String
          let build = app?["CFBundleVersion"] as? String
          result([
            "version": version as Any,
            "build": build.flatMap { Int($0) } as Any,
          ])
        default:
          result(FlutterMethodNotImplemented)
        }
      }

    // The Dart side is lib/widgets/motion.dart.
    let motion = FlutterMethodChannel(name: "privatium/motion", binaryMessenger: messenger)
    motion.setMethodCallHandler { call, result in
      call.method == "reducesMotion"
        ? result(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        : result(FlutterMethodNotImplemented)
    }
    // For as long as the app runs, like the window.
    _ = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
      object: nil, queue: .main
    ) { _ in
      motion.invokeMethod(
        "reducesMotion",
        arguments: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    super.awakeFromNib()
  }

  // The red button quits, like Cmd+Q. The app may have a question first, so the window stays
  // open until it has an answer.
  @objc func windowShouldClose(_ sender: NSWindow) -> Bool {
    NSApp.terminate(nil)
    return false
  }
}
