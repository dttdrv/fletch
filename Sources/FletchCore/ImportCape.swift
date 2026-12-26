import Foundation

/// Turns a Mousecape `.cape` file into a pack.
public enum CapeImport {
    private static let maximumBytes = 64 << 20
    private static let maximumPixels = 32 << 20
    private static let maximumFrames = 1000

    /// The resize cursors that point both ways. The others of the same role point one way only.
    private static let twoWay = Set([19, 23, 28, 30, 32, 34].map { "com.apple.cursor.\($0)" })

    public static func package(from url: URL) throws -> Package {
        let file = url.lastPathComponent
        let data = try ImportedPack.read(url.resolvingSymlinksInPath(), maximumBytes: maximumBytes)
        guard let cape = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let cursors = cape["Cursors"] as? [String: Any] else {
            throw FletchError("“\(file)” is damaged or is not a Mousecape file.")
        }

        let name = cape["CapeName"] as? String ?? url.deletingPathExtension().lastPathComponent
        var pack = ImportedPack(name: name, author: cape["Author"] as? String, summary: "Imported from Mousecape.")
        var damaged: [String] = []
        for role in CursorRole.allCases {
            let names = role.systemNames.filter { twoWay.contains($0) } + role.systemNames.filter { !twoWay.contains($0) }
            let found = names.compactMap { cursors[$0] as? [String: Any] }
            if !found.isEmpty, !found.contains(where: { add($0, as: role, to: &pack) }) { damaged.append(role.title.lowercased()) }
        }

        guard pack.cursors[.arrow] != nil else {
            throw FletchError(damaged.contains(CursorRole.arrow.title.lowercased())
                ? "The arrow in “\(file)” is damaged." : "“\(file)” has no arrow, and every pack needs one.")
        }
        if !damaged.isEmpty { pack.summary += " Left out because of damage: \(damaged.joined(separator: ", "))." }
        return try pack.package()
    }

    private static func add(_ cursor: [String: Any], as role: CursorRole, to pack: inout ImportedPack) -> Bool {
        func number(_ key: String, in range: ClosedRange<Double>) -> Double? {
            (cursor[key] as? Double).flatMap { range.contains($0) ? $0 : nil }
        }
        guard let width = number("PointsWide", in: 1...4096), let height = number("PointsHigh", in: 1...4096),
              let x = number("HotSpotX", in: -4096...4096), let y = number("HotSpotY", in: -4096...4096),
              let count = number("FrameCount", in: 1...Double(maximumFrames)).map({ Int($0) }),
              let representations = cursor["Representations"] as? [Data] else { return false }
        let strips = representations.prefix(16)
            .compactMap { ImportedPack.image(from: $0, maximumPixels: maximumPixels) }
            .filter { $0.height >= count }
        guard let strip = strips.max(by: { $0.width * $0.height < $1.width * $1.height }) else { return false }

        let loop: Loop
        if count == 1 {
            loop = .still
        } else {
            guard let duration = number("FrameDuration", in: 0...60) else { return false }
            loop = Loop(steps: (0..<count).map { ($0, 1) }, unit: max(duration, 1 / 120))
        }
        let frameHeight = strip.height / count
        do {
            try pack.add(role, loop: loop, size: CGSize(width: width, height: height), hotspot: CGPoint(x: x, y: y)) { index in
                guard let frame = strip.cropping(to: CGRect(x: 0, y: index * frameHeight, width: strip.width, height: frameHeight)) else {
                    throw FletchError("A cursor image cannot be read.")
                }
                return frame
            }
            return true
        } catch {
            return false
        }
    }
}
