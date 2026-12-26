import AppKit
import CoreImage
import Vision

/// A picture on its way to becoming a cursor.
public struct PictureDraft: Identifiable, Sendable {
    public let id = UUID()
    public let original: CGImage
    /// The subject without its background, when macOS can find one.
    public let cutout: CGImage?
    public var name: String
    public var usesCutout: Bool
    /// The point that clicks, from 0 to 1 across the trimmed picture, from the top left.
    public var hotspot: CGPoint
    /// Longest side in points.
    public var length = 48.0

    public static let lengths: ClosedRange<Double> = 24...96

    public var image: CGImage { usesCutout ? cutout ?? original : original }

    public init(_ url: URL) throws {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0 else {
            throw FletchError("Fletch cannot use “\(url.lastPathComponent)”. Try a picture, or .cur, .ani, .cape or .fletch files.")
        }
        // 4 pixels per point at the largest size is as sharp as a pointer gets
        let scale = min(1024 / max(image.size.width, image.size.height), 8)
        let context = try CGContext.bitmap(width: max(1, Int(image.size.width * scale)), height: max(1, Int(image.size.height * scale)))
        context.interpolationQuality = .high
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
        NSGraphicsContext.current = previous

        let drawn = try context.finished()
        guard let trimmed = Self.trim(drawn) else { throw FletchError("“\(url.lastPathComponent)” is completely transparent.") }
        original = trimmed.image
        name = String(url.deletingPathExtension().lastPathComponent.prefix(40))
        // a picture that already has a clear background needs no cutting out
        cutout = trimmed.hasClearPixels ? nil : Self.subject(of: drawn).flatMap { Self.trim($0)?.image }
        usesCutout = cutout != nil
        hotspot = .zero
        hotspot = suggestedHotspot
    }

    /// The solid pixel closest to the top left corner, where an arrow would have its tip.
    public var suggestedHotspot: CGPoint {
        guard let pixels = Alpha(image) else { return .zero }
        var best = CGPoint.zero, bestDistance = Int.max
        for y in stride(from: 0, to: pixels.height, by: 2) {
            for x in stride(from: 0, to: pixels.width, by: 2) where pixels[x, y] > 128 && x + y < bestDistance {
                bestDistance = x + y
                best = CGPoint(x: Double(x) / Double(pixels.width), y: Double(y) / Double(pixels.height))
            }
        }
        return best
    }

    public func package() throws -> Package {
        let image = image
        let ratio = length / Double(max(image.width, image.height))
        let size = CGSize(width: max(1, Double(image.width) * ratio), height: max(1, Double(image.height) * ratio))
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw FletchError("The picture could not be saved.")
        }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let manifest = Pack.Manifest(
            id: "picture-" + id.uuidString.prefix(8).lowercased(), name: title.isEmpty ? "My picture" : title, author: "You",
            backdrop: Self.backdrop(for: image), shadow: nil,
            cursors: [.arrow: Pack.Cursor(image: "arrow.png", size: size,
                                          hotspot: CGPoint(x: hotspot.x * size.width, y: hotspot.y * size.height))])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return Package(kind: .pack, files: ["pack.json": try encoder.encode(manifest), "arrow.png": png])
    }

    // MARK: - pixels

    private struct Alpha {
        let width: Int, height: Int
        private let bytes: [UInt8]

        init?(_ image: CGImage) {
            width = image.width
            height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height)
            let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                              bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                return true
            }
            guard drawn else { return nil }
            self.bytes = bytes
        }

        subscript(x: Int, y: Int) -> UInt8 { bytes[y * width + x] }
    }

    private static func trim(_ image: CGImage) -> (image: CGImage, hasClearPixels: Bool)? {
        guard let pixels = Alpha(image) else { return nil }
        var left = pixels.width, right = -1, top = pixels.height, bottom = -1, clear = 0
        for y in 0..<pixels.height {
            for x in 0..<pixels.width {
                guard pixels[x, y] > 8 else { clear += 1; continue }
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left, let result = image.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)) else { return nil }
        return (result, clear * 50 > pixels.width * pixels.height)
    }

    private static func subject(of image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil, let result = request.results?.first,
              let buffer = try? result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: false)
        else { return nil }
        let picture = CIImage(cvPixelBuffer: buffer)
        return CIContext().createCGImage(picture, from: picture.extent)
    }

    /// A quiet version of the picture's average colour.
    private static func backdrop(for image: CGImage) -> Pack.Backdrop? {
        guard let context = try? CGContext.bitmap(width: 1, height: 1), let data = context.data else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixel = data.assumingMemoryBound(to: UInt8.self)
        guard pixel[3] > 0 else { return nil }
        let alpha = Double(pixel[3]) / 255
        let color = NSColor(srgbRed: Double(pixel[2]) / 255 / alpha, green: Double(pixel[1]) / 255 / alpha, blue: Double(pixel[0]) / 255 / alpha, alpha: 1)
        func hex(saturation: Double, brightness: Double) -> String {
            let quiet = NSColor(hue: color.hueComponent, saturation: min(color.saturationComponent, saturation), brightness: brightness, alpha: 1)
            let c = quiet.usingColorSpace(.sRGB) ?? quiet
            return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
        }
        return Pack.Backdrop(light: hex(saturation: 0.35, brightness: 0.9), dark: hex(saturation: 0.45, brightness: 0.34))
    }
}
