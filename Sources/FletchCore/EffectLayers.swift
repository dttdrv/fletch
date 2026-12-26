import AppKit

/// Where effects are drawn: a whole screen, or a card in the app.
@MainActor
final class Surface {
    /// Hosts the layers. AppKit decides the direction of y from the view and ignores the layer's own setting.
    final class View: NSView {
        override var isFlipped: Bool { true }
    }

    let root = CALayer()
    /// From the top left of the main screen, like pointer positions.
    var frame: CGRect

    init(frame: CGRect, scale: CGFloat) {
        self.frame = frame
        root.contentsScale = scale
    }

    func attach(to view: View) {
        root.frame = view.bounds
        view.layer = root
        view.wantsLayer = true
    }

    func local(_ position: CGPoint) -> CGPoint { CGPoint(x: position.x - frame.minX, y: position.y - frame.minY) }
}

/// A clear window over one screen that lets every click through.
@MainActor
final class OverlayWindow {
    let surface: Surface
    private let panel: NSPanel

    init(screen: NSScreen) {
        surface = Surface(frame: screen.frame.fromTopLeft, scale: screen.backingScaleFactor)
        panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let view = Surface.View(frame: CGRect(origin: .zero, size: screen.frame.size))
        surface.attach(to: view)
        panel.contentView = view
        panel.orderFrontRegardless()
    }

    func close() { panel.close() }
}

extension CGRect {
    /// AppKit measures screens from the bottom left of the main one, pointer positions come from its top left.
    @MainActor var fromTopLeft: CGRect {
        CGRect(x: minX, y: (NSScreen.screens.first?.frame.height ?? 0) - maxY, width: width, height: height)
    }
}

/// One follower on every surface.
@MainActor
final class FollowerLayers {
    private struct Sample { var position: CGPoint, time: CFTimeInterval }

    /// Far enough to cover any display from any pointer position.
    private static let reach: CGFloat = 20_000

    private let style: FollowerStyle
    private let layers: [(surface: Surface, layer: CALayer)]
    private var samples: [Sample] = []
    /// Seconds until a trail is gone.
    var length: Double { style.length }

    init(_ style: FollowerStyle, on surfaces: [Surface], at position: CGPoint) {
        self.style = style
        layers = surfaces.map { surface in
            let layer = Self.make(style, scale: surface.root.contentsScale)
            surface.root.addSublayer(layer)
            return (surface, layer)
        }
        if style.shape != .trail {
            _ = move(to: position, from: position, time: 0)
            for (_, layer) in layers {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.duration = 0.2
                layer.add(fade, forKey: "appear")
            }
        }
    }

    func remove() { layers.forEach { $0.layer.removeFromSuperlayer() } }

    /// `expected` is where the pointer will be when this frame is on screen. Returns true while there is still something to animate.
    func move(to expected: CGPoint, from position: CGPoint, time: CFTimeInterval) -> Bool {
        guard style.shape == .trail else {
            for (surface, layer) in layers { layer.position = surface.local(expected) }
            return false
        }
        // the guess goes only into the tip, because guesses jump back and forth
        if samples.last?.position != position { samples.append(Sample(position: position, time: time)) }
        samples.removeAll { time - $0.time > style.length }
        let ribbon = ribbon(to: expected, at: time)
        for (surface, layer) in layers {
            guard let layer = layer as? CAShapeLayer else { continue }
            var shift = CGAffineTransform(translationX: -surface.frame.minX, y: -surface.frame.minY)
            layer.path = ribbon?.copy(using: &shift)
        }
        return !samples.isEmpty
    }

    func press(_ isDown: Bool) {
        guard style.shape != .trail else { return }
        let scale = isDown ? style.pressedScale : 1
        let opacity = Float(isDown ? style.pressedOpacity : style.opacity)
        for (_, layer) in layers {
            // start from what is on screen, so a quick second click never jumps
            let current = layer.presentation() ?? layer
            for (path, from, to) in [("transform.scale", current.value(forKeyPath: "transform.scale"), scale as Any), ("opacity", current.opacity, opacity)] {
                let change = CABasicAnimation(keyPath: path)
                change.fromValue = from
                change.toValue = to
                change.duration = isDown ? 0.12 : 0.22
                change.timingFunction = .strongEaseOut
                layer.add(change, forKey: path)
                layer.setValue(to, forKeyPath: path)
            }
        }
    }

    // MARK: - drawing

