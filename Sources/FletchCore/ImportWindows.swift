import Foundation
import ImageIO

/// Turns Windows `.cur` and `.ani` files into a pack.
public enum WindowsImport {
    private static let maximumBytes = 64 << 20
    private static let maximumEntries = 5000
    /// Windows shows every cursor at this size, whatever the size of its images.
    private static let points = 32.0

    /// Files that belong together: one folder, or everything dropped loose.
    private struct Source {
        let name: String?
        var cursors: [URL] = []
        var schemes: [URL] = []
    }

    private struct Plan {
        /// Best file first.
        var roles: [CursorRole: [URL]] = [:]
        /// Files whose name says nothing.
        var unnamed: [URL] = []
        var name: String?
        var author: String?
    }

    public static func package(from urls: [URL]) throws -> Package {
        let plans = try sources(in: urls).filter { !$0.cursors.isEmpty }.map { ($0, plan(for: $0)) }
        // a download often holds the same set in several sizes or colours. ties go to the first, which is the outermost
        guard let best = plans.map(\.1.roles.count).max(), let (source, plan) = plans.first(where: { $0.1.roles.count == best }) else {
            throw FletchError("There are no Windows cursors here. Their names end in .cur or .ani.")
        }

        var pack = ImportedPack(name: "", author: plan.author, summary: "Imported from Windows cursors.")
        var refused: [String: FletchError] = [:]
        func add(_ candidates: [URL], as role: CursorRole) -> URL? {
            for url in candidates {
                do {
                    try self.add(WindowsCursor(ImportedPack.read(url, maximumBytes: maximumBytes)), as: role, to: &pack)
                    return url
                } catch {
                    let name = url.lastPathComponent
                    refused[name] = error as? FletchError ?? FletchError("“\(name)” is damaged or is not a Windows cursor.")
                }
            }
            return nil
        }

        guard let arrow = add(plan.roles[.arrow] ?? guesses(for: source, plan), as: .arrow) else {
            guard refused.count == 1, let reason = refused.values.first else {
                throw FletchError("These files are damaged or are not Windows cursors.")
            }
            throw reason
        }
        for role in CursorRole.allCases where role != .arrow { _ = add(plan.roles[role] ?? [], as: role) }

        pack.name = plan.name ?? source.name ?? looseName(source.cursors, arrow: arrow)
        if !refused.isEmpty { pack.summary += " Left out because of damage: \(refused.keys.sorted().joined(separator: ", "))." }
        return try pack.package()
    }

    private static func add(_ cursor: WindowsCursor, as role: CursorRole, to pack: inout ImportedPack) throws {
        let first = try cursor.picture(cursor.loop.frames[0])
        let scale = points / Double(max(first.image.width, first.image.height))
        try pack.add(role, loop: cursor.loop,
                     size: CGSize(width: Double(first.image.width) * scale, height: Double(first.image.height) * scale),
                     hotspot: CGPoint(x: first.hotspot.x * scale, y: first.hotspot.y * scale)) { try cursor.picture($0).image }
    }

    // MARK: finding files

