import AppKit

/// One cursor's images, ready to draw at any size.
public struct CursorArt: Sendable {
    public let frames: [Data]
    public let frameDuration: Double
    public let size: CGSize
    public let hotspot: CGPoint
    public let shadow: Pack.Shadow?

    public init(frames: [Data], frameDuration: Double, size: CGSize, hotspot: CGPoint, shadow: Pack.Shadow?) {
        self.frames = frames
        self.frameDuration = frameDuration
        self.size = size
        self.hotspot = hotspot
        self.shadow = shadow
    }

    /// All frames stacked top to bottom, which is the layout macOS wants. `scale` is pixels per point.
    /// A larger `canvas` adds clear space on the right and below, so the hotspot stays where it is.
    public func strip(scale: CGFloat, canvas: CGSize? = nil) throws -> CGImage {
        let canvas = canvas ?? size
        let width = Int((canvas.width * scale).rounded())
        let height = Int((canvas.height * scale).rounded())
        let context = try CGContext.bitmap(width: width, height: height * frames.count)

        context.interpolationQuality = .high
        for (index, data) in frames.enumerated() {
            guard let image = NSImage(data: data) else { throw FletchError("A cursor image cannot be read.") }
            let frame = CGRect(x: 0, y: height * (frames.count - 1 - index), width: width, height: height)
            let drawing = CGRect(x: 0, y: frame.maxY - (size.height * scale).rounded(),
                                 width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
            context.saveGState()
            context.clip(to: frame)
            if let shadow {
                context.setShadow(offset: CGSize(width: 0, height: -shadow.y * scale), blur: shadow.blur * scale,
                                  color: CGColor(gray: 0, alpha: shadow.opacity))
            }
            // the layer makes the whole drawing cast one shadow, not one per shape
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            image.draw(in: drawing)
            NSGraphicsContext.current = previous
            context.endTransparencyLayer()
            context.restoreGState()
        }
        return try context.finished()
    }

    /// Only the first frame.
    var still: CursorArt { CursorArt(frames: [frames[0]], frameDuration: 0, size: size, hotspot: hotspot, shadow: shadow) }

    /// Single frames for showing inside the app.
    public func images(scale: CGFloat) throws -> [CGImage] {
        let strip = try strip(scale: scale)
        let height = strip.height / frames.count
        return frames.indices.compactMap {
            strip.cropping(to: CGRect(x: 0, y: $0 * height, width: strip.width, height: height))
        }
    }
}

extension CGContext {
    /// A clear 8-bit canvas in the byte order the window server uses.
    static func bitmap(width: Int, height: Int, space: CGColorSpace? = nil) throws -> CGContext {
        guard let space = space ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { throw FletchError("There is not enough memory to draw this cursor.") }
        return context
    }

    func finished() throws -> CGImage {
        guard let image = makeImage() else { throw FletchError("There is not enough memory to draw this cursor.") }
        return image
    }
}
