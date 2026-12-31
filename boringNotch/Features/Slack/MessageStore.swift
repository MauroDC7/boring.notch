//
//  MessageStore.swift
//  boringNotch
//
//  The latest Slack messages, in memory only, and the connection they come from.
//

import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let slackSound = Key<Bool>("slackSound", default: false)
}

@MainActor
final class MessageStore: ObservableObject {
    static let shared = MessageStore()

    @Published private(set) var messages: [SlackMessage] = []
    @Published private(set) var hasUnread = false
    /// Off also means that there are no tokens yet.
    @Published private(set) var status = SlackStatus.off

    /// True while the Slack tab is on screen.
    var isVisible = false {
        didSet { if isVisible { hasUnread = false } }
    }

    private static let source = "Slack"
    private var client: SlackClient?

    /// Starts or stops to match the setting. Without tokens nothing runs.
    func apply() {
        client?.stop()
        client = nil
        if Defaults[.slackEnabled], let tokens = SlackTokens.load() {
            connect(with: tokens)
        } else {
            status = .off
            messages = []
            hasUnread = false
            NoticeCenter.shared.dismiss(source: Self.source)
        }
    }

    func connect(with tokens: SlackTokens, api: URL = SlackClient.api) {
        let client = SlackClient(
            tokens: tokens, api: api,
            onStatus: { [weak self] in self?.status = $0 },
            onMessage: { [weak self] in self?.receive($0) })
        client.start()
        self.client = client
    }

    func disconnect() {
        SlackTokens.delete()
        apply()
    }

    private func receive(_ message: SlackMessage) {
        messages = Array(([message] + messages).prefix(20))
        // Already reading along, here or in Slack itself.
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard !isVisible, app != "com.tinyspeck.slackmacgap" else { return }

        hasUnread = true
        notify(
            title: message.channel.map { "\(message.sender) in #\($0)" } ?? message.sender,
            text: message.text, picture: message.picture
        ) { [weak self] in self?.open(message) }
    }

    /// Opens the conversation in Slack.
    func open(_ message: SlackMessage) {
        hasUnread = false
        guard let link = message.link, NSWorkspace.shared.open(link) else { return NSSound.beep() }
    }

    func showTestNotice() {
        notify(title: "Testbericht", text: "Zo ziet een bericht van Slack eruit.", picture: .initial(of: "Test"))
    }

    private func notify(title: String, text: String, picture: NSImage, action: (() -> Void)? = nil) {
        NoticeCenter.shared.show(Notice(
            source: Self.source, tab: .messages, title: title, text: text, symbol: "bubble.left.fill",
            color: .slack, picture: picture, action: action))
        if Defaults[.slackSound] { NSSound(named: "Pop")?.play() }
    }
}

// MARK: - Look

extension Color {
    static let slack = Color(red: 0.50, green: 0.24, blue: 0.55)
}

extension NSImage {
    /// Stands in for a profile picture.
    static func initial(of name: String) -> NSImage {
        NSImage(size: NSSize(width: 52, height: 52), flipped: false) { bounds in
            NSColor(white: 0.3, alpha: 1).setFill()
            bounds.fill()
            let letter = NSAttributedString(string: name.prefix(1).uppercased(), attributes: [
                .font: NSFont.systemFont(ofSize: 26, weight: .semibold), .foregroundColor: NSColor.white,
            ])
            let size = letter.size()
            letter.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
            return true
        }
    }
}
