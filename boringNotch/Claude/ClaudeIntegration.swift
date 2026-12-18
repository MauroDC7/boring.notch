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
    static let claudeClickToJump = Key<Bool>("claudeClickToJump", default: true)
    static let characterSleeps = Key<Bool>("characterSleeps", default: true)
    static let characterDances = Key<Bool>("characterDances", default: true)
    /// Shown while sleeping, dancing and for the test alert.
    static let favoriteCharacter = Key<PixelCharacterID>("favoriteCharacter", default: .spiky)
}

extension PixelCharacterID: Defaults.Serializable {}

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

/// Brings the user to where a session runs.
enum ClaudeJump {
    /// Editors that open a folder through a URL; that also works from the sandbox.
    private static let editorSchemes = [
        "com.microsoft.VSCode": "vscode",
        "com.microsoft.VSCodeInsiders": "vscode-insiders",
        "com.todesktop.230313mzl4w4u92": "cursor",
        "com.exafunction.windsurf": "windsurf",
        "com.vscodium": "vscodium",
    ]

    @MainActor
    static func open(_ session: ClaudeSession) {
        let editor = session.hostApp.flatMap { editorSchemes[$0] }
            // Sessions from before the app was passed along: VS Code is the usual place.
            ?? (session.hostApp == nil ? "vscode" : nil)

        if let editor, let directory = session.projectDir,
           let path = directory.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let url = URL(string: "\(editor)://file\(path)"),
           NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            // Focuses the window that already has this folder open.
            NSWorkspace.shared.open(url)
        } else if let app = session.hostApp,
                  let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
            // Terminals and Claude Desktop: the right app, not the exact tab.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        } else {
            NSSound.beep()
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
                Defaults.Toggle(key: .claudeClickToJump) { Text("Klik opent het project") }
                Button("Testmelding tonen") { ClaudeSessionStore.shared.showTestAlert() }
            } header: {
                Text("Meldingen")
            }
            .disabled(!enabled)
            Section {
                FavoriteCharacterPicker()
                Defaults.Toggle(key: .characterSleeps) { Text("Slaapt als er niets gebeurt") }
                Defaults.Toggle(key: .characterDances) { Text("Danst als er muziek speelt") }
            } header: {
                Text("Mannetje")
            } footer: {
                Text("Elke Claude-sessie krijgt een eigen mannetje, steeds hetzelfde per project. Je favoriet slaapt en danst. Bij een lange opdracht gaat het mannetje vanzelf zweten.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Claude")
    }
}

/// The five characters side by side; the chosen one gets a ring.
private struct FavoriteCharacterPicker: View {
    @Default(.favoriteCharacter) private var favorite

    var body: some View {
        LabeledContent("Favoriet") {
            HStack(spacing: 6) {
                ForEach(PixelCharacterID.allCases) { id in
                    Button { favorite = id } label: {
                        PixelSpriteView(character: id, mood: .cheering, animated: false)
                            .frame(width: 28, height: 28)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(.black))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(favorite == id ? Color.accentColor : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .help(id.name)
                    .accessibilityLabel(id.name)
                    .accessibilityAddTraits(favorite == id ? .isSelected : [])
                }
            }
        }
    }
}
