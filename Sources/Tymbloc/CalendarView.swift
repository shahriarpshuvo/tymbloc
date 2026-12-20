import SwiftUI
import TymblocCore

enum Span: String, CaseIterable {
    case day = "Day", three = "3 Days", week = "Week", month = "Month"
    var count: Int {
        switch self {
        case .day, .month: 1
        case .three: 3
        case .week: 7
        }
    }
}

func minute(of date: Date, on day: Day) -> Int {
    Int(date.timeIntervalSince(day.date(minute: 0)) / 60)
}

struct CalendarView: View {
    @Environment(Store.self) private var store
    @AppStorage("span") private var savedSpan = Span.day.rawValue
    @AppStorage("foldsSleep") private var folds = true
    @State private var heldScale: TimeScale?
    @State private var offset: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)

    private let gutter: CGFloat = 62

    private var span: Span { Span(rawValue: savedSpan) ?? .day }

    private var days: [Day] {
        span == .week ? store.focus.week : (0..<span.count).map(store.focus.adding)
    }

    private var scale: TimeScale {
        heldScale ?? TimeScale(days: days.map(store.plan.slots), folds: folds)
    }

    var body: some View {
        VStack(spacing: 0) {
            header.overlay(alignment: .bottom) { if span == .day { Rectangle().fill(Color.line).frame(height: 1) } }
            if span == .month {
                MonthView { day in
                    store.focus = day
                    savedSpan = Span.day.rawValue
                }
            } else {
                GeometryReader { box in
                    let room = box.size.width - gutter - 14
                    let width = max(span == .day ? 0 : 132, room / CGFloat(days.count))
                    VStack(spacing: 0) {
                        if span != .day { dayHeader(width, room) }
                        grid(width, scrolls: width * CGFloat(days.count) > room + 1)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.8)
                if let detail { Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Earlier").keyboardShortcut("[")
                Button { go(store.today) } label: { Text("Today").padding(.horizontal, 6) }.keyboardShortcut("t")
                Button { step(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Later").keyboardShortcut("]")
            }
            .buttonStyle(IconButtonStyle())
            ViewThatFits(in: .horizontal) {
                Choices(options: Span.allCases.map { ($0.rawValue, $0.rawValue, nil) }, selection: $savedSpan).fixedSize()
                Picker("View", selection: $savedSpan) {
                    ForEach(Span.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .layoutPriority(-1)
            Menu {
                Toggle("Shrink Sleep", isOn: $folds)
                if span != .month {
                    Toggle("Reminders on \(store.focus.short)", isOn: Binding(
                        get: { !store.plan.isOff(store.focus) },
                        set: { on in store.change { $0.setOff(!on, on: store.focus) } }
                    ))
                    Divider()
                    Button("Reset \(store.focus.short) to Your Routine") {
                        store.schedule("Reset Day", replacingContent: true) { $0.reset(store.focus) }
                    }
                    .disabled(store.plan.days[store.focus.key]?.blocks == nil)
                }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Calendar options")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var title: String {
        switch span {
        case .day: return store.focus.long
        case .month: return store.focus.noon.formatted(.dateTime.month(.wide).year())
        default:
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
            return "\(days[0].noon.formatted(style)) to \(days[days.count - 1].noon.formatted(style))"
        }
    }

    private var detail: String? {
        guard span == .day else { return nil }
        if store.plan.isOff(store.focus) { return "Day off, no reminders" }
        let work = store.plan.slots(on: store.focus).filter { $0.block.kind.isWork }.reduce(0) { $0 + $1.end - $1.start }
        let tasks = store.plan.tasks.filter { $0.day == store.focus.key }
        let done = tasks.filter { $0.stage == .done }.count
        return tasks.isEmpty ? "\(Wording.length(work)) of work blocks" : "\(Wording.length(work)) of work blocks, \(done) of \(tasks.count) tasks done"
    }

    private func step(_ direction: Int) {
        go(span == .month ? store.focus.addingMonths(direction) : store.focus.adding(direction * span.count))
    }

    private func go(_ day: Day) {
        store.selection = nil
        store.openTask = nil
        store.focus = day
    }

    private func dayHeader(_ width: CGFloat, _ room: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: gutter, height: 1)
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let today = day == store.today
                    Button {
                        go(day)
                        savedSpan = Span.day.rawValue
                    } label: {
                        HStack(spacing: 6) {
                            Text(day.noon.formatted(.dateTime.weekday(.abbreviated))).foregroundStyle(today ? Color.nowLine : .secondary)
                            Text("\(day.day)").font(.title3.weight(.semibold)).foregroundStyle(today ? Color.nowLine : .primary)
                            if store.plan.isOff(day) { Text("Off").font(.caption).foregroundStyle(.secondary) }
                        }
                        .frame(width: width, height: 34)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help("Open this day")
                }
            }
            .offset(x: -offset)
            .frame(width: max(0, room), alignment: .leading)
            .clipped()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }

    private func grid(_ width: CGFloat, scrolls: Bool) -> some View {
        let scale = scale
        let height = scale.y(scale.end)
        return ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        ForEach(scale.hours, id: \.self) { hour in
                            Text(Wording.clock(hour).replacingOccurrences(of: ":00", with: ""))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .opacity(days.contains(store.today) && abs(minute(of: store.now, on: store.today) - hour) < 14 ? 0 : 1)
                                .frame(height: 14)
                                .offset(y: scale.y(hour) - 7)
                        }
                        if days.contains(store.today) {
                            Text(Wording.clock(minute(of: store.now, on: store.today)))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.nowLine)
                                .frame(height: 14)
                                .offset(y: scale.y(minute(of: store.now, on: store.today)) - 7)
                        }
                    }
                    .frame(width: gutter - 8, height: height, alignment: .topTrailing)
                    .padding(.trailing, 8)
                    let columns = HStack(alignment: .top, spacing: 0) {
                        ForEach(days, id: \.self) { day in
                            DayColumn(day: day, scale: scale, wide: width > 230, heldScale: $heldScale).frame(width: width, height: height)
                        }
                    }
                    if scrolls {
                        ScrollView(.horizontal) { columns }
                            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { offset = $1 }
                    } else {
                        columns.onAppear { offset = 0 }
                    }
                }
                .padding(.trailing, 14)
                .padding(.vertical, 14)
            }
            .scrollPosition($position)
            .onAppear(perform: scroll)
            .onChange(of: store.focus) { scroll() }
            .onChange(of: savedSpan) { offset = 0; scroll() }
    }

    private func scroll() {
        let target: Int
        if let slot = store.selectedSlot, days.contains(slot.day) {
            target = slot.start
        } else if days.contains(store.today) {
            target = minute(of: store.now, on: store.today)
        } else {
            target = 750
        }
        let y = max(0, scale.y(target) - 180)
        DispatchQueue.main.async { position.scrollTo(y: y) }
    }
}

private struct MonthView: View {
    @Environment(Store.self) private var store
    let open: (Day) -> Void

    var body: some View {
        let grid = store.focus.monthGrid, stats = store.plan.stats()
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(grid.prefix(7), id: \.self) { day in
                    Text(day.noon.formatted(.dateTime.weekday(.abbreviated))).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 26)
                }
            }
            Rectangle().fill(Color.line).frame(height: 1)
            GeometryReader { box in
                let rows = grid.count / 7, height = box.size.height / CGFloat(rows)
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(grid[row * 7..<row * 7 + 7], id: \.self) { day in
                                MonthCell(day: day, inMonth: day.month == store.focus.month, stat: stats[day] ?? DayStat(), height: height, open: open)
                            }
                        }
                        .frame(height: height)
                    }
                }
            }
        }
    }
}

