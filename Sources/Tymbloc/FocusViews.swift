import SwiftUI
import TymblocCore

extension FocusTimer {
    var tint: Color { isBreak ? .calmText : .deepText }
    var isPaused: Bool { resumed == nil }

    func progress(_ now: Date) -> Double { 1 - Double(remaining(at: now)) / Double(max(1, length)) }
}

struct RoundButton: View {
    let icon: String
    let name: String
    var size: CGFloat = 40
    var fill: Color?
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(fill == nil ? Color.primary : .white)
                .frame(width: size, height: size)
                .background(fill ?? Color.primary.opacity(0.08), in: .circle)
                .contentShape(.circle)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
    }
}

struct FocusButton: View {
    @Environment(Store.self) private var store
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            if let timer = store.plan.timer {
                HStack(spacing: 7) {
                    Ring(progress: timer.progress(store.now), color: timer.tint, width: 3) { EmptyView() }.frame(width: 16, height: 16)
                    Text(Wording.timer(timer.remaining(at: store.now))).monospacedDigit()
                }
                .opacity(timer.isPaused ? 0.6 : 1)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                    Text("Focus")
                }
            }
        }
        .buttonStyle(SoftButtonStyle())
        .help("Focus timer")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { FocusCard().padding(20).frame(width: 280) }
    }
}

struct FocusCard: View {
    @Environment(Store.self) private var store
    var inTray = false
    @State private var task: String?
    @State private var minutes: Int?

    var body: some View {
        VStack(spacing: 14) {
            if let timer = store.plan.timer { running(timer) } else { ready }
            MusicRow()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func running(_ timer: FocusTimer) -> some View {
        let length = Wording.length(timer.length / 60)
        heading(timer.isBreak ? "Break" : timer.title == "Focus" ? store.current.map { Wording.name($0.block) } ?? "Focus" : timer.title,
                timer.isPaused ? "Paused" : timer.isBreak ? length : "\(length) of focus")
        Dial(progress: timer.progress(store.now), color: timer.tint) {
            RoundButton(icon: timer.isPaused ? "play.fill" : "pause.fill", name: timer.isPaused ? "Resume" : "Pause", size: 84, fill: timer.isBreak ? .calmFill : .deep) {
                store.controlFocus { $0.toggleFocus(now: $1) }
            }
        }
        controls(Wording.timer(timer.remaining(at: store.now))) {
            RoundButton(icon: timer.isBreak ? "forward.fill" : "stop.fill", name: timer.isBreak ? "Skip the break" : "Stop and save the time", size: 32) {
                store.controlFocus { $0.stopFocus(now: $1) }
            }
        } more: {
            RoundButton(icon: "plus", name: "Add 15 minutes", size: 32) { store.controlFocus { plan, _ in plan.extendFocus(by: 15) } }
        }
        if !inTray, !timer.isBreak, let task = store.plan.task(timer.task) {
            Button { store.toggleDone(task) } label: { Label("Finish Task", systemImage: "checkmark") }.buttonStyle(SoftButtonStyle(wide: true))
        }
    }

    @ViewBuilder
    private var ready: some View {
        let length = minutes ?? store.plan.preferences.focusMinutes
        if inTray {
            if let slot = store.current {
                heading(Wording.name(slot.block), "\(Wording.length(Wording.minutes(from: store.now, to: slot.endDate))) left")
            }
        } else {
            chooser
        }
        Dial(progress: 0, color: .deepText) {
            RoundButton(icon: "play.fill", name: "Start \(Wording.length(length)) of focus", size: 84, fill: .deep) {
                store.startFocus(task, minutes: length)
            }
            .keyboardShortcut(inTray ? nil : .defaultAction)
        }
        controls(Wording.length(length)) {
            RoundButton(icon: "minus", name: "15 minutes less", size: 32) { minutes = max(15, length - 15) }.disabled(length <= 15)
        } more: {
            RoundButton(icon: "plus", name: "15 minutes more", size: 32) { minutes = min(180, length + 15) }.disabled(length >= 180)
        }
    }

    @ViewBuilder
    private var chooser: some View {
        let today = store.plan.tasks.filter { $0.stage.isOpen && $0.day == store.today.key }
            .sorted { ($0.block == store.current?.block.id ? 0 : 1, $0.order) < ($1.block == store.current?.block.id ? 0 : 1, $1.order) }
        if !today.isEmpty {
            let menu = Menu {
                Button("No task") { task = nil }
                Divider()
                ForEach(today) { item in Button(item.title) { task = item.id } }
            } label: {
                Text(store.plan.task(task)?.title ?? "Choose a task").lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            ViewThatFits(in: .horizontal) {
                menu.fixedSize()
                menu.fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 1) {
            Text(title).font(.title3.bold()).lineLimit(1)
            Text(detail).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func controls(_ time: String, @ViewBuilder _ less: () -> some View, @ViewBuilder more: () -> some View) -> some View {
        HStack(spacing: 10) {
            less()
            Text(time).font(.system(size: 32, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1)
                .contentTransition(.numericText()).frame(minWidth: 124)
            more()
        }
    }
}

private struct Dial<Content: View>: View {
    let progress: Double
    let color: Color
    @ViewBuilder let content: Content

    var body: some View {
        Ring(progress: progress, color: color, width: 7) {
            Wedge(share: min(1, progress)).fill(color.opacity(0.2)).padding(3)
            if progress > 0 {
                Circle().fill(color).frame(width: 15, height: 15).offset(y: -66).rotationEffect(.degrees(360 * min(1, progress)))
            }
            content
        }
        .frame(width: 139, height: 139)
        .padding(4)
    }
}

private struct Wedge: Shape {
    let share: Double

    func path(in box: CGRect) -> Path {
        Path { path in
            let center = CGPoint(x: box.midX, y: box.midY)
            path.move(to: center)
            path.addArc(center: center, radius: box.width / 2, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * share), clockwise: false)
        }
    }
}

struct StreakBadge: View {
    @Environment(Store.self) private var store
    var body: some View {
        let streak = store.plan.streak(today: store.today).current
        HStack(spacing: 4) {
            Image(systemName: streak > 0 ? "flame.fill" : "flame")
            Text("\(streak)").monospacedDigit()
        }
        .foregroundStyle(streak > 0 ? Color.nowLine : .secondary)
        .help(streak == 0 ? "Reach \(Wording.length(store.plan.preferences.deepGoal)) of deep work in a day to start a streak" : "\(streak) day streak")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak) day streak")
    }
}
