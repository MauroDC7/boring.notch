//
//  ClaudeSessionStore.swift
//  boringNotch
//
//  Keeps track of running Claude Code sessions based on hook events.
//  Everything lives in memory only: nothing from a conversation is written to disk.
//

import Foundation
import SwiftUI

/// The subset of a Claude Code hook payload that the notch needs.
struct ClaudeHookEvent: Decodable {
    struct BackgroundTask: Decodable {
        let type: String?
    }

    /// The few tool arguments that say what Claude is doing. Never fails: unknown shapes give nils.
    struct ToolInput: Decodable {
        var filePath, command, description, pattern, query, url, skill: String?

        enum CodingKeys: String, CodingKey {
            case filePath = "file_path", notebookPath = "notebook_path"
            case command, description, pattern, query, url, skill
        }

        init(filePath: String? = nil, command: String? = nil, description: String? = nil,
             pattern: String? = nil, query: String? = nil, url: String? = nil, skill: String? = nil) {
            (self.filePath, self.command, self.description) = (filePath, command, description)
            (self.pattern, self.query, self.url, self.skill) = (pattern, query, url, skill)
        }

        init(from decoder: Decoder) throws {
            guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
            func text(_ key: CodingKeys) -> String? { try? c.decodeIfPresent(String.self, forKey: key) }
            filePath = text(.filePath) ?? text(.notebookPath)
            command = text(.command)
            description = text(.description)
            pattern = text(.pattern)
            query = text(.query)
            url = text(.url)
            skill = text(.skill)
        }
    }

    let sessionID: String
    let name: String
    let cwd: String?
    let transcriptPath: String?
    let agentID: String?
    let notificationType: String?
    let lastAssistantMessage: String?
    let error: String?
    let backgroundTasks: [BackgroundTask]?
    let toolName: String?
    let toolInput: ToolInput?
    /// Taken from request headers instead of the payload.
    var project: String?
    var projectDir: String?
    var hostApp: String?

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
        case name = "hook_event_name"
        case cwd
        case transcriptPath = "transcript_path"
        case agentID = "agent_id"
        case notificationType = "notification_type"
        case lastAssistantMessage = "last_assistant_message"
        case error
        case backgroundTasks = "background_tasks"
        case toolName = "tool_name"
        case toolInput = "tool_input"
    }
}

struct ClaudeSession: Identifiable, Equatable {
    enum State: Equatable {
        case working, needsYou, done, failed
    }

    let id: String
    var project: String
    var isPersonalProfile: Bool
    /// Where to jump to on a click.
    var projectDir: String?
    var hostApp: String?
    var state: State
    var stateSince: Date
    var lastEvent: Date
    var summary: String = ""
    /// Each session has its own character, the same one for a project where possible.
    var character: PixelCharacterID = .spiky
    /// What Claude is doing right now, e.g. "Bewerkt ContentView.swift". Only while working.
    var activity: String?
    /// False while a finished session has not been looked at in the open notch yet.
    var seen: Bool = true
}

struct ClaudeAlert: Equatable, Identifiable {
    let id = UUID()
    let sessionID: String
    let project: String
    let state: ClaudeSession.State
    let text: String
}

@MainActor
final class ClaudeSessionStore: ObservableObject {
    static let shared = ClaudeSessionStore()

    @Published private(set) var sessions: [ClaudeSession] = []
    @Published private(set) var alert: ClaudeAlert?
    /// Called for every alert, e.g. to play a sound.
    var onAlert: ((ClaudeAlert) -> Void)?
    /// Decides whether a state is allowed to raise an alert.
    var shouldAlert: (ClaudeSession.State) -> Bool = { _ in true }

    private var expiryTask: Task<Void, Never>?
    private var sweatTask: Task<Void, Never>?

    /// After this long on one question the character starts to sweat.
    static let sweatAfter: TimeInterval = 3 * 60
    private var alertTask: Task<Void, Never>?

