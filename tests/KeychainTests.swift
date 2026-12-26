// Optional integration test. The random account exists only for this test.
// No production account or previously saved record is requested.
import Foundation
import Security
import CryptoKit

enum TestError: Error { case wrongKey, cleanup(OSStatus) }

func checkTemporaryItem() throws {
    let account = "integration-" + UUID().uuidString
    let request: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "ae.apexlabs.veylit.local.v1",
        kSecAttrAccount as String: account
    ]
    let first = try LocalVault.keychainKey(account, create: true)
    let result = Result { try LocalVault.keychainKey(account, create: false) }
    let status = SecItemDelete(request as CFDictionary)
    guard status == errSecSuccess else { throw TestError.cleanup(status) }
    guard try result.get() == first else { throw TestError.wrongKey }
}

do {
    try checkTemporaryItem()
    print("PASS: temporary Keychain item created, read back and deleted")
} catch {
    print("FAIL: temporary Keychain integration check failed (\(error))")
    exit(1)
}
