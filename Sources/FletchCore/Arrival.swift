import Foundation
import UniformTypeIdentifiers

/// Whatever someone dropped, pasted, chose or linked to, turned into packs.
public struct Arrival: Sendable {
    public let package: Package
    /// Kept for pictures, to change the click point or bring the background back.
    public let draft: PictureDraft?

    public init(_ draft: PictureDraft) throws {
        package = try draft.package()
        self.draft = draft
    }

    private init(_ package: Package) {
        self.package = package
        draft = nil
    }

    private static let maximumDownload = 32 << 20, maximumUnpacked = 256 << 20, maximumFiles = 5000, maximumPictures = 12

    public static func read(_ urls: [URL]) async throws -> [Arrival] {
        let scratch = URL.temporaryDirectory.appending(path: "Fletch-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        var files: [URL] = []
        for url in urls { files.append(url.isFileURL ? url : try await download(url, into: scratch)) }
        return try read(files: files, scratch: scratch)
    }

    private static func read(files: [URL], scratch: URL) throws -> [Arrival] {
        var windows: [URL] = [], pictures: [URL] = [], arrivals: [Arrival] = []
        for url in files {
            switch url.pathExtension.lowercased() {
            case "fletch": arrivals.append(Arrival(try Package(archive: ImportedPack.read(url, maximumBytes: Package.maximumBytes))))
            case "cape": arrivals.append(Arrival(try CapeImport.package(from: url)))
            case "cur", "ani", "inf": windows.append(url)
            case "zip":
                try ImportedPack.check(url, maximumBytes: maximumUnpacked)
                arrivals += try read(folder: unpack(url, into: scratch), scratch: scratch)
            default:
                if (try url.resourceValues(forKeys: [.isDirectoryKey])).isDirectory == true {
                    arrivals += try read(folder: url, scratch: scratch)
                } else {
                    try ImportedPack.check(url, maximumBytes: maximumUnpacked)
                    pictures.append(url)
                }
            }
        }
        guard pictures.count <= maximumPictures else {
            throw FletchError("These are \(pictures.count) pictures. Add up to \(maximumPictures) at a time.")
        }
        arrivals += try pictures.map { try Arrival(PictureDraft($0)) }
        if !windows.isEmpty { arrivals.append(Arrival(try WindowsImport.package(from: windows))) }
        return arrivals
    }

    private static func read(folder: URL, scratch: URL) throws -> [Arrival] {
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        if names.contains(Package.manifestName) { return [Arrival(try Package(folder: folder))] }
        let files = try files(in: folder)
        let ready = files.filter { ["fletch", "cape"].contains($0.pathExtension.lowercased()) }
        if !ready.isEmpty { return try read(files: ready, scratch: scratch) }
        let pictures = files.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
        let hasCursors = files.contains { ["cur", "ani"].contains($0.pathExtension.lowercased()) }
        if hasCursors { return [Arrival(try WindowsImport.package(from: [folder]))] }
        guard !pictures.isEmpty else { throw FletchError("There are no cursors or pictures in “\(folder.lastPathComponent)”.") }
        return try read(files: pictures, scratch: scratch)
    }

    /// Everything inside, also in folders further down.
    static func files(in folder: URL) throws -> [URL] {
        let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles)
        var files: [URL] = [], count = 0
        while let file = walk?.nextObject() as? URL {
            count += 1
            guard count <= maximumFiles else {
                throw FletchError("“\(folder.lastPathComponent)” holds too many files. Choose the folder with the cursors in it.")
            }
            if (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { files.append(file) }
        }
        return files
    }

    // MARK: - links and archives

    /// Two files can have the same name, so each gets a folder of its own.
    private static func place(for name: String, in scratch: URL) throws -> URL {
        let folder = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder.appending(path: name)
    }

    private static func unpack(_ archive: URL, into scratch: URL) throws -> URL {
        // the sizes that an archive states can be wrong, so this counts what comes out before anything is written
        let size = try run("/bin/sh", "-c", "/usr/bin/tar -xOf \"$0\" --passphrase none | /usr/bin/head -c \(maximumUnpacked + 1) | /usr/bin/wc -c", archive.path)
        guard let bytes = Int(size.trimmingCharacters(in: .whitespacesAndNewlines)), bytes <= maximumUnpacked else {
            throw FletchError("“\(archive.lastPathComponent)” is too large.")
        }
        let folder = try place(for: archive.deletingPathExtension().lastPathComponent, in: scratch)
        _ = try run("/usr/bin/ditto", "-x", "-k", archive.path, folder.path)
        return folder
    }

    private static func run(_ tool: String, _ arguments: String...) throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw FletchError("This archive cannot be opened. It is damaged, or it needs a password.") }
        return String(decoding: data, as: UTF8.self)
    }

    /// A link to a page gives the picture that the page shows when it is shared.
    private static func download(_ link: URL, into scratch: URL, from page: String? = nil) async throws -> URL {
        var parts = URLComponents(url: link, resolvingAgainstBaseURL: true)
        parts?.scheme = "https"
        guard let url = parts?.url else { throw FletchError("This link cannot be opened.") }
        let bytes: URLSession.AsyncBytes, response: URLResponse
        do {
            (bytes, response) = try await URLSession.shared.bytes(for: URLRequest(url: url, timeoutInterval: 20))
        } catch let error as URLError where [.appTransportSecurityRequiresSecureConnection, .secureConnectionFailed].contains(error.code) {
            throw FletchError("This link has no secure connection. Copy the picture itself and paste it here.")
        }
        defer { bytes.task.cancel() }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 404, 410: throw FletchError("There is nothing at this link.")
        default: throw FletchError("The website does not give out what is at this link. Copy the picture itself and paste it here.")
        }
        var data = Data()
        // stops in time, whatever size the server promised
        for try await byte in bytes {
            data.append(byte)
            guard data.count <= maximumDownload else { throw FletchError("The file at this link is larger than \(maximumDownload >> 20) MB.") }
        }
        if response.mimeType == "text/html" {
            let text = String(decoding: data, as: UTF8.self)
            let tag = text.firstMatch(of: /(?i)<meta[^>]*(?:property|name)=["']og:image["'][^>]*>/)?.output
            guard page == nil, let address = tag?.firstMatch(of: /content=["']([^"']+)["']/)?.1.replacing("&amp;", with: "&"),
                  let picture = URL(string: String(address), relativeTo: url) else {
                throw FletchError("This link opens a page without a picture. Copy the picture itself and paste it here.")
            }
            return try await download(picture.absoluteURL, into: scratch, from: url.host() ?? "Picture")
        }
        let suggested = URL(filePath: response.suggestedFilename ?? "Picture")
        // pictures of pages often have a code for a name
        let name = page.map { $0 + "." + suggested.pathExtension } ?? suggested.lastPathComponent
        let file = try place(for: name, in: scratch)
        try data.write(to: file)
        return file
    }
}
