import CoreGraphics
import CursorSPI
import Foundation

/// The pointer size and colors from System Settings, Accessibility, Display.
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

    /// True if the pointer is not the usual black and white. macOS can then show its own pointer instead of ours.
    public static var hasChosenColors: Bool {
        isChosen("cursorFill", usual: 0) || isChosen("cursorOutline", usual: 1)
    }

    public static let settingsPage = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Display")!

    private static let domain = "com.apple.universalaccess" as CFString

    private static func value(_ key: String) -> Any? {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key as CFString, domain)
    }

    private static func isChosen(_ key: String, usual: Double) -> Bool {
        guard let parts = value(key) as? [String: NSNumber] else { return false }
        return ["red", "green", "blue"].contains { abs((parts[$0]?.doubleValue ?? usual) - usual) > 0.01 }
    }
}
