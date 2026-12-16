import CryptoKit
import CuefinCore
import Foundation
import Security

protocol SecretStore {
    func read(_ account: String) throws -> String?
    func write(_ value: String, to account: String) throws
    func delete(_ account: String) throws
    func clear() throws
}

extension SecretStore {
    func credential(_ account: String?) throws -> String {
        guard let account else { throw CuefinError.invalidEndpoint }
        return try read(account) ?? ""
    }
}

struct KeychainStore: SecretStore {
    let service: String
    init(service: String = "io.github.vraj1103.Cuefin.credentials") { self.service = service }

    private func query(_ account: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: false
        ]
        if let account { query[kSecAttrAccount as String] = account }
        return query
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            throw AppIssue("Keychain access failed (\(status)). Unlock your login keychain and try again.")
        }
    }

    func read(_ account: String) throws -> String? {
        var match = query(account)
        match[kSecReturnData as String] = true
        match[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(match as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
            throw AppIssue("Couldn’t read the saved key. Remove it and save it again.")
        }
        return value
    }

    func write(_ value: String, to account: String) throws {
        let match = query(account)
        let change = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(match as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound {
            var item = match
            item[kSecValueData as String] = Data(value.utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            try check(SecItemAdd(item as CFDictionary, nil))
        } else { try check(status) }
    }

    func delete(_ account: String) throws { try remove(query(account)) }
    func clear() throws {
        // The macOS login keychain removes only the first match by default. Select all
        // accounts for this service explicitly so old endpoints and audio keys are erased too.
        var all = query(nil)
        all[kSecMatchLimit as String] = kSecMatchLimitAll
        try remove(all)
    }

    private func remove(_ items: [String: Any]) throws {
        let status = SecItemDelete(items as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }
}

/// Optional, device-local history. The encryption key lives outside the archive and is removed
/// when history is turned off. No screenshot, audio buffer or executable action is Codable.
struct ChatArchive {
    let store: any SecretStore
    let location: URL
    private let account = "chat-archive-v1"

    init(store: any SecretStore, folder: URL = URL.applicationSupportDirectory.appendingPathComponent("Cuefin")) {
        self.store = store
        self.location = folder.appendingPathComponent("conversations.v1")
    }

    private func key(create: Bool) throws -> SymmetricKey {
        if let string = try store.read(account), let raw = Data(base64Encoded: string), raw.count == 32 {
            return SymmetricKey(data: raw)
        }
        guard create, !FileManager.default.fileExists(atPath: location.path) else {
            throw AppIssue("The chat key is unavailable. Unlock Keychain before loading history.")
        }
        let key = SymmetricKey(size: .bits256)
        try store.write(key.withUnsafeBytes { Data($0).base64EncodedString() }, to: account)
        return key
    }

    func read() throws -> [Conversation] {
        guard FileManager.default.fileExists(atPath: location.path) else { return [] }
        do {
            let box = try AES.GCM.SealedBox(combined: Data(contentsOf: location))
            let plain = try AES.GCM.open(box, using: key(create: false))
            return try JSONDecoder().decode([Conversation].self, from: plain)
        } catch {
            throw AppIssue("Couldn’t unlock saved chats. Check Keychain or clear history in Privacy.")
        }
    }

    func write(_ chats: [Conversation]) throws {
        let saved = Array(chats.filter { !$0.turns.isEmpty }.prefix(20))
        guard !saved.isEmpty else { try clear(); return }
        do {
            let raw = try JSONEncoder().encode(saved)
            let sealed = try AES.GCM.seal(raw, using: key(create: true))
            guard let combined = sealed.combined else { throw AppIssue("Chat encryption failed.") }
            try FileManager.default.createDirectory(at: location.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try combined.write(to: location, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: location.path)
        } catch {
            throw AppIssue("Couldn’t save encrypted chat history. Check Keychain and available disk space.")
        }
    }

    func clear() throws {
        if FileManager.default.fileExists(atPath: location.path) {
            try FileManager.default.removeItem(at: location)
        }
        try store.delete(account)
    }
}