    private static func sources(in urls: [URL]) throws -> [Source] {
        let manager = FileManager.default
        var loose = Source(name: nil)
        var folders: [Source] = []
        for url in urls.map({ $0.resolvingSymlinksInPath() }) {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                collect(url, into: &loose)
                continue
            }
            var found: [String: Source] = [:]
            var count = 0
            let walk = manager.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
            while let file = walk?.nextObject() as? URL {
                count += 1
                guard count <= maximumEntries else {
                    throw FletchError("“\(url.lastPathComponent)” holds too many files. Choose the folder with the cursors in it.")
                }
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
                let folder = file.deletingLastPathComponent()
                let isTop = folder.resolvingSymlinksInPath().path == url.path
                let name = url.lastPathComponent + (isTop ? "" : " \(folder.lastPathComponent)")
                collect(file, into: &found[folder.path, default: Source(name: name)])
            }
            let depth = { (path: String) in path.count { $0 == "/" } }
            let paths = found.keys.sorted { (depth($0), $0) < (depth($1), $1) }
            let schemes = found.values.flatMap(\.schemes)
            let isOnlySet = found.values.count { !$0.cursors.isEmpty } == 1
            for var source in paths.compactMap({ found[$0] }) {
                // the .inf often sits one folder above the cursors
                if source.schemes.isEmpty { source.schemes = schemes }
                folders.append(isOnlySet
                    ? Source(name: url.lastPathComponent, cursors: source.cursors, schemes: source.schemes) : source)
            }
        }
        return [loose] + folders
    }

    private static func collect(_ url: URL, into source: inout Source) {
        switch url.pathExtension.lowercased() {
        case "cur", "ani": source.cursors.append(url)
        case "inf": source.schemes.append(url)
        default: break
        }
    }

    private static func looseName(_ files: [URL], arrow: URL) -> String {
        let manager = FileManager.default
        let shared: [FileManager.SearchPathDirectory] = [.downloadsDirectory, .desktopDirectory, .documentDirectory]
        let places = shared.flatMap { manager.urls(for: $0, in: .userDomainMask) } + [manager.homeDirectoryForCurrentUser]
        let parents = Set(files.map { $0.deletingLastPathComponent().path })
        // "Downloads" says nothing about the cursors
        guard files.count > 1, parents.count == 1, let parent = parents.first, !places.contains(where: { $0.path == parent }) else {
            return arrow.deletingPathExtension().lastPathComponent
        }
        return URL(filePath: parent).lastPathComponent
    }

    // MARK: matching files to roles

    private static func plan(for source: Source) -> Plan {
        let files = source.cursors.sorted {
            ($0.lastPathComponent.count, $0.lastPathComponent) < ($1.lastPathComponent.count, $1.lastPathComponent)
        }
        let byName = Dictionary(files.map { ($0.lastPathComponent.lowercased(), $0) }) { first, _ in first }
        let schemes = source.schemes.prefix(20).compactMap { url in
            (try? ImportedPack.read(url, maximumBytes: CursorScheme.maximumBytes)).map { CursorScheme($0, files: Set(byName.keys)) }
        }
        let scheme = schemes.max { $0.known.count < $1.known.count }.flatMap { $0.known.isEmpty ? nil : $0 }

        var plan = Plan(name: scheme?.name, author: scheme?.author)
        for (role, file) in scheme?.roles ?? [:] { plan.roles[role] = byName[file].map { [$0] } }

        let words = files.map { CursorName.words(in: $0.deletingPathExtension().lastPathComponent) }
        // words in every name are the name of the set, not of the cursor
        let shared = files.count > 1 ? words.dropFirst().reduce(Set(words[0])) { $0.intersection($1) } : []
        var named: [CursorRole: [URL]] = [:]
        for (file, words) in zip(files, words) where scheme?.known.contains(file.lastPathComponent.lowercased()) != true {
            let own = words.filter { !shared.contains($0) }.joined(separator: " ")
            switch CursorName.meaning(of: own) ?? CursorName.meaning(of: words.joined(separator: " ")) {
            case .role(let role): named[role, default: []].append(file)
            case .noMacRole: break
            case nil: plan.unnamed.append(file)
            }
        }
        // Windows' own sets call the background cursor "wait" and the blocking one "busy"
        if named[.busy] == nil, plan.roles[.busy] == nil, let both = named[.wait] {
            let isBusy = { (url: URL) in url.lastPathComponent.lowercased().contains("busy") }
            let blocking = both.filter(isBusy), background = both.filter { !isBusy($0) }
            if !blocking.isEmpty, !background.isEmpty { named[.wait] = blocking; named[.busy] = background }
        }
        plan.roles.merge(named) { scheme, _ in scheme }
        return plan
    }

    /// Without a clear arrow: unclear names first, then whatever clicks near its top left corner like an arrow does.
    private static func guesses(for source: Source, _ plan: Plan) -> [URL] {
        let ranked = source.cursors.map { url in
            let cursor = try? WindowsCursor(ImportedPack.read(url, maximumBytes: maximumBytes))
            let picture = cursor.flatMap { try? $0.picture($0.loop.frames[0]) }
            let clicksTopLeft = picture.map {
                $0.hotspot.x * 3 < Double($0.image.width) && $0.hotspot.y * 3 < Double($0.image.height)
            } ?? false
            let rank = (plan.unnamed.contains(url) ? 0 : 4) + (clicksTopLeft ? 0 : 2) + (cursor?.loop.frames.count == 1 ? 0 : 1)
            return (rank, url.lastPathComponent, url)
        }
        return ranked.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }
}

// MARK: - names

private enum CursorName {
    enum Meaning {
        case role(CursorRole)
        /// Windows has it, macOS does not: handwriting, alternate select, location and person.
        case noMacRole
    }

