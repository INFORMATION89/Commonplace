#if SELF_TEST
  import Foundation

  /// Stands in for the keychain in the self-test, which must never touch the real one.
  final class MemorySecrets: SecretStore, @unchecked Sendable {
    private var items: [String: Data] = [:]
    private let lock = NSLock()
    func read(_ account: String) throws -> Data? { lock.withLock { items[account] } }
    func write(_ data: Data, account: String) throws { lock.withLock { items[account] = data } }
    func delete(_ account: String) throws { lock.withLock { items[account] = nil } }
    func allowPrompts(_ allow: Bool) {}
  }
#endif
