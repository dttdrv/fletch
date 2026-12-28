import FletchCore
import Foundation

/// Something you can point with: the Mac's own cursors, a pack on this Mac, or one from the online gallery.
/// A pack has the same id before and after its download.
enum Choice: Identifiable {
    case system
    case installed(Pack)
    case online(Gallery.Item)

    var id: String {
        switch self {
        case .system: "system"
        case .installed(let pack): "pack/" + pack.id
        case .online(let item): "pack/" + item.id
        }
    }

    var name: String {
        switch self {
        case .system: "macOS"
        case .installed(let pack): pack.manifest.name
        case .online(let item): item.name
        }
    }

    var summary: String? {
        switch self {
        case .system: "The cursors your Mac came with."
        case .installed(let pack): pack.manifest.summary
        case .online(let item): item.summary
        }
    }

    /// Who drew it, for artwork that is not ours.
    var credit: String? {
        let (author, license) = switch self {
        case .system: (nil as String?, nil as String?)
        case .installed(let pack): (pack.manifest.author, pack.manifest.license)
        case .online(let item): (item.author, item.license)
        }
        guard let author, let license, author != "Fletch" else { return nil }
        return "\(author), \(license)"
    }

    var source: URL? {
        let source = switch self {
        case .system: nil as String?
        case .installed(let pack): pack.manifest.source
        case .online(let item): item.source
        }
        return source.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
    }

    var backdrop: Pack.Backdrop {
        let fallback = Pack.Backdrop(light: "#D9DCE1", dark: "#3A3D43")
        return switch self {
        case .system: fallback
        case .installed(let pack): pack.manifest.backdrop ?? fallback
        case .online(let item): item.backdrop ?? fallback
        }
    }

    var roles: [CursorRole] {
        switch self {
        case .system: [.arrow, .text]
        case .installed(let pack): CursorRole.allCases.filter { pack.manifest.cursors[$0] != nil }
        case .online: Gallery.previewRoles
        }
    }

    /// Changes whenever the images do.
    var artID: String {
        switch self {
        case .system: "system"
        case .installed(let pack): pack.folder.path
        case .online(let item): item.sha256
        }
    }

    /// Reads the images later, away from the main thread.
    @MainActor
    func artLoader(for role: CursorRole) -> @Sendable () -> CursorArt? {
        switch self {
        case .system:
            let art = CursorServer.systemArt(for: role)
            return { art }
        case .installed(let pack): return { try? pack.art(for: role) }
        case .online(let item): return { item.art(for: role) }
        }
    }
}
