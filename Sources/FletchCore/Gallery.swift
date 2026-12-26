import Foundation

/// The online list of packs and plugins: `gallery/index.json` in the GitHub repository.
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
        /// Small enough to send with the list, so a pack can be tried before it is downloaded.
        public var previews: [CursorRole: Preview]?
        /// The whole plugin, so it can be tried before it is downloaded.
        public var plugin: Plugin.Manifest?

        public func art(for role: CursorRole) -> CursorArt? {
            guard let preview = previews?[role], preview.size.count == 2, preview.hotspot.count == 2,
                  preview.size.allSatisfy({ (1...Pack.maximumSize).contains($0) }) else { return nil }
            return CursorArt(frames: [preview.image], frameDuration: 0,
                             size: CGSize(width: preview.size[0], height: preview.size[1]),
                             hotspot: CGPoint(x: preview.hotspot[0], y: preview.hotspot[1]), shadow: shadow)
        }
    }

    public static let previewRoles: [CursorRole] = [.arrow, .link, .text]

    public var format = 1
    public var items: [Item]

    public static func fetch(from base: URL) async throws -> Gallery {
        let data = try await download(base.appending(path: "index.json"), limit: Package.maximumBytes)
        guard let gallery = try? JSONDecoder().decode(Gallery.self, from: data), gallery.format == 1 else {
            throw FletchError("The gallery needs a newer version of Fletch.")
        }
        return gallery
    }

    public static func package(for item: Item, from base: URL) async throws -> Package {
        guard !item.file.contains("/") else { throw FletchError("“\(item.name)” has a damaged gallery entry.") }
        let data = try await download(base.appending(path: item.file), limit: Package.maximumBytes)
        guard Package.checksum(data) == item.sha256 else {
            throw FletchError("“\(item.name)” does not match the gallery’s checksum, so it was not installed.")
        }
        return try Package(archive: data)
    }

    private static func download(_ url: URL, limit: Int) async throws -> Data {
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 20))
        } catch {
            throw FletchError("The gallery could not be reached. Check your connection.")
        }
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw FletchError("The gallery could not be reached (error \(status)).")
        }
        guard data.count <= limit else { throw FletchError("The gallery sent a file that is too large.") }
        return data
    }

    /// Writes one `.fletch` file per folder, and the list.
    public static func build(folders: [URL], featured: [String], into output: URL) throws -> Gallery {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var items: [Item] = []
        for folder in folders {
            let package = try Package(folder: folder)
            let data = try package.archive()
            var item: Item
            switch package.kind {
            case .pack:
                let pack = try Pack(folder: folder)
                let manifest = pack.manifest
                item = Item(kind: .pack, id: pack.id, name: manifest.name, author: manifest.author, summary: manifest.summary,
                            license: manifest.license, source: manifest.source, category: manifest.category,
                            file: pack.id + ".fletch", bytes: data.count, sha256: Package.checksum(data),
                            backdrop: manifest.backdrop, shadow: manifest.shadow)
                item.previews = try previewRoles.reduce(into: [:]) { previews, role in
                    guard let cursor = manifest.cursors[role], let art = try pack.art(for: role) else { return }
                    previews[role] = Item.Preview(image: art.frames[0], size: cursor.size, hotspot: cursor.hotspot)
                }
            case .plugin:
                let plugin = try Plugin(folder: folder)
                let manifest = plugin.manifest
                item = Item(kind: .plugin, id: manifest.id, name: manifest.name, author: manifest.author, summary: manifest.summary, license: manifest.license,
                            file: manifest.id + ".fletch", bytes: data.count, sha256: Package.checksum(data),
                            backdrop: manifest.backdrop, plugin: manifest)
            }
            guard item.id == folder.lastPathComponent else {
                throw FletchError("The folder “\(folder.lastPathComponent)” must have the same name as its id, “\(item.id)”.")
            }
            if featured.contains(item.id) { item.isFeatured = true }
            try data.write(to: output.appending(path: item.file))
            items.append(item)
        }
        let gallery = Gallery(items: items.sorted { ($0.kind.rawValue, $0.name) < ($1.kind.rawValue, $1.name) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]
        try encoder.encode(gallery).write(to: output.appending(path: "index.json"))
        return gallery
    }
}
