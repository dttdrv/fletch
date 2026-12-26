import CoreGraphics
import Foundation

/// An effect around the pointer. It is a description, not a program: Fletch does all the drawing.
public struct Plugin: Identifiable, Sendable {
    public struct Manifest: Codable, Sendable {
        public var format: Int
        public var id: String
        public var name: String
        public var author: String
        public var license: String?
        public var summary: String?
        /// An SF Symbol name.
        public var symbol: String?
        /// The color behind the plugin in the app.
        public var backdrop: Pack.Backdrop?
        public var settings: [Setting]?
        public var follow: [Follower]?
        public var click: [Burst]?

        public var defaults: [String: SettingValue] {
            Dictionary((settings ?? []).map { ($0.key, $0.defaultValue) }, uniquingKeysWith: { first, _ in first })
        }
    }

    public enum Setting: Codable, Sendable, Identifiable {
        case color(key: String, label: String, value: String)
        case number(key: String, label: String, value: Double, range: ClosedRange<Double>)

        private enum Keys: String, CodingKey { case key, label, type, `default`, min, max }

        public init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: Keys.self)
            let key = try box.decode(String.self, forKey: .key)
            let label = try box.decode(String.self, forKey: .label)
            switch try box.decode(String.self, forKey: .type) {
            case "color":
                self = .color(key: key, label: label, value: try box.decode(String.self, forKey: .default))
            case "number":
                let min = try box.decode(Double.self, forKey: .min), max = try box.decode(Double.self, forKey: .max)
                guard min < max else {
                    throw DecodingError.dataCorruptedError(forKey: .min, in: box, debugDescription: "min must be below max")
                }
                self = .number(key: key, label: label, value: try box.decode(Double.self, forKey: .default), range: min...max)
            case let other:
                throw DecodingError.dataCorruptedError(forKey: .type, in: box, debugDescription: "unknown type \(other)")
            }
        }

        public func encode(to encoder: Encoder) throws {
            var box = encoder.container(keyedBy: Keys.self)
            try box.encode(key, forKey: .key)
            switch self {
            case .color(_, let label, let value):
                try box.encode(label, forKey: .label)
                try box.encode("color", forKey: .type)
                try box.encode(value, forKey: .default)
            case .number(_, let label, let value, let range):
                try box.encode(label, forKey: .label)
                try box.encode("number", forKey: .type)
                try box.encode(value, forKey: .default)
                try box.encode(range.lowerBound, forKey: .min)
                try box.encode(range.upperBound, forKey: .max)
            }
        }

        public var key: String {
            switch self {
            case .color(let key, _, _), .number(let key, _, _, _): key
            }
        }

        public var id: String { key }

        public var defaultValue: SettingValue {
            switch self {
            case .color(_, _, let value): .color(value)
            case .number(_, _, let value, _): .number(value)
            }
        }
    }

    public enum SettingValue: Codable, Sendable, Equatable {
        case color(String), number(Double)
    }

    /// Stays on the pointer.
    public struct Follower: Codable, Sendable {
        public enum Shape: String, Codable, Sendable { case circle, ring, spotlight, trail }

        public struct Pressed: Codable, Sendable {
            public var scale: Double?
            public var opacity: Double?
        }

        public var shape: Shape
        public var color: Paint
        public var size: Amount?
        public var width: Amount?
        public var opacity: Amount?
        /// Seconds a trail stays.
        public var length: Amount?
        public var pressed: Pressed?
    }

    /// Drawn once at every click.
    public struct Burst: Codable, Sendable {
        public enum Shape: String, Codable, Sendable { case circle, ring, square }
        public enum Button: String, Codable, Sendable { case left, right }

        public struct State: Codable, Sendable {
            public var scale: Amount?
            public var opacity: Amount?
            public var width: Amount?
        }

        public var shape: Shape
        public var color: Paint
        /// Leave out for both buttons.
        public var button: Button?
        public var count: Amount?
        public var size: Amount?
        public var width: Amount?
        /// How far the pieces fly.
        public var spread: Amount?
        /// How far they drop on the way.
        public var fall: Amount?
        /// Degrees.
        public var spin: Amount?
        public var from: State?
        public var to: State?
        public var duration: Amount
        public var delay: Amount?
    }

    /// A number, `"$key"` for a setting, or `[low, high]` for a random value each time.
    public enum Amount: Codable, Sendable {
        case fixed(Double), setting(String), random(ClosedRange<Double>)

        public init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if let number = try? box.decode(Double.self) {
                self = .fixed(number)
            } else if let pair = try? box.decode([Double].self) {
                guard pair.count == 2, pair[0] <= pair[1] else {
                    throw DecodingError.dataCorruptedError(in: box, debugDescription: "a random value is written as [low, high]")
                }
                self = .random(pair[0]...pair[1])
            } else {
                self = .setting(try box.decode(SettingReference.self).key)
            }
        }

        public func encode(to encoder: Encoder) throws {
            var box = encoder.singleValueContainer()
            switch self {
            case .fixed(let number): try box.encode(number)
            case .random(let range): try box.encode([range.lowerBound, range.upperBound])
            case .setting(let key): try box.encode("$" + key)
            }
        }
    }

    /// A colour, `"$key"` for a setting, or a list to pick from.
    public enum Paint: Codable, Sendable {
        case colors([String]), setting(String)

        public init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if let reference = try? box.decode(SettingReference.self) {
                self = .setting(reference.key)
            } else {
                let colors = try (try? box.decode([String].self)) ?? [box.decode(String.self)]
                guard !colors.isEmpty, colors.allSatisfy({ CGColor.hex($0) != nil }) else {
                    throw DecodingError.dataCorruptedError(in: box, debugDescription: "a color is written as #FF5A36")
                }
                self = .colors(colors)
            }
        }

        public func encode(to encoder: Encoder) throws {
            var box = encoder.singleValueContainer()
            switch self {
            case .colors(let colors): try box.encode(colors)
            case .setting(let key): try box.encode("$" + key)
            }
        }
    }

    private struct SettingReference: Decodable {
        let key: String
        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            let text = try box.decode(String.self)
            guard text.hasPrefix("$") else {
                throw DecodingError.dataCorruptedError(in: box, debugDescription: "a setting is written as $key")
            }
            key = String(text.dropFirst())
        }
    }

    public let manifest: Manifest
    public let folder: URL
    public var id: String { manifest.id }

    public init(folder: URL) throws {
        self.folder = folder
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: folder.appending(path: "plugin.json")))
        } catch let error as DecodingError {
            throw FletchError("The plugin “\(folder.lastPathComponent)” has a mistake in plugin.json: \(error.reason).")
        }
        guard manifest.format == 1 else { throw FletchError("“\(manifest.name)” needs a newer version of Fletch.") }
        try Package.check(id: manifest.id)
        guard !(manifest.follow ?? []).isEmpty || !(manifest.click ?? []).isEmpty else {
            throw FletchError("“\(manifest.name)” does nothing. It needs “follow” or “click”.")
        }
        // resolving with the defaults finds a wrong setting name now, not at the first click
        let values = Values(manifest.defaults)
        try manifest.follow?.forEach { _ = try FollowerStyle($0, values) }
        try manifest.click?.forEach { _ = try BurstStyle($0, values) }
    }
}

private extension DecodingError {
    var reason: String {
        func place(_ context: Context) -> String { context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".") }
        return switch self {
        case .keyNotFound(let key, let context): "“\(([place(context)].filter { !$0.isEmpty } + [key.stringValue]).joined(separator: "."))” is missing"
        case .dataCorrupted(let context), .typeMismatch(_, let context), .valueNotFound(_, let context):
            "\(place(context)): \(context.debugDescription)"
        @unknown default: "it cannot be read"
        }
    }
}
