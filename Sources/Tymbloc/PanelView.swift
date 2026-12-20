import SwiftUI
import TymblocCore

struct PanelView: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FocusCard().overlay(alignment: .topTrailing) { if store.current != nil { blockMenu.offset(x: 6, y: 3) } }
            if store.current != nil { TodayLine() }
            if store.plan.timer == nil, let slot = store.plan.unanswered(now: store.now).last {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Did you do \(Wording.name(slot.block))?").fontWeight(.semibold).lineLimit(1)
                    StatusButtons(slot: slot)
                }
            }
            if let slot = store.current {
                let tasks = store.plan.tasks(on: slot.day, block: slot.block.id).filter { $0.stage != .cancelled }
                if !tasks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) { ForEach(tasks.prefix(4)) { TaskRow(task: $0, opens: false) } }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus").foregroundStyle(.secondary)
                TextField("Add a task", text: $text, prompt: Text("Add a task")).labelsHidden().textFieldStyle(.plain).onSubmit {
                    store.quickAdd(text, to: store.current)
                    text = ""
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 9))
            if let next = store.next { upcoming(next) }
            if store.notificationsBlocked {
                HStack(spacing: 8) {
                    Text("Notifications are off.").font(.callout).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Turn On", action: openNotificationSettings).buttonStyle(SoftButtonStyle())
                }
            }
            SaveWarning()
            MusicRow()
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
    }

    private func upcoming(_ slot: Slot) -> some View {
        HStack(spacing: 8) {
            Text("Next").foregroundStyle(.secondary)
            Text(Wording.name(slot.block)).fontWeight(.medium).lineLimit(1)
            Spacer(minLength: 0)
            Text(Wording.clock(slot.start)).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.14)) }
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Open") { actions.openCalendar(nil) }.buttonStyle(SoftButtonStyle()).help("Open Tymbloc")
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                icon("gearshape", "Settings") { actions.openSettings() }
                icon("rectangle.portrait.and.arrow.right", "Exit Tymbloc") { NSApp.terminate(nil) }
            }
            .padding(.trailing, -6)
        }
    }

    private func icon(_ image: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: image) }.buttonStyle(IconButtonStyle()).help(name).accessibilityLabel(name)
    }

    private var blockMenu: some View {
        Menu {
            Button("Make This Block 15 Minutes Longer") { store.extendBlock(by: 15) }
            Button("Start the Next Block Now") { store.startNextBlock() }
            Button("Turn Today Off") { store.change { $0.setOff(true, on: store.today) } }
            Divider()
            Button(store.plan.preferences.speaks ? "Mute the Voice" : "Turn the Voice On") {
                store.change { $0.preferences.speaks.toggle() }
                if !store.plan.preferences.speaks { actions.hush() }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 28, height: 28)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More for this block")
    }
}

@MainActor func openNotificationSettings() {
    let id = Bundle.main.bundleIdentifier ?? ""
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!)
}
