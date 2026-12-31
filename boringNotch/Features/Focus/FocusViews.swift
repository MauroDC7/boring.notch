//
//  FocusViews.swift
//  boringNotch
//

import Defaults
import SwiftUI

extension FocusTimer.Phase {
    var title: String { self == .focus ? "Focus" : "Pauze" }
    var color: Color { self == .focus ? .orange : .mint }
}

/// Redraws its content when the timer changes and every `interval` seconds while it runs,
/// in step with the end date. Nothing ticks when it is paused or out of sight.
private struct FocusCountdown<Content: View>: View {
    @ObservedObject var timer: FocusTimer
    let interval: TimeInterval
    /// Gets the whole seconds that are left.
    @ViewBuilder let content: (Int) -> Content

    var body: some View {
        if case .running(let end) = timer.state {
            TimelineView(.periodic(from: end - timer.length, by: interval)) { context in
                content(seconds(at: context.date))
            }
            .transition(.identity)
        } else {
            content(seconds(at: .now)).transition(.identity)
        }
    }

    /// Rounded up, so the last second shows as 1. The margin absorbs rounding errors in the dates.
    private func seconds(at date: Date) -> Int {
        Int((timer.left(at: date) - 0.001).rounded(.up))
    }
}

/// The minutes left, next to the closed notch.
struct FocusRing: View {
    @ObservedObject var timer = FocusTimer.shared
    let side: CGFloat

    var body: some View {
        FocusCountdown(timer: timer, interval: 60) { seconds in
            let minutes = (seconds + 59) / 60
            let color = timer.isRunning ? timer.phase.color : .gray
            Text("\(minutes)")
                .font(.system(size: side * 0.45, weight: .bold, design: .rounded))
                .foregroundStyle(timer.isRunning ? .white : .gray)
                .frame(width: side, height: side)
                .background {
                    ZStack {
                        Circle().stroke(color.opacity(0.3), lineWidth: 2)
                        Circle().trim(from: 0, to: Double(seconds) / timer.length)
                            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(1)
                }
                .accessibilityElement()
                .accessibilityLabel("\(timer.phase.title), nog \(minutes) min")
        }
    }
}

struct FocusTabView: View {
    @ObservedObject var timer = FocusTimer.shared

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    FocusCountdown(timer: timer, interval: 1) { seconds in
                        Text(Duration.seconds(seconds), format: .time(pattern: .minuteSecond(padMinuteToLength: 2)))
                            .font(.system(size: 50, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(timer.isRunning ? .white : .gray)
                    }
                }
                Spacer()
                controls
            }
            Group {
                if timer.isActive { progress } else { lengths }
            }
            .frame(height: 24)
        }
        .padding(.horizontal, 5)
        .padding(.top, 6)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(timer.phase.title).font(.headline).foregroundStyle(timer.phase.color)
            HStack(spacing: 4) {
                ForEach(0..<FocusTimer.roundsPerSet, id: \.self) { round in
                    Circle().fill(round < timer.rounds ? FocusTimer.Phase.focus.color : .gray.opacity(0.3))
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(timer.rounds) van \(FocusTimer.roundsPerSet) rondes klaar")
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            button("Stoppen", icon: "stop.fill", action: timer.stop)
                .disabled(!timer.isActive && timer.phase == .focus && timer.rounds == 0)
            button(
                timer.isRunning ? "Pauzeren" : "Starten", icon: timer.isRunning ? "pause.fill" : "play.fill",
                scale: .large, action: timer.isRunning ? timer.pause : timer.start)
            button(timer.phase == .focus ? "Naar de pauze" : "Naar de focus", icon: "forward.fill", action: timer.skip)
        }
    }

    private func button(
        _ title: String, icon: String, scale: Image.Scale = .medium, action: @escaping () -> Void
    ) -> some View {
        HoverButton(icon: icon, scale: scale, action: action)
            .help(title)
            .accessibilityLabel(title)
    }

    private var progress: some View {
        FocusCountdown(timer: timer, interval: 1) { seconds in
            Capsule().fill(.gray.opacity(0.3))
                .overlay {
                    GeometryReader { geometry in
                        Capsule().fill(timer.isRunning ? timer.phase.color : .gray)
                            .frame(width: geometry.size.width * Double(seconds) / timer.length)
                    }
                }
                .frame(height: 5)
        }
        .accessibilityHidden(true)
    }

    private var lengths: some View {
        HStack(spacing: 6) {
            ForEach(timer.phase == .focus ? [5, 15, 25, 50] : [5, 10, 15], id: \.self) { minutes in
                let selected = minutes == timer.minutes
                Button { timer.choose(minutes: minutes) } label: {
                    Text("\(minutes) min")
                        .font(.caption)
                        .foregroundStyle(selected ? .white : .gray)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(.white.opacity(selected ? 0.15 : 0.06)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
        }
    }
}

struct FocusSettings: View {
    @Default(.focusEnabled) private var enabled
    @Default(.focusMinutes) private var focusMinutes
    @Default(.pauseMinutes) private var pauseMinutes

    var body: some View {
        Section {
            Defaults.Toggle(key: .focusEnabled) { Text("Focustimer in de notch tonen") }
                .onChange(of: enabled) { if !enabled { FocusTimer.shared.stop() } }
            Group {
                Stepper(value: $focusMinutes, in: 5...90, step: 5) {
                    LabeledContent("Focus", value: "\(focusMinutes) min")
                }
                Stepper(value: $pauseMinutes, in: 1...30) {
                    LabeledContent("Pauze", value: "\(pauseMinutes) min")
                }
                Defaults.Toggle(key: .focusSound) { Text("Geluid afspelen als de tijd om is") }
            }
            .disabled(!enabled)
        } header: {
            Text("Focustimer")
        } footer: {
            Text("Na elke vierde ronde duurt de pauze \(FocusTimer.longPauseMinutes) minuten.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
