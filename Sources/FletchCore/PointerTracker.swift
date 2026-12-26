import AppKit

/// Reports where the pointer will be when the next frame is on screen, once per frame, while it moves.
///
/// Mouse events arrive between frames and a window drawn from them trails the real pointer, which the display
/// hardware moves on its own. Reading the position at the start of each frame and looking ahead by the time the
/// frame needs to reach the screen closes that gap.
@MainActor
final class PointerTracker: NSObject {
    /// Return true to get another frame although the pointer rests.
    var onFrame: (_ expected: CGPoint, _ position: CGPoint, _ time: CFTimeInterval) -> Bool = { _, _, _ in false }

    private var link: CADisplayLink?
    private var last: (position: CGPoint, time: CFTimeInterval)?
    private var velocity = CGVector.zero
    private var restingFrames = 0

    /// From the top left of the main screen.
    static var position: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    func wake() {
        restingFrames = 0
        guard link == nil else {
            link?.isPaused = false
            return
        }
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
        guard let link = screen?.displayLink(target: self, selector: #selector(step)) else { return }
        let rate = Float(screen?.maximumFramesPerSecond ?? 60)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Also call when displays change, the link belongs to one of them.
    func stop() {
        link?.invalidate()
        link = nil
        last = nil
        velocity = .zero
    }

    @objc private func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let position = Self.position
        if let last, now > last.time {
            let elapsed = now - last.time
            let current = elapsed < 0.05
                ? CGVector(dx: (position.x - last.position.x) / elapsed, dy: (position.y - last.position.y) / elapsed)
                : .zero
            // one noisy sample must not throw the shape forward
            velocity = CGVector(dx: (velocity.dx + current.dx) / 2, dy: (velocity.dy + current.dy) / 2)
            if position == last.position {
                restingFrames += 1
                velocity = .zero
            } else {
                restingFrames = 0
            }
        }
        last = (position, now)

        // the window server shows this frame one refresh after the link's own target
        let lead = max(0, link.targetTimestamp - now) + link.duration
        let expected = CGPoint(x: position.x + velocity.dx * lead, y: position.y + velocity.dy * lead)
        let wantsMore = onFrame(expected, position, now)
        if restingFrames > 12, !wantsMore {
            link.isPaused = true
            last = nil
            velocity = .zero
        }
    }
}
