import FletchCore
import Observation
import ServiceManagement
import SwiftUI

/// Packs that go together. What the user added comes first, if there is any.
struct Shelf: Identifiable {
    static let categories = ["playful", "minimal", "classic"]

    let id: String
    let choices: [Choice]
}

@MainActor @Observable
final class AppModel {
    static let galleryURL = UserDefaults.standard.string(forKey: "galleryURL").flatMap(URL.init(string:))
        ?? URL(string: "https://raw.githubusercontent.com/dttdrv/fletch/main/gallery")!

    private struct ChosenSize: Codable { var size: Double, settingsSize: Double }

    var problem: String?
    var picture: PictureDraft?

    private(set) var packs: [Pack] = []
    private(set) var online: [Gallery.Item] = []
    private(set) var galleryProblem: String?
    /// The pack that is being downloaded.
    private(set) var busy: String?

    private(set) var activePackID: String?
    private(set) var pointerSize = SystemPointer.size
    private(set) var hasChosenColors = false
    private var settingsSize = SystemPointer.settingsSize
    /// What was downloaded, to notice when the gallery has something newer.
    private var checksums: [String: String]

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var chosenSize: ChosenSize?
    @ObservationIgnored private var applying: Task<Void, Never>?
    @ObservationIgnored private var downloading: Task<Void, Never>?
    @ObservationIgnored private var samples: [String: Pack] = [:]

    init(library: Library) {
        self.library = library
        activePackID = defaults.string(forKey: "activePack")
        checksums = defaults.stored("checksums") ?? [:]
        chosenSize = defaults.stored("pointerSize")
        problem = reload().first
        refresh()
    }

    // MARK: - cursors

