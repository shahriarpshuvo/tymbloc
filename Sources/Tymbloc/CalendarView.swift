import SwiftUI
import TymblocCore

struct CalendarView: View {
    @Environment(Store.self) private var store
    @AppStorage("showsWeek") private var showsWeek = false
    @State private var heldAxis: ClosedRange<Int>?

    static let hour: CGFloat = 64
    private let gutter: CGFloat = 58

    private var days: [Day] { showsWeek ? store.focus.week : [store.focus] }

    private var axis: ClosedRange<Int> {
        if let heldAxis { return heldAxis }
        let all = days.map(store.plan.slots)
        let first = all.compactMap(\.first?.start).min() ?? 330
        let last = all.compactMap(\.last?.end).max() ?? 1770
        return Int((Double(first) / 60).rounded(.down)) * 60 ... Int((Double(last) / 60).rounded(.up)) * 60
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if showsWeek { weekHeader }
            Divider()
            grid
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title).font(.title2.bold()).lineLimit(1)
            Spacer(minLength: 8)
            if !showsWeek {
                if store.plan.days[store.focus.key]?.blocks != nil {
                    Button("Reset Day") {
                        store.schedule("Reset Day", replacingContent: true) { $0.reset(store.focus) }
                    }
                    .help("Go back to your everyday routine for this day")
                }
                Toggle("Reminders", isOn: Binding(
                    get: { !store.plan.isOff(store.focus) },
                    set: { on in store.change { $0.setOff(!on, on: store.focus) } }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Turn this day on or off")
            }
            Picker("View", selection: $showsWeek) {
                Text("Day").tag(false)
                Text("Week").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            HStack(spacing: 2) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(showsWeek ? "Previous week" : "Previous day")
                Button("Today") { go(store.today) }
                Button { step(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(showsWeek ? "Next week" : "Next day")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var title: String {
        guard showsWeek, let first = days.first, let last = days.last else { return store.focus.long }
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return "\(first.noon.formatted(style)) to \(last.noon.formatted(style))"
    }

    private func step(_ direction: Int) {
        go(store.focus.adding(direction * (showsWeek ? 7 : 1)))
    }

    private func go(_ day: Day) {
        store.selection = nil
        store.openTask = nil
        store.focus = day
    }

    private var weekHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: gutter, height: 1)
            ForEach(days, id: \.self) { day in
                Button {
                    go(day)
                    showsWeek = false
                } label: {
                    VStack(spacing: 1) {
                        Text(day.noon.formatted(.dateTime.weekday(.abbreviated).day()))
                            .fontWeight(day == store.today ? .bold : .regular)
                            .foregroundStyle(day == store.today ? Color.deepText : .primary)
                        if store.plan.isOff(day) {
                            Text("Off").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Open this day")
            }
        }
        .padding(.trailing, 16)
    }

    private var grid: some View {
        let axis = axis
        return ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(stride(from: axis.lowerBound, to: axis.upperBound, by: 60)), id: \.self) { minute in
                            Text(Wording.clock(minute).replacingOccurrences(of: ":00", with: ""))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .offset(y: -7)
                                .frame(width: gutter - 8, height: Self.hour, alignment: .topTrailing)
                                .id(minute)
                        }
                    }
                    .padding(.trailing, 8)
                    ForEach(days, id: \.self) { day in
                        DayColumn(day: day, axis: axis, wide: !showsWeek, heldAxis: $heldAxis)
                    }
                }
                .padding(.trailing, 16)
                .padding(.vertical, 14)
            }
            .onAppear { scroll(proxy) }
            .onChange(of: store.focus) { scroll(proxy) }
            .onChange(of: showsWeek) { scroll(proxy) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        let target: Int
        if let slot = store.selectedSlot, days.contains(slot.day) {
            target = slot.start
        } else if days.contains(store.today) {
            target = minute(of: store.now, on: store.today)
        } else {
            target = 870
        }
        DispatchQueue.main.async {
            proxy.scrollTo(Int((Double(target) / 60).rounded(.down)) * 60, anchor: UnitPoint(x: 0, y: 0.3))
        }
    }
}

func minute(of date: Date, on day: Day) -> Int {
    Int(date.timeIntervalSince(day.date(minute: 0)) / 60)
}

private struct DayColumn: View {
    @Environment(Store.self) private var store
    @Environment(Agenda.self) private var agenda
    let day: Day
    let axis: ClosedRange<Int>
    let wide: Bool
    @Binding var heldAxis: ClosedRange<Int>?

    private func y(_ minute: Int) -> CGFloat {
        CGFloat(minute - axis.lowerBound) / 60 * CalendarView.hour
    }

    var body: some View {
        let off = store.plan.isOff(day)
        ZStack(alignment: .topLeading) {
            Path { path in
                for minute in stride(from: axis.lowerBound, through: axis.upperBound, by: 60) {
                    path.move(to: CGPoint(x: 0, y: y(minute)))
                    path.addLine(to: CGPoint(x: 4000, y: y(minute)))
                }
            }
            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            .clipped()
            ForEach(store.plan.slots(on: day)) { slot in
                BlockView(slot: slot, wide: wide, axis: axis, heldAxis: $heldAxis)
                    .frame(height: max(8, y(slot.end) - y(slot.start) - 2))
                    .offset(y: y(slot.start) + 1)
            }
            .opacity(off ? 0.4 : 1)
            ForEach(agenda.events(on: day, from: axis.lowerBound, to: axis.upperBound)) { event in
                HStack(alignment: .top, spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 3)
                    Text(event.title).font(.caption.weight(.medium)).lineLimit(wide ? 2 : 1)
                    Spacer(minLength: 0)
                }
                .padding(3)
                .frame(width: wide ? 190 : 62, height: max(18, y(event.end) - y(event.start) - 2), alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(event.color.opacity(0.7)))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 5)
                .offset(y: y(event.start) + 1)
                .help("\(event.title), \(Wording.clock(event.start)) to \(Wording.clock(event.end))")
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel("Calendar event, \(event.title), \(Wording.clock(event.start)) to \(Wording.clock(event.end))")
            }
            if day == store.today {
                Rectangle().fill(Color.nowLine.opacity(0.5))
                    .frame(height: 2)
                    .overlay(alignment: .leading) { Circle().fill(Color.nowLine).frame(width: 8, height: 8).offset(x: -4) }
                    .offset(y: y(minute(of: store.now, on: day)) - 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: y(axis.upperBound), maxHeight: y(axis.upperBound), alignment: .topLeading)
        .coordinateSpace(name: day.key)
    }
}

private struct BlockView: View {
    private enum Grip { case top, body, bottom }

    @Environment(Store.self) private var store
    let slot: Slot
    let wide: Bool
    let axis: ClosedRange<Int>
    @Binding var heldAxis: ClosedRange<Int>?
    @State private var dragStart: CGPoint?
    @State private var origin: Slot?
    @State private var targeted = false

    private var selected: Bool {
        store.selection == Store.Selection(day: slot.day, id: slot.block.id)
    }

    var body: some View {
        let deep = slot.block.kind == .deepWork
        let length = slot.end - slot.start
        let note = store.plan.note(on: slot.day, slot.block.id)
        content(length, note)
            .padding(.horizontal, 8)
            .padding(.vertical, length < 30 ? 0 : 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: length < 45 ? .leading : .topLeading)
            .foregroundStyle(deep ? .white : .primary)
            .background(deep ? Color.deep : Color.calm, in: .rect(cornerRadius: 6))
            .overlay {
                if selected || targeted {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2)
                    RoundedRectangle(cornerRadius: 4).strokeBorder(.white, lineWidth: 1.5).padding(2)
                }
            }
            .clipShape(.rect(cornerRadius: 6))
            .padding(.horizontal, 2)
            .contentShape(.rect)
            .onTapGesture { store.select(slot) }
            .gesture(drag(.body))
            .dropDestination(for: String.self) { ids, _ in
                store.drop(ids, "Plan Task") { $0.place($1, on: slot.day, block: slot.block.id, now: Date()) }
            } isTargeted: { targeted = $0 }
            .overlay(alignment: .top) { handle(.top) }
            .overlay(alignment: .bottom) { handle(.bottom) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Wording.name(slot.block)), \(Wording.range(slot))")
            .accessibilityValue(note)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { store.select(slot) }
    }

    @ViewBuilder
    private func content(_ length: Int, _ note: String) -> some View {
        let name = Text(Wording.name(slot.block)).fontWeight(.semibold)
        let extra = store.plan.summary(slot)
        let tasks = store.plan.tasks(on: slot.day, block: slot.block.id)
        let finished = tasks.filter { $0.stage == .done }.count
        if length < 45 {
            HStack(spacing: 8) {
                name
                if wide {
                    Text(Wording.range(slot)).monospacedDigit().opacity(0.85)
                    Text(extra).opacity(0.85)
                }
                if !note.isEmpty { noteMark }
            }
            .font(length < 25 ? .caption : .callout)
            .lineLimit(1)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    name
                    if wide { Text(Wording.range(slot)).font(.callout.monospacedDigit()).opacity(0.85) }
                    if !tasks.isEmpty { Text("\(finished)/\(tasks.count)").font(.callout.monospacedDigit()).opacity(0.85) }
                    if !note.isEmpty && (!wide || length < 60) { noteMark }
                }
                .lineLimit(1)
                if !extra.isEmpty { Text(extra).font(.callout).opacity(0.85).lineLimit(wide || length < 60 ? 1 : 2) }
                if wide && !note.isEmpty && length >= 60 {
                    Text(note).font(.callout.italic()).opacity(0.85).lineLimit(max(1, (length - 45) / 18))
                }
            }
        }
    }

    private var noteMark: some View {
        Image(systemName: "note.text").font(.caption).opacity(0.85)
    }

    private func handle(_ grip: Grip) -> some View {
        Color.clear
            .frame(height: slot.end - slot.start < 25 ? 4 : 7)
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
                    heldAxis = axis
                    store.beginDrag()
                    store.select(slot)
                }
                guard let origin else { return }
                let delta = Double(value.translation.height / CalendarView.hour * 60)
                func snap(_ minute: Int) -> Int { Int(((Double(minute) + delta) / 5).rounded()) * 5 }
                store.drag { plan in
                    switch grip {
                    case .top: plan.setStart(on: origin.day, origin.block.id, to: snap(origin.start))
                    case .bottom: plan.setEnd(on: origin.day, origin.block.id, to: snap(origin.end))
                    case .body: plan.move(on: origin.day, origin.block.id, by: snap(origin.start) - origin.start)
                    }
                }
            }
            .onEnded { _ in
                dragStart = nil
                origin = nil
                heldAxis = nil
                store.endDrag(grip == .body ? "Move Block" : "Resize Block")
            }
    }
}
