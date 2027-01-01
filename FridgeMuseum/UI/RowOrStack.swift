import SwiftUI

/// Two views side by side when they fit, else the second under the first. A view between them (a divider) shows only side
/// by side. The museum's children and filters on iPad, the craft panel's 背景 and its swatches.
///
/// A Layout, not a ViewThatFits: every view exists once, and nothing is built while laying out. ViewThatFits builds its
/// next candidate the moment it first needs it — during an animation that is off the main thread, where the content closure
/// of a ForEach in it stops the app (Swift 6 checks that it runs on the main actor).
struct RowOrStack: Layout {
    /// Side by side: the least room between the two.
    var gap: CGFloat = 0
    /// Stacked: the room between them.
    var stackGap: CGFloat = 0
    /// What the second needs beside the first; it then gets all that is left of the row. nil: its own width, at the trailing
    /// edge.
    var secondNeeds: CGFloat? = nil
    /// Stacked: the second's distance from the leading edge.
    var stackedInset: CGFloat = 0
    /// Side by side: the height the first is centred on (the swatches' circles). nil: both start at the top.
    var firstCentre: CGFloat? = nil

    /// Whether both fit one row (tested in RowOrStackTests).
    static func fitsOneRow(width: CGFloat, first: CGFloat, second: CGFloat, gap: CGFloat) -> Bool {
        first + gap + second <= width + 0.5
    }

    private struct Plan {
        var frames: [CGRect]
        var size: CGSize
    }

    private func plan(width proposed: CGFloat?, subviews: Subviews) -> Plan {
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        guard subviews.count > 1, let first = subviews.first, let second = subviews.last else {
            let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposed, height: nil)) ?? .zero
            return Plan(frames: [CGRect](repeating: CGRect(origin: .zero, size: size), count: subviews.count), size: size)
        }
        let last = subviews.count - 1
        let a = first.sizeThatFits(.unspecified), ideal = second.sizeThatFits(.unspecified)
        let needs = secondNeeds ?? ideal.width
        let width = proposed ?? a.width + gap + needs
        guard Self.fitsOneRow(width: width, first: a.width, second: needs, gap: gap) else {
            let top = first.sizeThatFits(ProposedViewSize(width: width, height: nil))
            let left = max(0, width - stackedInset)
            let b = second.sizeThatFits(ProposedViewSize(width: left, height: nil))
            frames[0] = CGRect(x: 0, y: 0, width: min(width, top.width), height: top.height)
            frames[last] = CGRect(x: stackedInset, y: top.height + stackGap, width: left, height: b.height)
            return Plan(frames: frames, size: CGSize(width: width, height: top.height + stackGap + b.height))
        }
        let w = secondNeeds == nil ? ideal.width : max(needs, width - a.width - gap)
        let b = second.sizeThatFits(ProposedViewSize(width: w, height: nil))
        let y = firstCentre.map { max(0, $0 - a.height / 2) } ?? 0
        let height = max(y + a.height, b.height)
        frames[0] = CGRect(x: 0, y: y, width: a.width, height: a.height)
        frames[last] = CGRect(x: secondNeeds == nil ? width - w : a.width + gap, y: 0, width: w, height: b.height)
        for i in 1..<last {
            let s = subviews[i].sizeThatFits(ProposedViewSize(width: gap, height: height))
            frames[i] = CGRect(x: a.width + (gap - s.width) / 2, y: (height - s.height) / 2, width: s.width, height: s.height)
        }
        return Plan(frames: frames, size: CGSize(width: width, height: height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(width: proposal.width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = plan(width: bounds.width, subviews: subviews).frames
        for (i, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + frames[i].minX, y: bounds.minY + frames[i].minY),
                       proposal: ProposedViewSize(frames[i].size))
        }
    }
}
