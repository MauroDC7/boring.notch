//
//  ClawdCharacter.swift
//  boringNotch
//
//  Claude's own little character: an orange block with two eyes, stubby arms
//  and four legs. No outline or boots, like the original.
//

extension PixelCharacter {
    static let clawd: PixelCharacter = {
        enum Arm { case side, up, high, down }
        enum Eyes { case open, closed, down }

        /// The body sits on the ground (row 23) unless `dy` lifts it; `short` legs are lifted off it.
        func pose(
            dy: Int = 0, eyes: Eyes = .open, left: Arm = .side, right: Arm = .side,
            short: Set<Int> = [], extras: [(part: [String], x: Int, y: Int)] = []
        ) -> [String] {
            var canvas = PixelCanvas()
            let top = 10 + dy, bottom = top + 9

            func fill(_ xs: ClosedRange<Int>, _ ys: ClosedRange<Int>, _ key: Character = "C") {
                for y in ys { for x in xs { canvas.set(x, y, key) } }
            }

            fill(2...21, top...bottom)
            for (xs, arm) in [(0...1, left), (22...23, right)] {
                switch arm {
                case .side: fill(xs, (top + 4)...(top + 5))
                case .up: fill(xs, (top + 2)...(top + 3))
                case .high: fill(xs, (top - 2)...(top + 1))
                case .down: fill(xs, (top + 6)...(top + 7))
                }
            }
            for (index, x) in [4, 8, 14, 18].enumerated() {
                let length = short.contains(index) ? 3 : 4
                fill(x...(x + 1), (bottom + 1)...(bottom + length))
            }
            for x in [7, 15] {
                switch eyes {
                case .open: fill(x...(x + 1), (top + 2)...(top + 4), "P")
                case .closed: fill(x...(x + 1), (top + 4)...(top + 4), "P")
                case .down: fill(x...(x + 1), (top + 4)...(top + 5), "P")
                }
            }
            for extra in extras { canvas.draw(extra.part, x: extra.x, y: extra.y) }
            return canvas.rows
        }

        let bigZ = ["WWWW", "..W.", ".W..", "WWWW"]
        let drop = [".B", "BB", "BB"]
        let stand = pose()
        let walking = [pose(short: [0, 2]), pose(dy: 1), pose(short: [1, 3])]
        let jump = pose(dy: -3, left: .high, right: .high, short: [0, 1, 2, 3])
        let crouch = pose(dy: 1, left: .down, right: .down)

        return PixelCharacter(
            palette: ["C": 0xD97757, "P": 0x161616, "W": 0xFFF3DF, "B": 0x6EC6FF],
            working: PixelAnimation(frames: walking, framesPerSecond: 5),
            waving: PixelAnimation(frames: [pose(right: .high), pose(right: .up)], framesPerSecond: 3),
            cheering: PixelAnimation(
                frames: [jump, crouch, jump, crouch, stand, stand, stand, stand], framesPerSecond: 5),
            failed: PixelAnimation(
                frames: [pose(dy: 1, eyes: .down, left: .down, right: .down)], framesPerSecond: 1),
            sweating: PixelAnimation(
                frames: [
                    pose(short: [0, 2], extras: [(drop, 0, 6)]),
                    pose(dy: 1, extras: [(drop, 0, 8)]),
                    pose(short: [1, 3], extras: [(drop, 0, 10)]),
                ],
                framesPerSecond: 5),
            sleeping: PixelAnimation(
                frames: [
                    pose(eyes: .closed),
                    pose(eyes: .closed, extras: [(["WW", "WW"], 21, 6)]),
                    pose(dy: 1, eyes: .closed, extras: [(bigZ, 19, 3)]),
                    pose(dy: 1, eyes: .closed, extras: [(bigZ, 19, 3)]),
                ],
                framesPerSecond: 1.5),
            dancing: PixelAnimation(
                frames: [
                    pose(left: .high, right: .down, short: [0, 1]),
                    pose(dy: 1, left: .up, right: .up),
                    pose(left: .down, right: .high, short: [2, 3]),
                    pose(dy: 1, left: .up, right: .up),
                    jump,
                    pose(dy: 1, left: .up, right: .up),
                ],
                framesPerSecond: 4))
    }()
}
