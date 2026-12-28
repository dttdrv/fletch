import Foundation

/// A cursor people can recognise, and the macOS names it is registered under.
public enum CursorRole: String, CaseIterable, Codable, Sendable, CodingKeyRepresentable {
    // the order they are shown in
    case arrow, link, text
    case verticalText = "vertical-text"
    case grab, grabbing, busy, wait, copy, alias
    case notAllowed = "not-allowed"
    case remove
    case contextMenu = "context-menu"
    case help, crosshair, cell, move
    case resizeX = "resize-x"
    case resizeY = "resize-y"
    case resizeNWSE = "resize-nwse"
    case resizeNESW = "resize-nesw"
    case zoomIn = "zoom-in"
    case zoomOut = "zoom-out"

    var systemNames: [String] {
        switch self {
        // macOS 26 added the S names. macOS 27 ignores the older ones.
        case .arrow: ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS"]
        case .text: ["com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamXOR", "com.apple.coregraphics.IBeamS"]
        case .wait: ["com.apple.coregraphics.Wait"]
        case .alias: numbered(2)
        case .notAllowed: numbered(3)
        case .busy: numbered(4)
        case .copy: numbered(5)
        case .crosshair: numbered(7, 8, 20)
        case .grabbing: numbered(11)
        case .grab: numbered(12)
        case .link: numbered(13)
        case .resizeX: numbered(17, 18, 19, 27, 28, 38)
        case .resizeY: numbered(21, 22, 23, 31, 32, 36)
        case .contextMenu: numbered(24)
        case .remove: numbered(25)
        case .verticalText: numbered(26)
        case .resizeNESW: numbered(29, 30, 37)
        case .resizeNWSE: numbered(33, 34, 35)
        case .move: numbered(39)
        case .help: numbered(40)
        case .cell: numbered(41)
        case .zoomIn: numbered(42)
        case .zoomOut: numbered(43)
        }
    }

    /// CoreCursorUnregisterAll does not bring these back, so their originals have to be saved.
    var isPermanent: Bool {
        switch self {
        case .arrow, .text, .wait: true
        default: false
        }
    }

    public var title: String {
        switch self {
        case .arrow: "Arrow"
        case .text: "Text"
        case .verticalText: "Vertical text"
        case .link: "Link"
        case .grab: "Grab"
        case .grabbing: "Grabbing"
        case .busy: "Busy"
        case .wait: "Wait"
        case .crosshair: "Crosshair"
        case .copy: "Copy"
        case .alias: "Shortcut"
        case .notAllowed: "Not allowed"
        case .remove: "Remove"
        case .contextMenu: "Menu"
        case .help: "Help"
        case .resizeX: "Resize width"
        case .resizeY: "Resize height"
        case .resizeNWSE: "Resize corner, left"
        case .resizeNESW: "Resize corner, right"
        case .move: "Move"
        case .cell: "Cell"
        case .zoomIn: "Zoom in"
        case .zoomOut: "Zoom out"
        }
    }

    private func numbered(_ ids: Int...) -> [String] { ids.map { "com.apple.cursor.\($0)" } }
}
