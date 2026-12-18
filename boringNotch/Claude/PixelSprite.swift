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

/// What the character is doing.
enum PixelMood: Equatable {
    case working, sweating, waving, cheering, failed, sleeping, dancing

    var label: String {
        switch self {
        case .working: return "Claude is bezig"
        case .sweating: return "Claude is al lang bezig"
        case .waving: return "Claude heeft je nodig"
        case .cheering: return "Claude is klaar"
        case .failed: return "Claude is gestopt"
        case .sleeping: return "Slaapt"
        case .dancing: return "Danst op de muziek"
        }
    }
}

extension ClaudeSession.State {
    var mood: PixelMood {
        switch self {
        case .working: return .working
        case .needsYou: return .waving
        case .done: return .cheering
        case .failed: return .failed
        }
    }
}

/// The characters to choose from. The raw value is stored in the settings.
enum PixelCharacterID: String, CaseIterable, Identifiable {
    case spiky, bolletje, blokje, vlammetje, clawd

    var id: String { rawValue }

    var name: String {
        switch self {
        case .spiky: return "Spiky"
        case .bolletje: return "Bolletje"
        case .blokje: return "Blokje"
        case .vlammetje: return "Vlammetje"
        case .clawd: return "Claude"
        }
    }

    var character: PixelCharacter {
        switch self {
        case .spiky: return .spiky
        case .bolletje: return .bolletje
        case .blokje: return .blokje
        case .vlammetje: return .vlammetje
        case .clawd: return .clawd
        }
    }
}

struct PixelCharacter {
    /// Colour per character in the grids; anything not listed is transparent.
    let palette: [Character: UInt32]
    let working: PixelAnimation
    let waving: PixelAnimation
    let cheering: PixelAnimation
    let failed: PixelAnimation
    let sweating: PixelAnimation
    let sleeping: PixelAnimation
    let dancing: PixelAnimation

    func animation(for mood: PixelMood) -> PixelAnimation {
        switch mood {
        case .working: return working
        case .sweating: return sweating
        case .waving: return waving
        case .cheering: return cheering
        case .failed: return failed
        case .sleeping: return sleeping
        case .dancing: return dancing
        }
    }

    func images(for mood: PixelMood) -> [CGImage] {
        animation(for: mood).frames.compactMap(image)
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
    var character: PixelCharacterID = .spiky
    let mood: PixelMood
    var animated = true

    func makeNSView(context: Context) -> PixelSpriteNSView { PixelSpriteNSView() }

    func updateNSView(_ view: PixelSpriteNSView, context: Context) {
        view.show(character, mood: mood, animated: animated)
    }
}

final class PixelSpriteNSView: NSView {
    private let sprite = CALayer()
    private var images: [CGImage] = []
    private var framesPerSecond = 1.0
    private var current: (character: PixelCharacterID, mood: PixelMood, animated: Bool)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        sprite.magnificationFilter = .nearest
        sprite.minificationFilter = .nearest
        layer?.addSublayer(sprite)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ id: PixelCharacterID, mood: PixelMood, animated: Bool) {
        guard current == nil || current! != (id, mood, animated) else { return }
        current = (id, mood, animated)
        images = id.character.images(for: mood)
        framesPerSecond = id.character.animation(for: mood).framesPerSecond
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
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 1, maximum: 15, preferred: 8)
        sprite.add(animation, forKey: "frames")
    }
}
