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

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(fill == nil ? Color.primary : .white)
                .frame(width: size, height: size)
                .background(fill ?? Color.primary.opacity(0.08), in: .circle)
                .contentShape(.circle)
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
    @State private var task: String?
    @State private var minutes: Int?

    var body: some View {
        VStack(spacing: 16) {
            if let timer = store.plan.timer { running(timer) } else { ready }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func running(_ timer: FocusTimer) -> some View {
        dial(timer.progress(store.now), timer.tint, Wording.timer(timer.remaining(at: store.now)),
             timer.isPaused ? "Paused" : timer.isBreak ? "Break" : "Focus")
        if timer.title != "Focus", !timer.isBreak { Text(timer.title).fontWeight(.medium).lineLimit(2).multilineTextAlignment(.center) }
        HStack(spacing: 16) {
            RoundButton(icon: timer.isBreak ? "forward.fill" : "stop.fill", name: timer.isBreak ? "Skip the break" : "Stop and save the time") {
                store.controlFocus { $0.stopFocus(now: $1) }
            }
            RoundButton(icon: timer.isPaused ? "play.fill" : "pause.fill", name: timer.isPaused ? "Resume" : "Pause", size: 54, fill: timer.isBreak ? .calmFill : .deep) {
                store.controlFocus { $0.toggleFocus(now: $1) }
            }
            RoundButton(icon: "plus", name: "Add 15 minutes") { store.controlFocus { plan, _ in plan.extendFocus(by: 15) } }
        }
        if !timer.isBreak, let task = store.plan.task(timer.task) {
            Button { store.toggleDone(task) } label: { Label("Finish Task", systemImage: "checkmark") }.buttonStyle(SoftButtonStyle(wide: true))
        }
    }

    @ViewBuilder
    private var ready: some View {
        let length = minutes ?? store.plan.preferences.focusMinutes
        let today = store.plan.tasks.filter { $0.stage != .done && $0.day == store.today.key }
            .sorted { ($0.block == store.current?.block.id ? 0 : 1, $0.order) < ($1.block == store.current?.block.id ? 0 : 1, $1.order) }
        dial(0, .deepText, Wording.length(length), store.plan.preferences.breakMinutes > 0 ? "then \(store.plan.preferences.breakMinutes)m break" : "Focus")
        if !today.isEmpty {
            Menu {
                Button("No task") { task = nil }
                Divider()
                ForEach(today) { item in Button(item.title) { task = item.id } }
            } label: {
                Text(store.plan.task(task)?.title ?? "Choose a task").lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 200)
        }
        HStack(spacing: 16) {
            RoundButton(icon: "minus", name: "15 minutes less") { minutes = max(15, length - 15) }.disabled(length <= 15)
            RoundButton(icon: "play.fill", name: "Start the timer", size: 54, fill: .deep) {
                store.startFocus(task, minutes: length)
            }
            .keyboardShortcut(.defaultAction)
            RoundButton(icon: "plus", name: "15 minutes more") { minutes = min(180, length + 15) }.disabled(length >= 180)
        }
    }

    private func dial(_ progress: Double, _ color: Color, _ time: String, _ caption: String) -> some View {
        Ring(progress: progress, color: color, width: 8) {
            VStack(spacing: 2) {
                Text(time).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                Text(caption).font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(width: 160, height: 160)
        .accessibilityElement(children: .combine)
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