private struct MonthCell: View {
    @Environment(Store.self) private var store
    let day: Day
    let inMonth: Bool
    let stat: DayStat
    let height: CGFloat
    let open: (Day) -> Void
    @State private var targeted = false

    private var lines: [(id: String, text: String, tint: Color, done: Bool)] {
        let extras = store.plan.extras.filter { extra in store.plan.blocks(on: day).contains { $0.id == extra.id } }
            .map { ($0.id, "\(Wording.clock($0.block.start).replacingOccurrences(of: ":00", with: "")) \(Wording.name($0.block))", store.tint($0.block), false) }
        let tasks = store.plan.tasks.filter { $0.day == day.key || ($0.day == nil && $0.doneAt.map(store.plan.logicalDay) == day) }
            .map { ($0.id, $0.title, store.plan.project($0.project)?.tint ?? .secondary, $0.stage == .done) }
        let coming = day > store.today
            ? store.plan.series.filter { $0.rule.matches(day) && $0.last ?? "" < day.key }
                .map { ($0.id, $0.task.title, store.plan.project($0.task.project)?.tint ?? .secondary, false) } : []
        let marks = store.plan.timed(on: day)
            .map { ($0.id, "\(Wording.clock($0.time!).replacingOccurrences(of: ":00", with: "")) \($0.text)", $0.kind == .reminder ? Color.nowLine : .deepText, $0.done) }
        return extras + marks + tasks + coming
    }