    /// The character in the closed notch and what it is doing; nil hides it.
    /// The character is nil when the session is unknown, such as for the test alert.
    func figure(now: Date = Date()) -> (mood: PixelMood, character: PixelCharacterID?)? {
        if let alert { return (alert.state.mood, session(alert.sessionID)?.character) }
        if let waiting = sessions.first(where: { $0.state == .needsYou }) { return (.waving, waiting.character) }
        let working = sessions.filter { $0.state == .working }
        if let busy = working.first(where: { mood(of: $0, now: now) == .sweating }) ?? working.first {
            return (mood(of: busy, now: now), busy.character)
        }
        if let unseen = sessions.first(where: { !$0.seen }) { return (unseen.state.mood, unseen.character) }
        return nil
    }

    func mood(of session: ClaudeSession, now: Date = Date()) -> PixelMood {
        if session.state == .working, now.timeIntervalSince(session.stateSince) >= Self.sweatAfter {
            return .sweating
        }
        return session.state.mood
    }

    // MARK: - Events

    func handle(_ event: ClaudeHookEvent, now: Date = Date()) {
        // Subagents share the session id; only their tool use is interesting (as a sign of life).
        let isToolUse = ["PreToolUse", "PostToolUse", "PostToolUseFailure"].contains(event.name)
        if event.agentID != nil && !isToolUse && event.name != "Notification" { return }

        switch event.name {
        case "UserPromptSubmit":
            if alert?.sessionID == event.sessionID { dismissAlert() }
            update(event, to: .working, now: now, restart: true)
            setActivity("Denkt na", for: event.sessionID)

        case "PreToolUse", "PostToolUse", "PostToolUseFailure":
            if let session = session(event.sessionID), session.state == .done || session.state == .failed {
                // A straggler from a background agent or a late delivery must not reopen a finished turn.
                guard event.agentID == nil, now.timeIntervalSince(session.stateSince) > 1 else { return }
            }
            if alert?.sessionID == event.sessionID { dismissAlert() }
            update(event, to: .working, now: now)
            if event.name == "PreToolUse",
               let text = Self.activity(tool: event.toolName, input: event.toolInput) {
                setActivity(text, for: event.sessionID)
            }

        case "Notification":
            switch event.notificationType {
            case "permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input":
                guard session(event.sessionID)?.state != .needsYou else { return }
                update(event, to: .needsYou, now: now)
                raiseAlert(for: event.sessionID, text: "Wacht op jouw antwoord")
            case "idle_prompt":
                // Claude is idle although no Stop arrived, e.g. after Esc in an older version.
                if session(event.sessionID)?.state == .working {
                    update(event, to: .done, now: now)
                }
            default:
                break
            }

        case "Stop":
            // Agents still running: Claude continues by itself when they finish. Shells are not
            // counted, because a dev server would otherwise hold back the alert forever.
            let agents: Set<String> = ["subagent", "workflow", "teammate"]
            if event.backgroundTasks?.contains(where: { agents.contains($0.type ?? "") }) == true {
                update(event, to: .working, now: now)
                return
            }
            let summary = Self.summarize(event.lastAssistantMessage)
            update(event, to: .done, now: now, summary: summary, seen: false)
            raiseAlert(for: event.sessionID, text: summary.isEmpty ? "Klaar" : summary)

        case "StopFailure":
            let text = Self.describe(error: event.error)
            update(event, to: .failed, now: now, summary: text, seen: false)
            raiseAlert(for: event.sessionID, text: text)

        case "Interrupt":
            if alert?.sessionID == event.sessionID { dismissAlert() }
            if session(event.sessionID) != nil {
                update(event, to: .done, now: now, summary: "Onderbroken")
            }

        case "SessionEnd":
            if alert?.sessionID == event.sessionID { dismissAlert() }
            sessions.removeAll { $0.id == event.sessionID }

        default:
            break
        }
        expire(now: now)
    }

    /// The user opened the notch, so finished sessions no longer need attention.
    func markSeen() {
        dismissAlert()
        guard sessions.contains(where: { !$0.seen }) else { return }
        for index in sessions.indices { sessions[index].seen = true }
    }

    func reset() {
        dismissAlert()
        expiryTask?.cancel()
        sweatTask?.cancel()
        sessions.removeAll()
    }

