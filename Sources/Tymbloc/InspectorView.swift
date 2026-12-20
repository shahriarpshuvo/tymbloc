import SwiftUI
import TymblocCore

struct InspectorView: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions
    let slot: Slot
    @State private var confirmsDelete = false

    private var block: Block { slot.block }

    private func bind<T>(_ path: WritableKeyPath<Block, T>) -> Binding<T> {
        Binding(
            get: { store.plan.slot(on: slot.day, block.id)?.block[keyPath: path] ?? block[keyPath: path] },
            set: { value in store.change { $0.update(on: slot.day, block.id) { $0[keyPath: path] = value } } }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: block.icon).foregroundStyle(store.tint(block))
                Text(slot.day.short).foregroundStyle(.secondary)
                Spacer()
                CloseButton { store.selection = nil }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    fields
                }
                .padding(16)
            }
            Rectangle().fill(Color.line).frame(height: 1)
            footer.padding(12)
        }
    }

    @ViewBuilder
    private var fields: some View {
        TextField("Title", text: bind(\.title), prompt: Text("Block name"), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.title2.bold())
        Picker("Type", selection: bind(\.kind)) {
            ForEach(Kind.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        Form {
            TimeField(label: "Starts", minute: slot.start) { minute in
                store.schedule("Change Time") { $0.setStart(on: slot.day, block.id, to: minute) }
            }
            TimeField(label: "Ends", minute: slot.end) { minute in
                store.schedule("Change Time") { $0.setEnd(on: slot.day, block.id, to: minute) }
            }
            LabeledContent("Length") { Text(Wording.length(slot.end - slot.start)).monospacedDigit().foregroundStyle(.secondary) }
            ProjectPicker(selection: bind(\.project))
            RepeatPicker(rule: store.plan.rule(for: block.id, on: slot.day), day: slot.day) { rule in
                let today = store.today
                store.schedule("Change Repeat", replacingContent: true) { $0.setRule(rule, on: slot.day, block.id, today: today) }
            }
        }
        .formStyle(.columns)
        if block.kind.isWork, slot.startDate <= store.now {
            field("How did it go?") {
                StatusButtons(slot: slot)
                Text("\(Wording.length(store.live.worked(slot))) of \(Wording.length(slot.end - slot.start)) worked").foregroundStyle(.secondary).monospacedDigit()
            }
        }
        field("Tasks") {
            let tasks = store.plan.tasks(on: slot.day, block: block.id)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(tasks) { TaskRow(task: $0) }
                AddTaskField(slot: slot)
            }
        }
        field("Notes for \(slot.day.short)") { BlockLog(slot: slot) }
        field("Description") {
            area(text: bind(\.detail), prompt: "Optional", lines: 1...6)
        }
        field("Reminder says") {
            HStack(alignment: .top, spacing: 6) {
                area(text: bind(\.message), prompt: "It's time for \(Wording.name(block))", lines: 1...4)
                Button { actions.preview(store.plan.speech(slot, minutes: 5)) } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(IconButtonStyle())
                .help("Hear it")
                .accessibilityLabel("Hear the reminder")
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.plan.isChanged(on: slot.day, block.id) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Changed for this day only.").foregroundStyle(.secondary)
                    Button("Use From Now On") { apply(.future) }.buttonStyle(StrongButtonStyle(wide: true))
                    Button("Use on All Days, Past Too") { apply(.all) }.buttonStyle(SoftButtonStyle(wide: true))
                }
            }
            HStack {
                Button { store.add(after: slot) } label: { Label("Split in Two", systemImage: "square.split.1x2") }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(slot.end - slot.start < Plan.shortest * 2)
                    .help("Make a new block from the second half of this one")
                Spacer()
                Button { confirmsDelete = true } label: { Image(systemName: "trash") }
                    .buttonStyle(IconButtonStyle()).help("Delete").accessibilityLabel("Delete")
                    .disabled(store.plan.blocks(on: slot.day).count < 2)
            }
        }
        .confirmationDialog("Delete \(Wording.name(block))?", isPresented: $confirmsDelete) {
            Button("Delete Only on \(slot.day.short)") { store.delete(slot, nil) }
            Button("Delete From Now On", role: .destructive) { store.delete(slot, .future) }
            Button("Delete on All Days, Past Too", role: .destructive) { store.delete(slot, .all) }
            Button("Cancel", role: .cancel) {}
        } message: {
            let isFirst = store.plan.blocks(on: slot.day).first?.id == block.id
            Text("The block \(isFirst ? "after" : "before") it takes over the time.")
        }
    }

    private func apply(_ scope: Scope) {
        let today = store.today
        store.schedule("Change Repeating Block", replacingContent: true) { $0.apply(from: slot.day, block.id, scope, today: today) }
    }

    private func field(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.callout.weight(.semibold))
            content()
        }
    }

    private func area(text: Binding<String>, prompt: String, lines: ClosedRange<Int>) -> some View {
        TextField("", text: text, prompt: Text(prompt), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .lineLimit(lines)
            .fieldBox()
    }
}

struct TimeField: View {
    let label: String
    let minute: Int
    let commit: (Int) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                TextField(label, text: $text)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 92)
                    .focused($focused)
                    .onSubmit { focused = false }
                    .onChange(of: focused) { if !focused { apply() } }
                Stepper(label) { commit(minute + 5) } onDecrement: { commit(minute - 5) }
                    .labelsHidden()
            }
        }
        .onAppear { text = Wording.clock(minute) }
        .onChange(of: minute) { text = Wording.clock(minute) }
    }

    private func apply() {
        if let new = Wording.parse(text, near: minute), new != minute { commit(new) }
        text = Wording.clock(minute)
    }
}
