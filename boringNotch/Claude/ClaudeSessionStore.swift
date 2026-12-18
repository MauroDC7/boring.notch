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

    let sessionID: String
    let name: String
    let cwd: String?
    let transcriptPath: String?
    let agentID: String?
    let notificationType: String?
    let lastAssistantMessage: String?
    let error: String?
    let backgroundTasks: [BackgroundTask]?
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
    private var alertTask: Task<Void, Never>?

    /// What the character in the closed notch should be doing; nil hides it.
    var figureState: ClaudeSession.State? {
        if let alert { return alert.state }
        if sessions.contains(where: { $0.state == .needsYou }) { return .needsYou }
        if sessions.contains(where: { $0.state == .working }) { return .working }
        return sessions.first(where: { !$0.seen })?.state
    }

    // MARK: - Events

    func handle(_ event: ClaudeHookEvent, now: Date = Date()) {
        // Subagents share the session id; only their tool use is interesting (as a sign of life).
        let isToolUse = event.name == "PostToolUse" || event.name == "PostToolUseFailure"
        if event.agentID != nil && !isToolUse && event.name != "Notification" { return }

        switch event.name {
        case "UserPromptSubmit":
            if alert?.sessionID == event.sessionID { dismissAlert() }
            update(event, to: .working, now: now, restart: true)

        case "PostToolUse", "PostToolUseFailure":
            if let session = session(event.sessionID), session.state == .done || session.state == .failed {
                // A straggler from a background agent or a late delivery must not reopen a finished turn.
                guard event.agentID == nil, now.timeIntervalSince(session.stateSince) > 1 else { return }
            }
            if alert?.sessionID == event.sessionID { dismissAlert() }
            update(event, to: .working, now: now)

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
            sessions[index] = session
        } else {
            let folder = event.project.flatMap { $0.isEmpty ? nil : $0 }
                ?? event.cwd.map { ($0 as NSString).lastPathComponent } ?? "Claude"
            sessions.insert(
                ClaudeSession(
                    id: event.sessionID, project: folder,
                    isPersonalProfile: event.transcriptPath?.contains("/.claude-personal/") ?? false,
                    projectDir: event.projectDir ?? event.cwd, hostApp: event.hostApp,
                    state: state, stateSince: now, lastEvent: now, summary: summary, seen: seen),
                at: 0)
        }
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
