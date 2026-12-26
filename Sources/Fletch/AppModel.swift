import FletchCore
import Observation
import ServiceManagement
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case cursors, plugins, discover

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

/// A part of the gallery.
enum Shelf: String, CaseIterable {
    case all, minimal, classic, playful, plugins

    func holds(_ item: Gallery.Item) -> Bool {
        switch self {
        case .all: true
        case .plugins: item.kind == .plugin
        case .minimal, .classic, .playful: item.kind == .pack && item.category == rawValue
        }
    }
}

@MainActor @Observable
final class AppModel {
    static let galleryURL = UserDefaults.standard.string(forKey: "galleryURL").flatMap(URL.init(string:))
        ?? URL(string: "https://raw.githubusercontent.com/dttdrv/fletch/main/gallery")!

    private struct ChosenSize: Codable { var size: Double, settingsSize: Double }

    var page = Page.cursors
    var shelf = Shelf.all
    var isSearching = false
    var problem: String?
    var picture: PictureDraft?

    private(set) var packs: [Pack] = []
    private(set) var plugins: [Plugin] = []
    private(set) var online: [Gallery.Item] = []
    private(set) var galleryProblem: String?
    private(set) var busy: Set<String> = []

    private(set) var activePackID: String?
    private(set) var enabledPlugins: Set<String>
    private(set) var pointerSize = SystemPointer.size
    private var settingsSize = SystemPointer.settingsSize
    private var pluginSettings: [String: [String: Plugin.SettingValue]]
    /// What was downloaded, to notice when the gallery has something newer.
    private var checksums: [String: String]

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let host = PluginHost()
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var chosenSize: ChosenSize?
    @ObservationIgnored private var drawnFor = 0.0
    @ObservationIgnored private var settingsColors = SystemPointer.settingsColors
    @ObservationIgnored private var applying: Task<Void, Never>?

    init(library: Library) {
        self.library = library
        activePackID = defaults.string(forKey: "activePack")
        enabledPlugins = Set(defaults.stringArray(forKey: "enabledPlugins") ?? [])
        pluginSettings = defaults.stored("pluginSettings") ?? [:]
        checksums = defaults.stored("checksums") ?? [:]
        chosenSize = defaults.stored("pointerSize")
        problem = reload().first
        updatePlugins()
        refresh()
    }

    // MARK: - cursors

    var choices: [Choice] { [.system] + packs.map(Choice.installed) }
    var activePack: Pack? { packs.first { $0.id == activePackID } }
    var activeChoice: Choice { activePack.map(Choice.installed) ?? .system }

    func isActive(_ choice: Choice) -> Bool { choice.id == activeChoice.id }

    func use(_ choice: Choice) {
        switch choice {
        case .system:
            applying?.cancel()
            attempt { try CursorServer.restore() }
            setActive(nil)
        case .installed(let pack):
            use(pack)
        case .online(let item):
            Task {
                guard await download(item), let pack = packs.first(where: { $0.id == item.id }) else { return }
                use(pack)
            }
        }
    }

    /// Follows System Settings and puts the pack back when macOS has dropped it, as it does at login.
    func refresh() {
        settingsSize = SystemPointer.settingsSize
        if let chosenSize {
            // someone who moves the slider in System Settings wants that size
            if abs(chosenSize.settingsSize - settingsSize) > 0.001 { followSettingsSize() }
            else if abs(SystemPointer.size - chosenSize.size) > 0.001 { SystemPointer.size = chosenSize.size }
        }
        pointerSize = SystemPointer.size

        let colors = SystemPointer.settingsColors
        if colors != settingsColors {
            settingsColors = colors
            retint()
        }
        guard let pack = activePack else { return }
        let isApplied = (try? CursorServer.isApplied(pack)) ?? false
        if !isApplied || drawnFor < CursorServer.density(pointerSize: pointerSize) { apply(pack) }
    }

    private func use(_ pack: Pack) {
        setActive(pack.id)
        apply(pack)
    }

    private func apply(_ pack: Pack) {
        applying?.cancel()
        let pointerSize = pointerSize
        drawnFor = CursorServer.density(pointerSize: pointerSize)
        applying = Task {
            do {
                let drawn = try await Task.detached(priority: .userInitiated) { try CursorServer.prepare(pack, pointerSize: pointerSize) }.value
                guard !Task.isCancelled else { return }
                try CursorServer.apply(drawn)
            } catch {
                setActive(nil)
                problem = error.localizedDescription
            }
        }
    }

    private func setActive(_ id: String?) {
        activePackID = id
        defaults.set(id, forKey: "activePack")
    }

    // MARK: - size and colours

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

    /// Two-colour packs take the pointer colours from System Settings, if someone changed them there.
    private func retint() {
        for index in packs.indices { packs[index].tint = settingsColors }
    }

    // MARK: - plugins

    func setPlugin(_ id: String, enabled: Bool) {
        if enabled { enabledPlugins.insert(id) } else { enabledPlugins.remove(id) }
        defaults.set(enabledPlugins.sorted(), forKey: "enabledPlugins")
        updatePlugins()
    }

