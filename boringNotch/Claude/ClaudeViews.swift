//
//  ClaudeViews.swift
//  boringNotch
//

import SwiftUI

extension ClaudeSession.State {
    var label: String {
        switch self {
        case .working: return "Bezig"
        case .needsYou: return "Heeft je nodig"
        case .done: return "Klaar"
        case .failed: return "Gestopt"
        }
    }

    var color: Color {
        switch self {
        case .working: return .blue
        case .needsYou: return .orange
        case .done: return .green
        case .failed: return .red
        }
    }
}

/// The line that drops out of the closed notch when Claude finishes or needs an answer.
struct ClaudeAlertView: View {
    let alert: ClaudeAlert
    var onSelect: (() -> Void)?

    var body: some View {
        ClickableRow(onSelect: onSelect, help: "Open project", inset: 0) { content }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(alert.state.color).frame(width: 6, height: 6)
                Text(alert.project).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(alert.state.label).foregroundStyle(alert.state.color).fixedSize()
            }
            .font(.caption)
            if alert.text != alert.state.label {
                Text(alert.text)
                    .font(.caption)
                    .foregroundStyle(.gray)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }
}

/// The list of sessions in the open notch.
struct ClaudeSessionsView: View {
    let sessions: [ClaudeSession]
    var onSelect: ((ClaudeSession) -> Void)?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(sessions) { session in
                    ClickableRow(onSelect: onSelect.map { select in { select(session) } }, help: "Open project") {
                        ClaudeSessionRow(session: session)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct ClaudeSessionRow: View {
    let session: ClaudeSession
    @ObservedObject private var store = ClaudeSessionStore.shared

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            PixelSpriteView(character: session.character, mood: store.mood(of: session), animated: session.state != .done)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(session.project).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                    if session.isPersonalProfile {
                        Image(systemName: "person.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(.gray)
                            .help("Persoonlijk profiel")
                    }
                }
                .foregroundStyle(.white)
                HStack(spacing: 4) {
                    Text(session.state.label).foregroundStyle(session.state.color)
                    if session.state == .working {
                        Text(session.stateSince, style: .timer).monospacedDigit().foregroundStyle(.gray)
                    }
                }
                if session.state == .working, let activity = session.activity {
                    Text(activity).foregroundStyle(.gray).lineLimit(1).truncationMode(.middle)
                        .contentTransition(.opacity)
                        .animation(.smooth(duration: 0.2), value: activity)
                } else if !session.summary.isEmpty {
                    Text(session.summary).foregroundStyle(.gray).lineLimit(2)
                }
            }
            .font(.caption)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Makes a row clickable with a light hover, or leaves it as is without an action.
private struct ClickableRow<Content: View>: View {
    let onSelect: (() -> Void)?
    let help: String
    var inset: CGFloat = 4
    @ViewBuilder let content: () -> Content
    @State private var hovering = false

    var body: some View {
        if let onSelect {
            Button(action: onSelect) {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(inset)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.white.opacity(hovering && inset > 0 ? 0.08 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(help)
        } else {
            content().padding(inset)
        }
    }
}
