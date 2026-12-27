import SwiftUI

/// Puts views next to each other and starts a new line when the next one doesn't fit, so long words (German, Russian) never make
/// the row wider than the room it was given.
struct WrapRow: Layout {
    var spacing: CGFloat = 12, lineSpacing: CGFloat = 4

    /// Which views share a line. One that is wider than the room gets a line of its own.
    static func lines(_ widths: [CGFloat], room: CGFloat, spacing: CGFloat) -> [Range<Int>] {
        var out: [Range<Int>] = [], first = 0, used: CGFloat = 0
        for (i, w) in widths.enumerated() {
            if i > first, used + spacing + w > room + 0.5 { out.append(first..<i); first = i; used = w }
            else { used += (i > first ? spacing : 0) + w }
        }
        if first < widths.count { out.append(first..<widths.count) }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let room = proposal.width ?? .infinity
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let lines = Self.lines(sizes.map(\.width), room: room, spacing: spacing)
        let width = lines.map { l in sizes[l].map(\.width).reduce(0, +) + spacing * CGFloat(l.count - 1) }.max() ?? 0
        let height = lines.map { l in sizes[l].map(\.height).max() ?? 0 }.reduce(0, +) + lineSpacing * CGFloat(max(0, lines.count - 1))
        return CGSize(width: min(width, room), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY
        for l in Self.lines(sizes.map(\.width), room: bounds.width, spacing: spacing) {
            var x = bounds.minX
            let h = sizes[l].map(\.height).max() ?? 0
            for i in l {
                let w = min(sizes[i].width, bounds.width)
                subviews[i].place(at: CGPoint(x: x, y: y + h / 2), anchor: .leading, proposal: ProposedViewSize(width: w, height: sizes[i].height))
                x += w + spacing
            }
            y += h + lineSpacing
        }
    }
}
