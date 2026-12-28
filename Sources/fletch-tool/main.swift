import FletchCore
import Foundation

let usage = """
    fletch-tool check <folder>...            Check packs for the gallery
    fletch-tool gallery <output> <folder>... Build the .fletch files and index.json. <output>/FEATURED lists the ids shown first
    fletch-tool apply <pack folder>          Use a pack on this Mac
    fletch-tool restore                      Put the original cursors back
    """

func folder(_ path: String) -> URL { URL(filePath: path, directoryHint: .isDirectory).standardizedFileURL }

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    switch (arguments.first, arguments.count) {
    case ("check", 2...):
        let scratch = FileManager.default.temporaryDirectory.appending(path: "fletch-check-\(ProcessInfo.processInfo.processIdentifier)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        for path in arguments.dropFirst() {
            // installing runs every check a user's Mac would
            try Pack(folder: Package(folder: folder(path)).install(into: scratch)).requireEveryCursor()
            print("ok  \(path)")
        }
    case ("gallery", 3...):
        let output = folder(arguments[1])
        let featured = try String(contentsOf: output.appending(path: "FEATURED"), encoding: .utf8).split(separator: "\n").map(String.init)
        let gallery = try Gallery.build(folders: arguments.dropFirst(2).map(folder), featured: featured, into: output)
        for item in gallery.items { print("\(item.id)  \(item.bytes / 1024) KB") }
    case ("apply", 2):
        try CursorServer.apply(await CursorServer.prepare(Pack(folder: folder(arguments[1])), pointerSize: SystemPointer.size))
    case ("restore", 1):
        try CursorServer.restore()
    default:
        print(usage)
        exit(64)
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
