import SwiftUI
import TymblocCore

struct Actions {
    var openCalendar: (Slot?) -> Void = { _ in }
    var openSettings: () -> Void = {}
    var preview: (String) -> Void = { _ in }
    var hush: () -> Void = {}
}

extension EnvironmentValues {
    @Entry var actions = Actions()
}

extension Color {
    static let deep = adaptive(light: 0x27496D, dark: 0x3F6E9E)
    static let deepText = adaptive(light: 0x27496D, dark: 0x9CC4EC)
    static let calm = adaptive(light: 0xE9ECEF, dark: 0x34383D)
    static let nowLine = adaptive(light: 0xD9482B, dark: 0xFF6B4A)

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
    static let colorNames = ["Blue", "Orange", "Aqua", "Yellow", "Pink", "Green", "Violet", "Red"]
    static func swatch(_ index: Int) -> Image {
        let color = NSColor(palette[((index % 8) + 8) % 8])
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { box in
            color.setFill()
            NSBezierPath(ovalIn: box.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        return Image(nsImage: image)
    }
    var tint: Color { Self.palette[((color % 8) + 8) % 8] }
}

struct KindDot: View {
    let kind: Kind
    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(kind == .deepWork ? Color.deep : Color.secondary.opacity(0.45))
            .frame(width: 4)
    }
}

struct NoteField: View {
    @Environment(Store.self) private var store
    let slot: Slot
    let prompt: String
    var lines: ClosedRange<Int> = 1...4

    var body: some View {
        TextField("Note", text: Binding(
            get: { store.plan.note(on: slot.day, slot.block.id) },
            set: { text in store.change { $0.setNote(text, on: slot.day, slot.block.id) } }
        ), prompt: Text(prompt), axis: .vertical)
        .labelsHidden()
        .textFieldStyle(.plain)
        .lineLimit(lines)
        .padding(8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 7))
        .id(slot.id)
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