    private static func make(_ style: FollowerStyle, scale: CGFloat) -> CALayer {
        let layer: CALayer
        switch style.shape {
        case .circle, .ring:
            layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: style.size, height: style.size)
            // corner radius and border cost no bitmap
            layer.cornerRadius = style.size / 2
            if style.shape == .ring {
                layer.borderWidth = style.width
                layer.borderColor = style.color
            } else {
                layer.backgroundColor = style.color
            }
        case .trail:
            let shape = CAShapeLayer()
            shape.fillColor = style.color
            shape.contentsScale = scale
            layer = shape
        case .spotlight:
            layer = spotlight(style)
        }
        layer.opacity = Float(style.opacity)
        return layer
    }

    /// A soft hole made of one small gradient and four plain rectangles, so no screen-sized bitmap is needed.
    private static func spotlight(_ style: FollowerStyle) -> CALayer {
        let holder = CALayer()
        let half = style.size * 0.75
        let hole = CAGradientLayer()
        hole.type = .radial
        hole.frame = CGRect(x: -half, y: -half, width: half * 2, height: half * 2)
        hole.startPoint = CGPoint(x: 0.5, y: 0.5)
        hole.endPoint = CGPoint(x: 1, y: 1)
        let clear = style.color.copy(alpha: 0) ?? style.color
        hole.colors = [clear, clear, style.color]
        hole.locations = [0, 0.62, 0.72]
        holder.addSublayer(hole)
        // each reaches a little over the hole's own dark rim, or a hairline shows between them
        let inner = half - 1
        for frame in [CGRect(x: -reach, y: -reach, width: reach * 2, height: reach - inner),
                      CGRect(x: -reach, y: inner, width: reach * 2, height: reach - inner),
                      CGRect(x: -reach, y: -half, width: reach - inner, height: half * 2),
                      CGRect(x: inner, y: -half, width: reach - inner, height: half * 2)] {
            let edge = CALayer()
            edge.frame = frame
            edge.backgroundColor = style.color
            holder.addSublayer(edge)
        }
        return holder
    }

    /// A brush pulled along the pointer's way: round everywhere, full width at the tip and thinner with age.
    private func ribbon(to tip: CGPoint, at time: CFTimeInterval) -> CGPath? {
        guard samples.count > 1 else { return nil }
        let points = samples.map { (center: $0.position, radius: style.width / 2 * (1 - (time - $0.time) / style.length)) }
            + [(center: tip, radius: style.width / 2)]
        let path = CGMutablePath()
        for index in 1..<points.count {
            let before = points[max(index - 2, 0)].center, from = points[index - 1]
            let to = points[index], after = points[min(index + 1, points.count - 1)].center
            // short straight pieces of a curve through the points
            let steps = min(max(Int(hypot(to.center.x - from.center.x, to.center.y - from.center.y) / 6), 1), 12)
            var last = from
            for step in 1...steps {
                let part = Double(step) / Double(steps)
                let next = (center: CGPoint.curve(before, from.center, to.center, after, part), radius: from.radius + (to.radius - from.radius) * part)
                path.addPiece(from: last, to: next)
                last = next
            }
        }
        return path
    }
}

private extension CGPoint {
    /// Catmull-Rom, which passes through every point.
    static func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: Double) -> CGPoint {
        func value(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
            0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
        }
        return CGPoint(x: value(a.x, b.x, c.x, d.x), y: value(a.y, b.y, c.y, d.y))
    }
}

private extension CGMutablePath {
    /// A circle at the end and the area between both circles. All pieces turn the same way, so overlaps fill instead of cutting holes.
    func addPiece(from a: (center: CGPoint, radius: Double), to b: (center: CGPoint, radius: Double)) {
        addEllipse(in: CGRect(x: b.center.x - b.radius, y: b.center.y - b.radius, width: b.radius * 2, height: b.radius * 2))
        let dx = b.center.x - a.center.x, dy = b.center.y - a.center.y, distance = hypot(dx, dy)
        guard distance > 0.01 else { return }
        let side = CGPoint(x: dy / distance, y: -dx / distance)
        move(to: CGPoint(x: a.center.x + side.x * a.radius, y: a.center.y + side.y * a.radius))
        addLine(to: CGPoint(x: b.center.x + side.x * b.radius, y: b.center.y + side.y * b.radius))
        addLine(to: CGPoint(x: b.center.x - side.x * b.radius, y: b.center.y - side.y * b.radius))
        addLine(to: CGPoint(x: a.center.x - side.x * a.radius, y: a.center.y - side.y * a.radius))
        closeSubpath()
    }
}

@MainActor
enum BurstLayers {
    /// `turn` places the piece on the circle around the pointer, from 0 to 1. `frozen` holds it at one moment, also from 0 to 1.
    static func play(_ style: BurstStyle, turn: Double, on surface: Surface, at position: CGPoint, frozen: Double? = nil,
                     completion: @escaping @MainActor () -> Void) {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: style.size, height: style.size)
        layer.position = surface.local(position)
        switch style.shape {
        case .ring:
            layer.cornerRadius = style.size / 2
            layer.borderWidth = style.from.width
            layer.borderColor = style.color
        case .circle:
            layer.cornerRadius = style.size / 2
            layer.backgroundColor = style.color
        case .square:
            layer.backgroundColor = style.color
        }

        let angle = turn * 2 * .pi
        var changes: [(String, Any, Any)] = [
            ("transform.scale", style.from.scale, style.to.scale),
            ("opacity", style.from.opacity, style.to.opacity),
            ("transform.rotation.z", 0, style.spin * .pi / 180),
            ("position.x", layer.position.x, layer.position.x + cos(angle) * style.spread),
            ("position.y", layer.position.y, layer.position.y + sin(angle) * style.spread + style.fall),
        ]
        if style.shape == .ring { changes.append(("borderWidth", style.from.width, style.to.width)) }
        let group = CAAnimationGroup()
        group.animations = changes.map { path, from, to in
            let animation = CABasicAnimation(keyPath: path)
            animation.fromValue = from
            animation.toValue = to
            // on the steep curve the shape would be invisible long before it arrives
            animation.timingFunction = path == "opacity" ? CAMediaTimingFunction(name: .linear) : .strongEaseOut
            return animation
        }
        group.duration = style.duration
        group.beginTime = style.delay > 0 ? CACurrentMediaTime() + style.delay : 0
        group.fillMode = .both
        group.isRemovedOnCompletion = false
        if let frozen {
            group.beginTime = 0
            group.speed = 0
            group.timeOffset = frozen * style.duration
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                layer.removeFromSuperlayer()
                completion()
            }
        }
        surface.root.addSublayer(layer)
        layer.add(group, forKey: nil)
        CATransaction.commit()
    }
}

extension CAMediaTimingFunction {
    @MainActor static let strongEaseOut = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
}
