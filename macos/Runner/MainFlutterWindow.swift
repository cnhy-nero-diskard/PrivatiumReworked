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
    // The Dart side is thisDevice in lib/sync/this_device.dart.
    FlutterMethodChannel(name: "privatium/device", binaryMessenger: messenger)
      .setMethodCallHandler { _, result in result(Host.current().localizedName) }

    super.awakeFromNib()
  }

  // The red button quits, like Cmd+Q. The app may have a question first, so the window stays
  // open until it has an answer.
  @objc func windowShouldClose(_ sender: NSWindow) -> Bool {
    NSApp.terminate(nil)
    return false
  }
}
