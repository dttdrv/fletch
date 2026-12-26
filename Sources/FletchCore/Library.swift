import Foundation

/// The packs and plugins on this Mac: the ones inside the app, then the ones the user added.
public struct Library: Sendable {
    public let bundled: URL
    public let added: URL

    public init(bundled: URL, added: URL) {
        self.bundled = bundled
        self.added = added
    }

    public struct Contents: Sendable {
        public var packs: [Pack] = []
        public var plugins: [Plugin] = []
        /// Items that could not be read, with the reason.
        public var problems: [String] = []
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
            for folder in folders(in: root.appending(path: "plugins")) {
                do {
                    let plugin = try Plugin(folder: folder)
                    if let index = contents.plugins.firstIndex(where: { $0.id == plugin.id }) { contents.plugins[index] = plugin } else { contents.plugins.append(plugin) }
                } catch { contents.problems.append(error.localizedDescription) }
            }
        }
        return contents
    }

    @discardableResult
    public func add(_ package: Package) throws -> URL {
        try package.install(into: added.appending(path: package.kind == .pack ? "packs" : "plugins"))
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
