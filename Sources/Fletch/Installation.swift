import AppKit

/// Fletch installs itself: opened from the disk image, it copies itself to Applications and goes on from there.
@MainActor
enum Installation {
    static var isInApplications: Bool {
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL
        return FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
            .contains { $0.standardizedFileURL == folder }
    }

    /// True on a disk image, and for a fresh download, which macOS runs from a hidden read-only copy that is gone after a restart.
    static var isNeeded: Bool { !isInApplications && isReadOnly(Bundle.main.bundleURL) }

    /// The copy on the disk image has just opened this one.
    static let hasJustInstalled = UserDefaults.standard.bool(forKey: "hasJustInstalled")

    static func install(orElse model: AppModel) async {
        do {
            let target = try await copy()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            configuration.arguments = ["-hasJustInstalled", "YES"]
            _ = try await NSWorkspace.shared.openApplication(at: target, configuration: configuration)
            // the new window is there before this one goes
            try await Task.sleep(for: .seconds(0.4))
            // from the run loop, because quitting waits for a task and this one would be in its way
            NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)
        } catch {
            model.stage = .ready
            model.problem = "Move Fletch to your Applications folder, then open it there. \(error.localizedDescription)"
        }
    }

    private static func copy() async throws -> URL {
        let app = Bundle.main.bundleURL, files = FileManager.default
        let shared = URL(filePath: "/Applications")
        let folder = files.isWritableFile(atPath: shared.path) ? shared : URL.homeDirectory.appending(path: "Applications")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appending(path: "Fletch.app")
        if files.fileExists(atPath: target.path) {
            guard Bundle(url: target)?.bundleIdentifier == Bundle.main.bundleIdentifier else { throw CocoaError(.fileWriteFileExists) }
            try await quitOthers()
            try files.trashItem(at: target, resultingItemURL: nil)
        }
        try files.copyItem(at: app, to: target)
        // the copy keeps the download mark, and macOS would hide it again. It was already allowed to open.
        let process = try Process.run(URL(filePath: "/usr/bin/xattr"), arguments: ["-dr", "com.apple.quarantine", target.path])
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
        return target
    }

    /// An app that is replaced while it runs disappears without a word.
    private static func quitOthers() async throws {
        let others = Bundle.main.bundleIdentifier.map(NSRunningApplication.runningApplications(withBundleIdentifier:))?.filter { $0 != .current } ?? []
        others.forEach { $0.terminate() }
        // it finishes its last change first, which takes up to 10 seconds
        for _ in 0..<60 where others.contains(where: { !$0.isTerminated }) { try await Task.sleep(for: .seconds(0.2)) }
        guard others.allSatisfy(\.isTerminated) else { throw CocoaError(.fileWriteFileExists) }
    }

    /// Puts the disk image away once the copy on it has quit.
    static func ejectDiskImage() async {
        for _ in 0..<5 {
            try? await Task.sleep(for: .seconds(1))
            let images = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? []).filter {
                isReadOnly($0) && Bundle(url: $0.appending(path: "Fletch.app"))?.bundleIdentifier == Bundle.main.bundleIdentifier
            }
            if images.allSatisfy({ (try? NSWorkspace.shared.unmountAndEjectDevice(at: $0)) != nil }) { return }
        }
    }

    private static func isReadOnly(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true }
}
