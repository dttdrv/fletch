import CoreGraphics
import CursorSPI
import Foundation

/// The pointer size and colours from System Settings, Accessibility, Display.
@MainActor
public enum SystemPointer {
    public static let sizes: ClosedRange<Double> = 1...4

    /// The size in use now. macOS applies it to every cursor, also to the ones from a pack.
    ///
    /// Setting it changes the pointer at once. macOS does not let other apps save it, so it returns to
    /// `settingsSize` at the next login unless it is set again.
    public static var size: Double {
        get {
            var scale: Float = 1
            CGSGetCursorScale(CGSMainConnectionID(), &scale)
            return Double(scale)
        }
        set { CGSSetCursorScale(CGSMainConnectionID(), Float(min(max(newValue, sizes.lowerBound), sizes.upperBound))) }
    }

    /// The size saved in System Settings.
    public static var settingsSize: Double { (value("mouseDriverCursorSize") as? NSNumber)?.doubleValue ?? 1 }

    /// The colours chosen in System Settings, or nothing while they are the usual black and white.
    public static var settingsColors: Pack.Colors? {
        let colors = Pack.Colors(fill: color("cursorFill") ?? "#000000", outline: color("cursorOutline") ?? "#FFFFFF")
        return colors == Pack.Colors(fill: "#000000", outline: "#FFFFFF") ? nil : colors
    }

    private static let domain = "com.apple.universalaccess" as CFString

    private static func value(_ key: String) -> Any? {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key as CFString, domain)
    }

    private static func color(_ key: String) -> String? {
        guard let parts = value(key) as? [String: NSNumber] else { return nil }
        let bytes = ["red", "green", "blue"].compactMap { parts[$0].map { Int((min(max($0.doubleValue, 0), 1) * 255).rounded()) } }
        return bytes.count == 3 ? "#" + bytes.map { String(format: "%02X", $0) }.joined() : nil
    }
}
