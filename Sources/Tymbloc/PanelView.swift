import SwiftUI
import TymblocCore

struct PanelView: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions

    private var later: [Slot] {
        guard let next = store.next, store.current != nil else { return [] }
        return store.plan.slots(on: store.today).filter { $0.startDate > next.startDate }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let slot = store.current { now(slot) } else { dayOff }
            if store.notificationsBlocked { blocked }
            SaveWarning()
            if let next = store.next {
                Divider()
                upcoming(next)
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 340)
    }

    private func now(_ slot: Slot) -> some View {
        let left = Wording.minutes(from: store.now, to: slot.endDate)
        let total = Double(max(1, slot.end - slot.start))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Wording.name(slot.block)).font(.title2.bold()).lineLimit(2)
                Spacer()
                Text("\(Wording.length(left)) left")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.deepText)
            }
            ProgressView(value: min(total, max(0, total - Double(left))), total: total)
                .tint(Color.deepText)
                .accessibilityLabel("Time used in this block")
            Text(Wording.range(slot)).font(.callout).foregroundStyle(.secondary)
            let tasks = store.plan.tasks(on: slot.day, block: slot.block.id)
            if tasks.isEmpty, let project = store.plan.project(slot.block.project) {
                Text(project.name).fontWeight(.medium)
            }
            if !slot.block.detail.isEmpty {
                Text(slot.block.detail).foregroundStyle(.secondary)
            }
            ForEach(tasks) { TaskRow(task: $0, opens: false) }
            AddTaskField(slot: slot)
            NoteField(slot: slot, prompt: "Add a note for this block")
            FocusControls()
        }
    }

    private var dayOff: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today is off").font(.title2.bold())
            Text("No reminders until the next day starts.").foregroundStyle(.secondary)
            Button("Turn today back on") { store.change { $0.setOff(false, on: store.today) } }
        }
    }

    private var blocked: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Notifications are turned off for Tymbloc, so you will only hear reminders.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Notification Settings", action: openNotificationSettings)
        }
    }

    private func upcoming(_ next: Slot) -> some View {
        let wait = Wording.minutes(from: store.now, to: next.startDate)
        return VStack(alignment: .leading, spacing: 2) {
            Text("Up next").font(.callout.weight(.semibold)).foregroundStyle(.secondary).padding(.bottom, 2)
            row(next, trailing: "in \(Wording.length(wait))", strong: true)
            if !later.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(later) { row($0, trailing: Wording.clock($0.start), strong: false) }
                    }
                }
                .frame(height: min(CGFloat(later.count) * 26, 182))
            }
        }
    }

    private func row(_ slot: Slot, trailing: String, strong: Bool) -> some View {
        Button { actions.openCalendar(slot) } label: {
            HStack(spacing: 8) {
                KindDot(kind: slot.block.kind).frame(height: strong ? 30 : 14)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Wording.name(slot.block)).fontWeight(strong ? .semibold : .regular).lineLimit(1)
                    if strong {
                        Text(store.plan.summary(slot)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Text(trailing).monospacedDigit().foregroundStyle(.secondary)
            }
            .frame(height: strong ? 40 : 26)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button("Open Tymbloc") { actions.openCalendar(nil) }
            Spacer()
            StreakBadge()
            let speaks = store.plan.preferences.speaks
            Button {
                store.change { $0.preferences.speaks.toggle() }
                if speaks { actions.hush() }
            } label: {
                Image(systemName: speaks ? "speaker.wave.2" : "speaker.slash").frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help(speaks ? "Mute the voice" : "Turn the voice on")
            .accessibilityLabel(speaks ? "Mute the voice" : "Turn the voice on")
            Menu {
                if store.current != nil {
                    Button("Turn Today Off") { store.change { $0.setOff(true, on: store.today) } }
                }
                Button("Settings…") { actions.openSettings() }
                Divider()
                Button("Quit Tymbloc") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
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
