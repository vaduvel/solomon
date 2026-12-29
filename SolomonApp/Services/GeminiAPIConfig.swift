import Foundation
import Security

enum GeminiAPIConfig {
    enum Role: Sendable { case advisor, transactionImport }

    static let model = "gemini-4-hydrogen"
    static let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!

    // One Keychain record keeps the two roles in sync across upgrades. No iCloud sync.
    private static var record: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "ro.solomon") + ".personal.gemini",
         kSecAttrAccount as String: "advisor-import-v1"]
    }

    private static func pair(_ data: Data) -> [String]? {
        guard let value = String(data: data, encoding: .utf8) else { return nil }
        let fields = value.split(whereSeparator: \.isNewline).map(String.init)
        guard fields.count == 2, fields.allSatisfy({ field in
            (16...512).contains(field.utf8.count) && field.utf8.allSatisfy { (33...126).contains($0) }
        }) else { return nil }
        return fields
    }

    static func key(for role: Role) -> String? {
        var query = record
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let fields = pair(data) else { return nil }
        return fields[role == .advisor ? 0 : 1]
    }

    static var isConfigured: Bool { key(for: .advisor) != nil }

    static func preparePersonalAccess() {
        UserDefaults.standard.removeObject(forKey: "GEMINI_API_KEY")
        #if DEBUG && !targetEnvironment(simulator)
        let base = URL.cachesDirectory.appendingPathComponent("ro.solomon.personal-v1")
        let incoming = base.appendingPathExtension("pending")
        let ready = base.appendingPathExtension("ready")
        let files = FileManager.default
        if files.fileExists(atPath: incoming.path) {
            defer { try? files.removeItem(at: incoming) }
            guard let data = try? Data(contentsOf: incoming), pair(data) != nil else { return }
            let values: [String: Any] = [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            ]
            var status = SecItemUpdate(record as CFDictionary, values as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(record.merging(values) { _, value in value } as CFDictionary, nil)
            }
            guard status == errSecSuccess else {
                try? files.removeItem(at: ready)
                return
            }
        }
        if isConfigured {
            if !files.fileExists(atPath: ready.path) {
                try? Data("hydrogen-v1".utf8).write(to: ready, options: .atomic)
            }
        } else {
            try? files.removeItem(at: ready)
        }
        #endif
    }
}
