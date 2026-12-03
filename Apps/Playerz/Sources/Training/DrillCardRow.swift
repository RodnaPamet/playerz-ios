import SwiftUI

/// The card's two parts side by side: the first takes `fraction` of the
/// width (the animation, its height from its 16:9), the second the rest,
/// both centred on the taller one.
struct DrillCardRow: Layout {
    var fraction: CGFloat = 0.45
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        let (lead, rest) = widths(width)
        let height = subviews.enumerated().map { index, subview in
            subview.sizeThatFits(ProposedViewSize(width: index == 0 ? lead : rest, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (lead, rest) = widths(bounds.width)
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let width = index == 0 ? lead : rest
            subview.place(
                at: CGPoint(x: x, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: width, height: nil)
            )
            x += width + spacing
        }
    }

    private func widths(_ width: CGFloat) -> (lead: CGFloat, rest: CGFloat) {
        let lead = ((width - spacing) * fraction).rounded()
        return (lead, max(0, width - spacing - lead))
    }
}
