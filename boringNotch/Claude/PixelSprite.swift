//
//  PixelSprite.swift
//  boringNotch
//
//  Draws a pixel character from text grids. Core Animation swaps the frames,
//  so the app itself does no work while the character moves.
//

import AppKit
import SwiftUI

struct PixelAnimation {
    let frames: [[String]]
    let framesPerSecond: Double
}

struct PixelCharacter {
    /// Colour per character in the grids; anything not listed is transparent.
    let palette: [Character: UInt32]
    let working: PixelAnimation
    let waving: PixelAnimation
    let cheering: PixelAnimation
    let failed: PixelAnimation

    func animation(for state: ClaudeSession.State) -> PixelAnimation {
        switch state {
        case .working: return working
        case .needsYou: return waving
        case .done: return cheering
        case .failed: return failed
        }
    }

    func images(for state: ClaudeSession.State) -> [CGImage] {
        animation(for: state).frames.compactMap(image)
    }

    private func image(from rows: [String]) -> CGImage? {
        let width = rows.map(\.count).max() ?? 0
        guard width > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * rows.count * 4)
        for (y, row) in rows.enumerated() {
            for (x, key) in row.enumerated() {
                guard let color = palette[key] else { continue }
                let offset = (y * width + x) * 4
                pixels[offset] = UInt8(color >> 16 & 0xFF)
                pixels[offset + 1] = UInt8(color >> 8 & 0xFF)
                pixels[offset + 2] = UInt8(color & 0xFF)
                pixels[offset + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width, height: rows.count, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

struct PixelSpriteView: NSViewRepresentable {
    var character: PixelCharacter = .placeholder
    let state: ClaudeSession.State
    var animated = true

    func makeNSView(context: Context) -> PixelSpriteNSView { PixelSpriteNSView() }

    func updateNSView(_ view: PixelSpriteNSView, context: Context) {
        view.show(character, state: state, animated: animated)
    }
}

final class PixelSpriteNSView: NSView {
    private let sprite = CALayer()
    private var images: [CGImage] = []
    private var framesPerSecond = 1.0
    private var current: (state: ClaudeSession.State, animated: Bool)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        sprite.magnificationFilter = .nearest
        sprite.minificationFilter = .nearest
        layer?.addSublayer(sprite)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ character: PixelCharacter, state: ClaudeSession.State, animated: Bool) {
        guard current == nil || current! != (state, animated) else { return }
        current = (state, animated)
        images = character.images(for: state)
        framesPerSecond = character.animation(for: state).framesPerSecond
        needsLayout = true
        animate()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
        animate()
    }

    override func layout() {
        super.layout()
        guard let image = images.first else { return }
        // Whole device pixels per sprite pixel keep the art crisp.
        let scale = window?.backingScaleFactor ?? 2
        let fit = min(bounds.width / CGFloat(image.width), bounds.height / CGFloat(image.height)) * scale
        let pixel = (fit >= 1 ? floor(fit) : fit) / scale
        let size = CGSize(width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
        let origin = CGPoint(
            x: ((bounds.width - size.width) / 2 * scale).rounded() / scale,
            y: ((bounds.height - size.height) / 2 * scale).rounded() / scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.frame = CGRect(origin: origin, size: size)
        CATransaction.commit()
    }

    private func animate() {
        sprite.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = images.first
        CATransaction.commit()

        guard window != nil, images.count > 1, current?.animated == true,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = images
        animation.calculationMode = .discrete
        animation.duration = Double(images.count) / framesPerSecond
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 4, maximum: 15, preferred: 8)
        sprite.add(animation, forKey: "frames")
    }
}

// MARK: - Placeholder character

extension PixelCharacter {
    /// Stand-in until the real character is drawn.
    static let placeholder: PixelCharacter = {
        let head = [
            ".....HHHHHH.....",
            "....HHHHHHHH....",
            "....HSSSSSSH....",
            "....SSESSESS....",
            "....SSSSSSSS....",
            ".....SSSSSS.....",
        ]
        let sadHead = [
            ".....HHHHHH.....",
            "....HHHHHHHH....",
            "....HSSSSSSH....",
            "....SSSSSSSS....",
            "....SEESSEES....",
            ".....SSSSSS.....",
        ]
        let legs = [
            ".....PPPPPP.....",
            ".....PP..PP.....",
            ".....PP..PP.....",
            ".....BB..BB.....",
        ]
        let blank = "................"
        let typingA = ["....TTTTTTTT....", "...TTTTTTTTTT...", "..SSLLLLLLLL.S..", "....LLLLLLLLS..."]
        let typingB = ["....TTTTTTTT....", "...TTTTTTTTTT...", "..S.LLLLLLLLSS..", "...SLLLLLLLL...."]
        let armsDown = ["....TTTTTTTT....", "...STTTTTTTTS...", "...STTTTTTTTS...", "...S.TTTTTT.S..."]
        let waveBody = ["....TTTTTTTTS...", "...STTTTTTTT....", "...STTTTTTTT....", "...S.TTTTTT....."]
        // The raised hand sits beside the head.
        func hand(_ rows: [String], _ columns: [Int: Int]) -> [String] {
            rows.enumerated().map { index, row in
                guard let column = columns[index] else { return row }
                var cells = Array(row)
                cells[column] = "S"
                return String(cells)
            }
        }
        let waveA = [blank] + hand(head, [3: 13, 4: 13, 5: 13]) + waveBody + legs + [blank]
        let waveB = [blank] + hand(head, [3: 15, 4: 14, 5: 13]) + waveBody + legs + [blank]
        let cheerHead = hand(hand(head, [2: 2, 3: 2, 4: 3, 5: 3]), [2: 13, 3: 13, 4: 12, 5: 12])
        let cheerBody = ["....TTTTTTTT....", "....TTTTTTTT....", "....TTTTTTTT....", ".....TTTTTT....."]
        let stand = [blank] + head + armsDown + legs + [blank]
        let ground = [blank] + cheerHead + cheerBody + legs + [blank]
        let jump = cheerHead + cheerBody + legs + [blank, blank]

        return PixelCharacter(
            palette: [
                "H": 0x9A5B34, "S": 0xF2C79B, "E": 0x2B2B33, "T": 0x5AA9E6,
                "P": 0x7C83A0, "B": 0xE8E8E8, "L": 0xC9CED8,
            ],
            working: PixelAnimation(
                frames: [[blank] + head + typingA + legs + [blank], [blank] + head + typingB + legs + [blank]],
                framesPerSecond: 4),
            waving: PixelAnimation(frames: [waveA, waveB], framesPerSecond: 3),
            cheering: PixelAnimation(frames: [jump, ground, jump, ground, stand, stand, stand, stand], framesPerSecond: 5),
            failed: PixelAnimation(
                frames: [[blank] + sadHead + armsDown + legs + [blank]], framesPerSecond: 1))
    }()
}