    var body: some View {
        let lines = lines, room = max(0, Int((height - 34) / 18)), shown = lines.count > room ? max(0, room - 1) : lines.count
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(day.day)")
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .foregroundStyle(day == store.today ? .white : .primary)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(day == store.today ? Color.deep : .clear, in: .circle)
                Spacer(minLength: 0)
                if stat.deep > 0 { Text(Wording.length(stat.deep)).help("Deep work").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            }
            ForEach(lines.prefix(shown), id: \.id) { line in
                HStack(spacing: 4) {
                    Circle().fill(line.tint).frame(width: 6, height: 6)
                    Text(line.text).font(.caption).strikethrough(line.done).foregroundStyle(line.done ? .secondary : .primary).lineLimit(1)
                }
                .frame(height: 15)
            }
            if shown < lines.count { Text("\(lines.count - shown) more").font(.caption).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(targeted ? Color.deep.opacity(0.14) : inMonth ? .clear : Color.side)
        .opacity(inMonth ? 1 : 0.55)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
        .overlay(alignment: .trailing) { Rectangle().fill(Color.line).frame(width: 1) }
        .contentShape(.rect)
        .onTapGesture { open(day) }
        .dropDestination(for: String.self) { ids, _ in
            store.drop(ids, "Plan Task") { $0.place($1, on: day, now: Date()) }
        } isTargeted: { targeted = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(day.long), \(lines.count) items")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(day) }
    }
}

private struct DayColumn: View {
    @Environment(Store.self) private var store
    @Environment(Agenda.self) private var agenda
    let day: Day
    let scale: TimeScale
    let wide: Bool
    @Binding var heldScale: TimeScale?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(scale.hours, id: \.self) { hour in
                Rectangle().fill(Color.line.opacity(0.7)).frame(height: 1).offset(y: scale.y(hour))
            }
            ForEach(store.plan.slots(on: day)) { slot in
                BlockView(slot: slot, wide: wide, scale: scale, heldScale: $heldScale)
                    .frame(height: max(8, scale.y(slot.end) - scale.y(slot.start) - 3))
                    .offset(y: scale.y(slot.start) + 1.5)
            }
            .opacity(store.plan.isOff(day) ? 0.4 : 1)
            ForEach(agenda.events(on: day, from: scale.start, to: scale.end)) { event($0) }
            ForEach(store.plan.timed(on: day)) { mark($0) }
            if day == store.today {
                Rectangle().fill(Color.nowLine.opacity(0.45)).frame(height: 1)
                    .overlay(alignment: .leading) { Circle().fill(Color.nowLine).frame(width: 7, height: 7).offset(x: -3) }
                    .offset(y: scale.y(minute(of: store.now, on: day)) - 0.5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .leading) { Rectangle().fill(Color.line.opacity(0.7)).frame(width: 1) }
        .coordinateSpace(name: day.key)
    }

    private func mark(_ entry: Entry) -> some View {
        HStack(spacing: 5) {
            Image(systemName: entry.kind == .reminder ? "bell.fill" : "calendar").font(.caption2).foregroundStyle(entry.kind == .reminder ? Color.nowLine : .deepText)
            Text(wide ? "\(Wording.clock(entry.time!)) \(entry.text)" : entry.text).font(.caption.weight(.medium)).strikethrough(entry.done).lineLimit(1)
        }
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background(Color.card, in: .capsule)
        .overlay(Capsule().strokeBorder(Color.line))
        .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
        .frame(maxWidth: wide ? 260 : 110, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 8)
        .offset(y: scale.y(entry.time!) + 3)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("\(entry.kind.title), \(entry.text), \(Wording.clock(entry.time!))")
    }

    private func event(_ event: Agenda.Event) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: "calendar").font(.caption2).foregroundStyle(event.color)
            Text(event.title).font(.caption.weight(.medium)).lineLimit(wide ? 2 : 1)
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(width: wide ? 190 : 62, height: max(20, scale.y(event.end) - scale.y(event.start) - 3), alignment: .topLeading)
        .background(Color.card, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(event.color.opacity(0.7)))
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 6)
        .offset(y: scale.y(event.start) + 1.5)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Calendar event, \(event.title), \(Wording.clock(event.start)) to \(Wording.clock(event.end))")
    }
}

