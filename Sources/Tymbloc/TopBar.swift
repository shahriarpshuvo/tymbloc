import AppKit
import SwiftUI
import TymblocCore

final class TopBar: NSObject, NSToolbarDelegate {
    private static let left = NSToolbarItem.Identifier("left")
    private static let right = NSToolbarItem.Identifier("right")
    private let views: [NSToolbarItem.Identifier: NSView]

    init(_ window: NSWindow, _ wrap: (AnyView) -> AnyView) {
        func host(_ view: some View) -> NSView {
            let host = NSHostingView(rootView: wrap(AnyView(view.labelStyle(.titleAndIcon).frame(height: 36).fixedSize())))
            host.sizingOptions = [.intrinsicContentSize]
            return host
        }
        views = [Self.left: host(TopLeft()), Self.right: host(TopRight())]
        super.init()
        let toolbar = NSToolbar(identifier: "main")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = NSColor(Color.side)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [Self.left, .flexibleSpace, Self.right] }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let view = views[id] else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.view = view
        item.isBordered = false
        item.visibilityPriority = .high
        return item
    }
}

private struct TopLeft: View {
    @AppStorage("tab") private var savedTab = MainView.Tab.calendar.rawValue
    @AppStorage("showsSidebar") private var showsSidebar = true

    var body: some View {
        HStack(spacing: 8) {
            Button { showsSidebar.toggle() } label: { Image(systemName: "sidebar.left") }
                .buttonStyle(IconButtonStyle(on: showsSidebar))
                .help(showsSidebar ? "Hide the sidebar" : "Show the sidebar")
                .accessibilityLabel(showsSidebar ? "Hide the sidebar" : "Show the sidebar")
            Choices(options: MainView.Tab.allCases.map { ($0.rawValue, $0.rawValue, $0.icon) }, selection: $savedTab)
        }
    }
}

private struct TopRight: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions

    var body: some View {
        HStack(spacing: 8) {
            FocusButton()
            StreakBadge().padding(.horizontal, 6)
            Button { store.adding = store.adding == nil ? .task : nil } label: { Label("New", systemImage: "plus") }
                .buttonStyle(StrongButtonStyle())
                .help("Add a task, a block or a journal note")
                .popover(isPresented: Binding(get: { store.adding != nil }, set: { if !$0 { store.adding = nil } }), arrowEdge: .bottom) { AddPopover() }
            Button { actions.openSettings() } label: { Image(systemName: "gearshape") }
                .buttonStyle(IconButtonStyle())
                .help("Settings")
                .accessibilityLabel("Settings")
        }
    }
}
