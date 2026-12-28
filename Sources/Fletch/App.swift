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

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Installation.moveToApplications() { return }
        NSApp.mainMenu = makeMainMenu()
        if Installation.isInApplications { model.setUp() }

        let event = NSAppleEventManager.shared().currentAppleEvent
        let openedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        guard openedAtLogin else { return showWindow() }
        Task {
            await model.returnAfterLogin()
            // from the run loop, because quitting waits for a task and this one would be in its way
            if window == nil { NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0) }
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

    func applicationDidBecomeActive(_ notification: Notification) {
        // someone may come back from System Settings
        model.refresh()
    }

    /// The cursors stay on without Fletch, so nothing has to keep running.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await model.finishChanges()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    // MARK: - window

    @objc private func showWindow() {
        // at login there is no window, and no Dock icon either
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 740),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Fletch"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.acceptsMouseMovedEvents = true
            window.delegate = self
            window.contentViewController = NSHostingController(rootView: MainView(model: model))
            window.setContentSize(NSSize(width: 1040, height: 740))
            window.center()
            window.setFrameAutosaveName("main")
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.terminate(nil)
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
        let add = ActionItem("Add Your Own…", key: "o") { [weak self, model] in
            self?.showWindow()
            FilePicker.choose(for: model)
        }
        let menu = NSMenu()
        menu.addItem(submenu("Fletch", [
            item("About Fletch", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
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
            item("Paste", #selector(NSText.paste(_:)), "v"),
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
