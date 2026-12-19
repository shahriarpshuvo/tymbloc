import SwiftUI
import TymblocCore

struct InspectorView: View {
    @Environment(Store.self) private var store
    @Environment(\.actions) private var actions
    let slot: Slot
    @State private var tasks = ""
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
                Text(slot.day.short).foregroundStyle(.secondary)
                Spacer()
                Button { store.selection = nil } label: {
                    Image(systemName: "xmark").frame(width: 22, height: 22).contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    fields
                }
                .padding(16)
            }
            Divider()
            footer.padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { tasks = block.tasks.joined(separator: "\n") }
        .onChange(of: block.tasks) { _, new in
            if clean(tasks) != new { tasks = new.joined(separator: "\n") }
        }
    }

    @ViewBuilder
    private var fields: some View {
        TextField("Title", text: bind(\.title), prompt: Text("Block name"), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.title2.bold())
        Picker("Type", selection: bind(\.kind)) {
            Text("Deep work").tag(Kind.deepWork)
            Text("Routine").tag(Kind.routine)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        VStack(spacing: 8) {
            TimeField(label: "Starts", minute: slot.start) { minute in
                store.schedule("Change Time") { $0.setStart(on: slot.day, block.id, to: minute) }
            }
            TimeField(label: "Ends", minute: slot.end) { minute in
                store.schedule("Change Time") { $0.setEnd(on: slot.day, block.id, to: minute) }
            }
            HStack {
                Text("Length")
                Spacer()
                Text(Wording.length(slot.end - slot.start)).monospacedDigit()
            }
            .foregroundStyle(.secondary)
        }
        if block.kind == .deepWork {
            field("Tasks", hint: "One per line. Spoken with the reminder.") {
                area(text: Binding(get: { tasks }, set: { text in
                    tasks = text
                    let list = clean(text)
                    if list != block.tasks {
                        store.change { $0.update(on: slot.day, block.id) { $0.tasks = list } }
                    }
                }), prompt: "What will you work on?", lines: 2...8)
            }
        }
        field("Note for \(slot.day.short)") {
            NoteField(slot: slot, prompt: "Only kept on this day", lines: 3...10)
        }
        field("Description") {
            area(text: bind(\.detail), prompt: "Optional", lines: 1...6)
        }
        field("Reminder says") {
            HStack(alignment: .top, spacing: 6) {
                area(text: bind(\.message), prompt: "It's time for \(Wording.name(block))", lines: 1...4)
                Button { actions.preview(Wording.speech(block, minutes: 5)) } label: {
                    Image(systemName: "play.fill").frame(width: 22, height: 30)
                }
                .buttonStyle(.borderless)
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
                    Button {
                        store.schedule("Use Every Day", replacingContent: true) {
                            $0.useEveryDay(from: slot.day, block.id, today: store.today)
                        }
                    } label: {
                        Text("Use Every Day").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.deep)
                    .controlSize(.large)
                }
            }
            HStack {
                Button("Split in Two") { store.add(after: slot) }
                    .disabled(slot.end - slot.start < Plan.shortest * 2)
                    .help("Make a new block from the second half of this one")
                Spacer()
                Button("Delete…", role: .destructive) { confirmsDelete = true }
                    .disabled(store.plan.blocks(on: slot.day).count < 2)
            }
        }
        .confirmationDialog("Delete \(Wording.name(block))?", isPresented: $confirmsDelete) {
            Button("Delete Only on \(slot.day.short)") { store.delete(slot, everyDay: false) }
            Button("Delete Every Day", role: .destructive) { store.delete(slot, everyDay: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            let isFirst = store.plan.blocks(on: slot.day).first?.id == block.id
            Text("The block \(isFirst ? "after" : "before") it takes over the time.")
        }
    }

    private func clean(_ text: String) -> [String] {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func field(_ label: String, hint: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.callout.weight(.semibold))
            content()
            if let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func area(text: Binding<String>, prompt: String, lines: ClosedRange<Int>) -> some View {
        TextField("", text: text, prompt: Text(prompt), axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .lineLimit(lines)
            .padding(8)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
    }
}

private struct TimeField: View {
    let label: String
    let minute: Int
    let commit: (Int) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
            Spacer()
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
        .onAppear { text = Wording.clock(minute) }
        .onChange(of: minute) { text = Wording.clock(minute) }
    }

    private func apply() {
        if let new = Wording.parse(text, near: minute), new != minute { commit(new) }
        text = Wording.clock(minute)
    }
}
