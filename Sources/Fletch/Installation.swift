import AppKit

@MainActor
enum Installation {
    static var isInApplications: Bool {
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL
        return FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
            .contains { $0.standardizedFileURL == folder }
    }

    /// macOS runs a freshly downloaded app from a hidden read-only copy that is gone after a restart. Fletch then puts itself in
    /// Applications and opens from there. Returns true if this copy is about to quit.
    static func moveToApplications() -> Bool {
        let app = Bundle.main.bundleURL
        guard app.path.contains("/AppTranslocation/") else { return false }
        let files = FileManager.default
        do {
            let shared = URL(filePath: "/Applications")
            let folder = files.isWritableFile(atPath: shared.path) ? shared : URL.homeDirectory.appending(path: "Applications")
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appending(path: "Fletch.app")
            if files.fileExists(atPath: target.path) {
                // another app has the same name
                guard Bundle(url: target)?.bundleIdentifier == Bundle.main.bundleIdentifier else { return false }
                try files.trashItem(at: target, resultingItemURL: nil)
            }
            try files.copyItem(at: app, to: target)
            // the copy keeps the download mark, and macOS would hide it again. It was already allowed to open.
            try run("/usr/bin/xattr", "-dr", "com.apple.quarantine", target.path)
            try run("/usr/bin/open", "-n", target.path)
            NSApp.terminate(nil)
            return true
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Move Fletch to your Applications folder, then open it there."
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return false
        }
    }

    private static func run(_ tool: String, _ arguments: String...) throws {
        let process = try Process.run(URL(filePath: tool), arguments: arguments)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    }
}
