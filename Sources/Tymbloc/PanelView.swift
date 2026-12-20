import SwiftUI
import TymblocCore

struct PanelView: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.plan.timer != nil || store.current != nil { FocusCard(inTray: true) } else { dayOff }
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
            if store.notificationsBlocked {
                HStack(spacing: 8) {
                    Text("Notifications are off.").font(.callout).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Turn On", action: openNotificationSettings).buttonStyle(SoftButtonStyle())
                }
            }
            SaveWarning()
            footer
        }
        .padding(16)
        .frame(width: 320)
    }

    private var dayOff: some View {
        HStack(spacing: 12) {
            Image(systemName: "beach.umbrella.fill").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Today is off").font(.title3.bold())
                Text("No reminders today").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Turn On") { store.change { $0.setOff(false, on: store.today) } }.buttonStyle(SoftButtonStyle())
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if store.plan.timer == nil, let next = store.next {
                Text("Next: \(Wording.name(next.block)), \(Wording.clock(next.start))").font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button("Open") { actions.openCalendar(nil) }.buttonStyle(SoftButtonStyle()).help("Open Tymbloc")
            Menu {
                if store.current != nil {
                    Button("Make This Block 15 Minutes Longer") { store.extendBlock(by: 15) }
                    Button("Start the Next Block Now") { store.startNextBlock() }
                    Button("Turn Today Off") { store.change { $0.setOff(true, on: store.today) } }
                    Divider()
                }
                Button(store.plan.preferences.speaks ? "Mute the Voice" : "Turn the Voice On") {
                    store.change { $0.preferences.speaks.toggle() }
                    if !store.plan.preferences.speaks { actions.hush() }
                }
                Button("Settings…") { actions.openSettings() }
                Divider()
                Button("Quit Tymbloc") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More")
        }
    }
}

@MainActor func openNotificationSettings() {
    let id = Bundle.main.bundleIdentifier ?? ""
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!)
}
