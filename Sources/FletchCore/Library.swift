import Foundation

/// The packs on this Mac: the ones inside the app, then the ones the user added.
public struct Library: Sendable {
    public let bundled: URL
    public let added: URL

    public init(bundled: URL, added: URL) {
        self.bundled = bundled
        self.added = added
    }

    public struct Contents: Sendable {
        public var packs: [Pack] = []
        /// Items that could not be read, with the reason.
        public var problems: [String] = []
    }

    /// Installing and removing packs both replace whole folders.
    public var packsChanged: Date? {
        try? added.appending(path: "packs").resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    public func load() -> Contents {
        var contents = Contents()
        for root in [bundled, added] {
            for folder in folders(in: root.appending(path: "packs")) {
                do {
                    let pack = try Pack(folder: folder)
                    if let index = contents.packs.firstIndex(where: { $0.id == pack.id }) { contents.packs[index] = pack } else { contents.packs.append(pack) }
                } catch { contents.problems.append(error.localizedDescription) }
            }
        }
        return contents
    }

    /// The last list from the internet, or the one that came with this version of the app.
    public var gallery: Gallery? { Gallery(contentsOf: galleryFile) ?? Gallery(contentsOf: bundled.appending(path: "gallery.json")) }
    public var galleryFile: URL { added.appending(path: "gallery.json") }

    @discardableResult
    public func add(_ package: Package) throws -> URL {
        try package.install(into: added.appending(path: "packs"))
    }

    public func canRemove(_ folder: URL) -> Bool {
        folder.standardizedFileURL.path.hasPrefix(added.standardizedFileURL.path + "/")
    }

    /// Moves it to the Trash, so a mistake can be undone.
    public func remove(_ folder: URL) throws {
        guard canRemove(folder) else { throw FletchError("This one comes with Fletch and cannot be removed.") }
        try FileManager.default.trashItem(at: folder, resultingItemURL: nil)
    }

    private func folders(in root: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        // ORDER lists the ids that come first, one per line
        let order = (try? String(contentsOf: root.appending(path: "ORDER"), encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        func rank(_ folder: URL) -> (Int, String) {
            (order.firstIndex(of: folder.lastPathComponent) ?? order.count, folder.lastPathComponent)
        }
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }.sorted { rank($0) < rank($1) }
    }
}
