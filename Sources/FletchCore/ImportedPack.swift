import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A pack being built from another app's cursor files.
struct ImportedPack {
    /// 8 pixels per point for a 32 point cursor. More only makes the pack heavier.
    private static let maximumPixels = 256

    var name: String
    var author: String?
    var summary: String
    private(set) var cursors: [CursorRole: Pack.Cursor] = [:]
    private var files: [String: Data] = [:]

    init(name: String, author: String?, summary: String) {
        self.name = name
        self.author = author
        self.summary = summary
    }

    /// `image` is asked once for every different frame in the loop.
    mutating func add(_ role: CursorRole, loop: Loop, size: CGSize, hotspot: CGPoint, image: (Int) throws -> CGImage) throws {
        var images: [String: Data] = [:]
        let names = loop.frames.map { "\(role.rawValue)-\($0 + 1).png" }
        for (name, frame) in zip(names, loop.frames) where images[name] == nil {
            images[name] = try Self.png(image(frame))
        }

        let fit = min(1, Pack.maximumSize / max(size.width, size.height))
        let canvas = CGSize(width: max(1, size.width * fit), height: max(1, size.height * fit))
        let point = CGPoint(x: min(max(0, hotspot.x * fit), canvas.width), y: min(max(0, hotspot.y * fit), canvas.height))
        cursors[role] = images.count == 1
            ? Pack.Cursor(image: names[0], size: canvas, hotspot: point)
            : Pack.Cursor(frames: names, frameDuration: loop.frameDuration, size: canvas, hotspot: point)
        files.merge(images) { $1 }
    }

    func package() throws -> Package {
        let title = Self.line(name) ?? "Imported cursors"
        // many downloads have the same name, and one must not replace the other
        let content = files.sorted { $0.key < $1.key }.reduce(into: Data()) { $0 += Data($1.key.utf8) + $1.value }
        let manifest = Pack.Manifest(id: "import-\(Self.slug(title))\(Package.checksum(content).prefix(8))", name: title, author: author.flatMap(Self.line) ?? "Unknown",
                                     summary: summary, cursors: cursors)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var files = files
        files["pack.json"] = try encoder.encode(manifest)
        return Package(files: files)
    }

    static func read(_ url: URL, maximumBytes: Int) throws -> Data {
        try check(url, maximumBytes: maximumBytes)
        guard let data = try? Data(contentsOf: url) else { throw unreadable(url) }
        return data
    }

    /// Reading takes as much memory as the file is large, and reading a pipe would wait forever.
    static func check(_ url: URL, maximumBytes: Int) throws {
        guard let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), values.isRegularFile == true else {
            throw unreadable(url)
        }
        guard let size = values.fileSize, size <= maximumBytes else {
            throw FletchError("“\(url.lastPathComponent)” is larger than \(maximumBytes >> 20) MB.")
        }
    }

    private static func unreadable(_ url: URL) -> FletchError { FletchError("“\(url.lastPathComponent)” cannot be opened.") }

    /// Reads the size before the pixels, so a small file cannot unpack into gigabytes.
    static func image(from data: Data, maximumPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maximumPixels / height else { return nil }
        // the pixels are unpacked on first use, and only that shows whether they are intact
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil), image.dataProvider?.data != nil else { return nil }
        return image
    }

    private static func png(_ image: CGImage) throws -> Data {
        let fit = Double(maximumPixels) / Double(max(image.width, image.height))
        var image = image
        if fit < 1 {
            let width = max(1, Int(Double(image.width) * fit)), height = max(1, Int(Double(image.height) * fit))
            let context = try CGContext.bitmap(width: width, height: height)
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            image = try context.finished()
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw FletchError("There is not enough memory to read this cursor.")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FletchError("A cursor image cannot be read.") }
        return data as Data
    }

    private static func line(_ text: String) -> String? {
        let words = text.components(separatedBy: .whitespacesAndNewlines.union(.controlCharacters)).filter { !$0.isEmpty }
        return words.isEmpty ? nil : String(words.joined(separator: " ").prefix(60))
    }

    /// The readable part of an id. Empty for a name made only of symbols.
    private static func slug(_ name: String) -> String {
        let latin = name.applyingTransform(StringTransform("Any-Latin; Latin-ASCII"), reverse: false) ?? name
        return String(latin.lowercased().split { !("a"..."z").contains($0) && !("0"..."9").contains($0) }.map { $0 + "-" }.joined().prefix(40))
    }
}

/// Which source frames to show, each for the same time.
struct Loop {
    static let still = Loop(frames: [0], frameDuration: 0)

    let frames: [Int]
    let frameDuration: Double

    private init(frames: [Int], frameDuration: Double) {
        self.frames = frames
        self.frameDuration = frameDuration
    }

    /// Steps can last different times, counted in `unit` seconds. The whole loop keeps its length.
    init(steps: [(frame: Int, units: Int)], unit: Double) {
        let total = steps.reduce(0) { $0 + $1.units }
        let common = steps.reduce(0) { Self.commonDivisor($0, $1.units) }
        let count = min(total / common, Pack.maximumFrames)
        var frames: [Int] = []
        var step = 0
        var end = steps[0].units
        for index in 0..<count {
            // the step showing in the middle of this frame, in whole numbers: (index + 0.5) * total / count
            while end * 2 * count <= (2 * index + 1) * total { step += 1; end += steps[step].units }
            frames.append(steps[step].frame)
        }
        self.init(frames: frames, frameDuration: Double(total) * unit / Double(count))
    }

    private static func commonDivisor(_ a: Int, _ b: Int) -> Int { b == 0 ? a : commonDivisor(b, a % b) }
}
