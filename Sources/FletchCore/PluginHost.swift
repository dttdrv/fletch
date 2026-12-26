import AppKit

/// Runs the plugins that are on. With none on there is no window, no event monitor and no display link.
@MainActor
public final class PluginHost {
    private struct Running {
        var plugin: Plugin
        var values: Values
        var followers: [FollowerLayers] = []
    }

    private static let maximumPieces = 400

    private var running: [String: Running] = [:]
    private var windows: [OverlayWindow] = []
    private var monitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    private var pieces = 0
    private let tracker = PointerTracker()

    public init() {
        tracker.onFrame = { [weak self] in self?.move(to: $0, from: $1, time: $2) ?? false }
    }

    public var runningIDs: Set<String> { Set(running.keys) }

    public func start(_ plugin: Plugin, settings: [String: Plugin.SettingValue]) throws {
        guard running[plugin.id] == nil else { return }
        if running.isEmpty { open() }
        running[plugin.id] = Running(plugin: plugin, values: Values(settings))
        try rebuildFollowers(of: plugin.id)
    }

    public func stop(_ id: String) {
        guard let old = running.removeValue(forKey: id) else { return }
        withoutAnimation { old.followers.forEach { $0.remove() } }
        if running.isEmpty { close() }
    }

    public func update(_ id: String, settings: [String: Plugin.SettingValue]) throws {
        guard running[id] != nil else { return }
        running[id]?.values = Values(settings)
        try rebuildFollowers(of: id)
    }

    private func rebuildFollowers(of id: String) throws {
        guard let current = running[id] else { return }
        let styles = try (current.plugin.manifest.follow ?? []).map { try FollowerStyle($0, current.values) }
        withoutAnimation {
            current.followers.forEach { $0.remove() }
            running[id]?.followers = styles.map { FollowerLayers($0, on: windows.map(\.surface), at: PointerTracker.position) }
        }
    }

    // MARK: - screens and events

    private func open() {
        openWindows()
        // the global monitor sees every app except our own, the local one sees only ours
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                                             .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] in self?.handle($0) },
            NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] in self?.handle($0); return $0 },
        ].compactMap(\.self)
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.screensChanged() } }
    }

    private func close() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        screenObserver.map(NotificationCenter.default.removeObserver)
        screenObserver = nil
        tracker.stop()
        closeWindows()
    }

    private func openWindows() {
        windows = NSScreen.screens.map(OverlayWindow.init)
    }

    private func closeWindows() {
        windows.forEach { $0.close() }
        windows = []
    }

    private func screensChanged() {
        tracker.stop()
        closeWindows()
        openWindows()
        // the styles were valid a moment ago, only the windows are new
        for id in running.keys { try? rebuildFollowers(of: id) }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            press(true)
            click(event.type == .leftMouseDown ? .left : .right)
        case .leftMouseUp, .rightMouseUp:
            press(false)
        default:
            if running.values.contains(where: { !$0.followers.isEmpty }) { tracker.wake() }
        }
    }

    // MARK: - drawing

    private func move(to expected: CGPoint, from position: CGPoint, time: CFTimeInterval) -> Bool {
        var wantsMore = false
        withoutAnimation {
            for effect in running.values {
                for follower in effect.followers where follower.move(to: expected, from: position, time: time) { wantsMore = true }
            }
        }
        return wantsMore
    }

    private func press(_ isDown: Bool) {
        for effect in running.values { effect.followers.forEach { $0.press(isDown) } }
    }

    private func click(_ button: Plugin.Burst.Button) {
        let position = PointerTracker.position
        guard let surface = windows.first(where: { $0.surface.frame.contains(position) })?.surface else { return }
        for effect in running.values {
            for (style, turn) in effect.plugin.manifest.burst(for: button, effect.values) where pieces < Self.maximumPieces {
                pieces += 1
                BurstLayers.play(style, turn: turn, on: surface, at: position) { [weak self] in self?.pieces -= 1 }
            }
        }
    }
}

@MainActor
func withoutAnimation(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
}
