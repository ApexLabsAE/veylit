// Separate, authenticated local files for the two features that need to
// persist data. No plaintext fallback when Keychain or decryption fails.
import CryptoKit
import Foundation
import Security

@MainActor
final class LocalVault {
    enum Failure: Error { case keychain(OSStatus), invalidKey, invalidFile, notLoaded }
    typealias KeySource = (_ purpose: String, _ create: Bool) throws -> SymmetricKey

    private let url: URL
    private let purpose: String
    private let keySource: KeySource
    private var key: SymmetricKey?
    private var loaded = false
    private var context: Data { Data(("ae.apexlabs.veylit.local/v1/" + purpose).utf8) }

    init(directory: URL, purpose: String, keySource: @escaping KeySource = LocalVault.keychainKey) {
        url = directory.appendingPathComponent(purpose + ".sealed")
        self.purpose = purpose
        self.keySource = keySource
    }

    // Use the local macOS login Keychain. The app has no shared access group
    // and never requests iCloud synchronization or writes a key to preferences.
    nonisolated static func keychainKey(_ purpose: String, create: Bool) throws -> SymmetricKey {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "ae.apexlabs.veylit.local.v1",
            kSecAttrAccount as String: purpose
        ]
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecSuccess {
            guard let bytes = value as? Data, bytes.count == 32 else { throw Failure.invalidKey }
            return SymmetricKey(data: bytes)
        }
        guard create, status == errSecItemNotFound else { throw Failure.keychain(status) }
        let fresh = SymmetricKey(size: .bits256)
        var add = item
        add[kSecAttrLabel as String] = "Veylit Local — " + purpose
        add[kSecValueData as String] = fresh.withUnsafeBytes { Data($0) }
        let result = SecItemAdd(add as CFDictionary, nil)
        if result == errSecDuplicateItem { return try keychainKey(purpose, create: false) }
        guard result == errSecSuccess else { throw Failure.keychain(result) }
        return fresh
    }

    // The caller must successfully load the previous copy (or confirm the
    // file is absent) before writing. An unreadable vault is never reset.
    func load<T: Decodable>(_ type: T.Type) throws -> T? {
        loaded = false
        let sealed: Data
        do { sealed = try Data(contentsOf: url) }
        catch CocoaError.fileReadNoSuchFile {
            loaded = true
            return nil
        }
        let existing = try keySource(purpose, false)
        let box = try AES.GCM.SealedBox(combined: sealed)
        let clear = try AES.GCM.open(box, using: existing, authenticating: context)
        let result = try JSONDecoder().decode(type, from: clear)
        key = existing
        loaded = true
        return result
    }

    func save<T: Encodable>(_ record: T) throws {
        guard loaded else { throw Failure.notLoaded }
        let directory = url.deletingLastPathComponent()
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let attrs = try fm.attributesOfItem(atPath: directory.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory,
              attrs[.ownerAccountID] as? UInt32 == getuid() else { throw Failure.invalidFile }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        if key == nil {
            guard !fm.fileExists(atPath: url.path) else { throw Failure.invalidFile }
            key = try keySource(purpose, true)
        }
        guard let key else { throw Failure.invalidKey }
        let clear = try JSONEncoder().encode(record)
        guard let sealed = try AES.GCM.seal(clear, using: key, authenticating: context).combined else { throw Failure.invalidFile }
        try sealed.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