    /// Downloads it first if it is not on this Mac yet, or if there is a newer one.
    func setPlugin(_ item: Gallery.Item, enabled: Bool) {
        guard enabled, availability(of: item) != .installed else { return setPlugin(item.id, enabled: enabled) }
        Task {
            await download(item)
            // the older copy still works without a connection
            if availability(of: item) != .missing { setPlugin(item.id, enabled: true) }
        }
    }

    func settings(for plugin: Plugin.Manifest) -> [String: Plugin.SettingValue] {
        plugin.defaults.merging(pluginSettings[plugin.id] ?? [:]) { _, chosen in chosen }
    }

    func set(_ value: Plugin.SettingValue, for key: String, in plugin: Plugin.Manifest) {
        pluginSettings[plugin.id, default: [:]][key] = value
        settingsChanged(plugin)
    }

    func resetSettings(of plugin: Plugin.Manifest) {
        pluginSettings[plugin.id] = nil
        settingsChanged(plugin)
    }

    private func settingsChanged(_ plugin: Plugin.Manifest) {
        defaults.store(pluginSettings, "pluginSettings")
        attempt { try host.update(plugin.id, settings: settings(for: plugin)) }
    }

    private func updatePlugins() {
        for id in host.runningIDs.subtracting(enabledPlugins) { host.stop(id) }
        attempt {
            for plugin in plugins where enabledPlugins.contains(plugin.id) { try host.start(plugin, settings: settings(for: plugin.manifest)) }
        }
    }

    // MARK: - gallery

    enum Availability { case missing, outdated, installed }

    /// The gallery without what came with the app, which is on the other pages already.
    var newOnline: [Gallery.Item] {
        let bundled = Set(packs.filter { !canRemove($0.folder) }.map(\.id) + plugins.filter { !canRemove($0.folder) }.map(\.id))
        return online.filter { !bundled.contains($0.id) }
    }

    func discover(_ shelf: Shelf) {
        self.shelf = shelf
        page = .discover
    }

    func availability(of item: Gallery.Item) -> Availability {
        let isInstalled = switch item.kind {
        case .pack: packs.contains { $0.id == item.id }
        case .plugin: plugins.contains { $0.id == item.id }
        }
        guard isInstalled else { return .missing }
        return checksums[item.id].map { $0 == item.sha256 } ?? true ? .installed : .outdated
    }

    func refreshGallery() async {
        do {
            online = try await Gallery.fetch(from: Self.galleryURL).items
            galleryProblem = nil
        } catch {
            galleryProblem = error.localizedDescription
        }
    }

    @discardableResult
    func download(_ item: Gallery.Item) async -> Bool {
        guard busy.insert(item.id).inserted else { return false }
        defer { busy.remove(item.id) }
        do {
            try library.add(await Gallery.package(for: item, from: Self.galleryURL))
            checksums[item.id] = item.sha256
            defaults.store(checksums, "checksums")
            if item.kind == .plugin { host.stop(item.id) }
            reload()
            updatePlugins()
            if item.id == activePackID, let pack = activePack { apply(pack) }
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }

    /// All the cursors of an online pack, to look at before adding it.
    func sample(of item: Gallery.Item) async -> Pack? {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samples")
        return try? await Pack(folder: Gallery.package(for: item, from: Self.galleryURL).install(into: folder))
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
                        if names.contains("pack.json") || names.contains("plugin.json") {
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
        remove(folder: pack.folder, id: pack.id)
    }

    func remove(_ plugin: Plugin) {
        setPlugin(plugin.id, enabled: false)
        remove(folder: plugin.folder, id: plugin.id)
    }

    func export(_ pack: Pack, to url: URL) {
        attempt { try Package(folder: pack.folder).archive().write(to: url) }
    }

    private func remove(folder: URL, id: String) {
        attempt { try library.remove(folder) }
        checksums[id] = nil
        defaults.store(checksums, "checksums")
        reload()
    }

    private func finishAdding(_ package: Package) throws {
        let folder = try library.add(package)
        reload()
        // someone who just added something wants to see it
        switch package.kind {
        case .pack:
            page = .cursors
            if let pack = packs.first(where: { $0.id == folder.lastPathComponent }) { use(pack) }
        case .plugin:
            page = .plugins
            setPlugin(folder.lastPathComponent, enabled: true)
        }
    }

    /// Returns what could not be read.
    @discardableResult
    private func reload() -> [String] {
        let contents = library.load()
        packs = contents.packs
        plugins = contents.plugins
        retint()
        ArtCache.clear()
        return contents.problems
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }

    // MARK: - first launch

    /// Puts the first cursors on the pointer and keeps them there after a restart, so there is nothing left to set up.
    func setUp() {
        guard !defaults.bool(forKey: "isSetUp") else { return }
        defaults.set(true, forKey: "isSetUp")
        if activePackID == nil, let pack = packs.first { use(pack) }
        opensAtLogin = true
    }

    // MARK: - open at login

    var opensAtLogin: Bool {
        get {
            access(keyPath: \.opensAtLogin)
            return SMAppService.mainApp.status == .enabled
        }
        set {
            withMutation(keyPath: \.opensAtLogin) {
                attempt { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            }
        }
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
