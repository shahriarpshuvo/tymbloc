import SwiftUI
import TymblocCore

struct Actions {
    var openCalendar: (Slot?) -> Void = { _ in }
    var openSettings: () -> Void = {}
    var add: (AddKind) -> Void = { _ in }
    var preview: (String) -> Void = { _ in }
    var hush: () -> Void = {}
}

enum AddKind: String, CaseIterable {
    case task = "Task", block = "Block", journal = "Journal"
    var icon: String {
        switch self {
        case .task: "checkmark.circle"
        case .block: "calendar.badge.plus"
        case .journal: "book"
        }
    }
}

extension EnvironmentValues {
    @Entry var actions = Actions()
}

extension Color {
    static let canvas = adaptive(light: 0xFFFFFF, dark: 0x111216)
    static let side = adaptive(light: 0xF6F6F9, dark: 0x18191E)
    static let list = adaptive(light: 0xECEDF3, dark: 0x1B1D24)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x212329)
    static let field = adaptive(light: 0xECECF2, dark: 0x26282F)
    static let pill = adaptive(light: 0xFFFFFF, dark: 0x41444F)
    static let line = adaptive(light: 0xE3E3EA, dark: 0x2C2E36)
    static let deep = adaptive(light: 0x3B5BDB, dark: 0x4664E0)
    static let deepText = adaptive(light: 0x3650C8, dark: 0x93A8FF)
    static let calmFill = adaptive(light: 0x0B7A75, dark: 0x0E8580)
    static let calmText = adaptive(light: 0x0B7A75, dark: 0x4FD1C5)
    static let nowLine = adaptive(light: 0xE0393E, dark: 0xFF6B6B)

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

extension Day {
    var noon: Date { date(minute: 720) }
    var long: String { noon.formatted(.dateTime.weekday(.wide).day().month(.wide)) }
    var short: String { noon.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
}

extension Project {
    static let palette: [Color] = [
        .adaptive(light: 0x257DE0, dark: 0x338CED), .adaptive(light: 0xF47230, dark: 0xE76624),
        .adaptive(light: 0x00B894, dark: 0x00A888), .adaptive(light: 0xF2A600, dark: 0xD28E05),
        .adaptive(light: 0xEE7FAC, dark: 0xE24D8B), .adaptive(light: 0x008A17, dark: 0x0AAC23),
        .adaptive(light: 0x6A4CE2, dark: 0x9887EF), .adaptive(light: 0xEC4647, dark: 0xEB6263),
    ]
    static let strong: [Color] = [0x1F62B8, 0xB0470F, 0x00755F, 0x855B00, 0xB03A72, 0x007013, 0x5536C4, 0xBC2A2B]
        .map { .adaptive(light: $0, dark: $0) }
    static let colorNames = ["Blue", "Orange", "Aqua", "Yellow", "Pink", "Green", "Violet", "Red"]

    static func index(_ color: Int) -> Int { ((color % 8) + 8) % 8 }

    static func swatch(_ index: Int) -> Image {
        let color = NSColor(palette[self.index(index)])
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { box in
            color.setFill()
            NSBezierPath(ovalIn: box.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        return Image(nsImage: image)
    }

    var tint: Color { Self.palette[Self.index(color)] }
    var solid: Color { Self.strong[Self.index(color)] }
}

extension Tag {
    var tint: Color { Project.palette[Project.index(color)] }
}

extension Kind {
    var title: String {
        switch self {
        case .deepWork: "Deep work"
        case .shallowWork: "Shallow work"
        case .routine: "Routine"
        }
    }
}

extension Block {
    var icon: String {
        let name = title.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        if has("sleep", "nap") { return "moon.zzz.fill" }
        if has("fajr") { return "sunrise.fill" }
        if has("dhuhr", "zuhr") { return "sun.max.fill" }
        if has("asr") { return "sun.min.fill" }
        if has("maghrib") { return "sunset.fill" }
        if has("esha", "isha") { return "moon.stars.fill" }
        if has("break", "tea", "coffee", "snack") { return "cup.and.saucer.fill" }
        if has("gym", "walk", "run", "workout", "exercise") { return "figure.walk" }
        if has("lunch", "dinner", "breakfast", "meal") { return "fork.knife" }
        if has("meeting", "call") { return "person.2.fill" }
        if has("read", "book") { return "book.fill" }
        switch kind {
        case .deepWork: return "bolt.fill"
        case .shallowWork: return "leaf.fill"
        case .routine: return "circle.dotted"
        }
    }
}

extension Block {
    var hue: Color {
        switch icon {
        case "sunrise.fill", "sun.max.fill", "sun.min.fill": .adaptive(light: 0xD98200, dark: 0xFFB84D)
        case "sunset.fill": .adaptive(light: 0xD9572B, dark: 0xFF9070)
        case "moon.stars.fill", "moon.zzz.fill": .adaptive(light: 0x7652D6, dark: 0xB39DFF)
        case "cup.and.saucer.fill", "fork.knife": .adaptive(light: 0x94612F, dark: 0xD9A877)
        case "figure.walk": .adaptive(light: 0x1B8A4B, dark: 0x5FD38D)
        default: .secondary
        }
    }
}

extension Store {
    func tint(_ block: Block) -> Color {
        if let project = plan.project(block.project) { return project.tint }
        switch block.kind {
        case .deepWork: return .deepText
        case .shallowWork: return .calmText
        case .routine: return block.hue
        }
    }

    func solid(_ block: Block) -> Color {
        if let project = plan.project(block.project) { return project.solid }
        switch block.kind {
        case .deepWork: return .deep
        case .shallowWork: return .calmFill
        case .routine: return .adaptive(light: 0x545B6E, dark: 0x4B5163)
        }
    }
}

struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 28
    var on = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(on ? Color.deepText : .primary.opacity(0.75))
            .frame(minWidth: size, minHeight: size)
            .background(Color.primary.opacity(configuration.isPressed ? 0.16 : on ? 0.1 : hovering ? 0.07 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
            .onHover { hovering = $0 }
    }
}

struct SoftButtonStyle: ButtonStyle {
    var wide = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 28)
            .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 8))
            .overlay(Color.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.05 : 0).clipShape(.rect(cornerRadius: 8)))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(.rect)
            .onHover { hovering = $0 }
    }
}

