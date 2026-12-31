import AppKit
import CursorSPI

/// Swaps the system cursors. Changes last until logout, also after Fletch quits.
@MainActor
public enum CursorServer {
    struct Shape: Equatable, Sendable {
        var size: CGSize
        var hotspot: CGPoint
        var frameCount: Int
        var frameDuration: Double

        init(size: CGSize, hotspot: CGPoint, frameCount: Int, frameDuration: Double) {
            self.size = size
            self.hotspot = hotspot
            self.frameCount = frameCount
            self.frameDuration = frameDuration
        }

        init(_ cursor: Pack.Cursor, still: Bool) {
            let canvas = CGSize(width: max(cursor.size[0], minimumCanvas), height: max(cursor.size[1], minimumCanvas))
            self.init(size: canvas, hotspot: CGPoint(x: cursor.hotspot[0], y: cursor.hotspot[1]),
                      frameCount: still ? 1 : cursor.files.count, frameDuration: still ? 0 : cursor.frameDuration ?? 0)
        }

        static func == (a: Shape, b: Shape) -> Bool {
            // the window server stores these as 32-bit floats
            func near(_ x: Double, _ y: Double) -> Bool { abs(x - y) < 0.01 }
            return near(a.size.width, b.size.width) && near(a.size.height, b.size.height)
                && near(a.hotspot.x, b.hotspot.x) && near(a.hotspot.y, b.hotspot.y) && a.frameCount == b.frameCount
        }
    }

    struct Registration: Sendable {
        var shape: Shape
        var images: [CGImage]
    }

    /// A pack drawn and ready to hand to macOS.
    public struct Prepared: Sendable {
        public fileprivate(set) var byteCount = 0
        fileprivate var cursors: [(name: String, registration: Registration)] = []
    }

    /// Pixels per point that stay sharp on a Retina display when macOS enlarges the pointer.
    public nonisolated static func density(pointerSize: Double) -> Double { pointerSize > 2 ? 8 : 4 }

    /// MacBook Neo shows the system arrow instead of a small custom cursor, except near the edges of the screen. A larger canvas
    /// stops that. macOS has no way to ask for it, so this goes by the model. Elsewhere it would only cost memory.
    private nonisolated static let minimumCanvas: Double = {
        var name = [CChar](repeating: 0, count: 32), length = name.count
        sysctlbyname("hw.model", &name, &length, nil, 0)
        return name.starts(with: "Mac17,5\0".utf8.map(CChar.init)) ? 96 : 0
    }()

    /// Draws every cursor sharp enough for `pointerSize`. This is the slow part, so it runs off the main thread and stops when it is cancelled.
    public nonisolated static func prepare(_ pack: Pack, pointerSize: Double) async throws -> Prepared {
        let densities = [1, 2, density(pointerSize: pointerSize)]
        var prepared = Prepared()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for (role, cursor) in pack.manifest.cursors {
            try Task.checkCancellation()
            // a busy cursor that moves is information
            let still = role == .arrow && reduceMotion
            guard let art = try pack.art(for: role, firstFrameOnly: still) else { continue }
            let shape = Shape(cursor, still: still)
            let registration = Registration(shape: shape, images: try densities.map { try art.strip(scale: $0, canvas: shape.size) })
            prepared.byteCount += registration.images.reduce(0) { $0 + $1.bytesPerRow * $1.height }
            prepared.cursors += role.systemNames.map { ($0, registration) }
        }
        return prepared
    }

    public static func apply(_ prepared: Prepared) throws {
        try saveOriginals()
        // nothing from the previous pack may stay behind. This shows the Mac's own arrow for a moment, so only if it is needed.
        let names = Set(prepared.cursors.map(\.name))
        if CursorRole.allCases.flatMap(\.systemNames).contains(where: { !names.contains($0) && read($0) != nil }) { try restore() }
        for (name, registration) in prepared.cursors { try register(registration, as: name) }

        // macOS can report success and still ignore a cursor
        for (name, registration) in prepared.cursors {
            guard let current = read(name), current.shape == registration.shape else {
                try restore()
                throw FletchError("This version of macOS did not accept the new cursor. Your original cursors are back.")
            }
        }
    }

