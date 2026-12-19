import SwiftUI
import TymblocCore

struct ProgressScreen: View {
    @Environment(Store.self) private var store
    @AppStorage("progressDays") private var range = 7

    var body: some View {
        let stats = store.plan.stats()
        let streak = store.plan.streak(today: store.today)
        let days = (0..<range).map { store.today.adding(-$0) }
        let recent = days.compactMap { stats[$0] }
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    Text("Progress").font(.title2.bold())
                    Spacer()
                    Picker("Range", selection: $range) {
                        Text("Last 7 days").tag(7)
                        Text("Last 30 days").tag(30)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                HStack(alignment: .top, spacing: 12) {
                    tile(days: streak.current, "Current streak")
                    tile(days: streak.best, "Best streak")
                    tile(Wording.spent(recent.reduce(0) { $0 + $1.seconds }), "Focus time")
                    tile("\(recent.reduce(0) { $0 + $1.done })", "Tasks done")
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Every day").font(.headline)
                    HeatMap(stats: stats)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Focus time by project").font(.headline)
                    projects(days.last!)
                }
            }
            .padding(16)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tile(days: Int, _ label: String) -> some View {
        tile(days == 1 ? "1 day" : "\(days) days", label)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            Text("Start a focus timer on a task and your time will add up here.").foregroundStyle(.secondary)
        }
    }
}

struct HeatMap: View {
    @Environment(Store.self) private var store
    let stats: [Day: DayStat]
    @State private var width: CGFloat = 0
    @State private var hovered: Day?

    private static let shades: [Color] = [
        .adaptive(light: 0xE9ECEF, dark: 0x2B2F34), .adaptive(light: 0xB7D0E8, dark: 0x26435F),
        .adaptive(light: 0x7BA6CF, dark: 0x33628F), .adaptive(light: 0x4277AB, dark: 0x5390C9),
        .adaptive(light: 0x1F3F61, dark: 0x9CCBF7),
    ]
    private let cell: CGFloat = 13
    private let gap: CGFloat = 3
    private let labels: CGFloat = 34

    var body: some View {
        let count = min(53, max(8, Int((width - labels) / (cell + gap))))
        let start = store.today.week[0]
        let weeks = (0..<count).reversed().map { start.adding(-7 * $0).week }
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: gap) {
                VStack(alignment: .leading, spacing: gap) {
                    Color.clear.frame(height: 14)
                    ForEach(0..<7, id: \.self) { row in
                        Text(row % 2 == 1 ? weeks[0][row].noon.formatted(.dateTime.weekday(.abbreviated)) : " ")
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
                ForEach(0..<5) { RoundedRectangle(cornerRadius: 3).fill(Self.shades[$0]).frame(width: cell, height: cell) }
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
            RoundedRectangle(cornerRadius: 3)
                .fill(Self.shades[(stats[day] ?? DayStat()).level])
                .frame(width: cell, height: cell)
                .overlay {
                    if day == store.today || day == hovered {
                        RoundedRectangle(cornerRadius: 3).strokeBorder(Color.primary.opacity(0.6), lineWidth: 1)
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
        return "\(day.short): \(tasks), \(Wording.spent(stat.seconds)) focus"
    }
}
