import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // Keeps the window out of screenshots and screen sharing, where macOS allows it.
    self.sharingType = .none

    RegisterGeneratedPlugins(registry: flutterViewController)
    BiometricSeal.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  // The red button quits, like Cmd+Q. The app may have a question first, so the window stays
  // open until it has an answer.
  @objc func windowShouldClose(_ sender: NSWindow) -> Bool {
    NSApp.terminate(nil)
    return false
  }
}
