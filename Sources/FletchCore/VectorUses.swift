import Foundation

/// How often an SVG file draws its own parts again with `<use>`. macOS follows these without a limit, so a part that contains itself
/// ends the whole app, and a few lines that double each other never finish.
public final class VectorUses: NSObject, XMLParserDelegate {
    private static let maximum = 10_000, maximumDepth = 64

    /// The names of the elements around the current one, which can have several. The document itself has the empty name.
    private var open = [[""]]
    private var uses: [String: [String]] = [:]
    private var counts: [String: Int] = [:]

    /// False for every other kind of file.
    public static func areTooMany(in file: Data) -> Bool {
        let document = VectorUses(), parser = XMLParser(data: file)
        parser.delegate = document
        // a damaged file counts as far as it can be read
        _ = parser.parse()
        return document.count(in: "", depth: 0) > maximum
    }

    private func count(in part: String, depth: Int) -> Int {
        if let known = counts[part] { return known }
        guard depth < Self.maximumDepth else { return Self.maximum + 1 }
        var total = 0
        for other in uses[part] ?? [] where total <= Self.maximum { total += 1 + count(in: other, depth: depth + 1) }
        counts[part] = total
        return total
    }

    // macOS forgives capitals, prefixes and spaces, so names count as the same here when only those differ
    public func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        func values(of name: String) -> [String] { attributes.filter { Self.plain($0.key, after: ":") == name }.map { Self.plain($0.value, after: "#") } }
        open.append(values(of: "id"))
        guard Self.plain(name, after: ":") == "use" else { return }
        let links = values(of: "href")
        for part in open.joined() { uses[part, default: []] += links }
    }

    private static func plain(_ text: String, after mark: Character) -> String {
        (text.split(separator: mark).last ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { open.removeLast() }
}
