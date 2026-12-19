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

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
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
