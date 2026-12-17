//
//  SpikyCharacter.swift
//  boringNotch
//
//  The spiky character with orange boots, on a 24x24 grid. Every pose is
//  put together from the same parts, so it stays the same figure throughout.
//

/// A 24x24 canvas on which parts are stacked; "." is transparent.
private struct PixelCanvas {
    private(set) var cells = [[Character]](repeating: [Character](repeating: ".", count: 24), count: 24)

    var rows: [String] { cells.map { String($0) } }

    private mutating func set(_ x: Int, _ y: Int, _ key: Character) {
        if (0..<24).contains(x), (0..<24).contains(y) { cells[y][x] = key }
    }

    /// `outlined` first clears a one pixel edge, so a part stands out from whatever is behind it.
    mutating func draw(_ part: [String], x: Int = 0, y: Int = 0, outlined: Bool = false) {
        let pixels = part.enumerated().flatMap { dy, row in
            row.enumerated().filter { $0.element != "." }.map { (x + $0.offset, y + dy, $0.element) }
        }
        if outlined {
            for (px, py, _) in pixels {
                for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] { set(px + dx, py + dy, "P") }
            }
        }
        for (px, py, key) in pixels { set(px, py, key) }
    }
}

extension PixelCharacter {
    static let spiky: PixelCharacter = {
        let body = [
            "...........W............",
            "..........WKW...........",
            "..........WKW...WW......",
            "..WWW....WKKKWWWKW......",
            "..WKKWWWWKKKKKKKKWWWW...",
            "...WKKKKKKKKKKKKKKKKW...",
            "...WKKKKKKKKKKKKKKKW....",
            "....WKKKKKKKKKKKKKKKW...",
            "...WKKKKKKKKKKKKKKKKKWW.",
            ".WWKKKKKKKKKKKKKKKKKKKKW",
            "WKKKKKKKKKKKKKKKKKKKWWW.",
            ".WWKKKKKKKKKKKKKKKKW....",
            "...WKKKKKKKKKKKKKKKKW...",
            "..WWKKKKKKKKKKKKKKWW....",
            "....WKKKKKKKKKKKKW......",
            "....WWWWWWWWWWWWW.......",
        ]
        let eyes = [
            "...............FF",
            "..............FPPF",
            ".........FFF..FPPF",
            "........FFPPF.FFFF",
            "........FFPPF.FFFF",
            "........FFFFF..ss",
            "........FFFFF",
            ".........sss",
        ]
        let sadEyes = [
            "...............GG",
            "..............GGGG",
            ".........GGG..GGGG",
            "........GGGGG.FPPF",
            "........GGGGG.FPPF",
            "........FPPFF..ss",
            "........FPPFF",
            ".........sss",
        ]
        // Both gloves and arms behind the back.
        let handsBehind = [
            "........W",
            "..FFF..WKW",
            ".FFFFFWKW",
            ".FFFsFFKW",
            "..sFFFs",
            "....ss",
        ]
        let glove = [
            ".FFF.",
            "FFFFF",
            "FFFFs",
            ".Fss.",
        ]
        let boot = [
            ".OOOO..",
            ".HOOO..",
            ".HOOo..",
            ".OOOOO.",
            "OOOOOOO",
            "ooooooo",
            "RRRRRRR",
        ]
        let kickedBoot = [
            "OOO......",
            "OOOo.OOO.",
            "OHOOOOOoR",
            ".HOOOooR.",
            ".oOOoRR..",
            "..ooRR...",
            "...RR....",
        ]
        let leg = ["..KK...", ".WKKW.."]

        /// `boots` are the positions of upright boots; y 17 is the ground.
        func pose(
            bodyY: Int = 0, eyes eyeRows: [String]? = nil, boots: [(x: Int, y: Int)], kicking: Bool = false,
            behind: Bool = true, gloves: [(x: Int, y: Int)] = [], arms: [(x: Int, y: Int)] = []
        ) -> [String] {
            var canvas = PixelCanvas()
            canvas.draw(body, y: bodyY)
            for position in boots {
                canvas.draw(leg, x: position.x, y: position.y - 2)
                canvas.draw(boot, x: position.x, y: position.y, outlined: true)
            }
            if kicking {
                canvas.draw(["KK"], x: 15, y: 15)
                canvas.draw(kickedBoot, x: 15, y: 16)
            }
            canvas.draw(eyeRows ?? eyes, y: 5 + bodyY)
            if behind { canvas.draw(handsBehind, y: 12 + bodyY) }
            for arm in arms { canvas.draw(["W"], x: arm.x, y: arm.y, outlined: true) }
            for arm in arms { canvas.draw(["W"], x: arm.x, y: arm.y) }
            for position in gloves { canvas.draw(glove, x: position.x, y: position.y, outlined: true) }
            return canvas.rows
        }

        let stance = [(x: 5, y: 17), (x: 12, y: 17)]
        let walking = [
            pose(boots: [(8, 17)], kicking: true),
            pose(bodyY: 1, boots: [(6, 17), (14, 17)]),
            pose(boots: [(4, 15), (11, 17)]),
        ]
        let waving = [
            pose(boots: stance, gloves: [(19, 0)], arms: [(20, 6), (21, 5), (21, 4)]),
            pose(boots: stance, gloves: [(17, 0)], arms: [(20, 6), (20, 5), (19, 4)]),
        ]
        let jump = pose(
            boots: [(5, 15), (12, 15)], behind: false,
            gloves: [(0, 0), (19, 0)], arms: [(3, 6), (2, 5), (2, 4), (20, 6), (21, 5), (21, 4)])
        let crouch = pose(
            bodyY: 2, boots: stance, behind: false,
            gloves: [(0, 5), (19, 4)], arms: [(2, 9), (21, 8)])
        let stand = pose(boots: stance)

        return PixelCharacter(
            palette: [
                "W": 0xFFF3DF, "F": 0xFFF3DF, "s": 0xCDBDA5, "K": 0x161616, "P": 0x000000,
                "G": 0x4A4A4A, "O": 0xFF5A00, "o": 0xC93400, "H": 0xFFE2C4, "R": 0x6B6B6B,
            ],
            working: PixelAnimation(frames: walking, framesPerSecond: 5),
            waving: PixelAnimation(frames: waving, framesPerSecond: 3),
            cheering: PixelAnimation(
                frames: [jump, crouch, jump, crouch, stand, stand, stand, stand], framesPerSecond: 5),
            failed: PixelAnimation(
                frames: [pose(bodyY: 1, eyes: sadEyes, boots: stance)], framesPerSecond: 1))
    }()
}