    /// Every pack there is to choose from. One keeps its place when it is downloaded.
    var shelves: [Shelf] {
        let installed = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, $0) })
        let bundled = packs.filter { !canRemove($0.folder) }
        let listed = Set(bundled.map(\.id) + online.map(\.id))
        let gallery = online.filter { item in !bundled.contains { $0.id == item.id } }
        let added = packs.filter { !listed.contains($0.id) }

        let catalog = bundled.map { (category: $0.manifest.category, choice: Choice.installed($0)) }
            + (gallery.filter { $0.isFeatured == true } + gallery.filter { $0.isFeatured != true })
                .map { (category: $0.category, choice: installed[$0.id].map(Choice.installed) ?? .online($0)) }
            // before the gallery has arrived, or after a pack has left it
            + added.map { (category: $0.manifest.category, choice: .installed($0)) }
        let own = catalog.filter { !Shelf.categories.contains($0.category ?? "") }.map(\.choice)
        var shelves = Shelf.categories.map { category in Shelf(id: category, choices: catalog.filter { $0.category == category }.map(\.choice)) }
        if !own.isEmpty { shelves.insert(Shelf(id: "yours", choices: own), at: 0) }
        return shelves.filter { !$0.choices.isEmpty }
    }

    var activePack: Pack? { packs.first { $0.id == activePackID } }
    var activeChoice: Choice { activePack.map(Choice.installed) ?? .system }

    func isActive(_ choice: Choice) -> Bool { choice.id == activeChoice.id }

    func isBusy(_ choice: Choice) -> Bool {
        if case .online(let item) = choice { item.id == busy } else { false }
    }

    func use(_ choice: Choice) {
        downloading?.cancel()
        switch choice {
        case .system:
            applying?.cancel()
            attempt { try CursorServer.restore() }
            setActive(nil)
        case .installed(let pack):
            guard let newer = online.first(where: { $0.id == pack.id && checksums[pack.id] != nil && checksums[pack.id] != $0.sha256 }) else { return use(pack) }
            // the older copy still works without a connection
            downloadAndUse(newer, orUse: pack)
        case .online(let item):
            downloadAndUse(item)
        }
    }

    private func downloadAndUse(_ item: Gallery.Item, orUse older: Pack? = nil) {
        downloading = Task {
            do {
                busy = item.id
                defer { if busy == item.id { busy = nil } }
                let package = try await Gallery.package(for: item, from: Self.galleryURL)
                try Task.checkCancellation()
                try library.add(package)
                checksums[item.id] = item.sha256
                defaults.store(checksums, "checksums")
                reload()
                if let pack = packs.first(where: { $0.id == item.id }) { use(pack) }
            } catch {
                // someone who has clicked on another pack meanwhile does not wait for this one
                guard !Task.isCancelled else { return }
                if let older { use(older) } else { problem = error.localizedDescription }
            }
        }
    }

    /// Waits until the last click has reached the pointer.
    func finishChanges() async {
        await downloading?.value
        await applying?.value
    }

    /// Puts the pack back after a login. macOS may still set up its own pointer in the first moments, so this looks again for a while.
    func returnAfterLogin() async {
        for _ in 0..<30 {
            refresh()
            await applying?.value
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Follows System Settings and puts the pack back when macOS has dropped it, as it does at logout.
    func refresh() {
        settingsSize = SystemPointer.settingsSize
        if let chosenSize {
            // someone who moves the slider in System Settings wants that size
            if abs(chosenSize.settingsSize - settingsSize) > 0.001 { followSettingsSize() }
            else if abs(SystemPointer.size - chosenSize.size) > 0.001 { SystemPointer.size = chosenSize.size }
        }
        pointerSize = SystemPointer.size

        hasChosenColors = SystemPointer.hasChosenColors
        guard let pack = activePack else { return }
        if (try? CursorServer.isApplied(pack, pointerSize: pointerSize)) != true {
            // the choice stays even if it fails now, for example right after login
            apply(pack) {}
        }
    }

    private func use(_ pack: Pack) {
        setActive(pack.id)
        apply(pack) { self.setActive(nil) }
    }

    private func apply(_ pack: Pack, orElse giveUp: @escaping () -> Void) {
        applying?.cancel()
        let pointerSize = pointerSize
        applying = Task {
            do {
                let drawn = try await Task.detached(priority: .userInitiated) { try CursorServer.prepare(pack, pointerSize: pointerSize) }.value
                guard !Task.isCancelled else { return }
                try CursorServer.apply(drawn)
            } catch {
                giveUp()
                problem = error.localizedDescription
            }
        }
    }

    private func setActive(_ id: String?) {
        activePackID = id
        defaults.set(id, forKey: "activePack")
        returnsAtLogin(id != nil)
    }

    /// macOS drops custom cursors at logout. Fletch then opens for a moment at the next login, without a window.
    private func returnsAtLogin(_ isNeeded: Bool) {
        guard Installation.isInApplications else { return }
        let login = SMAppService.mainApp
        switch (login.status, isNeeded) {
        // turned off in System Settings, and it stays that way
        case (.requiresApproval, true), (.enabled, true): break
        case (_, true): attempt { try login.register() }
        case (.enabled, false), (.requiresApproval, false): attempt { try login.unregister() }
        case (_, false): break
        }
    }

    // MARK: - size

    /// Changes the pointer right away, so the slider can be judged with the pointer that drags it.
    func setPointerSize(_ size: Double) {
        SystemPointer.size = size
        pointerSize = size
        chosenSize = ChosenSize(size: size, settingsSize: settingsSize)
    }

    func finishPointerSize() {
        defaults.store(chosenSize, "pointerSize")
        refresh()
    }

    private func followSettingsSize() {
        SystemPointer.size = settingsSize
        pointerSize = SystemPointer.size
        chosenSize = nil
        defaults.store(chosenSize, "pointerSize")
    }

    // MARK: - gallery

    func refreshGallery() async {
        do {
            online = try await Gallery.fetch(from: Self.galleryURL).items
            galleryProblem = nil
        } catch {
            galleryProblem = error.localizedDescription
        }
    }

    /// All the cursors of an online pack, to look at before using it.
    func sample(of choice: Choice) async -> Pack? {
        guard case .online(let item) = choice else { return nil }
        if let sample = samples[item.sha256] { return sample }
        let folder = FileManager.default.temporaryDirectory.appending(path: "samples")
        let sample = try? await Pack(folder: Gallery.package(for: item, from: Self.galleryURL).install(into: folder))
        samples[item.sha256] = sample
        return sample
    }

    // MARK: - adding and removing

    /// Takes whatever was dropped or opened and works out what it is.
    func add(_ urls: [URL]) {
        var windows: [URL] = []
        attempt {
            for url in urls {
                switch url.pathExtension.lowercased() {
                case "fletch": try finishAdding(Package(archive: Data(contentsOf: url)))
                case "cape": try finishAdding(CapeImport.package(from: url))
                case "cur", "ani", "inf": windows.append(url)
                default:
                    if (try url.resourceValues(forKeys: [.isDirectoryKey])).isDirectory == true {
                        let names = try FileManager.default.contentsOfDirectory(atPath: url.path)
                        if names.contains(Package.manifestName) {
                            try finishAdding(Package(folder: url))
                        } else {
                            windows.append(url)
                        }
                    } else {
                        picture = try PictureDraft(url)
                    }
                }
            }
            if !windows.isEmpty { try finishAdding(WindowsImport.package(from: windows)) }
        }
    }

    func add(_ draft: PictureDraft) {
        attempt {
            try finishAdding(draft.package())
            picture = nil
        }
    }

    func canRemove(_ folder: URL) -> Bool { library.canRemove(folder) }

    func remove(_ pack: Pack) {
        if activePackID == pack.id { use(.system) }
        attempt { try library.remove(pack.folder) }
        checksums[pack.id] = nil
        defaults.store(checksums, "checksums")
        reload()
    }

    func export(_ pack: Pack, to url: URL) {
        attempt { try Package(folder: pack.folder).archive().write(to: url) }
    }

    private func finishAdding(_ package: Package) throws {
        let folder = try library.add(package)
        reload()
        // someone who just added something wants to see it
        if let pack = packs.first(where: { $0.id == folder.lastPathComponent }) { use(pack) }
    }

    /// Returns what could not be read.
    @discardableResult
    private func reload() -> [String] {
        let contents = library.load()
        packs = contents.packs
        ArtCache.clear()
        return contents.problems
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }

    // MARK: - first launch

    /// Puts the first cursors on the pointer, so there is nothing left to set up.
    func setUp() {
        guard !defaults.bool(forKey: "isSetUp") else { return }
        defaults.set(true, forKey: "isSetUp")
        if activePackID == nil, let pack = packs.first { use(pack) }
    }
}

private extension UserDefaults {
    func stored<Value: Decodable>(_ key: String) -> Value? {
        data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func store<Value: Encodable>(_ value: Value?, _ key: String) {
        set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
