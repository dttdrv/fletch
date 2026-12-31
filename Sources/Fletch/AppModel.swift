import FletchCore
import Observation
import OSLog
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
    var shown: [Shelf] { isSearching ? found : arranged }

    enum GalleryOrder: String { case category, name, installed }
    var galleryOrder: GalleryOrder {
        didSet {
            defaults.set(galleryOrder.rawValue, forKey: "galleryOrder")
            arrange()
        }
    }
    /// Something is on its way from a link or a file.
    private(set) var isAdding = false

    private(set) var packs: [Pack] = []
    private(set) var online: [Gallery.Item] = []
    /// The pack that is being downloaded.
    private(set) var busy: String?

    private(set) var rules: [AppRule] = []
    @ObservationIgnored private var frontApp: String?
    @ObservationIgnored private var libraryDate: Date?
    private static let log = Logger(subsystem: "dev.fletch.app", category: "Pointer")
    @ObservationIgnored private let prepared = NSCache<NSString, PreparedPack>()

    private final class PreparedPack {
        let value: CursorServer.Prepared
        init(_ value: CursorServer.Prepared) { self.value = value }
    }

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
        prepared.totalCostLimit = 32 << 20
        galleryOrder = GalleryOrder(rawValue: defaults.string(forKey: "galleryOrder") ?? "") ?? .category
        rules = defaults.stored("appRules") ?? []
        frontApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        online = library.gallery?.items ?? []
        readChoices()
        problem = reload().first
        if !rules.isEmpty { switchPointer() }
        refresh()
    }

    private func readChoices() {
        let current = defaults.string(forKey: "activePack")
        if current != activePackID { activePackID = current }
        checksums = defaults.stored("checksums") ?? [:]
        chosenSize = defaults.stored("pointerSize")
        colors = defaults.stored("packColors") ?? [:]
    }

    /// Someone may come back from System Settings, or from another copy of Fletch that is open too. The last choice counts, so this
    /// copy must not put its own back.
    func comeBack() {
        let previous = activePackID, oldColors = colors, oldChecksums = checksums
        readChoices()
        if libraryDate != library.packsChanged || oldColors != colors || oldChecksums != checksums || previous != activePackID {
            reload()
        }
        activate(Bundle.main.bundleIdentifier)
        refresh()
    }

    // MARK: - cursors

    /// Every pack there is to choose from. One keeps its place when it is downloaded.
    // search always uses the original category names and ranking
    private var shelves: [Shelf] = []
    private var arranged: [Shelf] = []

    private func arrange() {
        guard galleryOrder != .category else { arranged = shelves; return }
        let choices = shelves.flatMap(\.choices).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if galleryOrder == .name {
            arranged = [Shelf(id: "all cursors", choices: choices)]
            return
        }
        var installed: [Choice] = [.system], available: [Choice] = []
        for choice in choices {
            switch choice {
            case .system: break
            case .installed: installed.append(choice)
            case .online: available.append(choice)
            }
        }
        arranged = [Shelf(id: "installed", choices: installed)]
        if !available.isEmpty { arranged.append(Shelf(id: "gallery", choices: available)) }
    }

    private func rebuildShelves() {
        let packs = packs.filter { $0.id == activePackID || !isOutdated($0) }
        let installed = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, $0) })
        let bundled = packs.filter { !canRemove($0.folder) }
        let bundledIDs = Set(bundled.map(\.id))
        let listed = bundledIDs.union(online.map(\.id))
        let gallery = online.filter { !bundledIDs.contains($0.id) }
        let added = packs.filter { !listed.contains($0.id) }

        let catalog = bundled.map { (category: $0.manifest.category, choice: Choice.installed($0)) }
            + (gallery.filter { $0.isFeatured == true } + gallery.filter { $0.isFeatured != true })
                .map { (category: $0.category, choice: installed[$0.id].map(Choice.installed) ?? .online(painted($0))) }
            + added.map { (category: $0.manifest.category, choice: .installed($0)) }
        let own = catalog.filter { !Shelf.categories.contains($0.category ?? "") }.map(\.choice)
        var shelves = Shelf.categories.map { category in Shelf(id: category, choices: catalog.filter { $0.category == category }.map(\.choice)) }
        shelves[0].choices.insert(.system, at: 0)
        if !own.isEmpty { shelves.insert(Shelf(id: "yours", choices: own), at: 0) }
        self.shelves = shelves.filter { !$0.choices.isEmpty }
        arrange()
        rebuildSearch()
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

    func isBusy(_ choice: Choice) -> Bool {
        if case .online(let item) = choice { item.id == busy } else { false }
    }

    func use(_ choice: Choice) {
        stopDownloading()
        switch choice {
        case .system:
            setActive(nil)
            switchPointer()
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

    private struct SearchEntry {
        let choice: Choice
        let name: String
        let words: [String]
    }

    private struct RelatedSearch {
        let task: Task<Void, Never>
        var submitted = false
    }

    @ObservationIgnored private var searchIndex: [SearchEntry]?
    private var related: RelatedSearch?
    var isFindingRelated: Bool { related != nil }

    private func entries() -> [SearchEntry] {
        if let searchIndex { return searchIndex }
        let entries = shelves.flatMap { shelf in
            shelf.choices.map { choice in
                let text = [choice.name, shelf.id, choice.summary ?? "", choice.credit ?? ""].joined(separator: " ")
                return SearchEntry(choice: choice, name: choice.name.lowercased(), words: Self.words(in: text))
            }
        }
        searchIndex = entries
        return entries
    }

    private func rebuildSearch() {
        searchIndex = nil
        guard isSearching else { return }
        let submitted = related?.submitted == true
        search(after: query)
        if submitted { useFirstResult() }
    }

    /// Return can arrive while the Mac is still looking up the word.
    func useFirstResult() {
        if let first = found.first?.choices.first { use(first) }
        else { related?.submitted = true }
    }

    private func finishSearch() async {
        while let related, related.submitted { await related.task.value }
    }

    /// A link that was pasted is fetched right away. Typing one ends with Return.
    private func search(after old: String) {
        related?.task.cancel()
        related = nil
        if link != nil {
            if query.count > old.count + 1 { return addLink() }
            found = []
        } else {
            found = results(for: query)
        }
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
        let everything = entries()
        let color = PointerColor(query)
        let painted = color.map { color in everything.compactMap { $0.choice.painted(color.hex) } } ?? []

        let matches = everything.filter { entry in wanted.allSatisfy { word in entry.name.contains(word) || entry.words.contains { $0.hasPrefix(word) } } }
        // “cat” is a cat before it is Catppuccin, and “pizza” is Pizza before it is Slice Of Pizza
        let whole = matches.filter { $0.words.contains(last) }, begun = matches.filter { !$0.words.contains(last) }
        let cursors = [whole, begun].flatMap { group in
            group.filter { $0.name.contains(last) }.sorted { $0.name.count < $1.name.count } + group.filter { !$0.name.contains(last) }
        }
        if cursors.isEmpty, painted.isEmpty, last.count > 2 {
            // “dessert” is close to “chocolate”
            related = RelatedSearch(task: Task { [weak self] in
                let texts = everything.map { $0.choice.name + ". " + ($0.choice.summary ?? "") }
                let matches = await Meaning.shared.matches(for: last, in: texts)
                guard !Task.isCancelled, let self else { return }
                let submitted = self.related?.submitted == true
                self.related = nil
                guard !matches.isEmpty else { return }
                self.found = Self.resultShelves(matches.map { everything[$0].choice })
                if submitted { self.useFirstResult() }
            })
            return []
        }
        return Self.resultShelves(cursors.map(\.choice), painted: painted, color: color)
    }

    private static func resultShelves(_ cursors: [Choice], painted: [Choice] = [], color: PointerColor? = nil) -> [Shelf] {
        var shown = Set(painted.map(\.id))
        return [Shelf(id: color?.name ?? "", choices: painted),
                Shelf(id: "cursors", choices: cursors.filter { shown.insert($0.id).inserted })].filter { !$0.choices.isEmpty }
    }

    private static func words(in text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    // MARK: - color

    /// Nil brings the pack's own color back.
    func setColor(_ hex: String?, of pack: Pack) {
        guard colors[pack.id] != hex else { return }
        paint(pack.id, hex)
        rebuildShelves()
        guard activePackID == pack.id else { return }
        // the color picker sends many on the way
        switchPointer(after: .milliseconds(60))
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
            await finishSearch()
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
        guard let pack = effectivePack else { return }
        guard applying == nil else { return }
        if !CursorServer.isApplied(pack, pointerSize: pointerSize) {
            // the choice stays even if it fails now, for example right after login
            switchPointer()
        }
    }

    // MARK: - app switching

    private var rule: AppRule? { rules.first { $0.id == frontApp } }

    private var effectivePack: Pack? {
        guard let rule else { return activePack }
        guard let id = rule.packID else { return nil }
        return packs.first { $0.id == id } ?? activePack
    }

    func setRule(_ rule: AppRule) {
        if let index = rules.firstIndex(where: { $0.id == rule.id }) { rules[index] = rule }
        else { rules.append(rule) }
        saveRules()
    }

    func removeRule(_ rule: AppRule) {
        rules.removeAll { $0.id == rule.id }
        saveRules()
    }

    private func saveRules() {
        defaults.store(rules, "appRules")
        updateLoginItem()
        if rules.isEmpty { prepared.removeAllObjects() }
        if frontApp != Bundle.main.bundleIdentifier { switchPointer() }
    }

    func activate(_ bundleID: String?) {
        guard bundleID != frontApp else { return }
        let previous = effectivePack?.id
        frontApp = bundleID
        if previous != effectivePack?.id { switchPointer() }
    }

    private func use(_ pack: Pack) {
        if pack.color != colors[pack.id] {
            paint(pack.id, pack.color)
            rebuildShelves()
        }
        setActive(pack.id)
        switchPointer()
    }

    private func switchPointer(after delay: Duration = .zero) {
        applying?.cancel()
        applying = nil
        guard let pack = effectivePack else {
            attempt { try CursorServer.restore() }
            return
        }
        let pointerSize = pointerSize
        let key = "\(Choice.installed(pack).artID)|\(CursorServer.density(pointerSize: pointerSize))|\(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)" as NSString
        let isOverride = rule != nil
        applying = Task {
            defer { if !Task.isCancelled { applying = nil } }
            do {
                if delay != .zero { try await Task.sleep(for: delay) }
                try Task.checkCancellation()
                let drawn: CursorServer.Prepared
                if let cached = prepared.object(forKey: key) {
                    drawn = cached.value
                } else {
                    drawn = try await CursorServer.prepare(pack, pointerSize: pointerSize)
                    try Task.checkCancellation()
                    if !rules.isEmpty { prepared.setObject(PreparedPack(drawn), forKey: key, cost: drawn.byteCount) }
                }
                try CursorServer.apply(drawn)
                if !rules.isEmpty {
                    Self.log.notice("Verified cursor registrations for \(isOverride ? "app" : "global", privacy: .public) pack")
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isOverride {
                    frontApp = nil
                    switchPointer()
                } else {
                    attempt { try CursorServer.restore() }
                }
                problem = error.localizedDescription
            }
        }
    }

    private func setActive(_ id: String?) {
        let previous = activePack
        activePackID = id
        defaults.set(id, forKey: "activePack")
        if previous.map(isOutdated) == true || activePack.map(isOutdated) == true { rebuildShelves() }
        updateLoginItem()
    }

    /// macOS drops custom cursors and the size at logout. Fletch then opens for a moment at the next login, without a window.
    private var needsLogin: Bool { Installation.isInApplications && (activePackID != nil || chosenSize != nil || !rules.isEmpty) }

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
        rebuildShelves()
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
        do { try library.remove(pack.folder) } catch {
            problem = error.localizedDescription
            return
        }
        if rules.contains(where: { $0.packID == pack.id }) {
            rules.removeAll { $0.packID == pack.id }
            saveRules()
        }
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
        libraryDate = library.packsChanged
        let contents = library.load()
        packs = contents.packs.map { pack in
            var pack = pack
            pack.color = pack.manifest.color == nil ? nil : colors[pack.id]
            return pack
        }
        rebuildShelves()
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