struct StrongButtonStyle: ButtonStyle {
    var wide = false
    var color = Color.deep
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 30)
            .background(color, in: .rect(cornerRadius: 8))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(.rect)
    }
}

extension View {
    func fieldBox() -> some View { padding(.horizontal, 10).padding(.vertical, 8).background(Color.field, in: .rect(cornerRadius: 8)) }
    func cardBox() -> some View {
        background(Color.card, in: .rect(cornerRadius: 11)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.line))
    }
}

struct Choices<Value: Hashable>: View {
    let options: [(value: Value, label: String, icon: String?)]
    @Binding var selection: Value
    var fills = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button { selection = option.value } label: {
                    HStack(spacing: fills ? 4 : 5) {
                        if let icon = option.icon { Image(systemName: icon).font(.system(size: fills ? 11 : 12, weight: .medium)) }
                        if !option.label.isEmpty { Text(option.label).fontWeight(on ? .semibold : .regular) }
                    }
                    .lineLimit(1)
                    .padding(.horizontal, fills ? 1 : 9)
                    .frame(maxWidth: fills ? .infinity : nil, minHeight: 24)
                    .foregroundStyle(on ? .primary : .secondary)
                    .background(on ? Color.pill : .clear, in: .rect(cornerRadius: 6))
                    .shadow(color: .black.opacity(on ? 0.1 : 0), radius: 1, y: 0.5)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 8))
    }
}

struct ColorDot: View {
    @Binding var color: Int
    let name: String
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            Circle().fill(Project.palette[Project.index(color)]).frame(width: 16, height: 16).padding(4).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Colour of \(name), \(Project.colorNames[Project.index(color)])")
        .popover(isPresented: $isOpen) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28)), count: 4), spacing: 8) {
                ForEach(0..<8, id: \.self) { i in
                    Button { color = i; isOpen = false } label: {
                        Circle().fill(Project.palette[i]).frame(width: 22, height: 22)
                            .overlay { if i == Project.index(color) { Circle().strokeBorder(.primary, lineWidth: 2).padding(-3) } }
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Project.colorNames[i])
                }
            }
            .padding(12)
        }
    }
}

struct Ring<Content: View>: View {
    let progress: Double
    let color: Color
    var width: CGFloat = 6
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: width)
            if progress > 0 {
                Circle().trim(from: 0, to: min(1, max(0.004, progress)))
                    .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            content
        }
        .padding(width / 2)
    }
}

struct SaveWarning: View {
    @Environment(Store.self) private var store
    var body: some View {
        if let error = store.saveError {
            Label("Changes are not being saved. \(error)", systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Resizer: View {
    @Binding var width: Double
    let range: ClosedRange<Double>
    let usual: Double
    var fromRight = false
    @State private var start: Double?

    var body: some View {
        Rectangle().fill(Color.line).frame(width: 1)
            .overlay {
                Color.clear.frame(width: 9).contentShape(.rect)
                    .pointerStyle(.frameResize(position: fromRight ? .leading : .trailing))
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in
                            let from = start ?? width
                            start = from
                            width = min(range.upperBound, max(range.lowerBound, from + value.translation.width * (fromRight ? -1 : 1)))
                        }
                        .onEnded { _ in start = nil })
                    .onTapGesture(count: 2) { width = usual }
            }
            .zIndex(1)
            .accessibilityLabel("Resize")
            .accessibilityAdjustableAction { direction in
                let step: Double = direction == .increment ? 20 : -20
                width = min(range.upperBound, max(range.lowerBound, width + step))
            }
    }
}

enum Look: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"

    @MainActor static func apply() {
        NSApp.appearance = switch Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .system {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
