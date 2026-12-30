import SwiftUI

struct OrbitRing: Layout {
    static let capacity = 12

    static func iconSize(for count: Int) -> CGFloat { count <= 8 ? 60 : 40 }
    static func radius(for count: Int) -> CGFloat { count <= 8 ? 124 : 142 }

    static func offset(of index: Int, in count: Int) -> CGPoint {
        let angle = Angle.degrees(-62 + 360 / Double(count) * Double(index)).radians
        let radius = radius(for: count)
        return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let icon = Self.iconSize(for: subviews.count)
        for (index, subview) in subviews.enumerated() {
            let offset = Self.offset(of: index, in: subviews.count)
            subview.place(
                at: CGPoint(x: bounds.midX + offset.x, y: bounds.midY + offset.y - icon / 2),
                anchor: .top,
                proposal: .unspecified
            )
        }
    }
}
