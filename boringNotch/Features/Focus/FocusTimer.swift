//
//  FocusTimer.swift
//  boringNotch
//
//  Focus rounds with pauses in between. Views count down from the end date themselves,
//  so the timer only has to wake up once: at the end.
//

import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let focusMinutes = Key<Int>("focusMinutes", default: 25)
    static let pauseMinutes = Key<Int>("pauseMinutes", default: 5)
    static let focusSound = Key<Bool>("focusSound", default: true)
}

@MainActor
final class FocusTimer: ObservableObject {
    static let shared = FocusTimer()

    enum Phase { case focus, pause }

    enum State: Equatable {
        case idle
        case running(until: Date)
        case paused(left: TimeInterval)
    }

    static let roundsPerSet = 4
    static let longPauseMinutes = 15
    private static let noticeSource = "Timer"

    @Published private(set) var phase = Phase.focus
    @Published private(set) var state = State.idle
    /// Finished focus rounds; starts over after the long pause.
    @Published private(set) var rounds = 0
    /// Length of this phase only. Nil follows the settings.
    @Published private var chosenMinutes: Int?

    private var task: Task<Void, Never>?
    private let secondsPerMinute: TimeInterval

    /// Tests use shorter minutes.
    init(secondsPerMinute: TimeInterval = 60) {
        self.secondsPerMinute = secondsPerMinute
    }

    var isActive: Bool { state != .idle }

    var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    var minutes: Int {
        if let chosenMinutes { return chosenMinutes }
        guard phase == .pause else { return Defaults[.focusMinutes] }
        return rounds == Self.roundsPerSet ? Self.longPauseMinutes : Defaults[.pauseMinutes]
    }

    var length: TimeInterval { Double(minutes) * secondsPerMinute }

    func left(at date: Date = .now) -> TimeInterval {
        switch state {
        case .idle: return length
        case .running(let end): return max(0, end.timeIntervalSince(date))
        case .paused(let left): return left
        }
    }

    /// Starts the phase that is up, or continues a paused one.
    func start() {
        guard !isRunning else { return }
        let left = self.left()
        chosenMinutes = minutes  // From here on a change in the settings is for the next phase.
        state = .running(until: .now + left)
        NoticeCenter.shared.dismiss(source: Self.noticeSource)
        // This clock keeps counting while the Mac sleeps: an end that passed meanwhile comes on wake.
        let end = ContinuousClock.now + .seconds(left)
        task = Task { [weak self] in
            // Without a tolerance macOS may be 5% late, more than a minute on 25.
            try? await Task.sleep(until: end, tolerance: .milliseconds(100), clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    func pause() {
        guard isRunning else { return }
        task?.cancel()
        state = .paused(left: left())
    }

    /// Back to the start of the first round.
    func stop() {
        halt()
        phase = .focus
        rounds = 0
    }

    /// Goes to the next phase, which only starts by itself when this one was running.
    func skip() {
        let wasRunning = isRunning
        advance()
        if wasRunning { start() }
    }

    func choose(minutes: Int) {
        guard !isActive else { return }
        chosenMinutes = minutes
    }

    private func finish() {
        let finished = phase
        if finished == .focus { rounds += 1 }
        withAnimation(.smooth) { advance() }
        if Defaults[.focusSound] { NSSound(named: "Hero")?.play() }
        NoticeCenter.shared.show(
            Notice(
                source: Self.noticeSource,
                tab: .focus,
                title: finished == .focus ? "Focus klaar" : "Pauze voorbij",
                text: finished == .focus
                    ? "Klik om je pauze van \(minutes) min te starten" : "Klik om weer te beginnen",
                symbol: "timer",
                color: finished.color,
                action: { [weak self] in withAnimation(.smooth) { self?.start() } }),
            for: 15)
    }

    private func advance() {
        halt()
        if phase == .focus {
            phase = .pause
        } else {
            phase = .focus
            if rounds == Self.roundsPerSet { rounds = 0 }
        }
    }

    private func halt() {
        task?.cancel()
        state = .idle
        chosenMinutes = nil
        NoticeCenter.shared.dismiss(source: Self.noticeSource)
    }
}
