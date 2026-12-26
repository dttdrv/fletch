import AppKit
import FletchCore
import SwiftUI

/// Drawn cursor images. Drawing happens in the background, and never twice.
@MainActor
enum ArtCache {
    final class Drawing: Sendable {
        let frames: [CGImage]
        let frameDuration: Double
        let size: CGSize
        let hotspot: UnitPoint
        /// Moves the drawn part to the middle, because an arrow sits in a corner of its canvas.
        let centering: CGSize

        init?(_ art: CursorArt, scale: Scale, density: Double) {
            var magnification = 1.0, ink = CGRect(origin: .zero, size: art.size)
            switch scale {
            case .times(let factor):
                magnification = factor
            case .longestSide(let length):
                guard let outline = try? art.images(scale: 2).first, let drawn = outline.inkBounds else { return nil }
                ink = CGRect(x: drawn.minX / 2, y: drawn.minY / 2, width: drawn.width / 2, height: drawn.height / 2)
                magnification = length / max(ink.width, ink.height)
            }
            centering = CGSize(width: (art.size.width / 2 - ink.midX) * magnification, height: (art.size.height / 2 - ink.midY) * magnification)
            guard let images = try? art.images(scale: magnification * density), !images.isEmpty else { return nil }
            frames = images
            frameDuration = art.frameDuration
            size = CGSize(width: art.size.width * magnification, height: art.size.height * magnification)
            hotspot = UnitPoint(x: art.hotspot.x / art.size.width, y: art.hotspot.y / art.size.height)
        }

        var firstImage: NSImage { NSImage(cgImage: frames[0], size: size) }
        var pointer: PluginPad.Content.Arrow {
            .init(image: frames[0], size: size, hotspot: CGPoint(x: hotspot.x * size.width, y: hotspot.y * size.height))
        }
    }

    enum Scale: Hashable {
        case times(Double)
        /// Makes the drawn part this long, whatever the canvas around it.
        case longestSide(Double)
    }

    struct Request: Hashable {
        var artID: String
        var role: CursorRole
        var scale: Scale
        var density: Double

        var key: NSString { "\(artID)|\(role.rawValue)|\(scale)|\(density)" as NSString }
    }

    private static let cache = {
        let cache = NSCache<NSString, Drawing>()
        cache.countLimit = 400
        return cache
    }()

    static func cached(_ request: Request) -> Drawing? { cache.object(forKey: request.key) }

    static func draw(_ request: Request, of choice: Choice) async -> Drawing? {
        if let drawing = cached(request) { return drawing }
        let load = choice.artLoader(for: request.role)
        let drawing = await Task.detached(priority: .userInitiated) {
            load().flatMap { Drawing($0, scale: request.scale, density: request.density) }
        }.value
        if let drawing { cache.setObject(drawing, forKey: request.key) }
        return drawing
    }

    /// For menus, which cannot wait.
    static func menuImage(_ choice: Choice) -> NSImage? {
        let request = Request(artID: choice.artID, role: .arrow, scale: .longestSide(14), density: 2)
        guard let drawing = cached(request) ?? choice.artLoader(for: .arrow)().flatMap({ Drawing($0, scale: request.scale, density: 2) }) else { return nil }
        cache.setObject(drawing, forKey: request.key)
        return NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            drawing.firstImage.draw(in: CGRect(x: 9 - drawing.size.width / 2 + drawing.centering.width,
                                               y: 9 - drawing.size.height / 2 + drawing.centering.height,
                                               width: drawing.size.width, height: drawing.size.height),
                                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            return true
        }
    }

    /// Call when packs change, because a folder can come back with other images.
    static func clear() { cache.removeAllObjects() }
}

struct CursorImage: View {
    let choice: Choice
    let role: CursorRole
    var scale = ArtCache.Scale.times(1)
    @State private var drawing: ArtCache.Drawing?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let request = ArtCache.Request(artID: choice.artID, role: role, scale: scale, density: 2)
        Group {
            if let drawing = ArtCache.cached(request) ?? drawing {
                Group {
                    if drawing.frames.count > 1, !reduceMotion {
                        LoopingImage(drawing: drawing).frame(width: drawing.size.width, height: drawing.size.height)
                    } else {
                        Image(nsImage: drawing.firstImage)
                    }
                }
                .offset(drawing.centering)
            } else {
                Color.clear
            }
        }
        .task(id: request) { drawing = await ArtCache.draw(request, of: choice) }
    }
}

/// Core Animation plays the frames, which costs this app no time.
private struct LoopingImage: NSViewRepresentable {
    let drawing: ArtCache.Drawing

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard context.coordinator.shown !== drawing else { return }
        context.coordinator.shown = drawing
        let loop = CAKeyframeAnimation(keyPath: "contents")
        loop.values = drawing.frames
        loop.calculationMode = .discrete
        loop.duration = drawing.frameDuration * Double(drawing.frames.count)
        loop.repeatCount = .infinity
        loop.isRemovedOnCompletion = false
        view.layer?.contentsScale = 2
        view.layer?.contents = drawing.frames[0]
        view.layer?.add(loop, forKey: "frames")
    }

    final class Coordinator { var shown: ArtCache.Drawing? }
    func makeCoordinator() -> Coordinator { Coordinator() }
}

private struct TryCursor: ViewModifier {
    let choice: Choice
    let role: CursorRole
    @State private var drawing: ArtCache.Drawing?

    func body(content: Content) -> some View {
        // 4 pixels per point stays sharp when macOS enlarges the pointer
        let request = ArtCache.Request(artID: choice.artID, role: role, scale: .times(1), density: 4)
        content
            .pointerStyle((ArtCache.cached(request) ?? drawing).map { .image(Image(nsImage: $0.firstImage), hotSpot: $0.hotspot) })
            .task(id: request) { drawing = await ArtCache.draw(request, of: choice) }
    }
}

extension View {
    /// The real pointer becomes this cursor while it is over the view.
    func tryCursor(_ choice: Choice, _ role: CursorRole) -> some View { modifier(TryCursor(choice: choice, role: role)) }
}

private extension CGImage {
    /// The part that is not clear, in pixels from the top left. Needs a 32-bit image from `CursorArt`.
    var inkBounds: CGRect? {
        guard let data = dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return nil }
        var left = width, right = -1, top = height, bottom = -1
        for y in 0..<height {
            // the shadow is fainter than this and does not count
            for x in 0..<width where bytes[y * bytesPerRow + x * 4 + 3] > 100 {
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
            }
        }
        return right < left ? nil : CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    }
}

extension Pack.Backdrop {
    func color(_ scheme: ColorScheme) -> Color {
        Color(cgColor: cgColor(scheme))
    }

    /// Black or white, whichever is easier to read on this colour.
    func ink(_ scheme: ColorScheme) -> Color {
        let parts = (cgColor(scheme).components ?? [0, 0, 0]).prefix(3).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        return luminance > 0.179 ? .black : .white
    }

    private func cgColor(_ scheme: ColorScheme) -> CGColor {
        CGColor.hex(scheme == .dark ? dark : light) ?? CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
    }
}

extension CGColor {
    var hexText: String? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let parts = converted(to: space, intent: .defaultIntent, options: nil)?.components, parts.count >= 3 else { return nil }
        return "#" + parts.prefix(3).map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }
}
