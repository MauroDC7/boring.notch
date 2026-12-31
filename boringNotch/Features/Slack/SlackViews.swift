//
//  SlackViews.swift
//  boringNotch
//

import Defaults
import SwiftUI

// MARK: - The tab

struct MessagesTabView: View {
    @ObservedObject private var store = MessageStore.shared

    var body: some View {
        Group {
            if store.messages.isEmpty || hasFailed { placeholder } else { list }
        }
        .font(.caption)
        .onAppear { store.isVisible = true }
        .onDisappear { store.isVisible = false }
    }

    private var hasFailed: Bool {
        if case .failed = store.status { return true }
        return false
    }

    private var list: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 2) {
                ForEach(store.messages) { message in
                    ClickableRow(onSelect: { store.open(message) }, help: "Open in Slack") {
                        SlackMessageRow(message: message)
                    }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var placeholder: some View {
        VStack(spacing: 8) {
            Image(systemName: "bubble.left").font(.title2)
            switch store.status {
            case .connecting:
                Text("Verbinden met Slack…")
            case .connected:
                Text("Nog geen berichten. Privéberichten en vermeldingen komen hier binnen.")
            case .off:
                Text("Koppel Slack om je berichten hier te zien.")
                settingsButton
            case .failed(let reason):
                Text(reason)
                settingsButton
            }
        }
        .foregroundStyle(.gray)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settingsButton: some View {
        Button { SettingsWindowController.shared.showWindow() } label: {
            Text("Open instellingen")
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(0.15)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct SlackMessageRow: View {
    let message: SlackMessage

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(nsImage: message.picture)
                .resizable()
                .scaledToFill()
                .frame(width: 26, height: 26)
                .clipShape(Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(message.sender).fontWeight(.semibold).foregroundStyle(.white)
                    if let channel = message.channel { Text("#\(channel)") }
                    Spacer(minLength: 4)
                    Text(time).monospacedDigit().fixedSize()
                }
                .lineLimit(1)
                Text(message.text).lineLimit(2)
            }
            .foregroundStyle(.gray)
        }
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        let time = message.date.formatted(date: .omitted, time: .shortened)
        guard !Calendar.current.isDateInToday(message.date) else { return time }
        return message.date.formatted(.dateTime.weekday(.abbreviated)) + " " + time
    }
}

// MARK: - Settings

struct SlackSettings: View {
    @ObservedObject private var store = MessageStore.shared
    @Default(.slackEnabled) private var enabled

    var body: some View {
        Section {
            Defaults.Toggle(key: .slackEnabled) { Text("Slack in de notch tonen") }
                .onChange(of: enabled) { store.apply() }
            if enabled {
                LabeledContent("Verbinding") { Text(statusText).foregroundStyle(statusColor) }
                if store.status == .off { SlackSetup() }
                Defaults.Toggle(key: .slackSound) { Text("Geluid afspelen") }
                HStack {
                    Button("Testmelding tonen") { store.showTestNotice() }
                    Spacer()
                    if case .failed = store.status { Button("Opnieuw verbinden") { store.apply() } }
                    if store.status != .off { Button("Ontkoppelen", role: .destructive) { store.disconnect() } }
                }
            }
        } header: {
            Text("Slack")
        } footer: {
            Text("Je ziet privéberichten en berichten waarin je genoemd wordt. Ze worden niet opgeslagen. De tokens staan alleen in de sleutelhanger van deze Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var statusText: String {
        switch store.status {
        case .off: return "Nog niet gekoppeld"
        case .connecting: return "Verbinden…"
        case .connected(let team): return "Verbonden met \(team)"
        case .failed(let reason): return reason
        }
    }

    private var statusColor: Color {
        switch store.status {
        case .off, .connecting: return .secondary
        case .connected: return .green
        case .failed: return .red
        }
    }

    /// Slack's page for a new app, filled in with only the rights this needs.
    static let createLink: URL = {
        let manifest = """
            {"_metadata":{"major_version":1},\
            "display_information":{"name":"Notch Messages","description":"Shows my own Slack messages on my Mac"},\
            "oauth_config":{"scopes":{"user":["im:history","mpim:history","channels:history","groups:history",\
            "users:read","channels:read","groups:read"]}},\
            "settings":{"event_subscriptions":{"user_events":["message.im","message.mpim","message.channels","message.groups"]},\
            "org_deploy_enabled":false,"socket_mode_enabled":true,"token_rotation_enabled":false}}
            """
        let encoded = manifest.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "https://api.slack.com/apps?new_app=1&manifest_json=\(encoded)")!
    }()
}

/// The steps to make an own Slack app, which is what lets this work without a server in between.
private struct SlackSetup: View {
    @State private var app = ""
    @State private var user = ""
    @State private var problem: String?

    var body: some View {
        step(1, "Maak je eigen Slack-app. Alles is al ingevuld: kies je werkruimte en klik door tot Create.") {
            Button("Slack-app maken") { NSWorkspace.shared.open(SlackSettings.createLink) }
        }
        step(2, "Klik in je app op Basic Information en bij App-Level Tokens op Generate Token and Scopes. Geef het een naam, voeg connections:write toe en plak het token hier.") {
            SecureField("App-token", text: $app, prompt: Text("xapp-…"))
        }
        step(3, "Ga naar OAuth & Permissions en klik op Install to Workspace. Op je werk moet een beheerder dat soms eerst goedkeuren. Plak het User OAuth Token hier.") {
            SecureField("Gebruikerstoken", text: $user, prompt: Text("xoxp-…"))
        }
        HStack {
            if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
            Spacer()
            Button("Verbinden", action: connect).disabled(app.isEmpty || user.isEmpty)
        }
    }

    private func step<Content: View>(_ number: Int, _ text: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(number). \(text)").fixedSize(horizontal: false, vertical: true)
            content().labelsHidden().textFieldStyle(.roundedBorder)
        }
    }

    private func connect() {
        guard let tokens = SlackTokens(app: app, user: user) else {
            problem = "Het eerste token begint met xapp-, het tweede met xoxp-."
            return
        }
        guard tokens.save() else {
            problem = "De tokens konden niet in de sleutelhanger worden bewaard."
            return
        }
        MessageStore.shared.apply()
    }
}
