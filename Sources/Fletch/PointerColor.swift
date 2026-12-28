import FletchCore
import SwiftUI

/// A color someone can type or click.
struct PointerColor {
    let name: String
    let hex: String

    static let all = [("Red", "#FF3B30"), ("Orange", "#FF9500"), ("Yellow", "#FFCC00"), ("Green", "#34C759"), ("Blue", "#0A84FF"),
                      ("Purple", "#AF52DE"), ("Pink", "#FF2D8E"), ("White", "#FFFFFF"), ("Black", "#111114"), ("Mint", "#3EDBB5"),
                      ("Teal", "#1FA7B8"), ("Cyan", "#32C5FF"), ("Indigo", "#5856D6"), ("Violet", "#7F3DFF"), ("Magenta", "#E0189E"),
                      ("Coral", "#FF6F61"), ("Peach", "#FFB38A"), ("Lavender", "#B9A5FF"), ("Lime", "#B6F000"), ("Gold", "#D9A520"),
                      ("Brown", "#8B5E3C"), ("Navy", "#1B2A6B"), ("Gray", "#8E8E93"), ("Silver", "#C7CAD1")]
        .map { PointerColor(name: $0, hex: $1) }

    private init(name: String, hex: String) {
        self.name = name
        self.hex = hex
    }

    /// “pink”, “#ff2d8e”, “ff2d8e” or “#f2e”.
    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespaces).lowercased().replacing("grey", with: "gray")
        if text.wholeMatch(of: /#[0-9a-f]{3}/) != nil { text = text.dropFirst().map { "\($0)\($0)" }.joined() }
        if let match = text.wholeMatch(of: /#?([0-9a-f]{6})/) {
            self.init(name: "#" + match.1.uppercased(), hex: "#" + match.1.uppercased())
        } else if text.count > 2, let color = Self.all.first(where: { $0.name.lowercased().hasPrefix(text) }) {
            self = color
        } else {
            return nil
        }
    }

    var color: Color { Color(nsColor: NSColor(hex: hex) ?? .gray) }

    /// Two dots that look the same are one too many.
    func resembles(_ other: PointerColor) -> Bool {
        guard let a = CGColor.hex(hex)?.components, let b = CGColor.hex(other.hex)?.components else { return false }
        return zip(a, b).allSatisfy { abs($0 - $1) < 0.1 }
    }
}
