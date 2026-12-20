import SwiftUI
import TymblocCore

extension Entry {
    var symbol: String {
        switch kind {
        case .task: done ? "xmark" : "circle.fill"
        case .reminder: "bell.fill"
        case .event: "circle"
        case .note: "minus"
        }
    }
}

extension Entry.Kind {
    var title: String {
        switch self {
        case .task: "Task"
        case .reminder: "Reminder"
        case .event: "Event"
        case .note: "Note"
        }
    }

    var symbol: String { Entry(self, "").symbol }
}

struct LogEditor: View {
    @Binding var entries: [Entry]
    var prompt = "Add a note"
    var showsField = true
    @AppStorage("entryKind") private var usual = Entry.Kind.note
    @State private var text = ""
    @State private var editing: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(entries) { row($0) }
            if showsField { field }
        }
    }

    private func row(_ entry: Entry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Button { tap(entry) } label: {
                Image(systemName: entry.symbol)
                    .font(.system(size: entry.kind == .task && !entry.done ? 6 : 9, weight: .bold))
                    .frame(width: 20, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(entry.done ? .secondary : .primary)
            .disabled(entry.kind != .task)
            .help(entry.kind == .task ? (entry.done ? "Mark as not done" : "Mark as done") : entry.kind.title)
            .accessibilityLabel(entry.kind == .task ? "\(entry.done ? "Done" : "Open") task" : entry.kind.title)
            if entry.important {
                Image(systemName: "asterisk").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.nowLine)
                    .accessibilityLabel("Important")
            }
            Group {
                if editing == entry.id {
                    TextField("Line", text: Binding(get: { entry.text }, set: { text in change(entry) { $0.text = text } }), axis: .vertical)
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .onSubmit { editing = nil }
                        .onAppear { focused = true }
                        .onChange(of: focused) { if !focused { editing = nil } }
                } else {
                    Text(entry.text)
                        .strikethrough(entry.done)
                        .foregroundStyle(entry.done ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .onTapGesture { editing = entry.id }
                        .accessibilityAction(named: "Edit") { editing = entry.id }
                }
            }
            Menu {
                Button(entry.important ? "Not Important" : "Important") { change(entry) { $0.important.toggle() } }
                ForEach(Entry.Kind.plain.filter { $0 != entry.kind }, id: \.self) { kind in
                    Button("Change to \(kind.title)") { change(entry) { $0.kind = kind; $0.done = false } }
                }
                Divider()
                Button("Edit") { editing = entry.id }
                Button("Delete", role: .destructive) { entries.removeAll { $0.id == entry.id } }
            } label: {
                Image(systemName: "ellipsis").frame(width: 18, height: 18)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Options for \(entry.text)")
        }
    }

    private var field: some View {
        HStack(spacing: 6) {
            Button { usual = usual.next } label: {
                Image(systemName: usual.symbol)
                    .font(.system(size: usual == .task ? 6 : 9, weight: .bold))
                    .frame(width: 20, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.deepText)
            .help("New lines are a \(usual.title.lowercased()). Click to change.")
            .accessibilityLabel("New lines are a \(usual.title.lowercased())")
            TextField("New line", text: $text, prompt: Text(prompt))
                .labelsHidden()
                .textFieldStyle(.plain)
                .onSubmit(add)
        }
        .padding(.vertical, 5)
        .padding(.trailing, 8)
        .padding(.leading, 2)
        .background(Color.field, in: .rect(cornerRadius: 8))
        .help("Start with . for a task, o for an event, - for a note, * for important")
    }

    private func add() {
        if let entry = Entry.parse(text, usual: usual) { entries.append(entry) }
        text = ""
    }

    private func tap(_ entry: Entry) { change(entry) { $0.done.toggle() } }

    private func change(_ entry: Entry, _ body: (inout Entry) -> Void) {
        guard let i = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        body(&entries[i])
    }
}

struct BlockLog: View {
    @Environment(Store.self) private var store
    let slot: Slot
    var showsField = true

    var body: some View {
        LogEditor(entries: Binding(
            get: { store.plan.log(on: slot.day, slot.block.id) },
            set: { entries in store.change { $0.setLog(entries, on: slot.day, slot.block.id) } }
        ), showsField: showsField)
        .id(slot.id)
    }
}

struct TaskLog: View {
    @Environment(Store.self) private var store
    let task: Todo
    var showsField = true

    var body: some View {
        LogEditor(entries: Binding(
            get: { store.plan.task(task.id)?.log ?? [] },
            set: { entries in store.updateTask(task.id) { $0.log = entries } }
        ), showsField: showsField)
        .id(task.id)
    }
}

enum SlashOption: String, CaseIterable {
    case task = "Task", reminder = "Reminder", event = "Event", note = "Note", important = "Important", record = "Voice note", file = "Photo or file"

    var kind: Entry.Kind? {
        switch self {
        case .task: .task
        case .reminder: .reminder
        case .event: .event
        case .note: .note
        default: nil
        }
    }

    var icon: String {
        switch self {
        case .task: "checkmark.circle"
        case .reminder: "bell"
        case .event: "calendar"
        case .note: "text.alignleft"
        case .important: "star"
        case .record: "mic"
        case .file: "paperclip"
        }
    }

    var hint: String {
        switch self {
        case .task: "[]"
        case .reminder: "[r]"
        case .event: "[e]"
        case .note: "-"
        case .important: "*"
        case .record, .file: ""
        }
    }

    static func matching(_ text: String) -> [SlashOption]? {
        guard let word = text.split(separator: " ", omittingEmptySubsequences: false).last, let first = word.first, first == "/" || first == "[" else { return nil }
        let typed = word.dropFirst().lowercased()
        if typed.isEmpty { return allCases }
        let found = allCases.filter { option in option.rawValue.lowercased().split(separator: " ").contains { $0.hasPrefix(typed) } }
        return found.isEmpty ? nil : found
    }

    static func clear(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).dropLast().joined(separator: " ")
    }
}

struct JournalLine: View {
    @Environment(Store.self) private var store
    @Environment(Recorder.self) private var recorder
    let day: Day
    var startsFocused = false
    var done: () -> Void = {}
    @State private var text = ""
    @State private var kind = Entry.Kind.note
    @State private var important = false
    @State private var picked = 0
    @State private var isChoosing = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        let options = SlashOption.matching(text)
        VStack(alignment: .leading, spacing: 8) {
            if recorder.isRecording { recording } else { field(options) }
            if let options, !recorder.isRecording { menu(options) }
            if let problem = problem ?? recorder.problem {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { problem = store.attach(urls, on: day) }
        }
        .onAppear { if startsFocused { focused = true } }
    }

    private func field(_ options: [SlashOption]?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: Entry(kind, "").symbol)
                .font(.system(size: kind == .task ? 7 : 9, weight: .bold))
                .foregroundStyle(Color.deepText)
                .frame(width: 18)
                .help("New lines are a \(kind.title.lowercased())")
                .accessibilityLabel("New line is a \(kind.title.lowercased())")
            if important { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(Color.nowLine).accessibilityLabel("Important") }
            TextField("New line", text: $text, prompt: Text(prompt), axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { options == nil ? add() : choose(options![min(picked, options!.count - 1)]) }
                .onChange(of: text) {
                    picked = 0
                    guard let found = Mark.read(text) else { return }
                    if let new = found.mark.kind { kind = new }
                    if found.mark.important { important = true }
                    text = found.rest
                }
                .onKeyPress(.downArrow) { step(1, options) }
                .onKeyPress(.upArrow) { step(-1, options) }
                .onKeyPress(.escape) {
                    guard options != nil else { return .ignored }
                    text = SlashOption.clear(text)
                    return .handled
                }
                .onKeyPress(.delete) {
                    guard text.isEmpty, kind != .note || important else { return .ignored }
                    kind = .note
                    important = false
                    return .handled
                }
        }
    }

    private var prompt: String {
        switch kind {
        case .task: "What needs doing?"
        case .reminder: "Call Sam at 5 PM"
        case .event: "Standup at 11 AM"
        case .note: "Write, or type / to choose"
        }
    }

    private func step(_ by: Int, _ options: [SlashOption]?) -> KeyPress.Result {
        guard let options else { return .ignored }
        picked = (picked + by + options.count) % options.count
        return .handled
    }

    private func menu(_ options: [SlashOption]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element) { i, option in
                Button { choose(option) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: option.icon).font(.system(size: 12)).foregroundStyle(Color.deepText).frame(width: 18)
                        Text(option.rawValue)
                        Spacer(minLength: 4)
                        Text(option.hint).font(.callout.monospaced()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(i == picked ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 6))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { if $0 { picked = i } }
            }
        }
        .padding(4)
        .background(Color.card, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.line))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
    }

    private var recording: some View {
        TimelineView(.periodic(from: recorder.began, by: 1)) { context in
            HStack(spacing: 8) {
                Circle().fill(Color.nowLine).frame(width: 9, height: 9)
                Text("Recording \(Wording.timer(Int(context.date.timeIntervalSince(recorder.began))))").monospacedDigit()
                Spacer()
                Button("Save") { recorder.stop() }.buttonStyle(StrongButtonStyle())
            }
        }
    }

    private func choose(_ option: SlashOption) {
        text = SlashOption.clear(text)
        if let new = option.kind { kind = new }
        switch option {
        case .important: important = true
        case .record: recorder.start(on: day)
        case .file: isChoosing = true
        default: break
        }
        focused = true
    }

    private func add() {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.editJournal("Write in Journal", day) { $0.writeJournal(text, as: kind, important: important, on: day, now: Date()) }
        text = ""
        important = false
        focused = true
        done()
    }
}

