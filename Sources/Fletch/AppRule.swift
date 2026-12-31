import AppKit
import FletchCore

struct AppRule: Codable, Identifiable {
    let id: String
    let name: String
    /// nil selects the Mac's original cursors even when a global pack is on.
    var packID: Pack.ID?

    init(application: URL, packID: Pack.ID?) throws {
        guard let id = Bundle(url: application)?.bundleIdentifier, !id.isEmpty,
              id != Bundle.main.bundleIdentifier else { throw FletchError("Choose another Mac app.") }
        self.id = id
        name = application.deletingPathExtension().lastPathComponent
        self.packID = packID
    }
}
