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
            if let timer = store.plan.timer, let clock = store.clock {
                HStack(spacing: 7) {
                    Ring(progress: clock.share, color: timer.tint, width: 3) { EmptyView() }.frame(width: 16, height: 16)
                    Text(Wording.timer(clock.seconds)).monospacedDigit()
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
        .help("Timer")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(spacing: 16) {
                FocusCard(startsOnReturn: true)
                TodayLine()
                MusicRow()
            }
            .padding(20)
            .frame(width: 300)
        }
    }
}

struct FocusCard: View {
    @Environment(Store.self) private var store
    var startsOnReturn = false
    @State private var minutes: Int?

    var body: some View {
        if let slot = store.plan.timerSlot ?? store.trackable {
            VStack(spacing: 14) {
                VStack(spacing: 1) {
                    Text(store.plan.timer?.isBreak == true ? "Break" : Wording.name(slot.block)).font(.title3.bold()).lineLimit(1)
                    Text(Wording.range(slot)).foregroundStyle(.secondary).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                if store.plan.timer.map(\.countsUp) ?? !store.plan.preferences.countsDown { up(slot) } else { down(slot) }
            }
            .frame(maxWidth: .infinity)
        } else {
            LockedCard(namesNext: startsOnReturn)
        }
    }

    @ViewBuilder
    private func up(_ slot: Slot) -> some View {
        let worked = store.live.seconds(in: slot), length = slot.end - slot.start, runs = store.plan.timer != nil
        Dial(progress: Double(worked) / Double(max(1, length * 60)), color: .deepText) {
            RoundButton(icon: runs ? "pause.fill" : "play.fill", name: runs ? "Pause and save the time" : "Start the timer", size: 84, fill: .deep) {
                runs ? store.controlFocus { $0.stopFocus(now: $1) } : store.startFocus()
            }
            .keyboardShortcut(startsOnReturn ? .defaultAction : nil)
        }
        VStack(spacing: 0) {
            clock(Wording.timer(worked))
            Text("of \(Wording.length(length)) worked").foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func down(_ slot: Slot) -> some View {
        if let timer = store.plan.timer {
            Dial(progress: timer.progress(store.now), color: timer.tint) {
                RoundButton(icon: timer.isPaused ? "play.fill" : "pause.fill", name: timer.isPaused ? "Resume" : "Pause", size: 84, fill: timer.isBreak ? .calmFill : .deep) {
                    store.controlFocus { $0.toggleFocus(now: $1) }
                }
            }
            sides(Wording.timer(timer.remaining(at: store.now))) {
                RoundButton(icon: timer.isBreak ? "forward.fill" : "stop.fill", name: timer.isBreak ? "Skip the break" : "Stop and save the time", size: 32) {
                    store.controlFocus { $0.stopFocus(now: $1) }
                }
            } more: {
                RoundButton(icon: "plus", name: "Add 15 minutes", size: 32) { store.controlFocus { $0.extendFocus(by: 15, now: $1) } }
                    .disabled(store.now.addingTimeInterval(Double(timer.remaining(at: store.now) + 60)) > slot.endDate)
            }
        } else {
            let left = max(1, Wording.minutes(from: store.now, to: slot.endDate))
            let length = min(left, minutes ?? store.plan.preferences.focusMinutes)
            Dial(progress: 0, color: .deepText) {
                RoundButton(icon: "play.fill", name: "Start \(Wording.length(length))", size: 84, fill: .deep) { store.startFocus(minutes: length) }
                    .keyboardShortcut(startsOnReturn ? .defaultAction : nil)
            }
            sides(Wording.length(length)) {
                RoundButton(icon: "minus", name: "15 minutes less", size: 32) { minutes = max(5, length - 15) }.disabled(length <= 5)
            } more: {
                RoundButton(icon: "plus", name: "15 minutes more", size: 32) { minutes = length + 15 }.disabled(length >= left)
            }
        }
        let worked = store.live.focused(in: slot)
        if worked > 0 { Text("\(Wording.length(worked)) of \(Wording.length(slot.end - slot.start)) worked").foregroundStyle(.secondary) }
    }

    private func clock(_ time: String) -> some View {
        Text(time).font(.system(size: 32, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).contentTransition(.numericText())
    }

    private func sides(_ time: String, @ViewBuilder _ less: () -> some View, @ViewBuilder more: () -> some View) -> some View {
        HStack(spacing: 10) {
            less()
            clock(time).frame(minWidth: 130)
            more()
        }
    }
}

private struct LockedCard: View {
    @Environment(Store.self) private var store
    let namesNext: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let slot = store.current {
                let left = Wording.minutes(from: store.now, to: slot.endDate)
                HStack(spacing: 12) {
                    Ring(progress: 1 - Double(left) / Double(max(1, slot.end - slot.start)), color: store.tint(slot.block), width: 5) {
                        Image(systemName: slot.block.icon).font(.system(size: 16)).foregroundStyle(store.tint(slot.block))
                    }
                    .frame(width: 48, height: 48)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Wording.name(slot.block)).font(.title3.bold()).lineLimit(1)
                        Text("\(Wording.length(left)) left").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "beach.umbrella.fill").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Today is off").font(.title3.bold())
                        Text("No reminders today").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("Turn On") { store.change { $0.setOff(false, on: store.today) } }.buttonStyle(SoftButtonStyle())
                }
            }
            if store.current != nil, let next = store.nextWork {
                Label(!namesNext && next.startDate == store.next?.startDate ? "Timer opens with the next block" : "Timer opens with \(Wording.name(next.block)), \(Wording.clock(next.start))", systemImage: "lock.fill")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Store {
    var nextWork: Slot? {
        (0..<7).lazy.flatMap { self.plan.isOff(self.today.adding($0)) ? [] : self.plan.slots(on: self.today.adding($0)) }
            .first { $0.block.kind.isWork && $0.startDate > self.now }
    }
}

struct TodayLine: View {
    @Environment(Store.self) private var store

    var body: some View {
        let plan = store.live, deep = plan.stat(on: store.today).deep, goal = plan.preferences.deepGoal, sessions = plan.deepSessions(on: store.today)
        VStack(spacing: 6) {
            HStack {
                Text("\(Wording.length(deep)) of \(Wording.length(goal)) today")
                Spacer(minLength: 8)
                Text("\(sessions.done) of \(sessions.all) sessions")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            GeometryReader { box in
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(Color.deepText).frame(width: box.size.width * min(1, CGFloat(deep) / CGFloat(max(1, goal))))
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .combine)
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
