import Foundation
import TymblocCore

struct TimeScale: Equatable {
    static let hour: CGFloat = 64
    static let folded: CGFloat = 70

    let start: Int
    let end: Int
    var fold: ClosedRange<Int>?

    init(days: [[Slot]], folds: Bool) {
        let first = days.compactMap(\.first?.start).min() ?? 330
        let last = days.compactMap(\.last?.end).max() ?? 1770
        start = Int((Double(first) / 60).rounded(.down)) * 60
        end = Int((Double(last) / 60).rounded(.up)) * 60
        guard folds else { return }
        var common: ClosedRange<Int>?
        for (i, slots) in days.enumerated() {
            let long = slots.filter { $0.block.kind == .routine && $0.end - $0.start >= 240 }.max { $0.end - $0.start < $1.end - $1.start }
            guard let long else { return }
            let range = long.start...long.end
            if i == 0 { common = range } else if let current = common, current.overlaps(range) { common = current.clamped(to: range) } else { return }
        }
        if let common, common.upperBound - common.lowerBound >= 180 { fold = common }
    }

    func y(_ minute: Int) -> CGFloat {
        func plain(_ from: Int, _ to: Int) -> CGFloat { CGFloat(to - from) / 60 * Self.hour }
        guard let fold, minute > fold.lowerBound else { return plain(start, minute) }
        let before = plain(start, fold.lowerBound)
        if minute >= fold.upperBound { return before + Self.folded + plain(fold.upperBound, minute) }
        return before + CGFloat(minute - fold.lowerBound) / CGFloat(fold.upperBound - fold.lowerBound) * Self.folded
    }

    func minute(_ y: CGFloat) -> Double {
        guard let fold else { return Double(start) + Double(y / Self.hour * 60) }
        let low = self.y(fold.lowerBound), high = self.y(fold.upperBound)
        if y <= low { return Double(start) + Double(y / Self.hour * 60) }
        if y >= high { return Double(fold.upperBound) + Double((y - high) / Self.hour * 60) }
        return Double(fold.lowerBound) + Double((y - low) / Self.folded) * Double(fold.upperBound - fold.lowerBound)
    }

    var hours: [Int] {
        stride(from: start, through: end, by: 60).filter { hour in
            guard let fold else { return true }
            return hour <= fold.lowerBound || hour >= fold.upperBound
        }
    }
}
