import AppKit

public struct Pack: Identifiable, Sendable {
    public struct Manifest: Codable, Sendable {
        public var format = 1
        public var id: String
        public var name: String
        public var author: String
        public var license: String?
        public var summary: String?
        /// Where the original artwork lives.
        public var source: String?
        public var category: String?
        public var backdrop: Backdrop?
        public var shadow: Shadow?
        /// Only for packs drawn in exactly two colours. People can change them.
        public var colors: Colors?
        public var cursors: [CursorRole: Cursor]

        public init(id: String, name: String, author: String, summary: String? = nil, backdrop: Backdrop? = nil,
                    shadow: Shadow? = nil, cursors: [CursorRole: Cursor]) {
            self.id = id
            self.name = name
            self.author = author
            self.summary = summary
            self.backdrop = backdrop
            self.shadow = shadow
            self.cursors = cursors
        }
    }

    public struct Backdrop: Codable, Sendable, Hashable {
        public var light: String
        public var dark: String
        public init(light: String, dark: String) { self.light = light; self.dark = dark }
    }

    public struct Colors: Codable, Sendable, Hashable {
        public var fill: String
        public var outline: String
        public init(fill: String, outline: String) { self.fill = fill; self.outline = outline }

        /// Swaps these colours in an SVG for others.
        func replaced(by other: Colors, in svg: Data) -> Data {
            // the marker keeps the two apart when a new colour equals the other old one
            Data(String(decoding: svg, as: UTF8.self)
                .replacingOccurrences(of: fill, with: "\u{1}")
                .replacingOccurrences(of: outline, with: other.outline)
                .replacingOccurrences(of: "\u{1}", with: other.fill).utf8)
        }
    }

    public struct Shadow: Codable, Sendable {
        public var y: Double
        public var blur: Double
        public var opacity: Double
        public init(y: Double, blur: Double, opacity: Double) { self.y = y; self.blur = blur; self.opacity = opacity }
    }

    public struct Cursor: Codable, Sendable {
        public var image: String?
        public var frames: [String]?
        public var frameDuration: Double?
        public var size: [Double]
        public var hotspot: [Double]

        public init(image: String, size: CGSize, hotspot: CGPoint) {
            self.image = image
            self.size = [size.width, size.height]
            self.hotspot = [hotspot.x, hotspot.y]
        }

        public init(frames: [String], frameDuration: Double, size: CGSize, hotspot: CGPoint) {
            self.frames = frames
            self.frameDuration = frameDuration
            self.size = [size.width, size.height]
            self.hotspot = [hotspot.x, hotspot.y]
        }

        var files: [String] { frames ?? image.map { [$0] } ?? [] }
    }

    /// macOS refuses to register more.
    public static let maximumFrames = 24
    public static let maximumSize = 128.0

    public let manifest: Manifest
    public let folder: URL
    /// The colours the user chose instead of the pack's own.
    public var tint: Colors?
    public var id: String { manifest.id }

    public init(folder: URL) throws {
        self.folder = folder
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: folder.appending(path: "pack.json")))
        } catch {
            throw FletchError("The pack “\(folder.lastPathComponent)” has a damaged pack.json.")
        }
        guard manifest.format == 1 else { throw FletchError("“\(manifest.name)” needs a newer version of Fletch.") }
        try Package.check(id: manifest.id)
        guard manifest.cursors[.arrow] != nil else { throw FletchError("“\(manifest.name)” has no arrow.") }
        if let colors = manifest.colors {
            guard colors.fill != colors.outline, CGColor.hex(colors.fill) != nil, CGColor.hex(colors.outline) != nil else {
                throw FletchError("“\(manifest.name)”: “colors” needs two different colors like #101216.")
            }
        }
        for (role, cursor) in manifest.cursors { try check(cursor, role: role) }
    }

    public func art(for role: CursorRole) throws -> CursorArt? {
        guard let cursor = manifest.cursors[role] else { return nil }
        return try CursorArt(
            frames: cursor.files.map { name in
                let data = try Data(contentsOf: folder.appending(path: name))
                guard let colors = manifest.colors, let tint, name.hasSuffix(".svg") else { return data }
                return colors.replaced(by: tint, in: data)
            },
            frameDuration: cursor.frameDuration ?? 0,
            size: CGSize(width: cursor.size[0], height: cursor.size[1]),
            hotspot: CGPoint(x: cursor.hotspot[0], y: cursor.hotspot[1]),
            shadow: manifest.shadow)
    }

    private func check(_ cursor: Cursor, role: CursorRole) throws {
        let label = "“\(manifest.name)”, \(role.title.lowercased())"
        guard cursor.size.count == 2, cursor.hotspot.count == 2,
              cursor.size.allSatisfy({ (1...Self.maximumSize).contains($0) }) else {
            throw FletchError("\(label): the size must be between 1 and 128 points.")
        }
        guard (0...cursor.size[0]).contains(cursor.hotspot[0]), (0...cursor.size[1]).contains(cursor.hotspot[1]) else {
            throw FletchError("\(label): the click point is outside the image.")
        }
        guard (1...Self.maximumFrames).contains(cursor.files.count) else {
            throw FletchError("\(label): use 1 to 24 frames.")
        }
        guard cursor.files.count == 1 || (cursor.frameDuration ?? 0) > 0 else {
            throw FletchError("\(label): an animation needs a frame duration.")
        }
        for name in cursor.files {
            guard !name.contains("/"), let data = try? Data(contentsOf: folder.appending(path: name)), NSImage(data: data) != nil else {
                throw FletchError("\(label): “\(name)” is missing or cannot be read.")
            }
        }
    }
}
