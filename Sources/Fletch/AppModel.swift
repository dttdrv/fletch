import FletchCore
import Observation
import ServiceManagement
import SwiftUI

/// Packs that go together. What the user added comes first, if there is any.
struct Shelf: Identifiable {
    static let categories = ["playful", "minimal", "classic"]

    let id: String
    var choices: [Choice]
}

@MainActor @Observable
final class AppModel {
    static let galleryURL = UserDefaults.standard.string(forKey: "galleryURL").flatMap(URL.init(string:))
        ?? URL(string: "https://raw.githubusercontent.com/dttdrv/fletch/main/gallery")!

    enum Stage { case installing, welcome, ready }

    private struct ChosenSize: Codable { var size: Double, settingsSize: Double }

    var stage = Stage.ready
    var problem: String?
    var picture: PictureDraft?
    var showsSettings = false
    /// What someone is looking for: words, a color or a link.
    var query = "" { didSet { if query != oldValue { search(after: oldValue) } } }
    private(set) var found: [Shelf] = []
    var shown: [Shelf] { isSearching ? found : shelves }
    /// Something is on its way from a link or a file.
    private(set) var isAdding = false

    private(set) var packs: [Pack] = []
    private(set) var online: [Gallery.Item] = []
    /// The pack that is being downloaded.
    private(set) var busy: String?

    private(set) var activePackID: String?
    private(set) var pointerSize = SystemPointer.size
    private(set) var hasChosenColors = false
    private var loginStatus = SMAppService.mainApp.status
    private var settingsSize = SystemPointer.settingsSize
    /// What was downloaded, to notice when the gallery has something newer.
    private var checksums: [String: String] = [:]
    /// The colors people gave to packs.
    private var colors: [String: String] = [:]
    private var chosenSize: ChosenSize?

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let defaults = UserDefaults.standard
    /// The pictures from this session still have their background.
    @ObservationIgnored private var drafts: [String: PictureDraft] = [:]
    @ObservationIgnored private var adding: Task<Void, Never>?
    @ObservationIgnored private var applying: Task<Void, Never>?
    @ObservationIgnored private var downloading: Task<Void, Never>?

    init(library: Library) {
        self.library = library
        online = library.gallery?.items ?? []
        readChoices()
        problem = reload().first
        refresh()
    }

    private func readChoices() {
        activePackID = defaults.string(forKey: "activePack")
        checksums = defaults.stored("checksums") ?? [:]
        chosenSize = defaults.stored("pointerSize")
        colors = defaults.stored("packColors") ?? [:]
    }

    /// Someone may come back from System Settings, or from another copy of Fletch that is open too. The last choice counts, so this
    /// copy must not put its own back.
    func comeBack() {
        readChoices()
        reload()
        refresh()
    }

    // MARK: - cursors

