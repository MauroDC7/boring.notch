//
//  PixelFamily.swift
//  boringNotch
//
//  Spiky and his family on a 24x24 grid. They share eyes, gloves and boots and
//  differ in body and boot colour; every pose is put together from the same parts.
//

/// A 24x24 canvas on which parts are stacked; "." is transparent.
struct PixelCanvas {
    private(set) var cells = [[Character]](repeating: [Character](repeating: ".", count: 24), count: 24)

    var rows: [String] { cells.map { String($0) } }

    mutating func set(_ x: Int, _ y: Int, _ key: Character) {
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
    /// Builds every animation for a body; only the boots and a few accents change colour.
    static func family(body: [String], boots: (UInt32, UInt32, UInt32), accents: [Character: UInt32] = [:]) -> PixelCharacter {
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
        let closedEyes = [
            "",
            "",
            "..............sFFs",
            "",
            "........sFFFs",
        ]
        let bigZ = ["WWWW", "..W.", ".W..", "WWWW"]
        let smallZ = ["WW", "WW"]
        let drop = [".B", "BB", "BB"]

        /// `boots` are the positions of upright boots; y 17 is the ground.
        func pose(
            bodyY: Int = 0, eyes eyeRows: [String]? = nil, boots: [(x: Int, y: Int)], kicking: Bool = false,
            behind: Bool = true, gloves: [(x: Int, y: Int)] = [], arms: [(x: Int, y: Int)] = [],
            extras: [(part: [String], x: Int, y: Int)] = []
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
            for extra in extras { canvas.draw(extra.part, x: extra.x, y: extra.y) }
            return canvas.rows
        }

        let stance = [(x: 5, y: 17), (x: 12, y: 17)]
        let walking = [
            pose(boots: [(8, 17)], kicking: true),
            pose(bodyY: 1, boots: [(6, 17), (14, 17)]),
            pose(boots: [(4, 15), (11, 17)]),
        ]
        // The same walk with a drop running down his head.
        let sweating = [
            pose(boots: [(8, 17)], kicking: true, extras: [(drop, 0, 2)]),
            pose(bodyY: 1, boots: [(6, 17), (14, 17)], extras: [(drop, 0, 4)]),
            pose(boots: [(4, 15), (11, 17)], extras: [(drop, 0, 6)]),
        ]
        // Slow breathing with a Z now and then.
        let sleeping = [
            pose(eyes: closedEyes, boots: stance),
            pose(eyes: closedEyes, boots: stance, extras: [(smallZ, 21, 1)]),
            pose(bodyY: 1, eyes: closedEyes, boots: stance, extras: [(bigZ, 19, 0)]),
            pose(bodyY: 1, eyes: closedEyes, boots: stance, extras: [(bigZ, 19, 0)]),
        ]
        let leftUp = [(x: 3, y: 6), (x: 2, y: 5), (x: 2, y: 4)]
        let rightUp = [(x: 20, y: 6), (x: 21, y: 5), (x: 21, y: 4)]
        let danceLeft = pose(
            boots: [(5, 15), (12, 17)], behind: false,
            gloves: [(0, 0), (19, 7)], arms: leftUp + [(21, 11)])
        let danceRight = pose(
            boots: [(5, 17), (12, 15)], behind: false,
            gloves: [(19, 0), (0, 7)], arms: rightUp + [(2, 11)])
        let bop = pose(
            bodyY: 1, boots: stance, behind: false,
            gloves: [(0, 8), (19, 8)], arms: [(2, 12), (21, 12)])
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
                "G": 0x4A4A4A, "R": 0x6B6B6B, "B": 0x6EC6FF,
                "O": boots.0, "o": boots.1, "H": boots.2,
            ].merging(accents) { _, accent in accent },
            working: PixelAnimation(frames: walking, framesPerSecond: 5),
            waving: PixelAnimation(frames: waving, framesPerSecond: 3),
            cheering: PixelAnimation(
                frames: [jump, crouch, jump, crouch, stand, stand, stand, stand], framesPerSecond: 5),
            failed: PixelAnimation(
                frames: [pose(bodyY: 1, eyes: sadEyes, boots: stance)], framesPerSecond: 1),
            sweating: PixelAnimation(frames: sweating, framesPerSecond: 5),
            sleeping: PixelAnimation(frames: sleeping, framesPerSecond: 1.5),
            dancing: PixelAnimation(
                frames: [danceLeft, bop, danceRight, bop, jump, bop], framesPerSecond: 4))
    }

    static let spiky = family(body: spikyBody, boots: (0xFF5A00, 0xC93400, 0xFFE2C4))
    static let bolletje = family(body: bolletjeBody, boots: (0x3DBE5A, 0x23863A, 0xD8F5DC), accents: ["L": 0x5FD86F])
    static let blokje = family(body: blokjeBody, boots: (0x2F80ED, 0x1B57A8, 0xD6E6FF), accents: ["A": 0xFF3B30])
    static let vlammetje = family(body: vlammetjeBody, boots: (0xE53935, 0x9E1F1C, 0xFFD6D3), accents: ["Y": 0xFFC93C])

    private static let spikyBody = [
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

    /// Round, with a leaf on top.
    private static let bolletjeBody = [
        "............LL",
        "...........LLL",
        "..........WLWWWW",
        ".......WWWKKKKKKWW",
        "......WKKKKKKKKKKKW",
        ".....WKKKKKKKKKKKKKW",
        "....WKKKKKKKKKKKKKKKW",
        "....WKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "....WKKKKKKKKKKKKKKKW",
        "....WKKKKKKKKKKKKKKKW",
        ".....WWKKKKKKKKKKKWW",
        ".......WWWWWWWWWWW",
    ]

    /// A square robot with an antenna light and bolts on the sides.
    private static let blokjeBody = [
        "...........AA",
        "...........AA",
        "............W",
        "..WWWWWWWWWWWWWWWWWWW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "WWWKKKKKKKKKKKKKKKKKWWW",
        "WWWKKKKKKKKKKKKKKKKKWWW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WKKKKKKKKKKKKKKKKKW",
        "..WWWWWWWWWWWWWWWWWWW",
    ]

    /// Flames with glowing tips.
    private static let vlammetjeBody = [
        "............Y",
        "...........YWY",
        "......Y....WKKW",
        ".....YWY..WKKKW...Y",
        ".....WKKW.WKKKKW.YWY",
        "....WKKKKWKKKKKKWKKW",
        "....WKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKKW",
        "...WKKKKKKKKKKKKKKKKW",
        "....WKKKKKKKKKKKKKKKW",
        ".....WKKKKKKKKKKKKKW",
        "......WWWWWWWWWWWWW",
    ]
}
