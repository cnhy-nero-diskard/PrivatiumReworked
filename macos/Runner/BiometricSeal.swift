import CryptoKit
import FlutterMacOS
import LocalAuthentication

/// Locks a small secret with a key that only this Mac's Secure Enclave can use.
///
/// The Secure Enclave itself refuses to use the key without Touch ID, so the check can't
/// be skipped by changing the app. The Mac's password isn't accepted, and adding a
/// fingerprint makes the key useless.
///
/// The Keychain can do this too, but only in an app signed with an Apple identity.
///
/// The Dart side is DeviceBiometricSeal in lib/vault/biometric_seal.dart.
enum BiometricSeal {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "privatium/biometric_seal", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let bytes = (call.arguments as? FlutterStandardTypedData)?.data ?? Data()
      switch call.method {
      case "seal":
        result(Result { try seal(bytes) }.mapError { _ in Problem.unavailable }.reply)
      case "open":
        askForTouchID { answer in
          // Still off the main thread, which would freeze if the Secure Enclave is slow.
          let opened = answer.flatMap { context in open(bytes, context: context) }
          DispatchQueue.main.async { result(opened.reply) }
        }
      case "forget":
        // The key is part of the sealed bytes, which the Dart side deletes.
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  enum Problem: String, Error {
    case cancelled
    case lockedOut = "locked_out"
    case unavailable
    case invalidated
  }

  /// What is stored: the key, in a form only this Secure Enclave can read, the secret
  /// encrypted to it, and which fingerprints it was made for.
  private struct Sealed: Codable {
    let key: Data
    let encapsulatedKey: Data
    let ciphertext: Data
    let fingerprints: Data
  }

  private static let ciphersuite = HPKE.Ciphersuite.P256_SHA256_AES_GCM_256
  private static let info = Data("privatium-biometric-v1".utf8)

  /// Encrypts `secret` to a new key. This needs no Touch ID; only opening it does.
  static func seal(_ secret: Data) throws -> Data {
    guard let fingerprints = fingerprints() else { throw Problem.unavailable }
    let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: try touchIDOnly())
    var sender = try HPKE.Sender(
      recipientKey: key.publicKey, ciphersuite: ciphersuite, info: info)
    let ciphertext = try sender.seal(secret)
    return try JSONEncoder().encode(
      Sealed(
        key: key.dataRepresentation, encapsulatedKey: sender.encapsulatedKey,
        ciphertext: ciphertext, fingerprints: fingerprints))
  }

  /// `context` already holds a Touch ID approval. Without one, macOS would ask for it.
  static func open(_ bytes: Data, context: LAContext) -> Result<Data, Problem> {
    guard let sealed = try? JSONDecoder().decode(Sealed.self, from: bytes) else {
      return .failure(.invalidated)
    }
    do {
      let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(
        dataRepresentation: sealed.key, authenticationContext: context)
      var recipient = try HPKE.Recipient(
        privateKey: key, ciphersuite: ciphersuite, info: info,
        encapsulatedKey: sealed.encapsulatedKey)
      return .success(try recipient.open(sealed.ciphertext))
    } catch {
      // The error doesn't say whether the key is gone or may work next time.
      let now = fingerprints()
      return .failure(now == nil || now == sealed.fingerprints ? .unavailable : .invalidated)
    }
  }

  /// Something that changes when a fingerprint is added or removed, or nil if Touch ID can't
  /// be used. A new version of macOS can change it too, so it only explains a failure.
  private static func fingerprints() -> Data? {
    let context = LAContext()
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else {
      return nil
    }
    return context.evaluatedPolicyDomainState
  }

  private static func touchIDOnly() throws -> SecAccessControl {
    guard
      let access = SecAccessControlCreateWithFlags(
        nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        [.privateKeyUsage, .biometryCurrentSet], nil)
    else { throw Problem.unavailable }
    return access
  }

  /// Shows the Touch ID prompt. The answer arrives on a background thread.
  private static func askForTouchID(
    _ answer: @escaping (Result<LAContext, Problem>) -> Void
  ) {
    let context = LAContext()
    context.localizedCancelTitle = "Use password"
    // Hides the button that offers the Mac's own password.
    context.localizedFallbackTitle = ""
    guard let access = try? touchIDOnly() else { return answer(.failure(.unavailable)) }
    context.evaluateAccessControl(
      access, operation: .useKeyKeyExchange, localizedReason: "open your journal"
    ) { approved, error in
      answer(approved ? .success(context) : .failure(problem(for: error)))
    }
  }

  private static func problem(for error: Error?) -> Problem {
    switch (error as? LAError)?.code {
    case .userCancel, .userFallback, .systemCancel, .appCancel: .cancelled
    case .biometryLockout: .lockedOut
    default: .unavailable
    }
  }
}

extension Result where Success == Data, Failure == BiometricSeal.Problem {
  fileprivate var reply: Any {
    switch self {
    case .success(let data): FlutterStandardTypedData(bytes: data)
    case .failure(let problem): FlutterError(code: problem.rawValue, message: nil, details: nil)
    }
  }
}
