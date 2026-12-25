#if os(macOS)
import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// One optional login per Mac. The login keychain holds only an authenticated
/// ciphertext and a device-bound Secure Enclave key representation, never a
/// plaintext FamilyRx password. Actual decryption requires user presence.
///
/// This also works with the legacy login keychain used by locally built,
/// ad-hoc signed Mac apps, which lack a data-protection keychain access group.
enum DeviceSignIn {
    struct Credentials: Codable, Sendable {
        let origin: String
        let username: String
        let password: String
    }

    private struct Envelope: Codable {
        let version: Int
        let keyRepresentation: Data
        let ephemeralPublicKey: Data
        let ciphertext: Data
    }

    enum Failure: LocalizedError {
        case unavailable, storage, unlock, wrongServer
        var errorDescription: String? {
            switch self {
            case .unavailable: return "Secure device sign-in is unavailable on this Mac. Use your FamilyRx password."
            case .storage: return "Could not save or remove the protected login in Keychain. You can still sign in with your FamilyRx password."
            case .unlock: return "Could not unlock the saved login. Try again or use your FamilyRx password."
            case .wrongServer: return "This saved login belongs to a different FamilyRx server."
            }
        }
    }

    static let originPreference = "deviceSignInOrigin"
    private static let info = Data("FamilyRx.Mac.DeviceSignIn.v1".utf8)

    static var available: Bool {
        SecureEnclave.isAvailable && LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    private static var keychainQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "org.sweenlab.familyrx") + ".device-sign-in",
         kSecAttrAccount as String: "protected-login-v1",
         kSecUseDataProtectionKeychain as String: false]
    }

    static func save(_ credentials: Credentials) async throws {
        try await Task.detached(priority: .userInitiated) {
            guard available else { throw Failure.unavailable }
            guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                                                [.privateKeyUsage, .userPresence], nil) else {
                throw Failure.unavailable
            }
            let enclaveKey = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
            let ephemeral = P256.KeyAgreement.PrivateKey()
            let shared = try ephemeral.sharedSecretFromKeyAgreement(with: enclaveKey.publicKey)
            let key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: info,
                                                    sharedInfo: Data(credentials.origin.utf8), outputByteCount: 32)
            let sealed = try AES.GCM.seal(JSONEncoder().encode(credentials), using: key, authenticating: info)
            guard let ciphertext = sealed.combined else { throw Failure.storage }
            let data = try JSONEncoder().encode(Envelope(version: 1,
                keyRepresentation: enclaveKey.dataRepresentation,
                ephemeralPublicKey: ephemeral.publicKey.x963Representation, ciphertext: ciphertext))
            var attributes = keychainQuery
            attributes[kSecValueData as String] = data
            let status = SecItemAdd(attributes as CFDictionary, nil)
            if status == errSecDuplicateItem {
                let updated = SecItemUpdate(keychainQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
                guard updated == errSecSuccess else { throw Failure.storage }
            } else if status != errSecSuccess { throw Failure.storage }
        }.value
    }

    static func unlock(origin: String) async throws -> Credentials {
        try await Task.detached(priority: .userInitiated) {
            guard available else { throw Failure.unavailable }
            var query = keychainQuery
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
                  let data = item as? Data,
                  let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
                  envelope.version == 1 else { throw Failure.unlock }
            // The Secure Enclave enforces user presence at key agreement, not
            // merely an app-level authentication dialog. Use a fresh context.
            let context = LAContext()
            context.localizedReason = "Sign in to FamilyRx"
            context.touchIDAuthenticationAllowableReuseDuration = 0
            defer { context.invalidate() }
            do {
                let enclaveKey = try SecureEnclave.P256.KeyAgreement.PrivateKey(
                    dataRepresentation: envelope.keyRepresentation, authenticationContext: context)
                let ephemeral = try P256.KeyAgreement.PublicKey(x963Representation: envelope.ephemeralPublicKey)
                let shared = try enclaveKey.sharedSecretFromKeyAgreement(with: ephemeral)
                let key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: info,
                                                        sharedInfo: Data(origin.utf8), outputByteCount: 32)
                let plaintext = try AES.GCM.open(AES.GCM.SealedBox(combined: envelope.ciphertext),
                                                 using: key, authenticating: info)
                let credentials = try JSONDecoder().decode(Credentials.self, from: plaintext)
                guard credentials.origin == origin else { throw Failure.wrongServer }
                return credentials
            } catch let failure as Failure { throw failure }
            catch { throw Failure.unlock }
        }.value
    }

    static func forget() async throws {
        try await Task.detached(priority: .userInitiated) {
            let status = SecItemDelete(keychainQuery as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.storage }
        }.value
    }
}
#endif
