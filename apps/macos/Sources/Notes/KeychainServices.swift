import Foundation
@preconcurrency import PSC
import Security

/// Where the sign-in's bytes are kept. Tests use a fake: they never touch a real keychain.
protocol SecretStore: Sendable {
    /// Nil when there is none. Throws when the store refuses.
    func read(_ account: String) throws -> Data?
    func write(_ data: Data, account: String) throws
    func delete(_ account: String) throws
    /// While false, a question to the person is refused instead of shown.
    func allowPrompts(_ allowed: Bool)
}

struct SecretStoreFailure: Error {
    let status: Int32
}

/// The login keychain. PSC's own class uses the data protection keychain, which an unsigned build cannot open.
struct MacKeychain: SecretStore {
    private func query(_ account: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: AppConfig.keychainService,
            kSecAttrAccount: account,
        ]
    }

    func read(_ account: String) throws -> Data? {
        var request = query(account)
        request[kSecReturnData] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else {
            throw SecretStoreFailure(status: status)
        }
        return data
    }

    func write(_ data: Data, account: String) throws {
        var status = SecItemUpdate(query(account) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(account)
            item[kSecValueData] = data
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SecretStoreFailure(status: status) }
    }

    func delete(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecretStoreFailure(status: status)
        }
    }

    // The login keychain's question has no time limit, so it must not appear while writes are held.
    // Marked deprecated so that using the deprecated call, the only one for this keychain, is not a warning.
    @available(macOS, deprecated: 10.10)
    func allowPrompts(_ allowed: Bool) { SecKeychainSetUserInteractionAllowed(allowed) }
}

/// Keeps PSC's sign-in. What was read before a hold is served from memory while the hold lasts.
final class KeychainServices: PlatformServices, @unchecked Sendable {
    private struct Saved: Codable {
        var accessToken: String
        var refreshToken: String?
        var expiresAt: UInt64?
    }

    private let store: SecretStore
    private let lock = NSLock()
    private var cache: [String: Saved] = [:]
    private var refused = false

    private let offline: @Sendable () -> Bool

    init(store: SecretStore = MacKeychain(), offline: @escaping @Sendable () -> Bool = { false }) {
        (self.store, self.offline) = (store, offline)
    }

    private var unwritten: Set<String> = []

    /// Stops questions while writes are held. The sign-in was read while connecting, before the hold.
    func beginHold() { store.allowPrompts(false) }

    /// Allows questions again, then keeps a renewed sign-in the keychain would not take during the hold.
    func endHold() {
        store.allowPrompts(true)
        lock.withLock {
            for connection in unwritten {
                guard let saved = cache[connection] else { continue }
                if write(saved, connection) { unwritten.remove(connection) }
            }
        }
    }

    private func write(_ saved: Saved, _ connection: String) -> Bool {
        (try? store.write(JSONEncoder().encode(saved), account: connection)) != nil
    }

    func loadGithubCredential(connection: String) -> CredentialLookup {
        lock.withLock {
            if let saved = cache[connection] { return available(saved) }
            do {
                guard let data = try store.read(connection) else { return .missing }
                let saved = try JSONDecoder().decode(Saved.self, from: data)
                cache[connection] = saved
                return available(saved)
            } catch {
                return .unavailable
            }
        }
    }

    func saveGithubCredential(connection: String, credential: GitHubCredential) -> Bool {
        lock.withLock {
            let saved = Saved(
                accessToken: credential.accessToken, refreshToken: credential.refreshToken,
                expiresAt: credential.expiresAt)
            // Kept for this run even if the keychain refuses: the old refresh token no longer works.
            cache[connection] = saved
            if write(saved, connection) {
                unwritten.remove(connection)
                return true
            }
            unwritten.insert(connection)
            return false
        }
    }

    func deleteGithubCredential(connection: String) -> Bool {
        lock.withLock {
            cache[connection] = nil
            unwritten.remove(connection)
            return (try? store.delete(connection)) != nil
        }
    }

    func isOffline() -> Bool { offline() }

    private func available(_ saved: Saved) -> CredentialLookup {
        .available(
            credential: GitHubCredential(
                accessToken: saved.accessToken, refreshToken: saved.refreshToken, expiresAt: saved.expiresAt))
    }
}
