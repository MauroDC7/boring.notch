//
//  SlackText.swift
//  boringNotch
//
//  Turns Slack's message markup into plain text.
//

import Foundation

enum SlackText {
    /// Whether a channel message is meant for the user. Typed-out lookalikes arrive escaped.
    static func addresses(_ userID: String, in text: String) -> Bool {
        ["<@\(userID)>", "<@\(userID)|", "<!here", "<!channel", "<!everyone"].contains { text.contains($0) }
    }

    /// People and channels that are mentioned by id only, so their names can be looked up first.
    static func unnamedIDs(in text: String) -> [String] {
        text.matches(of: #/<[@#]([A-Z0-9]+)\|?>/#).map { String($0.1) }
    }

    static func plain(_ text: String, names: [String: String] = [:]) -> String {
        let readable = text.replacing(#/<([^<>]+)>/#) { label(for: $0.1, names: names) }
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            // Last, and & at the very end, so escaped text never turns into markup.
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        return String(readable.prefix(300))  // More never fits, and long text is slow to lay out.
    }

    /// The readable version of what stands between < and >.
    private static func label(for content: Substring, names: [String: String]) -> String {
        let parts = content.split(separator: "|", maxSplits: 1).map(String.init)
        guard let target = parts.first else { return "" }
        let given = parts.count > 1 ? parts[1] : nil
        let id = String(target.dropFirst())

        switch target.first {
        case "@":
            return "@" + (names[id] ?? given ?? "iemand")
        case "#":
            return "#" + (given ?? names[id] ?? "kanaal")
        case "!":
            if ["here", "channel", "everyone"].contains(id) { return "@" + id }
            return given ?? (id.hasPrefix("subteam") ? "@groep" : "")
        default:
            return given ?? target
        }
    }
}
