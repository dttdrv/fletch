import AppKit
import FletchCore
import SwiftUI

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let delegate = App()

    static func main() {
        NSApplication.shared.delegate = delegate
        NSApplication.shared.run()
    }

    private lazy var model = AppModel(library: Library(
        bundled: Bundle.main.resourceURL ?? Bundle.main.bundleURL,
        added: URL.applicationSupportDirectory.appending(path: "Fletch")))
    private var window: NSWindow?
    private var isQuitting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        model.start()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(activated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if Installation.hasJustInstalled { Task { await Installation.ejectDiskImage() } }

        let event = NSAppleEventManager.shared().currentAppleEvent
        let openedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        guard openedAtLogin else { return showWindow() }
        Task {
            await model.returnAfterLogin()
            // from the run loop, because quitting waits for a task and this one would be in its way
            if window == nil, model.rules.isEmpty { NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        showWindow()
        model.add(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    @objc private func activated(_ notification: Notification) {
        guard !isQuitting, !model.rules.isEmpty,
              let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        model.activate(app.bundleIdentifier)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !isQuitting { model.comeBack() }
    }

    /// Explicit Quit always leaves the global cursor on.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        isQuitting = true
        model.activate(nil)
        window?.orderOut(nil)
        Task {
            await model.finishChanges()
            // false if someone has opened Fletch again meanwhile
            sender.reply(toApplicationShouldTerminate: isQuitting)
        }
        return .terminateLater
    }

    // MARK: - window

    @objc private func showWindow() {
        isQuitting = false
        model.activate(Bundle.main.bundleIdentifier)
        // at login there is no window, and no Dock icon either
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let content = NSHostingController(rootView: MainView(model: model))
            content.sceneBridgingOptions = .toolbars
            let window = NSWindow(contentViewController: content)
            window.styleMask.insert(.fullSizeContentView)
            window.toolbarStyle = .unified
            window.title = "Fletch"
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.acceptsMouseMovedEvents = true
            window.delegate = self
            window.setContentSize(NSSize(width: 960, height: 720))
            window.center()
            window.setFrameAutosaveName("main")
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        if !model.rules.isEmpty {
            window = nil
            model.showsSettings = false
            NSApp.setActivationPolicy(.accessory)
            return
        }
        // after the window is gone. It would stay in front, dead, until the last change is finished
        NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)
    }

    func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
        // macOS ignores Quit for as long as a sheet is open, also at logout
        sheet.preventsApplicationTerminationWhenModal = false
        return rect
    }

    // MARK: - menu

    private func makeMainMenu() -> NSMenu {
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let item = NSMenuItem()
            item.submenu = NSMenu(title: title)
            items.forEach { item.submenu?.addItem($0) }
            return item
        }
        func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
            NSMenuItem(title: title, action: action, keyEquivalent: key)
        }
        let add = ActionItem("Choose a File…", key: "o") { [weak self, model] in
            self?.showWindow()
            FilePicker.choose(for: model)
        }
        let menu = NSMenu()
        menu.addItem(submenu("Fletch", [
            item("About Fletch", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            ActionItem("Settings…", key: ",") { [weak self, model] in
                self?.showWindow()
                model.showsSettings = true
            },
            .separator(),
            item("Hide Fletch", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Fletch", #selector(NSApplication.terminate(_:)), "q"),
        ]))
        menu.addItem(submenu("File", [add, .separator(), item("Close", #selector(NSWindow.performClose(_:)), "w")]))
        menu.addItem(submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            ActionItem("Paste", key: "v") { [model] in
                // pictures and files become a cursor, text goes where the caret is
                if !model.paste(), !NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) { model.searchPastedText() }
            },
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ]))
        let windowMenu = submenu("Window", [item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")])
        menu.addItem(windowMenu)
        NSApp.windowsMenu = windowMenu.submenu
        return menu
    }
}

private final class ActionItem: NSMenuItem {
    private let work: @MainActor () -> Void

    init(_ title: String, key: String = "", work: @escaping @MainActor () -> Void) {
        self.work = work
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used from a nib") }

    @objc @MainActor private func run() { work() }
}
