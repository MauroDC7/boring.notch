//
//  SlackTokens.swift
//  boringNotch
//
//  The two tokens of the user's own Slack app, kept in the login keychain. That one stays on this Mac:
//  only items marked as synchronizable go to iCloud.
//

import Foundation
import Security

struct SlackTokens: Equatable {
    /// Opens the connection (xapp-).
    let app: String
    /// Reads as the user (xoxp-).
    let user: String

    static let service = "com.maurodecleen.notch.slack"

    init?(app: String, user: String) {
        self.app = app.trimmingCharacters(in: .whitespacesAndNewlines)
        self.user = user.trimmingCharacters(in: .whitespacesAndNewlines)
        guard self.app.hasPrefix("xapp-"), self.user.hasPrefix("xoxp-") else { return nil }
    }

    static func load(service: String = service) -> SlackTokens? {
        var query = item(service)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data
        else { return nil }
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
        return lines.count == 2 ? SlackTokens(app: lines[0], user: lines[1]) : nil
    }

    func save(service: String = service) -> Bool {
        Self.delete(service: service)
        var attributes = Self.item(service)
        attributes[kSecAttrLabel] = "Mauro Notch: Slack"
        attributes[kSecValueData] = Data("\(app)\n\(user)".utf8)
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func delete(service: String = service) {
        SecItemDelete(item(service) as CFDictionary)
    }

    private static func item(_ service: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: "tokens",
            kSecAttrSynchronizable: false,
        ]
    }
}
