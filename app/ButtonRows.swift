import SwiftUI

/// Buttons side by side at their full width, going on in the next row when the row is full. An HStack squeezes them
/// instead, and "그래픽 메모리 줄이기 켜기" ended as "그래픽 메모리…". test/button-rows.sh checks the placing.
struct ButtonRows: Layout {
    var spacing: CGFloat = 8

    /// Where each button goes and how much room all of them take. A button wider than the whole row gets the row.
    static func place(_ sizes: [CGSize], width: CGFloat, spacing: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for s in sizes {
            let w = min(s.width, width)
            if x > 0, x + w > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            frames.append(CGRect(x: x, y: y, width: w, height: s.height))
            widest = max(widest, x + w)
            x += w + spacing
            rowHeight = max(rowHeight, s.height)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
    private func place(_ subviews: Subviews, _ width: CGFloat?) -> (frames: [CGRect], size: CGSize) {
        Self.place(subviews.map { $0.sizeThatFits(.unspecified) }, width: width ?? .infinity, spacing: spacing)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, proposal.width).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // the width it got, a hair wider: rounding must not push the last button of a row down
        for (v, f) in zip(subviews, place(subviews, bounds.width + 0.5).frames) {
            v.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: ProposedViewSize(f.size))
        }
    }
}
