import AppKit

/// A card that shows one plugin with a still picture of its effect, and runs it for real while the pointer is inside.
@MainActor
public final class PluginPad: NSView {
    public struct Content: Equatable {
        public struct Arrow: Equatable {
            var image: CGImage
            var size: CGSize
            var hotspot: CGPoint

            public init(image: CGImage, size: CGSize, hotspot: CGPoint) {
                self.image = image
                self.size = size
                self.hotspot = hotspot
            }
        }

        public var manifest: Plugin.Manifest
        public var settings: [String: Plugin.SettingValue]
        /// The plugin already draws on the whole screen, so the card must not draw it a second time.
        public var isRunning: Bool
        public var arrow: Arrow?

        public init(manifest: Plugin.Manifest, settings: [String: Plugin.SettingValue], isRunning: Bool, arrow: Arrow?) {
            self.manifest = manifest
            self.settings = settings
            self.isRunning = isRunning
            self.arrow = arrow
        }

        public static func == (a: Content, b: Content) -> Bool {
            a.manifest.id == b.manifest.id && a.settings == b.settings && a.isRunning == b.isRunning && a.arrow == b.arrow
        }
    }

    public var content: Content? { didSet { rebuild() } }
    public var onClick: () -> Void = {}

    private let surface = Surface(frame: .zero, scale: 2)
    private let canvas = Surface.View()
    private let tracker = PointerTracker()
    private var followers: [FollowerLayers] = []
    private var isInside = false

    public init() {
        super.init(frame: .zero)
        surface.attach(to: canvas)
        canvas.layer?.masksToBounds = true
        addSubview(canvas)
        tracker.onFrame = { [weak self] in self?.move(to: $0, from: $1, time: $2) ?? false }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    public override var isFlipped: Bool { true }

    public override func layout() {
        super.layout()
        guard canvas.frame != bounds else { return }
        canvas.frame = bounds
        rebuild()
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { leave() }
    }

    // MARK: - pointer

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    public override func mouseEntered(with event: NSEvent) {
        isInside = true
        rebuild()
        tracker.wake()
        // a click effect shows nothing until there is a click
        if let content, (content.manifest.follow ?? []).isEmpty, !content.isRunning { burst(.left) }
    }

    public override func mouseMoved(with event: NSEvent) { tracker.wake() }
    public override func mouseExited(with event: NSEvent) { leave() }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func mouseDown(with event: NSEvent) {
        guard content?.isRunning == false else { return }
        followers.forEach { $0.press(true) }
        burst(.left)
    }

    public override func mouseDragged(with event: NSEvent) { tracker.wake() }

    public override func mouseUp(with event: NSEvent) {
        followers.forEach { $0.press(false) }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
    }

    private func leave() {
        guard isInside else { return }
        isInside = false
        tracker.stop()
        rebuild()
    }

    // MARK: - drawing

    private func rebuild() {
        withoutAnimation {
            followers.forEach { $0.remove() }
            followers = []
            surface.root.sublayers?.forEach { $0.removeFromSuperlayer() }
            guard let content, bounds.width > 0 else { return }
            surface.root.contentsScale = window?.backingScaleFactor ?? 2
            updateFrame()
            if !isInside { drawStill(content) }
            else if !content.isRunning { followers = makeFollowers(content, at: PointerTracker.position) }
        }
    }

    private func updateFrame() {
        guard let window else { return }
        surface.frame = window.convertToScreen(convert(bounds, to: nil)).fromTopLeft
    }

    private func move(to expected: CGPoint, from position: CGPoint, time: CFTimeInterval) -> Bool {
        // the card moves under the pointer when the page scrolls
        updateFrame()
        var wantsMore = false
        withoutAnimation {
            for follower in followers where follower.move(to: expected, from: position, time: time) { wantsMore = true }
        }
        return wantsMore
    }

    private func burst(_ button: Plugin.Burst.Button) {
        guard let content else { return }
        updateFrame()
        for (style, turn) in content.manifest.burst(for: button, Values(content.settings)) {
            BurstLayers.play(style, turn: turn, on: surface, at: PointerTracker.position) {}
        }
    }

    private func makeFollowers(_ content: Content, at position: CGPoint) -> [FollowerLayers] {
        let values = Values(content.settings)
        return (content.manifest.follow ?? []).compactMap { follower in
            guard var style = try? FollowerStyle(follower, values) else { return nil }
            // a spotlight for a whole screen would cover the card
            style.size = min(style.size, bounds.height * 0.7)
            return FollowerLayers(style, on: [surface], at: position)
        }
    }

    /// The effect as it looks in the middle of a movement or a click.
    private func drawStill(_ content: Content) {
        // an arrow hangs down and to the right of its tip
        let tip = CGPoint(x: surface.frame.midX - 8, y: surface.frame.midY - 10)
        let still = makeFollowers(content, at: tip)
        // a rising curve that ends at the arrow
        let reach = min(bounds.width * 0.3, 110), steps = 24
        for step in 0...steps {
            let part = Double(step) / Double(steps), back = 1 - part
            let position = CGPoint(x: tip.x - reach * back, y: tip.y + reach * 0.42 * sin(back * .pi * 1.15))
            for follower in still { _ = follower.move(to: position, from: position, time: 1 + part * follower.length * 0.95) }
        }
        followers = still
        for (style, turn) in content.manifest.burst(for: .left, Values(content.settings)) {
            BurstLayers.play(style, turn: turn, on: surface, at: tip, frozen: 0.1) {}
        }
        guard let arrow = content.arrow else { return }
        let layer = CALayer()
        layer.contents = arrow.image
        layer.contentsGravity = .resize
        let origin = surface.local(tip)
        layer.frame = CGRect(x: origin.x - arrow.hotspot.x, y: origin.y - arrow.hotspot.y, width: arrow.size.width, height: arrow.size.height)
        surface.root.addSublayer(layer)
    }
}
