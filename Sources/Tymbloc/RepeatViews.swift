import SwiftUI
import TymblocCore

struct RepeatPicker: View {
    private enum Choice: String, CaseIterable {
        case once = "Only this day", daily = "Every day", weekly = "Chosen weekdays", biweekly = "Every 2 weeks", monthly = "Monthly"
    }

    let rule: Repeat?
    let day: Day
    let change: (Repeat?) -> Void

    private var choice: Choice {
        switch rule?.unit {
        case nil: .once
        case .day: .daily
        case .week: rule!.interval == 1 ? .weekly : .biweekly
        case .month: .monthly
        }
    }

    var body: some View {
        Picker("Repeats", selection: Binding(get: { choice }, set: set)) {
            ForEach(Choice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        if let rule, rule.unit == .week {
            LabeledContent("On") {
                HStack(spacing: 3) {
                    ForEach(Day.weekdayOrder, id: \.self) { weekday in
                        let on = rule.weekdays.contains(weekday)
                        Button { toggle(weekday, rule) } label: {
                            Text(Day.weekdayNames[weekday - 1].prefix(2))
                                .font(.caption.weight(.semibold))
                                .frame(width: 24, height: 24)
                                .foregroundStyle(on ? .white : .primary)
                                .background(on ? Color.deep : Color.primary.opacity(0.08), in: .circle)
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Day.weekdayNames[weekday - 1])
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func set(_ choice: Choice) {
        switch choice {
        case .once: change(nil)
        case .daily: change(Repeat(.day, from: day))
        case .weekly: change(Repeat(.week, weekdays: rule?.weekdays ?? [], from: day))
        case .biweekly: change(Repeat(.week, interval: 2, weekdays: rule?.weekdays ?? [], from: day))
        case .monthly: change(Repeat(.month, from: day))
        }
    }

    private func toggle(_ weekday: Int, _ rule: Repeat) {
        var next = rule
        if let i = next.weekdays.firstIndex(of: weekday) {
            guard next.weekdays.count > 1 else { return }
            next.weekdays.remove(at: i)
        } else {
            next.weekdays = (next.weekdays + [weekday]).sorted()
        }
        change(next)
    }
}

struct AddBlockForm: View {
    @Environment(Store.self) private var store
    let close: () -> Void
    @State private var title = ""
    @State private var kind = Kind.routine
    @State private var start = 1080
    @State private var length = 60
    @State private var project: String?
    @State private var rule: Repeat?

    private var day: Day { store.focus }

    private var shortened: [String] {
        var trial = store.plan
        let before = trial.slots(on: day)
        trial.addBlock(Block(kind: kind, title: title, start: start), length: length, on: day, rule: rule, today: store.today)
        let after = Dictionary(trial.slots(on: day).map { ($0.block.id, $0) }) { a, _ in a }
        return before.filter { old in after[old.block.id].map { $0.start != old.start || $0.end != old.end } ?? true }.map { Wording.name($0.block) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New block on \(day.short)").font(.headline)
            Form {
                TextField("Name", text: $title, prompt: Text("Gym"))
                Picker("Type", selection: $kind) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                TimeField(label: "Starts", minute: start) { start = ($0 % 1440 + 1440) % 1440 }
                TimeField(label: "Ends", minute: start + length) { length = max(Plan.shortest, (($0 - start) % 1440 + 1440) % 1440) }
                ProjectPicker(selection: $project)
                RepeatPicker(rule: rule, day: day) { rule = $0 }
            }
            .formStyle(.columns)
            Text("Takes time from \(shortened.formatted(.list(type: .and))).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction).buttonStyle(SoftButtonStyle())
                Button("Add Block") {
                    let block = Block(kind: kind, title: title.trimmingCharacters(in: .whitespaces), start: start, project: project)
                    store.addBlock(block, length: length, on: day, rule: rule)
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(StrongButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear {
            if day == store.today, let next = store.next { start = next.start % 1440 }
        }
    }
}