    /// Tried in order, so the general words come last. Digits are separate words here.
    private static let patterns: [(String, Meaning)] = [
        (#"zoom ?in"#, .role(.zoomIn)),
        (#"zoom ?out"#, .role(.zoomOut)),
        (#"vert(ical)? ?text"#, .role(.verticalText)),
        (#"\b(size ?)?(nw ?se|se ?nw)|(diag|dgn)\D*0?1\b|f ?diag|^size 2\b"#, .role(.resizeNWSE)),
        (#"\b(size ?)?(ne ?sw|sw ?ne)|(diag|dgn)\D*0?2\b|b ?diag|^size 1\b"#, .role(.resizeNESW)),
        (#"diag|dgn"#, .role(.resizeNWSE)),
        (#"\bvert|\b(size ?)?(ns|sn)\b|size ?ver|up ?down|row ?resize|^size 4\b"#, .role(.resizeY)),
        (#"horz|horiz|\b(size ?)?(we|ew)\b|size ?hor|left ?right|col ?resize|^size 3\b"#, .role(.resizeX)),
        (#"hand ?writ|\b(nw ?)?pen\b|pencil|alternat|\balt\b|\bup\b|up ?arrow|\blocation|\bpin\b|\bperson"#, .noMacRole),
        (#"cross|precis"#, .role(.crosshair)),
        (#"\bmove|size ?all|all ?scroll|fleur"#, .role(.move)),
        (#"unavail|not ?allow|\bno\b(?! \d)|no ?drop|forbid|prohibit"#, .role(.notAllowed)),
        (#"help|question"#, .role(.help)),
        (#"\bwork|app ?start|background|progress"#, .role(.busy)),
        (#"busy|\bwait|hourglass|loading"#, .role(.wait)),
        (#"context ?menu"#, .role(.contextMenu)),
        (#"\balias\b|shortcut"#, .role(.alias)),
        (#"grabbing|closed ?hand|dragging"#, .role(.grabbing)),
        (#"\bgrab\b|open ?hand"#, .role(.grab)),
        (#"text|i ?beam|\bbeam\b"#, .role(.text)),
        (#"link|\bhand"#, .role(.link)),
        (#"arrow|normal|default|pointer|standard"#, .role(.arrow)),
    ]

    static func words(in name: String) -> [String] {
        name.replacing(/([a-z])([A-Z])/) { "\($0.1) \($0.2)" }
            .replacing(/([A-Za-z])([0-9])/) { "\($0.1) \($0.2)" }
            .replacing(/([0-9])([A-Za-z])/) { "\($0.1) \($0.2)" }
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    static func meaning(of words: String) -> Meaning? {
        patterns.first { words.range(of: $0.0, options: .regularExpression) != nil }?.1
    }
}

// MARK: - install.inf

/// The part of a Windows setup file that says which cursor is which.
private struct CursorScheme {
    static let maximumBytes = 256 << 10
    private static let longestString = 260

    /// Registry names, in the order a scheme lists its files.
    private static let order: [(name: String, role: CursorRole?)] = [
        ("arrow", .arrow), ("help", .help), ("appstarting", .busy), ("wait", .wait), ("crosshair", .crosshair), ("ibeam", .text),
        ("nwpen", nil), ("no", .notAllowed), ("sizens", .resizeY), ("sizewe", .resizeX), ("sizenwse", .resizeNWSE),
        ("sizenesw", .resizeNESW), ("sizeall", .move), ("uparrow", nil), ("hand", .link), ("pin", nil), ("person", nil),
    ]

    private(set) var name: String?
    private(set) var author: String?
    /// File names in lowercase.
    private(set) var roles: [CursorRole: String] = [:]
    /// Every file the scheme names, including those macOS has no use for.
    private(set) var known: Set<String> = []

    private var strings: [String: String] = [:]

    /// `files` are the cursors that exist, in lowercase.
    init(_ data: Data, files: Set<String>) {
        var decoded: NSString?
        _ = NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &decoded, usedLossyConversion: nil)
        let text = (decoded as String? ?? String(decoding: data, as: UTF8.self)).replacing(/\\[ \t]*\r?\n/, with: "")

        var section = ""
        var lines: [[String]] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let line = Self.withoutComment(line).trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                section = line.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")).lowercased()
            } else if section == "strings" || section == "version", let equals = line.firstIndex(of: "=") {
                let key = line[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
                let value = Self.fields(String(line[line.index(after: equals)...])).joined(separator: ",")
                if section == "strings" { strings[key] = String(value.prefix(Self.longestString)) }
                if section == "version", key == "provider" { author = value }
            } else {
                lines.append(Self.fields(line))
            }
        }
        author = author.map(expand).flatMap { $0.contains("%") ? nil : $0 }

        // HKCU, key, value name, flags, value
        let entries = lines.filter { $0.count > 4 }.map { fields in
            (key: expand(fields[1]).lowercased(), name: expand(fields[2]), value: fields[4...].joined(separator: ","))
        }
        let schemes = entries.filter { $0.key == #"control panel\cursors\schemes"# }.map { entry in
            (name: entry.name, files: entry.value.split(separator: ",", omittingEmptySubsequences: false).map { fileName(String($0)) })
        }
        if let scheme = schemes.max(by: { $0.files.count(where: files.contains) < $1.files.count(where: files.contains) }) {
            name = scheme.name.contains("%") ? nil : scheme.name
            for (file, slot) in zip(scheme.files, Self.order) { assign(file, to: slot.role, files: files) }
        }
        for entry in entries where entry.key == #"control panel\cursors"# {
            guard let slot = Self.order.first(where: { $0.name == entry.name.lowercased() }) else { continue }
            assign(fileName(entry.value), to: slot.role, files: files)
        }
        guard known.isEmpty else { return }
        for (key, value) in strings.sorted(by: { $0.key < $1.key }) {
            // the usual template has "hand" for handwriting next to "link"
            let isPen = key == "hand" && strings["link"] != nil
            switch CursorName.meaning(of: CursorName.words(in: key).joined(separator: " ")) {
            case .role(let role): assign(fileName(value), to: isPen ? nil : role, files: files)
            case .noMacRole: assign(fileName(value), to: nil, files: files)
            case nil: break
            }
        }
    }

    private mutating func assign(_ file: String, to role: CursorRole?, files: Set<String>) {
        guard files.contains(file) else { return }
        known.insert(file)
        if let role, roles[role] == nil { roles[role] = file }
    }

    private func fileName(_ path: String) -> String {
        let last = expand(path).split { $0 == "\\" || $0 == "/" }.last ?? ""
        return last.trimmingCharacters(in: CharacterSet(charactersIn: "\" \t")).lowercased()
    }

    /// Replaces each %name% that [Strings] defines.
    private func expand(_ text: String) -> String {
        let parts = text.components(separatedBy: "%")
        return parts.enumerated().map { index, part in
            guard index % 2 == 1 else { return part }
            guard index < parts.count - 1 else { return "%" + part }
            return strings[part.lowercased()] ?? "%\(part)%"
        }.joined()
    }

    private static func withoutComment(_ line: Substring) -> String {
        var isQuoted = false
        return String(line.prefix { character in
            if character == "\"" { isQuoted.toggle() }
            return character != ";" || isQuoted
        })
    }

    private static func fields(_ line: String) -> [String] {
        var fields = [""]
        var isQuoted = false
        for character in line {
            switch character {
            case "\"": isQuoted.toggle()
            case "," where !isQuoted: fields.append("")
            default: fields[fields.count - 1].append(character)
            }
        }
        return fields.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

// MARK: - .cur and .ani

private struct DamagedFile: Error {}

/// Little-endian reading that fails instead of leaving the file.
private struct Bytes {
    private let raw: ArraySlice<UInt8>

    init(_ data: Data) { raw = [UInt8](data)[...] }
    private init(raw: ArraySlice<UInt8>) { self.raw = raw }

    var count: Int { raw.count }
    var data: Data { Data(raw) }

    /// Only for offsets already known to be inside.
    subscript(offset: Int) -> UInt8 { raw[raw.startIndex + offset] }

    func part(at offset: Int, count: Int) throws -> Bytes {
        guard offset >= 0, count >= 0, offset <= raw.count, count <= raw.count - offset else { throw DamagedFile() }
        return Bytes(raw: raw[(raw.startIndex + offset)..<(raw.startIndex + offset + count)])
    }

    func u16(_ offset: Int) throws -> Int {
        let part = try part(at: offset, count: 2)
        return Int(part[0]) | Int(part[1]) << 8
    }

    func u32(_ offset: Int) throws -> Int { try u16(offset) | u16(offset + 2) << 16 }
    func i32(_ offset: Int) throws -> Int { Int(Int32(truncatingIfNeeded: try u32(offset))) }

    func tag(_ offset: Int) throws -> String { String(decoding: try part(at: offset, count: 4).raw, as: UTF8.self) }
}

private struct WindowsCursor {
    /// The hotspot is in pixels of this image: every size in a file has its own.
    struct Picture {
        let image: CGImage
        let hotspot: CGPoint
    }

    private static let maximumSteps = 4096
    /// Animation times are in 1/60 s.
    private static let jiffy = 1.0 / 60
    private static let longestStep = 60 * 60

    let loop: Loop
    /// One .cur or .ico file for each frame.
    private let frames: [Bytes]

    init(_ data: Data) throws {
        let bytes = Bytes(data)
        guard try bytes.tag(0) == "RIFF" else {
            frames = [bytes]
            loop = .still
            return
        }
        guard try bytes.tag(8) == "ACON" else { throw DamagedFile() }

        var header: Bytes?, rates: Bytes?, sequence: Bytes?
        var frames: [Bytes] = []
        for (tag, body) in try Self.chunks(in: bytes.part(at: 12, count: bytes.count - 12)) {
            switch tag {
            case "anih": header = body
            case "rate": rates = body
            case "seq ": sequence = body
            case "LIST" where try body.count >= 4 && body.tag(0) == "fram":
                frames += try Self.chunks(in: body.part(at: 4, count: body.count - 4)).filter { $0.tag == "icon" }.map(\.body)
            default: break
            }
        }
        // fewer frames than promised means the file was cut off
        guard let header, !frames.isEmpty, try frames.count >= header.u32(4) else { throw DamagedFile() }

        let order = try sequence.map { sequence in try (0..<min(sequence.count / 4, Self.maximumSteps)).map { try sequence.u32($0 * 4) } }
            ?? Array(0..<min(frames.count, Self.maximumSteps))
        guard !order.isEmpty, order.allSatisfy(frames.indices.contains) else { throw DamagedFile() }
        let usual = try header.u32(28)
        let steps = try order.enumerated().map { index, frame in
            let rate = try rates.flatMap { index < $0.count / 4 ? try $0.u32(index * 4) : nil } ?? usual
            return (frame: frame, units: min(max(rate, 1), Self.longestStep))
        }
        loop = steps.count == 1 ? .still : Loop(steps: steps, unit: Self.jiffy)
        self.frames = frames
    }

    /// Stops at the first chunk that does not fit.
    private static func chunks(in bytes: Bytes) throws -> [(tag: String, body: Bytes)] {
        var chunks: [(tag: String, body: Bytes)] = []
        var offset = 0
        while bytes.count - offset >= 8 {
            let size = try bytes.u32(offset + 4)
            guard let body = try? bytes.part(at: offset + 8, count: size) else { break }
            chunks.append((try bytes.tag(offset), body))
            offset += 8 + size + size % 2
        }
        return chunks
    }

    /// The largest image that can be read.
    func picture(_ frame: Int) throws -> Picture {
        let file = frames[frame]
        let kind = try file.u16(2)
        guard try file.u16(0) == 0, kind == 1 || kind == 2 else { throw DamagedFile() }

        let entries = try (0..<min(file.u16(4), 64)).compactMap { index -> (image: WindowsImage, x: Int, y: Int)? in
            let entry = 6 + index * 16
            guard let body = try? file.part(at: file.u32(entry + 12), count: file.u32(entry + 8)),
                  let image = try? WindowsImage(body) else { return nil }
            return (image, try file.u16(entry + 4), try file.u16(entry + 6))
        }
        for entry in entries.sorted(by: { ($0.image.width * $0.image.height, $0.image.depth) > ($1.image.width * $1.image.height, $1.image.depth) }) {
            guard let image = try? entry.image.decoded() else { continue }
            // an icon has no hotspot, and Windows then uses the middle
            return Picture(image: image, hotspot: kind == 2 ? CGPoint(x: entry.x, y: entry.y)
                : CGPoint(x: Double(image.width) / 2, y: Double(image.height) / 2))
        }
        throw DamagedFile()
    }
}

/// One size inside a .cur file: a PNG, or a bitmap without its file header and with a mask after the colours.
private struct WindowsImage {
    private static let maximumSide = 1024

    let width: Int
    let height: Int
    let depth: Int
    private let bytes: Bytes
    private let isPNG: Bool

    init(_ bytes: Bytes) throws {
        self.bytes = bytes
        isPNG = try bytes.u32(0) == 0x474E_5089
        if isPNG {
            // big-endian, always in the first chunk
            let sizes = try bytes.part(at: 16, count: 8)
            width = (0..<4).reduce(0) { $0 << 8 | Int(sizes[$1]) }
            height = (4..<8).reduce(0) { $0 << 8 | Int(sizes[$1]) }
            depth = 32
        } else {
            width = try bytes.i32(4)
            // counts the colours and the mask
            height = abs(try bytes.i32(8)) / 2
            depth = try bytes.u16(14)
        }
        guard (1...Self.maximumSide).contains(width), (1...Self.maximumSide).contains(height) else { throw DamagedFile() }
    }

    func decoded() throws -> CGImage {
        guard isPNG else { return try bitmap() }
        guard let image = ImportedPack.image(from: bytes.data, maximumPixels: width * height) else { throw DamagedFile() }
        return image
    }

    private func bitmap() throws -> CGImage {
        let header = try bytes.u32(0), compression = try bytes.u32(16)
        guard header >= 40, [1, 4, 8, 16, 24, 32].contains(depth) else { throw DamagedFile() }
        // 3 means the channel order is spelled out. only the usual order is in use
        let hasMasks = compression == 3 && depth == 32
        guard try compression == 0 || hasMasks && bytes.u32(40) == 0xFF0000 else { throw DamagedFile() }

        let used = min(try bytes.u32(32), 256)
        let colourCount = used == 0 && depth <= 8 ? 1 << depth : used
        let paletteStart = header + (hasMasks && header == 40 ? 12 : 0)
        let palette = try bytes.part(at: paletteStart, count: colourCount * 4)
        let rowBytes = (width * depth + 31) / 32 * 4, maskRowBytes = (width + 31) / 32 * 4
        let colours = try bytes.part(at: paletteStart + palette.count, count: rowBytes * height)
        let isTopDown = try bytes.i32(8) < 0

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let row = (isTopDown ? y : height - 1 - y) * rowBytes
            for x in 0..<width {
                let out = (y * width + x) * 4
                func set(_ source: Bytes, _ offset: Int, alpha: UInt8) {
                    pixels[out] = source[offset + 2]
                    pixels[out + 1] = source[offset + 1]
                    pixels[out + 2] = source[offset]
                    pixels[out + 3] = alpha
                }
                switch depth {
                case 32: set(colours, row + x * 4, alpha: colours[row + x * 4 + 3])
                case 24: set(colours, row + x * 3, alpha: 0)
                case 16:
                    let value = Int(colours[row + x * 2]) | Int(colours[row + x * 2 + 1]) << 8
                    for channel in 0..<3 { pixels[out + channel] = UInt8((value >> (10 - channel * 5) & 31) * 255 / 31) }
                default:
                    let bit = x * depth
                    let index = Int(colours[row + bit / 8]) >> (8 - depth - bit % 8) & (1 << depth - 1)
                    guard index < colourCount else { throw DamagedFile() }
                    set(palette, index * 4, alpha: 0)
                }
            }
        }
        // an empty alpha channel means the file was made without one, and the mask counts
        if !stride(from: 3, to: pixels.count, by: 4).contains(where: { pixels[$0] != 0 }) {
            let mask = try bytes.part(at: paletteStart + palette.count + colours.count, count: maskRowBytes * height)
            applyMask(mask, rowBytes: maskRowBytes, isTopDown: isTopDown, to: &pixels)
        }

        guard let provider = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { throw DamagedFile() }
        return image
    }

    /// Masked white means "invert the screen", which macOS cannot do. Black with a white edge shows on any background too.
    private func applyMask(_ mask: Bytes, rowBytes: Int, isTopDown: Bool, to pixels: inout [UInt8]) {
        var inverted: [(x: Int, y: Int)] = []
        for y in 0..<height {
            let row = (isTopDown ? y : height - 1 - y) * rowBytes
            for x in 0..<width {
                let out = (y * width + x) * 4
                let isMasked = mask[row + x / 8] >> (7 - x % 8) & 1 == 1
                guard isMasked else { pixels[out + 3] = 255; continue }
                if pixels[out] == 255, pixels[out + 1] == 255, pixels[out + 2] == 255 { inverted.append((x, y)) }
                for channel in 0..<3 { pixels[out + channel] = 0 }
            }
        }
        for (x, y) in inverted { pixels[(y * width + x) * 4 + 3] = 255 }
        let edge = max(1, width / 32)
        for (x, y) in inverted {
            for nearY in max(0, y - edge)...min(height - 1, y + edge) {
                for nearX in max(0, x - edge)...min(width - 1, x + edge) {
                    let near = (nearY * width + nearX) * 4
                    guard pixels[near + 3] == 0 else { continue }
                    for channel in 0..<4 { pixels[near + channel] = 255 }
                }
            }
        }
    }
}
