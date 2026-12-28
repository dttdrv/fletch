import AppKit
import CryptoKit

/// Why a file was refused. The text is shown to the user as it is.
public struct FletchError: LocalizedError, Equatable {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

/// The files of one pack, before it is on disk. On disk as a single file it has the `.fletch` extension.
public struct Package: Codable, Sendable {
    /// Part of the file format. Version 0.1 also had plugins.
    public enum Kind: String, Codable, Sendable { case pack }

    public static let manifestName = "pack.json"
    static let maximumBytes = 16 << 20
    static let maximumFiles = 600
    /// A small PNG can unpack into more memory than the Mac has.
    private static let maximumPixels = 32 << 20

    public let format: Int
    public let kind: Kind
    public let files: [String: Data]

    public init(files: [String: Data]) {
        self.format = 1
        self.kind = .pack
        self.files = files
    }

    public init(archive data: Data) throws {
        guard data.count <= Self.maximumBytes else { throw FletchError("This file is larger than 16 MB.") }
        do {
            self = try JSONDecoder().decode(Package.self, from: data)
        } catch {
            throw FletchError("This is not a Fletch file.")
        }
        guard format == 1 else { throw FletchError("This file needs a newer version of Fletch.") }
    }

    public init(folder: URL) throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }
        guard names.contains(Self.manifestName) else {
            throw FletchError("“\(folder.lastPathComponent)” has no \(Self.manifestName).")
        }
        var files: [String: Data] = [:]
        for name in names { files[name] = try ImportedPack.read(folder.appending(path: name), maximumBytes: Self.maximumBytes) }
        self.init(files: files)
    }

    public func archive() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Checks everything and writes the files to a new folder named after the id. Replaces an older copy.
    @discardableResult
    public func install(into parent: URL) throws -> URL {
        guard files.count <= Self.maximumFiles else { throw FletchError("This file holds too many images.") }
        for (name, data) in files { try Self.check(name: name, data: data) }

        let manager = FileManager.default
        try manager.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: parent, create: true)
        defer { try? manager.removeItem(at: staging) }

        let id = try manifestID()
        let folder = staging.appending(path: id)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        for (name, data) in files { try data.write(to: folder.appending(path: name)) }
        _ = try Pack(folder: folder)

        let destination = parent.appending(path: id)
        if manager.fileExists(atPath: destination.path) {
            _ = try manager.replaceItemAt(destination, withItemAt: folder)
        } else {
            try manager.moveItem(at: folder, to: destination)
        }
        return destination
    }

    public static func checksum(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func check(id: String) throws {
        guard id.wholeMatch(of: /[a-z0-9][a-z0-9-]{0,63}/) != nil else {
            throw FletchError("“\(id)” is not a valid id. Use lowercase letters, digits and dashes.")
        }
    }

    private func manifestID() throws -> String {
        struct Identity: Decodable { let id: String }
        guard let data = files[Self.manifestName], let id = try? JSONDecoder().decode(Identity.self, from: data).id else {
            throw FletchError("\(Self.manifestName) is missing or damaged.")
        }
        try Self.check(id: id)
        return id
    }

    private static func check(name: String, data: Data) throws {
        guard name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._-]{0,99}\.(json|svg|png|txt)/) != nil else {
            throw FletchError("“\(name)” is not a file Fletch can use.")
        }
        if !["json", "txt"].contains((name as NSString).pathExtension) {
            guard !VectorUses.areTooMany(in: data), let image = NSImage(data: data) else { throw FletchError("“\(name)” cannot be read.") }
            guard image.representations.allSatisfy({ !($0 is NSBitmapImageRep) || $0.pixelsWide <= maximumPixels / max($0.pixelsHigh, 1) }) else { throw FletchError("“\(name)” is too large.") }
        }
        guard name.hasSuffix(".svg") else { return }
        let text = String(decoding: data, as: UTF8.self)
        // entities can grow without limit, scripts and outside links have no place in a cursor
        guard text.firstMatch(of: /(?i)<!ENTITY|<script|href\s*=\s*["'](?!#|data:)/) == nil else {
            throw FletchError("“\(name)” contains links or scripts, which cursors cannot use.")
        }
    }
}