    func showTestAlert() {
        present(ClaudeAlert(sessionID: "test", project: "Test", state: .done, text: "Zo ziet een melding eruit"))
    }

    func session(withID id: String) -> ClaudeSession? { session(id) }

    private func session(_ id: String) -> ClaudeSession? {
        sessions.first { $0.id == id }
    }

    private func update(
        _ event: ClaudeHookEvent, to state: ClaudeSession.State, now: Date,
        restart: Bool = false, summary: String = "", seen: Bool = true
    ) {
        if let index = sessions.firstIndex(where: { $0.id == event.sessionID }) {
            var session = sessions[index]
            session.lastEvent = now
            if session.state != state || restart { session.stateSince = now }
            session.state = state
            session.summary = summary
            session.seen = seen
            session.projectDir = event.projectDir ?? session.projectDir ?? event.cwd
            session.hostApp = event.hostApp ?? session.hostApp
            if state != .working { session.activity = nil }
            sessions[index] = session
        } else {
            let folder = event.project.flatMap { $0.isEmpty ? nil : $0 }
                ?? event.cwd.map { ($0 as NSString).lastPathComponent } ?? "Claude"
            sessions.insert(
                ClaudeSession(
                    id: event.sessionID, project: folder,
                    isPersonalProfile: event.transcriptPath?.contains("/.claude-personal/") ?? false,
                    projectDir: event.projectDir ?? event.cwd, hostApp: event.hostApp,
                    state: state, stateSince: now, lastEvent: now, summary: summary,
                    character: Self.character(for: folder, besides: sessions), seen: seen),
                at: 0)
        }
    }

    private func setActivity(_ text: String, for id: String) {
        guard let index = sessions.firstIndex(where: { $0.id == id }),
              sessions[index].activity != text else { return }
        sessions[index].activity = text
    }

    /// The project's own character, unless another project already shows it: then the next free one.
    nonisolated static func character(for project: String, besides others: [ClaudeSession]) -> PixelCharacterID {
        if let same = others.first(where: { $0.project == project }) { return same.character }
        let all = PixelCharacterID.allCases
        // FNV-1a, because String.hashValue changes with every launch.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in project.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        let start = Int(hash % UInt64(all.count))
        let taken = Set(others.map(\.character))
        for step in 0..<all.count where !taken.contains(all[(start + step) % all.count]) {
            return all[(start + step) % all.count]
        }
        return all[start]
    }

    // MARK: - Alerts

    private func raiseAlert(for id: String, text: String) {
        guard let session = session(id), shouldAlert(session.state) else { return }
        present(ClaudeAlert(sessionID: id, project: session.project, state: session.state, text: text))
    }

