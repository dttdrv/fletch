import SwiftUI

/// How things move in Fletch. Typing and arrow keys move nothing.
enum Motion {
    /// Something under the pointer answers.
    static let answer = Animation.easeOut(duration: 0.15)
    /// Something goes to a new place.
    static let settle = Animation.spring(duration: 0.35, bounce: 0.1)
    /// Something arrives.
    static let arrive = Animation.spring(duration: 0.5, bounce: 0.25)
}

/// A small jump that ends in a soft landing.
private struct Hop: ViewModifier {
    let count: Int
    let height: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Pose { var lift = 0.0, tilt = 0.0, stretch = 1.0 }

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: reduceMotion ? 0 : count) { view, pose in
            view
                // what it gains in height it loses in width
                .scaleEffect(x: 1 / pose.stretch, y: pose.stretch, anchor: .bottom)
                .rotationEffect(.degrees(pose.tilt))
                .offset(y: -pose.lift * height)
        } keyframes: { _ in
            KeyframeTrack(\.stretch) {
                CubicKeyframe(0.88, duration: 0.08)
                CubicKeyframe(1.08, duration: 0.1)
                CubicKeyframe(1, duration: 0.14)
                CubicKeyframe(0.9, duration: 0.1)
                SpringKeyframe(1, duration: 0.35, spring: .bouncy)
            }
            KeyframeTrack(\.lift) {
                LinearKeyframe(0, duration: 0.08)
                CubicKeyframe(1, duration: 0.15)
                CubicKeyframe(0, duration: 0.15)
            }
            KeyframeTrack(\.tilt) {
                LinearKeyframe(0, duration: 0.08)
                CubicKeyframe(-9, duration: 0.15)
                SpringKeyframe(0, duration: 0.45, spring: .bouncy)
            }
        }
    }
}

extension View {
    /// Jumps each time `count` changes.
    func hops(_ count: Int, height: Double) -> some View { modifier(Hop(count: count, height: height)) }
}

/// A circle that opens from a point until it covers everything.
struct Iris: Shape {
    let center: UnitPoint
    var openness: Double
    /// Everything but the circle, for an even-odd fill.
    var isHole = false

    var animatableData: Double {
        get { openness }
        set { openness = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let middle = CGPoint(x: rect.minX + rect.width * center.x, y: rect.minY + rect.height * center.y)
        let reach = hypot(max(middle.x - rect.minX, rect.maxX - middle.x), max(middle.y - rect.minY, rect.maxY - middle.y)) * max(openness, 0)
        var path = Path(ellipseIn: CGRect(x: middle.x - reach, y: middle.y - reach, width: 2 * reach, height: 2 * reach))
        if isHole { path.addRect(rect.insetBy(dx: -reach, dy: -reach)) }
        return path
    }
}