struct JournalView: View {
    @Environment(Store.self) private var store
    @State private var targeted = false
    @State private var problem: String?

    var body: some View {
        let day = store.focus, lines = store.plan.journal(on: day)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 2) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(day == store.today ? "Today" : day.noon.formatted(.dateTime.weekday(.wide))).font(.title3.bold())
                    Text(day.noon.formatted(.dateTime.day().month(.wide).year())).font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button { go(day.adding(-1)) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Day before")
                if day != store.today {
                    Button { go(store.today) } label: { Text("Today").font(.callout).padding(.horizontal, 4) }
                }
                Button { go(day.adding(1)) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Day after")
            }
            .buttonStyle(IconButtonStyle(size: 24))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
            Rectangle().fill(Color.line).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(lines) { JournalRow(entry: $0, day: day) }
                    JournalLine(day: day).id(day)
                    if let problem { Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(targeted ? Color.deep.opacity(0.12) : .clear)
            .dropDestination(for: URL.self) { urls, _ in
                let files = urls.filter(\.isFileURL)
                guard !files.isEmpty else { return false }
                problem = store.attach(files, on: day)
                return true
            } isTargeted: { targeted = $0 }
        }
    }

    private func go(_ day: Day) {
        store.selection = nil
        store.openTask = nil
        store.focus = day
    }
}