    /// Every pack there is to choose from. One keeps its place when it is downloaded.
    var shelves: [Shelf] {
        let packs = packs.filter { $0.id == activePackID || !isOutdated($0) }
        let installed = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, $0) })
        let bundled = packs.filter { !canRemove($0.folder) }
        let listed = Set(bundled.map(\.id) + online.map(\.id))
        let gallery = online.filter { item in !bundled.contains { $0.id == item.id } }
        let added = packs.filter { !listed.contains($0.id) }

        let catalog = bundled.map { (category: $0.manifest.category, choice: Choice.installed($0)) }
            + (gallery.filter { $0.isFeatured == true } + gallery.filter { $0.isFeatured != true })
                .map { (category: $0.category, choice: installed[$0.id].map(Choice.installed) ?? .online(painted($0))) }
            + added.map { (category: $0.manifest.category, choice: .installed($0)) }
        let own = catalog.filter { !Shelf.categories.contains($0.category ?? "") }.map(\.choice)
        var shelves = Shelf.categories.map { category in Shelf(id: category, choices: catalog.filter { $0.category == category }.map(\.choice)) }
        shelves[0].choices.insert(.system, at: 0)
        if !own.isEmpty { shelves.insert(Shelf(id: "yours", choices: own), at: 0) }
        return shelves.filter { !$0.choices.isEmpty }
    }

    /// The gallery has changed or dropped this pack since it was downloaded. What someone made or added has no checksum here.
    private func isOutdated(_ pack: Pack) -> Bool {
        guard let checksum = checksums[pack.id], canRemove(pack.folder), !online.isEmpty else { return false }
        return !online.contains { $0.id == pack.id && $0.sha256 == checksum }
    }

    /// Someone may have given the older copy a color.
    private func painted(_ item: Gallery.Item) -> Gallery.Item {
        var item = item
        if item.color != nil { item.paint = colors[item.id] }
        return item
    }

    var count: Int { Set(shelves.flatMap(\.choices).map(\.id)).count - 1 }
    var activePack: Pack? { packs.first { $0.id == activePackID } }
    var activeChoice: Choice { activePack.map(Choice.installed) ?? .system }

    func isActive(_ choice: Choice) -> Bool { choice.id == activeChoice.id }

    func isBusy(_ choice: Choice) -> Bool {
        if case .online(let item) = choice { item.id == busy } else { false }
    }

    func use(_ choice: Choice) {
        stopDownloading()
        switch choice {
        case .system:
            applying?.cancel()
            attempt { try CursorServer.restore() }
            setActive(nil)
        case .installed(let pack):
            use(pack)
            updateActivePack()
        case .online(let item):
            // the older copy does until the newer one is here
            if var older = packs.first(where: { $0.id == item.id }) {
                if older.manifest.color != nil { older.color = item.paint }
                use(older)
            }
            downloadAndUse(item)
        }
    }

    // MARK: - search

    /// A link that was pasted is fetched right away. Typing one ends with Return.
    private func search(after old: String) {
        if link != nil, query.count > old.count + 1 { return addLink() }
        found = link == nil ? results(for: query) : []
    }

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Short enough for a label, also when someone pastes a whole page.
    var queryLabel: String { query.count > 60 ? query.prefix(60) + "…" : query }

    private var link: URL? { Self.link(in: query) }

    private static func link(in text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.wholeMatch(of: /(?i)https?:\/\/[^\s\/]+\.\S+/) != nil else { return nil }
        return URL(string: text)
    }
    var isLink: Bool { link != nil }

    func addLink() {
        guard let link else { return }
        query = ""
        add([link])
    }

    private func results(for query: String) -> [Shelf] {
        let wanted = Self.words(in: query)
        guard let last = wanted.last else { return [] }
        let everything = shelves.flatMap { shelf in
            shelf.choices.map { (choice: $0, name: $0.name.lowercased(), words: Self.words(in: [$0.name, shelf.id, $0.summary ?? "", $0.credit ?? ""].joined(separator: " "))) }
        }
        let color = PointerColor(query)
        let painted = color.map { color in everything.compactMap { $0.choice.painted(color.hex) } } ?? []

        let matches = everything.filter { entry in wanted.allSatisfy { word in entry.name.contains(word) || entry.words.contains { $0.hasPrefix(word) } } }
        // “cat” is a cat before it is Catppuccin, and “pizza” is Pizza before it is Slice Of Pizza
        let whole = matches.filter { $0.words.contains(last) }, begun = matches.filter { !$0.words.contains(last) }
        var cursors = [whole, begun].flatMap { group in
            group.filter { $0.name.contains(last) }.sorted { $0.name.count < $1.name.count } + group.filter { !$0.name.contains(last) }
        }
        if cursors.isEmpty, painted.isEmpty, last.count > 2 {
            // “dessert” is close to “chocolate”
            cursors = everything.compactMap { entry in Meaning.distance(from: last, to: entry.choice.name + ". " + (entry.choice.summary ?? "")).map { (entry, $0) } }
                .sorted { $0.1 < $1.1 }.map(\.0)
        }
        var shown = Set(painted.map(\.id))
        return [Shelf(id: color?.name ?? "", choices: painted),
                Shelf(id: "cursors", choices: cursors.map(\.choice).filter { shown.insert($0.id).inserted })].filter { !$0.choices.isEmpty }
    }

    private static func words(in text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    // MARK: - color

    /// Nil brings the pack's own color back.
    func setColor(_ hex: String?, of pack: Pack) {
        paint(pack.id, hex)
        guard activePackID == pack.id, let pack = activePack else { return }
        // the color picker sends many on the way
        apply(pack, after: .milliseconds(60)) {}
    }

    private func paint(_ id: String, _ hex: String?) {
        colors[id] = hex
        defaults.store(colors, "packColors")
        if let place = packs.firstIndex(where: { $0.id == id }) { packs[place].color = hex }
    }

    // MARK: - keeping it

    private func stopDownloading() {
        downloading?.cancel()
        busy = nil
    }

    private func downloadAndUse(_ item: Gallery.Item) {
        busy = item.id
        downloading = Task {
            // after a cancel it says what is downloading next
            defer { if !Task.isCancelled { busy = nil } }
            do {
                let (package, checksum) = try await download(item)
                try Task.checkCancellation()
                try await install(package)
                checksums[item.id] = checksum
                if let paint = item.paint { colors[item.id] = paint }
                defaults.store(colors, "packColors")
                defaults.store(checksums, "checksums")
                reload()
                try Task.checkCancellation()
                if let pack = packs.first(where: { $0.id == item.id }) { use(pack) }
            } catch {
                // someone who has clicked on another pack meanwhile does not wait for this one
                if !Task.isCancelled, !packs.contains(where: { $0.id == item.id }) { problem = error.localizedDescription }
            }
        }
    }

    /// The gallery can change while the window is open, so a pack that does not arrive is looked up again.
    private func download(_ item: Gallery.Item) async throws -> (Package, checksum: String) {
        do {
            return (try await Gallery.package(for: item, from: Self.galleryURL), item.sha256)
        } catch {
            try Task.checkCancellation()
            await fetchGallery()
            guard let current = online.first(where: { $0.id == item.id }) else { throw FletchError("“\(item.name)” is no longer in the gallery.") }
            guard current.sha256 != item.sha256 else { throw error }
            return (try await Gallery.package(for: current, from: Self.galleryURL), current.sha256)
        }
    }

    /// Without a word if it fails, because the older copy still works.
    private func updateActivePack() {
        guard busy == nil, let pack = activePack, isOutdated(pack), let newer = online.first(where: { $0.id == pack.id }) else { return }
        downloadAndUse(newer)
    }

    /// Waits until the last click has reached the pointer, but not for a server or a file that does not answer.
    func finishChanges() async {
        let (end, continuation) = AsyncStream<Never>.makeStream()
        let limit = Task {
            try await Task.sleep(for: .seconds(10))
            continuation.finish()
        }
        Task {
            await adding?.value
            await downloading?.value
            await applying?.value
            continuation.finish()
        }
        for await _ in end {}
        limit.cancel()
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
        loginStatus = SMAppService.mainApp.status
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
        if pack.color != colors[pack.id] { paint(pack.id, pack.color) }
        setActive(pack.id)
        apply(pack) { self.setActive(nil) }
    }

    private func apply(_ pack: Pack, after delay: Duration = .zero, orElse giveUp: @escaping () -> Void) {
        applying?.cancel()
        let pointerSize = pointerSize
        applying = Task {
            do {
                try await Task.sleep(for: delay)
                let drawn = try await CursorServer.prepare(pack, pointerSize: pointerSize)
                guard !Task.isCancelled else { return }
                try CursorServer.apply(drawn)
            } catch is CancellationError {
            } catch {
                giveUp()
                problem = error.localizedDescription
            }
        }
    }

    private func setActive(_ id: String?) {
        activePackID = id
        defaults.set(id, forKey: "activePack")
        updateLoginItem()
    }

    /// macOS drops custom cursors and the size at logout. Fletch then opens for a moment at the next login, without a window.
    private var needsLogin: Bool { Installation.isInApplications && (activePackID != nil || chosenSize != nil) }

    private func updateLoginItem() {
        let login = SMAppService.mainApp
        switch (login.status, needsLogin) {
        // turned off in System Settings. Only the person at the Mac can allow it again.
        case (.requiresApproval, true), (.enabled, true): break
        case (_, true): attempt { try login.register() }
        case (.enabled, false), (.requiresApproval, false):
            if Installation.isInApplications { attempt { try login.unregister() } }
        case (_, false): break
        }
        loginStatus = login.status
    }

    var isBlockedAtLogin: Bool { needsLogin && loginStatus == .requiresApproval }

    // MARK: - size

    /// Changes the pointer right away, so the slider can be judged with the pointer that drags it.
    func setPointerSize(_ size: Double) {
        SystemPointer.size = size
        pointerSize = size
        chosenSize = ChosenSize(size: size, settingsSize: settingsSize)
    }

    func finishPointerSize() {
        defaults.store(chosenSize, "pointerSize")
        updateLoginItem()
        refresh()
    }

    var hasOwnSize: Bool { chosenSize != nil }

    func useSystemSize() {
        followSettingsSize()
        // a larger pointer can need the pack drawn sharper
        refresh()
    }

    private func followSettingsSize() {
        SystemPointer.size = settingsSize
        pointerSize = SystemPointer.size
        chosenSize = nil
        defaults.store(chosenSize, "pointerSize")
        updateLoginItem()
    }

    // MARK: - gallery

    /// The packs on this Mac and the last list still work without a connection.
    func refreshGallery() async {
        await fetchGallery()
        updateActivePack()
    }

    private func fetchGallery() async {
        guard let gallery = try? await Gallery.fetch(from: Self.galleryURL, keepingIn: library.galleryFile) else { return }
        online = gallery.items
        search(after: query)
    }

    // MARK: - adding and removing

    /// Takes whatever was dropped, opened or linked to and puts it on the pointer. There is nothing to fill in first.
    func add(_ urls: [URL]) {
        add { try await Arrival.read(urls) }
    }

    private func add(_ read: @escaping @Sendable () async throws -> [Arrival]) {
        stopAdding()
        isAdding = true
        adding = Task {
            defer { if !Task.isCancelled { isAdding = false } }
            do {
                let arrivals = try await read()
                try Task.checkCancellation()
                for arrival in arrivals { try await finishAdding(arrival) }
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
        }
    }

    func stopAdding() {
        adding?.cancel()
        isAdding = false
    }

    /// Returns false for ordinary text, which belongs in the search field.
    func paste() -> Bool {
        let board = NSPasteboard.general
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
            add(files)
        } else if let type = board.types?.first(where: { NSImage.imageTypes.contains($0.rawValue) }), let picture = board.data(forType: type),
                  // Word and Numbers add a picture of the text, and browsers add the address of the picture
                  board.string(forType: .string).map({ Self.link(in: $0) != nil }) ?? true {
            add {
                guard !VectorUses.areTooMany(in: picture), let image = NSImage(data: picture) else { throw FletchError("The picture you copied cannot be read.") }
                return [try Arrival(PictureDraft(image, name: "Pasted Picture"))]
            }
        } else {
            return false
        }
        return true
    }

    /// For when no text field is there to take it.
    func searchPastedText() {
        if let text = NSPasteboard.general.string(forType: .string) { query = text }
    }

    func add(_ draft: PictureDraft) {
        picture = nil
        add { [try Arrival(draft)] }
    }

    func edit(_ pack: Pack) { picture = drafts[pack.id] ?? PictureDraft(pack) }

    func canRemove(_ folder: URL) -> Bool { library.canRemove(folder) }

    func remove(_ pack: Pack) {
        if activePackID == pack.id { use(.system) }
        attempt { try library.remove(pack.folder) }
        paint(pack.id, nil)
        checksums[pack.id] = nil
        drafts[pack.id] = nil
        defaults.store(checksums, "checksums")
        reload()
    }

    func export(_ pack: Pack, to url: URL) {
        attempt { try Package(folder: pack.folder).archive().write(to: url) }
    }

    /// Checking and writing a large pack takes a second or more, so the window does not wait for it.
    @discardableResult
    private func install(_ package: Package) async throws -> URL {
        try await Task.detached(priority: .userInitiated) { [library] in try library.add(package) }.value
    }

    private func finishAdding(_ arrival: Arrival) async throws {
        // this came later than a click that is still waiting for its download
        stopDownloading()
        let folder = try await install(arrival.package)
        drafts[folder.lastPathComponent] = arrival.draft
        // it belongs to the person now, also when it replaces one from the gallery
        checksums[folder.lastPathComponent] = nil
        defaults.store(checksums, "checksums")
        reload()
        try Task.checkCancellation()
        // someone who just added something wants to see it
        if let pack = packs.first(where: { $0.id == folder.lastPathComponent }) { use(pack) }
    }

    /// Returns what could not be read.
    @discardableResult
    private func reload() -> [String] {
        let contents = library.load()
        packs = contents.packs.map { pack in
            var pack = pack
            pack.color = pack.manifest.color == nil ? nil : colors[pack.id]
            return pack
        }
        return contents.problems
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = error.localizedDescription }
    }

    // MARK: - first launch

    func start() {
        if Installation.isNeeded { stage = .installing } else if Installation.isInApplications, !defaults.bool(forKey: "isSetUp") { stage = .welcome }
    }

    /// There is nothing left to set up after this.
    func putOnFirstPack() {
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
