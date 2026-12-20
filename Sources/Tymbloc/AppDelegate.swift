import AppKit
import ServiceManagement
import SwiftUI
import TymblocCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = Store()
    private lazy var voice = Voice(store: store)
    private lazy var toolbox = Toolbox(store: store)
    private lazy var assistant = Assistant(store: store, toolbox: toolbox)
    private var server: ToolServer?
    private let agenda = Agenda()
    private lazy var recorder = Recorder(store: store)
    private lazy var music = Music(store: store)
    private var announcer: Announcer!
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var calendarWindow: NSWindow?
    private var topBar: TopBar?
    private var settingsWindow: NSWindow?

    private var actions: Actions {
        Actions(
            openCalendar: { [weak self] in self?.showCalendar($0) },
            openSettings: { [weak self] in self?.showSettings() },
            add: { [weak self] in self?.showAdd($0) },
            preview: { [weak self] in self?.voice.preview($0) },
            hush: { [weak self] in self?.voice.stop() }
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        Look.apply()
        UserDefaults.standard.set(MainView.Tab.board.rawValue, forKey: "tab")
        let position = "NSStatusItem Preferred Position tymbloc"
        if UserDefaults.standard.object(forKey: position) == nil {
            UserDefaults.standard.set(200, forKey: position)
        }
        UserDefaults.standard.register(defaults: ["NSStatusItemSpacing": 0, "NSStatusItemSelectionPadding": 0])
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "tymbloc"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.imageHugsTitle = true
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)

        announcer = Announcer(store: store, voice: voice)
        announcer.onOpen = { [weak self] in self?.showPanel() }

        let panel = NSHostingController(rootView: PanelView().environment(store).environment(music).environment(\.actions, actions))
        panel.sizingOptions = .preferredContentSize
        popover.contentViewController = panel
        popover.behavior = .transient

        trackStatus()
        server = ToolServer(folder: store.folder) { [toolbox] in answerMCP($0, toolbox) }
        if store.isFirstLaunch {
            if ProcessInfo.processInfo.environment["TYMBLOC_DATA"] == nil {
                try? SMAppService.mainApp.register()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.showPanel() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showCalendar(nil) }
        return true
    }

    private func trackStatus() {
        withObservationTracking {
            renderStatus()
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackStatus() }
        }
        music.follow()
    }

    private func renderStatus() {
        guard let button = statusItem.button else { return }
        announcer?.watchTimer()
        if let timer = store.plan.timer {
            let left = timer.remaining(at: store.now)
            let name = timer.isBreak ? "Break" : store.current.map { Wording.short($0.block) } ?? "Focus"
            button.title = "\(name), \(Wording.timer(left))"
            button.image = timer.resumed == nil ? Self.symbol("pause.circle")
                : timer.isBreak ? Self.symbol("cup.and.saucer.fill") : Self.ring(1 - Double(left) / Double(max(1, timer.length)))
            button.setAccessibilityLabel("\(timer.title), \(Wording.words(max(1, left / 60))) left")
        } else if let slot = store.current {
            let left = Wording.minutes(from: store.now, to: slot.endDate)
            let total = max(1, slot.end - slot.start)
            let title = Wording.name(slot.block)
            button.title = "\(Wording.short(slot.block)), \(Wording.length(left))"
            button.image = Self.ring(1 - Double(left) / Double(total))
            button.setAccessibilityLabel("\(title), \(Wording.words(left)) left")
        } else {
            button.title = "Off"
            button.image = Self.ring(0)
            button.setAccessibilityLabel("Tymbloc, day off")
        }
        let text = (button.title as NSString).size(withAttributes: [.font: button.font!]).width
        statusItem.length = ceil(text) + (button.image?.size.width ?? 0) + 4
    }

    private static func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
    }

    private static func ring(_ progress: Double) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            let center = NSPoint(x: 8, y: 8)
            let track = NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 12, height: 12))
            track.lineWidth = 2.5
            NSColor.black.withAlphaComponent(0.3).setStroke()
            track.stroke()
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 6, startAngle: 90, endAngle: 90 - 360 * min(1, max(0.02, progress)), clockwise: true)
            arc.lineWidth = 2.5
            arc.lineCapStyle = .round
            NSColor.black.setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func togglePanel() {
        popover.isShown ? popover.performClose(nil) : showPanel()
    }

    private func showPanel() {
        guard let button = statusItem.button, !popover.isShown else { return }
        store.now = Date()
        announcer.refreshPermission()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showCalendar(_ slot: Slot?) {
        popover.performClose(nil)
        store.focus = slot?.day ?? store.today
        if let slot { store.select(slot) }
        if calendarWindow == nil {
            let window = makeWindow("Tymbloc", MainView(), size: NSSize(width: 1180, height: 780))
            window.minSize = NSSize(width: 720, height: 520)
            topBar = TopBar(window) { AnyView(self.inject($0)) }
            window.setFrameAutosaveName("main")
            calendarWindow = window
        }
        present(calendarWindow!)
    }

    private func showAdd(_ kind: AddKind) {
        showCalendar(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.store.adding = kind }
    }

    @objc private func addTask() { showAdd(.task) }
    @objc private func addBlock() { showAdd(.block) }
    @objc private func addNote() { showAdd(.journal) }

    @objc private func showSettings() {
        popover.performClose(nil)
        announcer.refreshPermission()
        if settingsWindow == nil {
            let window = makeWindow("Tymbloc Settings", SettingsView(), size: NSSize(width: 580, height: 660))
            window.minSize = NSSize(width: 520, height: 420)
            settingsWindow = window
        }
        present(settingsWindow!)
    }

    private func makeWindow(_ title: String, _ view: some View, size: NSSize) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        let host = NSHostingView(rootView: inject(view))
        host.sizingOptions = []
        window.contentView = host
        window.center()
        return window
    }

    private func inject(_ view: some View) -> some View {
        view.environment(store).environment(voice).environment(assistant).environment(agenda).environment(recorder).environment(music).environment(\.actions, actions)
    }

    private func present(_ window: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { store.undo }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async {
            let open = [self.calendarWindow, self.settingsWindow].contains { $0?.isVisible == true || $0?.isMiniaturized == true }
            if !open { NSApp.setActivationPolicy(.accessory) }
        }
    }

    @objc private func openCalendarFromMenu() { showCalendar(nil) }

    private func makeMenu() -> NSMenu {
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let item = NSMenuItem()
            item.submenu = NSMenu(title: title)
            items.forEach { item.submenu!.addItem($0) }
            return item
        }
        func item(_ title: String, _ action: Selector, _ key: String, _ target: AnyObject? = nil, _ flags: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = flags
            item.target = target
            return item
        }
        let menu = NSMenu()
        menu.addItem(submenu("Tymbloc", [
            item("Settings…", #selector(showSettings), ",", self),
            .separator(),
            item("Hide Tymbloc", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Tymbloc", #selector(NSApplication.terminate(_:)), "q"),
        ]))
        menu.addItem(submenu("File", [
            item("New Task", #selector(addTask), "n", self),
            item("New Block", #selector(addBlock), "b", self, [.command, .shift]),
            item("New Journal Note", #selector(addNote), "j", self, [.command, .shift]),
        ]))
        menu.addItem(submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", nil, [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ]))
        menu.addItem(submenu("Window", [
            item("Tymbloc", #selector(openCalendarFromMenu), "0", self),
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ]))
        return menu
    }
}