private struct JournalRow: View {
    @Environment(Store.self) private var store
    @Environment(Recorder.self) private var recorder
    let entry: Entry
    let day: Day
    @State private var isEditing = false
    @State private var isHovering = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let line = store.plan.journalLine(entry, on: day), task = store.plan.task(entry.link)
        let faded = line.done || line.moved
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button { store.editJournal("Change Journal", day) { $0.toggleJournal(entry.id, on: day, now: Date()) } } label: {
                Image(systemName: line.moved ? "chevron.right" : line.done ? "xmark" : entry.symbol)
                    .font(.system(size: entry.kind == .task && !faded ? 7 : 9, weight: .bold))
                    .frame(width: 18, height: 18)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(faded ? .secondary : entry.kind == .reminder ? Color.nowLine : .primary)
            .disabled(entry.kind == .note || line.moved)
            .help(line.moved ? "Moved to another day" : line.done ? "Mark as not done" : entry.kind == .note ? "Note" : "Mark as done")
            .accessibilityLabel("\(entry.kind.title)\(line.done ? ", done" : line.moved ? ", moved" : "")")
            VStack(alignment: .leading, spacing: 5) {
                if isEditing {
                    TextField("Line", text: $draft, axis: .vertical)
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .onAppear { focused = true }
                        .onSubmit(save)
                        .onChange(of: focused) { if !focused { save() } }
                } else {
                    text(line.text)
                        .strikethrough(line.done)
                        .foregroundStyle(faded ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .onTapGesture { edit(line.text) }
                        .accessibilityAction(named: "Edit") { edit(line.text) }
                }
                if let task, let place = place(task) { Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                if let file = entry.file { attachment(file) }
            }
            menu(task, line.text).opacity(isHovering ? 1 : 0)
        }
        .onHover { isHovering = $0 }
    }

    private func text(_ body: String) -> Text {
        var result = Text(body)
        if let time = entry.time { result = Text("\(Text(Wording.clock(time)).fontWeight(.semibold).foregroundStyle(Color.deepText)) \(result)") }
        if entry.important { result = Text("\(Text(Image(systemName: "star.fill")).font(.caption).foregroundStyle(Color.nowLine)) \(result)") }
        return result
    }

    private func place(_ task: Todo) -> String? {
        guard let key = task.day, let other = Day(key: key) else { return "In your inbox" }
        let block = task.block.flatMap { store.plan.slot(on: other, $0) }.map { Wording.name($0.block) }
        return [other == day ? nil : other.short, block].compactMap { $0 }.joined(separator: ", ")
    }

    private func edit(_ text: String) {
        draft = text
        isEditing = true
    }

    private func save() {
        guard isEditing else { return }
        isEditing = false
        let clean = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean != store.plan.journalLine(entry, on: day).text else { return }
        store.editJournal("Change Journal", day) { $0.changeJournal(entry.id, on: day, now: Date()) { $0.text = clean } }
    }

    private func menu(_ task: Todo?, _ text: String) -> some View {
        Menu {
            Button("Edit", systemImage: "pencil") { edit(text) }
            if let task { Button("Open Task", systemImage: "arrow.up.right") { store.openTask = task.id } }
            Button(entry.important ? "Remove Star" : "Star", systemImage: "star") { change { $0.important.toggle() } }
            if entry.file == nil {
                Divider()
                ForEach(Entry.Kind.allCases.filter { $0 != entry.kind }, id: \.self) { kind in
                    Button("Change to \(kind.title)") { change { $0.kind = kind; $0.text = text } }
                }
            } else if let file = entry.file {
                Button("Show in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([store.attachment(file)]) }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { store.editJournal("Delete Line", day) { $0.deleteJournal(entry.id, on: day) } }
        } label: {
            Image(systemName: "ellipsis").frame(width: 18, height: 18)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Options")
    }

    private func change(_ body: @escaping (inout Entry) -> Void) {
        store.editJournal("Change Journal", day) { $0.changeJournal(entry.id, on: day, now: Date(), body) }
    }

    @ViewBuilder
    private func attachment(_ file: String) -> some View {
        if entry.isAudio {
            Button { recorder.play(file) } label: {
                HStack(spacing: 8) {
                    Image(systemName: recorder.playing == file ? "stop.fill" : "play.fill")
                    Text(recorder.playing == file ? "Playing" : "Play")
                    Spacer()
                    if let seconds = entry.seconds { Text(Wording.timer(seconds)).monospacedDigit().foregroundStyle(.secondary) }
                }
            }
            .buttonStyle(SoftButtonStyle(wide: true))
        } else if entry.isImage, let image = NSImage(contentsOf: store.attachment(file)) {
            Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 180).clipShape(.rect(cornerRadius: 8))
                .onTapGesture { NSWorkspace.shared.open(store.attachment(file)) }
                .accessibilityLabel(entry.text)
                .help("Open")
        } else {
            Button { NSWorkspace.shared.open(store.attachment(file)) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "doc")
                    Text("Open File")
                    Spacer()
                }
            }
            .buttonStyle(SoftButtonStyle(wide: true))
        }
    }
}