    private func present(_ newAlert: ClaudeAlert) {
        alertTask?.cancel()
        withAnimation(.smooth) { alert = newAlert }
        onAlert?(newAlert)
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.dismissAlert()
        }
    }

    private func dismissAlert() {
        alertTask?.cancel()
        guard alert != nil else { return }
        withAnimation(.smooth) { alert = nil }
    }

    // MARK: - Expiry

    /// How long a session may stay silent before it is considered stale.
    private static func lifetime(of state: ClaudeSession.State) -> TimeInterval {
        switch state {
        case .working: return 10 * 60
        case .needsYou: return 2 * 60 * 60
        case .done, .failed: return 60 * 60
        }
    }

    /// Drops stale sessions and sleeps until the next one is due, so nothing polls.
    func expire(now: Date = Date()) {
        let fresh = sessions.filter { now.timeIntervalSince($0.lastEvent) < Self.lifetime(of: $0.state) }
        if fresh.count != sessions.count { sessions = fresh }
        scheduleSweat()

        expiryTask?.cancel()
        guard let next = sessions.map({ $0.lastEvent.addingTimeInterval(Self.lifetime(of: $0.state)) }).min()
        else { return }
        let delay = max(1, next.timeIntervalSince(now) + 1)
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay), tolerance: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.expire()
        }
    }

    /// Wakes the views once when the next busy session starts to sweat; nothing polls.
    private func scheduleSweat() {
        sweatTask?.cancel()
        let now = Date()
        guard let next = sessions
            .filter({ $0.state == .working })
            .map({ $0.stateSince.addingTimeInterval(Self.sweatAfter) })
            .filter({ $0 > now })
            .min()
        else { return }
        sweatTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(next.timeIntervalSince(now) + 0.5), tolerance: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.objectWillChange.send()
            self.scheduleSweat()
        }
    }

    // MARK: - Text

    /// First meaningful line of Claude's answer, without Markdown.
    nonisolated static func summarize(_ message: String?) -> String {
        guard let message else { return "" }
        for rawLine in message.split(separator: "\n") {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("|") || line.hasPrefix("---") { continue }
            line = line.replacingOccurrences(of: #"^(#{1,6}|[-*>]|\d+\.)\s+"#, with: "", options: .regularExpression)
            line = line.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            line = line.replacingOccurrences(of: #"\*\*|__|`"#, with: "", options: .regularExpression)
            if line.isEmpty { continue }
            return line.count > 140 ? String(line.prefix(139)) + "…" : line
        }
        return ""
    }

    /// A short Dutch line for a tool call; nil keeps the previous line.
    nonisolated static func activity(tool: String?, input: ClaudeHookEvent.ToolInput?) -> String? {
        guard let tool else { return nil }
        let input = input ?? ClaudeHookEvent.ToolInput()
        let file = input.filePath.map { ($0 as NSString).lastPathComponent }

        func short(_ text: String?, _ limit: Int = 60) -> String? {
            guard let line = text?.split(separator: "\n").first?.trimmingCharacters(in: .whitespaces),
                  !line.isEmpty else { return nil }
            return line.count > limit ? String(line.prefix(limit - 1)) + "…" : line
        }

        switch tool {
        case "Read": return file.map { "Leest \($0)" } ?? "Leest een bestand"
        case "Edit", "MultiEdit", "NotebookEdit": return file.map { "Bewerkt \($0)" } ?? "Bewerkt een bestand"
        case "Write": return file.map { "Schrijft \($0)" } ?? "Schrijft een bestand"
        case "Bash", "PowerShell":
            // Claude's own description reads better than the raw command.
            if let text = short(input.description) { return text }
            return short(input.command).map { "Voert uit: \($0)" } ?? "Voert een opdracht uit"
        case "Grep": return short(input.pattern, 40).map { "Zoekt naar \"\($0)\"" } ?? "Zoekt in de code"
        case "Glob": return short(input.pattern, 40).map { "Zoekt bestanden \($0)" } ?? "Zoekt bestanden"
        case "WebSearch": return short(input.query, 50).map { "Zoekt online: \($0)" } ?? "Zoekt online"
        case "WebFetch":
            let host = input.url.flatMap { URL(string: $0)?.host() }
            return host.map { "Leest \($0)" } ?? "Leest een webpagina"
        case "Agent", "Task": return short(input.description).map { "Hulp-agent: \($0)" } ?? "Start een hulp-agent"
        case "Skill": return short(input.skill).map { "Gebruikt \($0)" } ?? "Gebruikt een vaardigheid"
        case "TodoWrite", "TaskCreate", "TaskUpdate": return "Werkt de takenlijst bij"
        case "AskUserQuestion", "ExitPlanMode", "EnterPlanMode", "ToolSearch": return nil
        default:
            if tool.hasPrefix("mcp__") {
                // mcp__server__tool_name -> "Gebruikt tool name"
                let name = tool.split(separator: "_", omittingEmptySubsequences: true).dropFirst(2).joined(separator: " ")
                return name.isEmpty ? "Gebruikt een koppeling" : "Gebruikt \(name)"
            }
            return "Gebruikt \(tool)"
        }
    }

    nonisolated static func describe(error: String?) -> String {
        switch error {
        case "rate_limit": return "Gestopt: limiet bereikt"
        case "authentication_failed", "oauth_org_not_allowed": return "Gestopt: opnieuw inloggen nodig"
        case "billing_error", "account_on_hold": return "Gestopt: probleem met je account"
        case "server_error": return "Gestopt: storing bij Claude"
        default: return "Gestopt door een fout"
        }
    }
}