private struct BlockView: View {
    private enum Grip { case top, body, bottom }

    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    let slot: Slot
    let wide: Bool
    let scale: TimeScale
    @Binding var heldScale: TimeScale?
    @State private var dragStart: CGPoint?
    @State private var origin: Slot?
    @State private var targeted = false

    private var selected: Bool { store.selection == Store.Selection(day: slot.day, id: slot.block.id) }
    private var isNow: Bool { slot == store.current }
    private var isOver: Bool { slot.endDate <= store.now }

    private var fill: Color {
        if isNow { return store.solid(slot.block) }
        guard slot.block.kind.isWork else { return Color.side }
        let strength = scheme == .dark ? 0.2 : 0.13
        return store.tint(slot.block).opacity(slot.block.kind == .deepWork ? strength : strength * 0.6)
    }

    var body: some View {
        let height = scale.y(slot.end) - scale.y(slot.start) - 3
        content(height)
            .padding(.horizontal, 10)
            .padding(.vertical, height < 34 ? 0 : 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: height < 44 ? .leading : .topLeading)
            .foregroundStyle(isNow ? .white : .primary)
            .opacity(isOver && !selected ? 0.6 : 1)
            .background(fill.opacity(isOver && !selected ? 0.6 : 1), in: .rect(cornerRadius: 8))
            .background(Color.canvas, in: .rect(cornerRadius: 8))
            .overlay(alignment: .leading) {
                if slot.block.kind.isWork, !isNow { Rectangle().fill(store.tint(slot.block)).frame(width: 3).opacity(isOver && !selected ? 0.5 : 1) }
            }
            .overlay {
                if selected || targeted { RoundedRectangle(cornerRadius: 8).strokeBorder(isNow ? Color.primary : store.solid(slot.block), lineWidth: 2) }
            }
            .clipShape(.rect(cornerRadius: 8))
            .padding(.horizontal, 3)
            .contentShape(.rect)
            .onTapGesture { store.select(slot) }
            .gesture(drag(.body))
            .dropDestination(for: String.self) { ids, _ in
                store.drop(ids, "Plan Task") { $0.place($1, on: slot.day, block: slot.block.id, now: Date()) }
            } isTargeted: { targeted = $0 }
            .overlay(alignment: .top) { handle(.top, height) }
            .overlay(alignment: .bottom) { handle(.bottom, height) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(Wording.name(slot.block)), \(Wording.range(slot))")
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { store.select(slot) }
    }

    @ViewBuilder
    private func content(_ height: CGFloat) -> some View {
        let tasks = store.plan.tasks(on: slot.day, block: slot.block.id)
        let coming = store.plan.coming(on: slot.day, block: slot.block.id, today: store.today)
        let notes = store.plan.log(on: slot.day, slot.block.id)
        let name = Text(Wording.name(slot.block)).fontWeight(.semibold)
        let icon = Image(systemName: slot.block.icon).font(.system(size: 11)).foregroundStyle(isNow ? .white : store.tint(slot.block)).frame(width: 15)
        let about = [store.plan.project(slot.block.project)?.name, slot.block.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        if height < 44 {
            HStack(spacing: 6) {
                icon
                name
                if wide {
                    Text(Wording.range(slot)).monospacedDigit().opacity(0.8)
                    Text(tasks.isEmpty ? about : tasks.map(\.title).joined(separator: ", ")).opacity(0.8)
                } else if !tasks.isEmpty {
                    Spacer(minLength: 0)
                    Text("\(tasks.count)").monospacedDigit().opacity(0.8)
                }
            }
            .font(height < 20 ? .caption : .callout)
            .lineLimit(1)
        } else {
            let room = max(0, Int((height - (wide ? 34 : 46)) / 19))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    icon
                    name
                    if wide { Text(Wording.range(slot)).font(.callout.monospacedDigit()).opacity(0.8) }
                    Spacer(minLength: 0)
                    if isNow, wide { Text("\(Wording.length(Wording.minutes(from: store.now, to: slot.endDate))) left").font(.callout.weight(.semibold).monospacedDigit()) }
                    if let status = store.plan.status(slot), slot.block.kind.isWork {
                        Image(systemName: status.icon).font(.system(size: 12)).accessibilityLabel(status.title).help(status.title)
                    }
                    if !notes.isEmpty { Image(systemName: "note.text").font(.caption).opacity(0.8).accessibilityLabel("Has notes") }
                }
                .lineLimit(1)
                if !wide { Text(Wording.clock(slot.start)).font(.caption.monospacedDigit()).opacity(0.8).padding(.leading, 21) }
                if tasks.isEmpty, coming.isEmpty {
                    if !about.isEmpty, room > 0 { Text(about).font(.callout).opacity(0.8).lineLimit(wide ? 1 : max(1, room)).padding(.leading, 21) }
                } else {
                    let shown = tasks.count > room ? max(0, room - 1) : tasks.count
                    ForEach(tasks.prefix(shown)) { task in
                        HStack(spacing: 6) {
                            Button { store.toggleDone(task) } label: {
                                Image(systemName: task.stage == .done ? "checkmark.circle.fill" : "circle").font(.system(size: 12)).frame(width: 15, height: 16).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(task.stage == .done ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
                            Text(task.title).strikethrough(task.stage == .done).opacity(task.stage == .done ? 0.65 : 1)
                        }
                        .font(.callout)
                        .lineLimit(1)
                    }
                    if shown == 0, !tasks.isEmpty {
                        Text(tasks.map(\.title).joined(separator: ", ")).font(.callout).opacity(0.8).lineLimit(1).padding(.leading, 21)
                    } else if shown < tasks.count { Text("\(tasks.count - shown) more").font(.caption).opacity(0.8).padding(.leading, 21) }
                    ForEach(coming.prefix(max(0, room - shown))) { item in
                        Label(item.task.title, systemImage: "repeat").font(.callout).opacity(0.7).lineLimit(1)
                    }
                }
            }
        }
    }

    private func handle(_ grip: Grip, _ height: CGFloat) -> some View {
        Color.clear
            .frame(height: height < 26 ? 4 : 7)
            .contentShape(.rect)
            .pointerStyle(.frameResize(position: grip == .top ? .top : .bottom))
            .gesture(drag(grip))
    }

    private func drag(_ grip: Grip) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(slot.day.key))
            .onChanged { value in
                if dragStart != value.startLocation {
                    dragStart = value.startLocation
                    origin = slot
                    heldScale = scale
                    store.beginDrag()
                    store.select(slot)
                }
                guard let origin else { return }
                func moved(_ minute: Int) -> Int { Int((scale.minute(scale.y(minute) + value.translation.height) / 5).rounded()) * 5 }
                store.drag { plan in
                    switch grip {
                    case .top: plan.setStart(on: origin.day, origin.block.id, to: moved(origin.start))
                    case .bottom: plan.setEnd(on: origin.day, origin.block.id, to: moved(origin.end))
                    case .body: plan.move(on: origin.day, origin.block.id, by: moved(origin.start) - origin.start)
                    }
                }
            }
            .onEnded { _ in
                dragStart = nil
                origin = nil
                heldScale = nil
                store.endDrag(grip == .body ? "Move Block" : "Resize Block")
            }
    }
}
