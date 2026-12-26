import CoreGraphics
import Foundation

/// Looks up plugin settings and keeps every number inside what is safe to draw.
struct Values {
    private let settings: [String: Plugin.SettingValue]
    init(_ settings: [String: Plugin.SettingValue]) { self.settings = settings }

    func number(_ amount: Plugin.Amount?, or fallback: Double, in range: ClosedRange<Double>) throws -> Double {
        let value: Double
        switch amount {
        case nil: value = fallback
        case .fixed(let number): value = number
        case .random(let bounds): value = .random(in: bounds)
        case .setting(let key):
            guard case .number(let number) = settings[key] else { throw FletchError("There is no number setting called “\(key)”.") }
            value = number
        }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    func color(_ paint: Plugin.Paint) throws -> CGColor {
        let text: String?
        switch paint {
        case .colors(let colors): text = colors.randomElement()
        case .setting(let key):
            guard case .color(let chosen) = settings[key] else { throw FletchError("There is no color setting called “\(key)”.") }
            text = chosen
        }
        guard let color = text.flatMap(CGColor.hex) else { throw FletchError("“\(text ?? "")” is not a color like #FF5A36.") }
        return color
    }
}

struct FollowerStyle {
    var shape: Plugin.Follower.Shape
    var color: CGColor
    var size: Double
    var width: Double
    var opacity: Double
    var length: Double
    var pressedScale: Double
    var pressedOpacity: Double

    init(_ follower: Plugin.Follower, _ values: Values) throws {
        shape = follower.shape
        color = try values.color(follower.color)
        size = try values.number(follower.size, or: 48, in: 1...2000)
        width = try values.number(follower.width, or: 4, in: 0.5...100)
        opacity = try values.number(follower.opacity, or: 1, in: 0...1)
        length = try values.number(follower.length, or: 0.3, in: 0.05...2)
        pressedScale = min(max(follower.pressed?.scale ?? 1, 0.1), 4)
        pressedOpacity = min(max(follower.pressed?.opacity ?? opacity, 0), 1)
    }
}

struct BurstStyle {
    struct State {
        var scale: Double, opacity: Double, width: Double
    }

    var shape: Plugin.Burst.Shape
    var color: CGColor
    var size: Double
    var width: Double
    var spread: Double
    var fall: Double
    var spin: Double
    var from: State
    var to: State
    var duration: Double
    var delay: Double

    init(_ burst: Plugin.Burst, _ values: Values) throws {
        shape = burst.shape
        color = try values.color(burst.color)
        size = try values.number(burst.size, or: 48, in: 1...1000)
        let width = try values.number(burst.width, or: 3, in: 0...100)
        self.width = width
        spread = try values.number(burst.spread, or: 0, in: 0...2000)
        fall = try values.number(burst.fall, or: 0, in: -2000...2000)
        spin = try values.number(burst.spin, or: 0, in: -3600...3600)
        func state(_ state: Plugin.Burst.State?) throws -> State {
            State(scale: try values.number(state?.scale, or: 1, in: 0...20), opacity: try values.number(state?.opacity, or: 1, in: 0...1),
                  width: try values.number(state?.width, or: width, in: 0...100))
        }
        from = try state(burst.from)
        to = try state(burst.to)
        duration = try values.number(burst.duration, or: 0.5, in: 0.05...5)
        delay = try values.number(burst.delay, or: 0, in: 0...5)
    }
}

extension Plugin.Manifest {
    /// Every piece one click throws, and where on the circle around the pointer it starts.
    func burst(for button: Plugin.Burst.Button, _ values: Values) -> [(style: BurstStyle, turn: Double)] {
        (click ?? []).filter { $0.button == nil || $0.button == button }.flatMap { burst in
            let count = Int((try? values.number(burst.count, or: 1, in: 1...100)) ?? 1)
            return (0..<count).compactMap { index in
                // settings were checked when the plugin was read
                (try? BurstStyle(burst, values)).map { ($0, (Double(index) + .random(in: 0...0.6)) / Double(count)) }
            }
        }
    }
}

extension CGColor {
    /// #RRGGBB in sRGB.
    public static func hex(_ text: String) -> CGColor? {
        guard text.hasPrefix("#"), text.count == 7, let value = UInt32(text.dropFirst(), radix: 16) else { return nil }
        func part(_ shift: UInt32) -> CGFloat { CGFloat(value >> shift & 0xFF) / 255 }
        return CGColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
    }
}
