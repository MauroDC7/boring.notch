//
//  ClaudeIntegration.swift
//  boringNotch
//
//  Connects the hook server, the session store and the user's settings.
//

import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let claudeEnabled = Key<Bool>("claudeEnabled", default: true)
    static let claudeAlertWhenDone = Key<Bool>("claudeAlertWhenDone", default: true)
    static let claudeAlertWhenNeeded = Key<Bool>("claudeAlertWhenNeeded", default: true)
    static let claudeSound = Key<Bool>("claudeSound", default: false)
}

@MainActor
final class ClaudeIntegration: ObservableObject {
    static let shared = ClaudeIntegration()

    @Published private(set) var isListening = false

    private lazy var server = ClaudeHookServer(
        port: UInt16(exactly: UserDefaults.standard.integer(forKey: "claudePort")).flatMap { $0 == 0 ? nil : $0 }
            ?? ClaudeHookServer.defaultPort,
        onEvent: { event in
            // The main queue keeps events in order, which separate tasks would not guarantee.
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard Defaults[.claudeEnabled] else { return }
                    ClaudeSessionStore.shared.handle(event)
                }
            }
        },
        onStatus: { listening in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { ClaudeIntegration.shared.isListening = listening }
            }
        })

    private init() {
        let store = ClaudeSessionStore.shared
        store.shouldAlert = { state in
            state == .needsYou ? Defaults[.claudeAlertWhenNeeded] : Defaults[.claudeAlertWhenDone]
        }
        store.onAlert = { alert in
            guard Defaults[.claudeSound] else { return }
            NSSound(named: alert.state == .needsYou ? "Ping" : "Glass")?.play()
        }
    }

    /// Starts or stops listening to match the setting.
    func apply() {
        if Defaults[.claudeEnabled] {
            server.start()
        } else {
            server.stop()
            ClaudeSessionStore.shared.reset()
        }
    }
}

struct ClaudeSettings: View {
    @ObservedObject private var integration = ClaudeIntegration.shared
    @Default(.claudeEnabled) private var enabled

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .claudeEnabled) { Text("Claude in de notch tonen") }
                    .onChange(of: enabled) { ClaudeIntegration.shared.apply() }
                LabeledContent("Verbinding") {
                    Text(integration.isListening ? "Luistert naar Claude Code" : "Niet actief")
                        .foregroundStyle(integration.isListening ? .green : .secondary)
                }
            } footer: {
                Text("De koppeling werkt alleen op deze Mac. Er wordt niets van je gesprekken opgeslagen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Defaults.Toggle(key: .claudeAlertWhenDone) { Text("Als Claude klaar is of stopt") }
                Defaults.Toggle(key: .claudeAlertWhenNeeded) { Text("Als Claude je nodig heeft") }
                Defaults.Toggle(key: .claudeSound) { Text("Geluid afspelen") }
                Button("Testmelding tonen") { ClaudeSessionStore.shared.showTestAlert() }
            } header: {
                Text("Meldingen")
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Claude")
    }
}
