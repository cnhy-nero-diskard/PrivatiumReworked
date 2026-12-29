import Cocoa
import FlutterMacOS

/// Opens the browser, for someone to sign in to Google there.
///
/// The Dart side is DesktopGoogleAccount in lib/sync/google_account.dart.
enum GoogleAccount {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "privatium/google_account", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "browse" else { return result(FlutterMethodNotImplemented) }
      // The app opens nothing else, whatever it is asked for.
      guard let url = (call.arguments as? String).flatMap({ URL(string: $0) }),
        url.scheme == "https", url.host == "accounts.google.com",
        NSWorkspace.shared.open(url)
      else { return result(FlutterError(code: "refused", message: nil, details: nil)) }
      result(nil)
    }
  }
}
