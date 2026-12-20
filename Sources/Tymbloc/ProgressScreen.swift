import SwiftUI
import TymblocCore

extension Status {
    var title: String {
        switch self {
        case .done: "Done"
        case .partly: "Partly"
        case .missed: "Missed"
        }
    }

    var icon: String {
        switch self {
        case .done: "checkmark.circle.fill"
        case .partly: "circle.lefthalf.filled"
        case .missed: "xmark.circle"
        }
    }
}

struct StatusButtons: View {
    @Environment(Store.self) private var store
    let slot: Slot

    var body: some View {
        let current = store.plan.status(slot)
        HStack(spacing: 6) {
            ForEach(Status.allCases, id: \.self) { status in
                Button { store.setStatus(status, slot) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: status.icon)
                        Text(status.title)
                    }
                    .font(.callout.weight(current == status ? .semibold : .regular))
                    .foregroundStyle(current == status ? .white : .primary)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(current == status ? Color.deep : Color.primary.opacity(0.08), in: .rect(cornerRadius: 7))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current == status ? .isSelected : [])
            }
        }
    }
}

struct ProgressScreen: View {
    @Environment(Store.self) private var store
    @AppStorage("progressDays") private var range = 7

    var body: some View {
        let plan = store.live, stats = plan.stats(), streak = plan.streak(today: store.today)
        let days = (0..<range).map { store.today.adding(-$0) }
        let recent = days.compactMap { stats[$0] }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Progress").font(.title2.bold())
                today(streak.current)
                VStack(alignment: .leading, spacing: 10) {
                    Text("This year").font(.headline)
                    HeatMap(stats: stats)
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Deep work each day").font(.headline)
                        Spacer()
                        Choices(options: [(7, "7 days", nil), (30, "30 days", nil)], selection: $range).fixedSize()
                    }
                    DeepWorkChart(days: days.reversed(), stats: stats, goal: store.plan.preferences.deepGoal)
                }
                HStack(alignment: .top, spacing: 12) {
                    tile(days: streak.current, "Current streak", "flame.fill")
                    tile(days: streak.best, "Best streak", "trophy.fill")
                    tile(Wording.length(recent.reduce(0) { $0 + $1.deep }), "Deep work, \(range) days", "bolt.fill")
                    tile("\(recent.reduce(0) { $0 + $1.done })", "Tasks done, \(range) days", "checkmark.circle.fill")
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Time by project, \(range) days").font(.headline)
                    projects(days.last!)
                }
            }
            .padding(20)
            .frame(maxWidth: 1000, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func today(_ streak: Int) -> some View {
        let plan = store.live, deep = plan.stat(on: store.today).deep, goal = plan.preferences.deepGoal, sessions = plan.deepSessions(on: store.today)
        let blocks = store.plan.slots(on: store.today).filter { $0.block.kind.isWork }
        let ring = VStack(spacing: 14) {
            Ring(progress: Double(deep) / Double(max(1, goal)), color: .deepText, width: 12) {
                VStack(spacing: 2) {
                    Text(Wording.length(deep)).font(.title.bold()).monospacedDigit()
                    Text("of \(Wording.length(goal))").foregroundStyle(.secondary)
                }
            }
            .frame(width: 150, height: 150)
            Text(message(deep, goal, streak))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 190)
            Text("\(sessions.done) of \(sessions.all) sessions done").fontWeight(.medium).monospacedDigit()
        }
        let list = VStack(alignment: .leading, spacing: 2) {
            Text("Work blocks today").font(.headline).padding(.bottom, 6)
            ForEach(blocks) { row($0) }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 28) {
                ring
                list.frame(minWidth: 360, maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 20) {
                ring
                list.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .background(Color.side, in: .rect(cornerRadius: 14))
    }

    private func message(_ deep: Int, _ goal: Int, _ streak: Int) -> String {
        if store.plan.isOff(store.today) { return "Today is off, so your streak is safe." }
        if deep >= goal { return "Goal reached. Today counts for your streak." }
        let left = Wording.length(goal - deep)
        return streak > 0 ? "\(left) more keeps your \(streak) day streak." : "\(left) more starts a streak."
    }

    private func row(_ slot: Slot) -> some View {
        let status = store.plan.status(slot), started = slot.startDate <= store.now
        return HStack(spacing: 10) {
            Image(systemName: status?.icon ?? (slot == store.current ? "circle.dotted" : "circle"))
                .foregroundStyle(status == .done || status == .partly ? Color.deepText : .secondary)
                .frame(width: 18)
            Text(Wording.name(slot.block)).lineLimit(1)
            Text(Wording.range(slot)).font(.callout.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).layoutPriority(-1)
            Spacer(minLength: 8)
            if started, store.live.worked(slot) > 0 { Text(Wording.length(store.live.worked(slot))).monospacedDigit().foregroundStyle(.secondary) }
            if started {
                Menu {
                    ForEach(Status.allCases, id: \.self) { option in
                        Button(option.title, systemImage: option.icon) { store.setStatus(option, slot) }
                    }
                    Divider()
                    Button("Clear") { store.setStatus(nil, slot) }
                } label: {
                    Text(status?.title ?? (slot == store.current ? "Now" : "Not checked"))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("Status of \(slot.block.title), \(status?.title ?? "not checked")")
            } else {
                Text("Later").foregroundStyle(.tertiary)
            }
        }
        .frame(height: 28)
    }

    private func tile(days: Int, _ label: String, _ icon: String) -> some View {
        tile(days == 1 ? "1 day" : "\(days) days", label, icon)
    }

    private func tile(_ value: String, _ label: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).foregroundStyle(Color.deepText).padding(.bottom, 4)
            Text(value).font(.title.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.side, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func projects(_ since: Day) -> some View {
        let rows = store.plan.secondsByProject(since: since)
        if let most = rows.first?.seconds {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach(rows, id: \.project?.id) { row in
                    GridRow {
                        Text(row.project?.name ?? "No project").lineLimit(1)
                        GeometryReader { box in
                            UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                                .fill(row.project?.tint ?? Color.secondary)
                                .frame(width: max(3, box.size.width * CGFloat(row.seconds) / CGFloat(most)))
                        }
                        .frame(height: 14)
                        Text(Wording.spent(row.seconds)).monospacedDigit().foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            Text("Start the timer in a work block and your time will add up here.").foregroundStyle(.secondary)
        }
    }
}

private struct DeepWorkChart: View {
    let days: [Day]
    let stats: [Day: DayStat]
    let goal: Int
    @State private var hovered: Day?

    var body: some View {
        let top = max(goal, days.compactMap { stats[$0]?.deep }.max() ?? 0), height: CGFloat = 130
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: days.count > 7 ? 4 : 12) {
                ForEach(days, id: \.self) { day in
                    let deep = stats[day]?.deep ?? 0
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            Color.clear
                            UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                                .fill(deep >= goal ? Color.deepText : Color.deepText.opacity(0.45))
                                .frame(height: deep == 0 ? 2 : max(4, height * CGFloat(deep) / CGFloat(top)))
                                .opacity(deep == 0 ? 0.3 : 1)
                        }
                        .frame(height: height)
                        Text(label(day)).font(.caption).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                            .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                    .onHover { hovered = $0 ? day : hovered == day ? nil : hovered }
                    .accessibilityElement()
                    .accessibilityLabel("\(day.short), \(Wording.length(deep)) of deep work")
                }
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) {
                Rectangle().fill(Color.nowLine.opacity(0.7)).frame(height: 1).offset(y: height * (1 - CGFloat(goal) / CGFloat(top)))
                    .allowsHitTesting(false)
            }
            HStack {
                if let hovered {
                    Text("\(hovered.short): \(Wording.length(stats[hovered]?.deep ?? 0)) deep, \(Wording.length(stats[hovered]?.shallow ?? 0)) shallow")
                }
                Spacer()
                Text("The line is your \(Wording.length(goal)) goal. A day that reaches it counts for your streak.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func label(_ day: Day) -> String {
        if days.count <= 7 { return day.noon.formatted(.dateTime.weekday(.abbreviated)) }
        return (days.count - 1 - (days.firstIndex(of: day) ?? 0)) % 5 == 0 ? "\(day.day)" : " "
    }
}

struct HeatMap: View {
    @Environment(Store.self) private var store
    let stats: [Day: DayStat]
    @State private var width: CGFloat = 0
    @State private var hovered: Day?

    private static let shades: [Color] = [
        .adaptive(light: 0xE8E8EF, dark: 0x26282F), .adaptive(light: 0xC3CDF8, dark: 0x2A3568),
        .adaptive(light: 0x8FA2F0, dark: 0x3E50A3), .adaptive(light: 0x5C76E6, dark: 0x6680EC),
        .adaptive(light: 0x2F48B8, dark: 0xA9B9FF),
    ]
    private let count = 53
    private let labels: CGFloat = 34
    private var gap: CGFloat { width < 700 ? 2 : 3 }
    private var cell: CGFloat { max(3, (width - labels + gap) / CGFloat(count) - gap) }
    private var corner: CGFloat { min(3, cell / 4) }

    var body: some View {
        let start = store.today.week[0]
        let weeks = (0..<count).reversed().map { start.adding(-7 * $0).week }
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: gap) {
                VStack(alignment: .leading, spacing: gap) {
                    Color.clear.frame(width: labels - gap, height: 14)
                    ForEach(0..<7, id: \.self) { row in
                        Text(row % 2 == 1 ? weeks[0][row].noon.formatted(.dateTime.weekday(.abbreviated)) : " ")
                            .fixedSize()
                            .frame(width: labels - gap, height: cell, alignment: .leading)
                    }
                }
                ForEach(weeks, id: \.first) { week in
                    VStack(spacing: gap) {
                        Text(month(week, in: weeks)).fixedSize().frame(width: cell, height: 14, alignment: .leading)
                        ForEach(week, id: \.self) { square($0) }
                    }
                }
            }
            HStack(spacing: gap) {
                Text(hovered.map(describe) ?? " ")
                Spacer()
                Text("Less")
                ForEach(0..<5) { RoundedRectangle(cornerRadius: 3).fill(Self.shades[$0]).frame(width: 13, height: 13) }
                Text("More")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    @ViewBuilder
    private func square(_ day: Day) -> some View {
        if day > store.today {
            Color.clear.frame(width: cell, height: cell)
        } else {
            RoundedRectangle(cornerRadius: corner)
                .fill(Self.shades[(stats[day] ?? DayStat()).level(goal: store.plan.preferences.deepGoal)])
                .frame(width: cell, height: cell)
                .overlay {
                    if day == store.today || day == hovered {
                        RoundedRectangle(cornerRadius: corner).strokeBorder(Color.primary.opacity(0.6), lineWidth: 1)
                    }
                }
                .onHover { hovered = $0 ? day : hovered == day ? nil : hovered }
                .accessibilityElement()
                .accessibilityLabel(describe(day))
        }
    }

    private func month(_ week: [Day], in weeks: [[Day]]) -> String {
        guard let first = week.first(where: { $0.day == 1 }), week != weeks.last else { return "" }
        return first.noon.formatted(.dateTime.month(.abbreviated))
    }

    private func describe(_ day: Day) -> String {
        let stat = stats[day] ?? DayStat()
        let tasks = stat.done == 1 ? "1 task" : "\(stat.done) tasks"
        return "\(day.short): \(Wording.length(stat.deep)) deep work, \(tasks)"
    }
}
