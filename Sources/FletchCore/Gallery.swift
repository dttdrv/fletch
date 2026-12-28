import Foundation

/// The online list of packs: `gallery/index.json` in the GitHub repository.
public struct Gallery: Codable, Sendable {
    public struct Item: Codable, Sendable, Identifiable {
        public struct Preview: Codable, Sendable {
            public var image: Data
            public var size: [Double]
            public var hotspot: [Double]
        }

        public var kind: Package.Kind
        public var id: String
        public var name: String
        public var author: String
        public var summary: String?
        public var license: String?
        public var source: String?
        public var category: String?
        /// Shown first.
        public var isFeatured: Bool?
        public var file: String
        public var bytes: Int
        public var sha256: String
        public var backdrop: Pack.Backdrop?
        public var shadow: Pack.Shadow?
        public var color: String?
        /// Replaces `color`, for trying the pack in another one.
        public var paint: String?
        /// Small enough to send with the list, so a pack can be tried before it is downloaded.
        public var previews: [CursorRole: Preview]?

        public func art(for role: CursorRole) -> CursorArt? {
            guard let preview = previews?[role], preview.size.count == 2, preview.hotspot.count == 2,
                  preview.size.allSatisfy({ (1...Pack.maximumSize).contains($0) }) else { return nil }
            return CursorArt(frames: [Recolor(from: color, to: paint)?(preview.image) ?? preview.image], frameDuration: 0,
                             size: CGSize(width: preview.size[0], height: preview.size[1]),
                             hotspot: CGPoint(x: preview.hotspot[0], y: preview.hotspot[1]), shadow: shadow)
        }

        public var shownBackdrop: Pack.Backdrop? { Pack.Backdrop(paint) ?? backdrop }
    }

    public static let previewRoles: [CursorRole] = [.arrow, .link, .text]

    public var format = 1
    public var items: [Item]

    init(items: [Item]) { self.items = items }

    public init(from decoder: Decoder) throws {
        /// Something only a newer Fletch can read must not hide the rest.
        struct Entry: Decodable {
            let item: Item?
            init(from decoder: Decoder) { item = try? Item(from: decoder) }
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decode(Int.self, forKey: .format)
        items = try container.decode([Entry].self, forKey: .items).compactMap(\.item)
    }

    public init?(contentsOf file: URL) {
        guard let data = try? Data(contentsOf: file), let gallery = Self(data) else { return nil }
        self = gallery
    }

    private init?(_ data: Data) {
        guard let gallery = try? JSONDecoder().decode(Gallery.self, from: data), gallery.format == 1 else { return nil }
        self = gallery
    }

    /// Nil if the copy in `file` is still up to date. The copy lets the next launch show the same list right away.
    public static func fetch(from base: URL, keepingIn file: URL) async throws -> Gallery? {
        // URLSession does not cache a list this large, so its version is kept here
        let versionFile = file.appendingPathExtension("etag")
        let version = Gallery(contentsOf: file) == nil ? nil : try? String(contentsOf: versionFile, encoding: .utf8)
        guard let (data, newVersion) = try await download(base.appending(path: "index.json"), unless: version) else { return nil }
        guard let gallery = Self(data) else { throw FletchError("The gallery needs a newer version of Fletch.") }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        if let newVersion { try Data(newVersion.utf8).write(to: versionFile, options: .atomic) } else { try? FileManager.default.removeItem(at: versionFile) }
        return gallery
    }

    public static func package(for item: Item, from base: URL) async throws -> Package {
        guard !item.file.contains("/") else { throw FletchError("“\(item.name)” has a damaged gallery entry.") }
        guard let data = try await download(base.appending(path: item.file))?.data, Package.checksum(data) == item.sha256 else {
            throw FletchError("“\(item.name)” does not match the gallery’s checksum, so it was not installed.")
        }
        return try Package(archive: data)
    }

    /// Nil if the server still has the version we know.
    private static func download(_ url: URL, unless version: String? = nil) async throws -> (data: Data, version: String?)? {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue(version, forHTTPHeaderField: "If-None-Match")
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw FletchError("The gallery could not be reached. Check your connection.")
        }
        let answer = response as? HTTPURLResponse
        if answer?.statusCode == 304 { return nil }
        if let status = answer?.statusCode, status != 200 {
            throw FletchError("The gallery could not be reached (error \(status)).")
        }
        guard data.count <= Package.maximumBytes else { throw FletchError("The gallery sent a file that is too large.") }
        return (data, answer?.value(forHTTPHeaderField: "ETag"))
    }

    /// Writes one `.fletch` file per folder, and the list.
    public static func build(folders: [URL], featured: [String], into output: URL) throws -> Gallery {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var items: [Item] = []
        for folder in folders {
            let package = try Package(folder: folder)
            let data = try package.archive()
            let pack = try Pack(folder: folder)
            try pack.requireEveryCursor()
            let manifest = pack.manifest
            var item = Item(kind: .pack, id: pack.id, name: manifest.name, author: manifest.author, summary: manifest.summary,
                            license: manifest.license, source: manifest.source, category: manifest.category,
                            file: pack.id + ".fletch", bytes: data.count, sha256: Package.checksum(data),
                            backdrop: manifest.backdrop, shadow: manifest.shadow, color: manifest.color)
            item.previews = try previewRoles.reduce(into: [:]) { previews, role in
                guard let cursor = manifest.cursors[role], let art = try pack.art(for: role) else { return }
                previews[role] = Item.Preview(image: art.frames[0], size: cursor.size, hotspot: cursor.hotspot)
            }
            guard item.id == folder.lastPathComponent else {
                throw FletchError("The folder “\(folder.lastPathComponent)” must have the same name as its id, “\(item.id)”.")
            }
            if featured.contains(item.id) { item.isFeatured = true }
            try data.write(to: output.appending(path: item.file))
            items.append(item)
        }
        let gallery = Gallery(items: items.sorted { $0.name < $1.name })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]
        try encoder.encode(gallery).write(to: output.appending(path: "index.json"))
        return gallery
    }
}