    public static func restore() throws {
        CoreCursorUnregisterAll(CGSMainConnectionID())
        for name in permanentNames {
            if let original = read(savedName(name)) { try register(original, as: name) }
        }
    }

    /// False when macOS has put its own arrow back, or when the pack was drawn for a smaller pointer.
    public static func isApplied(_ pack: Pack, pointerSize: Double) -> Bool {
        guard let name = CursorRole.arrow.systemNames.last, let current = read(name),
              let arrow = pack.manifest.cursors[.arrow] else { return false }
        let shape = Shape(arrow, still: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let pixels = current.images.map(\.width).max() ?? 0
        return current.shape == shape && Double(pixels) >= (current.shape.size.width * density(pointerSize: pointerSize)).rounded()
    }

    /// The Mac's own cursor, also while a pack is in use. Only the arrow and text cursors can be read back then.
    public static func systemArt(for role: CursorRole) -> CursorArt? {
        guard role.isPermanent, let name = role.systemNames.last, let cursor = read(savedName(name)) ?? read(name),
              cursor.shape.frameCount == 1, let image = cursor.images.max(by: { $0.width < $1.width }),
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
        return CursorArt(frames: [data], frameDuration: 0, size: cursor.shape.size, hotspot: cursor.shape.hotspot, shadow: nil)
    }

    // MARK: - originals

    private static var permanentNames: [String] {
        CursorRole.allCases.filter(\.isPermanent).flatMap(\.systemNames)
    }

    private static func savedName(_ name: String) -> String { "dev.fletch.original." + name }

    /// The copies live in the window server under our own names. They disappear at logout, exactly when macOS
    /// resets the cursors, so they can never be out of date.
    private static func saveOriginals() throws {
        for name in permanentNames where read(savedName(name)) == nil {
            guard let original = read(name) else { continue }
            try register(original.limitedToMaximumFrames(), as: savedName(name))
        }
    }

    // MARK: - private calls

    private static func register(_ cursor: Registration, as name: String) throws {
        var seed: Int32 = 0
        // only the arrow goes on the pointer right away. Showing each one would flick through the whole pack.
        let showNow = name == CursorRole.arrow.systemNames.last
        let error = CGSRegisterCursorWithImages(
            CGSMainConnectionID(), name, true, showNow, cursor.shape.size, cursor.shape.hotspot,
            cursor.shape.frameCount, cursor.shape.frameDuration, cursor.images as CFArray, &seed)
        guard error == .success else { throw FletchError("macOS refused the cursor (error \(error.rawValue)).") }
    }

    static func read(_ name: String) -> Registration? {
        var size = CGSize.zero, hotspot = CGPoint.zero, frameCount = 0, frameDuration: CGFloat = 0
        var images: CFArray?
        let error = CGSCopyRegisteredCursorImages(CGSMainConnectionID(), name, &size, &hotspot, &frameCount, &frameDuration, &images)
        guard error == .success, let images = images as? [CGImage], !images.isEmpty else { return nil }
        return Registration(shape: Shape(size: size, hotspot: hotspot, frameCount: frameCount, frameDuration: frameDuration), images: images)
    }
}

extension CursorServer.Registration {
    /// The macOS wait cursor has 30 frames, more than an app may register. Keeps the speed and drops a few frames.
    func limitedToMaximumFrames() throws -> Self {
        let frameCount = shape.frameCount
        guard frameCount > Pack.maximumFrames else { return self }
        var copy = self
        copy.shape.frameCount = Pack.maximumFrames
        copy.shape.frameDuration = shape.frameDuration * Double(frameCount) / Double(Pack.maximumFrames)
        copy.images = try images.map { image in
            let height = image.height / frameCount
            let context = try CGContext.bitmap(width: image.width, height: height * copy.shape.frameCount, space: image.colorSpace)
            for index in 0..<copy.shape.frameCount {
                let source = CGRect(x: 0, y: index * frameCount / copy.shape.frameCount * height, width: image.width, height: height)
                guard let frame = image.cropping(to: source) else { continue }
                context.draw(frame, in: CGRect(x: 0, y: height * (copy.shape.frameCount - 1 - index), width: image.width, height: height))
            }
            return try context.finished()
        }
        return copy
    }
}
