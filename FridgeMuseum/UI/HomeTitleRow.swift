import SwiftUI

/// How the phone's title row fits its width (round 4): the magnets, and who new works go to, in one row.
/// Too narrow (a small phone, 冷蔵庫美術館's six magnets, a long name): the magnets get a little smaller, then the name
/// goes (the avatar and the chevron stay, VoiceOver still says it), then the magnets shrink further. Never two lines.
enum TitleRowFit {
    /// The least between the magnets and the capsule.
    static let gap: CGFloat = 10
    /// The magnets' sizes (1 = 40 pt magnets), widest first. The last one fits the narrowest phone with the largest text.
    static let sizes: [CGFloat] = [1, 0.9, 0.84, 0.76, 0.68, 0.6, 0.5]
    /// The name stays as long as the magnets can have this size beside it.
    static let leastWithName: CGFloat = 0.76

    /// What each of the two is offered in a row this wide. `magnets`: their width at size 1; `named` and `avatar`: the
    /// capsule's width with the child's name and without it.
    static func make(width: CGFloat, magnets: CGFloat, named: CGFloat, avatar: CGFloat) -> (magnets: CGFloat, capsule: CGFloat) {
        let capsule = (magnets * leastWithName).rounded(.up) + gap + named <= width ? named : avatar
        return (max(width - gap - capsule, 0), capsule)
    }
}

/// 冰箱美術館 in magnets, then the 新作品的小朋友 capsule (none until there is a child). Settings stands beside it.
struct HomeTitleRow: View {
    let children: [Child]

    var body: some View {
        let sizes = TitleRowFit.sizes
        TitleRowLayout {
            // Written out instead of a ForEach: LayoutThreadRuleTests says why.
            ViewThatFits(in: .horizontal) {
                MagnetLetters(scale: sizes[0])
                MagnetLetters(scale: sizes[1])
                MagnetLetters(scale: sizes[2])
                MagnetLetters(scale: sizes[3])
                MagnetLetters(scale: sizes[4])
                MagnetLetters(scale: sizes[5])
                MagnetLetters(scale: sizes[6])
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("冰箱美術館"))
            .accessibilityAddTraits(.isHeader)
            if !children.isEmpty {
                CaptureChildPicker(style: .home, children: children)
            }
        }
    }
}

/// The magnets on the leading side, the capsule (if there is one) on the trailing side, both centred on one line; as wide
/// as it is offered, in one pass (TitleRowFit).
struct TitleRowLayout: Layout {
    /// The capsule's widths: its name fits any width but 0.
    private func widths(_ capsule: LayoutSubview) -> (named: CGFloat, avatar: CGFloat) {
        (capsule.sizeThatFits(.unspecified).width, capsule.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width)
    }

    private func sizes(_ width: CGFloat?, _ subviews: Subviews) -> (magnets: CGSize, capsule: CGSize, gap: CGFloat) {
        guard let magnets = subviews.first else { return (.zero, .zero, 0) }
        guard subviews.count > 1 else {
            return (magnets.sizeThatFits(ProposedViewSize(width: width, height: nil)), .zero, 0)
        }
        let natural = magnets.sizeThatFits(.unspecified)
        guard let width else { return (natural, subviews[1].sizeThatFits(.unspecified), TitleRowFit.gap) }
        let capsule = widths(subviews[1])
        let plan = TitleRowFit.make(width: width, magnets: natural.width, named: capsule.named, avatar: capsule.avatar)
        return (magnets.sizeThatFits(ProposedViewSize(width: plan.magnets, height: nil)),
                subviews[1].sizeThatFits(ProposedViewSize(width: plan.capsule, height: nil)), TitleRowFit.gap)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let row = sizes(proposal.width, subviews)
        let least = row.magnets.width + row.gap + row.capsule.width
        return CGSize(width: max(least, proposal.width ?? least), height: max(row.magnets.height, row.capsule.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let row = sizes(bounds.width, subviews)
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(row.magnets))
        guard subviews.count > 1 else { return }
        subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(row.capsule))
    }
}
