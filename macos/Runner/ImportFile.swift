import Cocoa
import FlutterMacOS

/// Lets someone choose a file to import, and reads it for the Dart side.
///
/// It is read where it is, a part at a time. A copy of it in the app's own folder would be a
/// journal that isn't encrypted. The sandbox only lets the app read what was chosen.
///
/// The Dart side is ImportFile in lib/imports/import_file.dart.
enum ImportFile {
  /// Everything about the file happens here, one after the other. It can take a while, such as
  /// when the file is in iCloud and has to be downloaded first.
  private static let queue = DispatchQueue(label: "privatium.import_file")
  private static var file: FileHandle?

  /// Waits for someone to choose.
  private static var panel: NSOpenPanel?

  static func register(with messenger: FlutterBinaryMessenger, window: NSWindow) {
    let channel = FlutterMethodChannel(
      name: "privatium/import_file", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak window] call, result in
      switch call.method {
      case "choose":
        guard let window else { return result(nil) }
        choose(over: window) { url in
          guard let url else { return result(nil) }
          answer(result) { try open(url) }
        }
      case "cancel":
        panel?.cancel(nil)
        result(nil)
      case "read":
        let arguments = call.arguments as? [String: Int] ?? [:]
        answer(result) {
          let bytes = try read(from: arguments["start"] ?? 0, count: arguments["count"] ?? 0)
          return FlutterStandardTypedData(bytes: bytes)
        }
      case "close":
        answer(result) {
          close()
          return nil
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func choose(over window: NSWindow, then: @escaping (URL?) -> Void) {
    let opened = NSOpenPanel()
    panel = opened
    opened.beginSheetModal(for: window) { response in
      panel = nil
      then(response == .OK ? opened.url : nil)
    }
  }

  /// Returns how long the file is.
  private static func open(_ url: URL) throws -> Int {
    close()
    let opened = try FileHandle(forReadingFrom: url)
    file = opened
    return Int(try opened.seekToEnd())
  }

  private static func read(from start: Int, count: Int) throws -> Data {
    guard let file else { throw CocoaError(.fileReadUnknown) }
    try file.seek(toOffset: UInt64(start))
    var bytes = Data(capacity: count)
    while bytes.count < count {
      guard let some = try file.read(upToCount: count - bytes.count), !some.isEmpty else {
        throw CocoaError(.fileReadCorruptFile)
      }
      bytes.append(some)
    }
    return bytes
  }

  private static func close() {
    try? file?.close()
    file = nil
  }

  private static func answer(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?) {
    queue.async {
      let answer: Any?
      do {
        answer = try work()
      } catch {
        // Without what it says, which can have the name of the file in it.
        answer = FlutterError(code: "unreadable", message: nil, details: nil)
      }
      DispatchQueue.main.async { result(answer) }
    }
  }
}
