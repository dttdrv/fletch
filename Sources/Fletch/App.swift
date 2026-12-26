import AppKit
import FletchCore
import SwiftUI

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private static let delegate = App()

    static func main() {
        NSApplication.shared.delegate = delegate
        NSApplication.shared.run()
    }

    private lazy var model = AppModel(library: Library(
        bundled: Bundle.main.resourceURL ?? Bundle.main.bundleURL,
        added: URL.applicationSupportDirectory.appending(path: "Fletch")))
    private var window: NSWindow?
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Installation.moveToApplications() { return }
        NSApp.mainMenu = makeMainMenu()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        let icon = Bundle.main.url(forResource: "menubar", withExtension: "svg").flatMap(NSImage.init(contentsOf:))
        icon?.isTemplate = true
        icon?.accessibilityDescription = "Fletch"
        statusItem.button?.image = icon
        keepCursorsApplied()
        if Installation.isInApplications { model.setUp() }

        let event = NSAppleEventManager.shared().currentAppleEvent
        let openedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !openedAtLogin { showWindow() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        showWindow()
        model.add(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    // MARK: - window

    @objc private func showWindow() {
        // the Dock icon is there only while the window is
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 740),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Fletch"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.acceptsMouseMovedEvents = true
            window.delegate = self
            let content = NSHostingController(rootView: MainView(model: model))
            content.sceneBridgingOptions = .toolbars
            window.contentViewController = content
            window.setContentSize(NSSize(width: 1040, height: 740))
            window.center()
            window.setFrameAutosaveName("main")
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        // drop the views too, so an idle Fletch holds almost nothing
        window = nil
        ArtCache.clear()
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: - keeping the cursors

    private func keepCursorsApplied() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
                     NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(checkCursors), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(checkCursors),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func checkCursors() {
        model.refresh()
    }

    // MARK: - menus

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.refresh()
        menu.removeAllItems()
        menu.addItem(.sectionHeader(title: "Cursors"))
        for choice in model.choices {
            let item = ActionItem(choice.name) { [model] in model.use(choice) }
            item.image = ArtCache.menuImage(choice)
            item.state = model.isActive(choice) ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Size"))
        let slider = NSMenuItem()
        slider.view = SizeMenuView(model: model)
        menu.addItem(slider)
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Plugins"))
        for plugin in model.plugins {
            let isOn = model.enabledPlugins.contains(plugin.id)
            let item = ActionItem(plugin.manifest.name) { [model] in model.setPlugin(plugin.id, enabled: !isOn) }
            item.image = plugin.manifest.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            item.state = isOn ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Open Fletch") { [weak self] in self?.showWindow() })
        let login = ActionItem("Open at Login") { [model] in model.opensAtLogin.toggle() }
        login.state = model.opensAtLogin ? .on : .off
        menu.addItem(login)
        menu.addItem(ActionItem("Quit Fletch") { NSApp.terminate(nil) })
    }

    private func show(_ page: Page) {
        model.page = page
        showWindow()
    }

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
            .separator(),
            ActionItem("Find", key: "f") { [weak self, model] in
                model.isSearching = true
                self?.show(.discover)
            },
        ]))
        menu.addItem(submenu("View", zip(Page.allCases, ["1", "2", "3"]).map { page, key in
            ActionItem(page.title, key: key) { [weak self] in self?.show(page) }
        }))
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

/// The pointer size, in the menu. The menu stays open while it moves.
private final class SizeMenuView: NSView {
    private let model: AppModel
    private let slider = NSSlider()

    init(model: AppModel) {
        self.model = model
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 26))
        slider.minValue = SystemPointer.sizes.lowerBound
        slider.maxValue = SystemPointer.sizes.upperBound
        slider.doubleValue = model.pointerSize
        slider.controlSize = .small
        slider.target = self
        slider.action = #selector(slide)
        slider.setAccessibilityLabel("Pointer size")
        slider.frame = bounds.insetBy(dx: 16, dy: 3)
        slider.autoresizingMask = .width
        autoresizingMask = .width
        addSubview(slider)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    @objc private func slide() {
        model.setPointerSize(slider.doubleValue)
        if NSApp.currentEvent?.type != .leftMouseDragged { model.finishPointerSize() }
    }
}
