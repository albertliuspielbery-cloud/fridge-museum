import SwiftUI

/// How the phone's title row fits its width (round 4): the magnets, and who new works go to, in one row.
/// Too narrow (a small phone, 冷蔵庫美術館's six magnets, a long name): the magnets get a little smaller, then the name
/// goes (the avatar and the chevron stay, VoiceOver still says it), then the magnets shrink further. Never two lines.
enum TitleRowFit {
    struct Step: Identifiable, Equatable, Sendable {
        let id: Int
        /// MagnetLetters' scale (1 = 40 pt magnets).
        let magnets: CGFloat
        /// The child's name next to the avatar.
        let name: Bool
    }

    /// The least between the magnets and the capsule.
    static let gap: CGFloat = 10

    /// Widest first; the last one fits the narrowest phone with the largest text.
    static let steps: [Step] = {
        let named: [CGFloat] = [1, 0.9, 0.84, 0.76]
        let avatarOnly: [CGFloat] = [0.9, 0.84, 0.76, 0.68, 0.6, 0.5]
        return (named.map { ($0, true) } + avatarOnly.map { ($0, false) }).enumerated()
            .map { Step(id: $0.offset, magnets: $0.element.0, name: $0.element.1) }
    }()

    /// No child yet: the magnets have the row to themselves.
    static let alone: [CGFloat] = [1, 0.9, 0.84, 0.76, 0.68, 0.6, 0.5]
}

/// 冰箱美術館 in magnets, then the 新作品的小朋友 capsule (hidden until there is a child). Settings stands beside it.
struct HomeTitleRow: View {
    let children: [Child]

    var body: some View {
        Group {
            if children.isEmpty {
                ViewThatFits(in: .horizontal) {
                    ForEach(TitleRowFit.alone, id: \.self) { title($0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ViewThatFits(in: .horizontal) {
                    ForEach(TitleRowFit.steps) { step in
                        HStack(spacing: 0) {
                            title(step.magnets)
                            Spacer(minLength: TitleRowFit.gap)
                            CaptureChildPicker(style: step.name ? .home : .homeAvatar, children: children)
                                .fixedSize()
                        }
                    }
                }
            }
        }
    }

    private func title(_ scale: CGFloat) -> some View {
        MagnetLetters(scale: scale)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("冰箱美術館"))
            .accessibilityAddTraits(.isHeader)
    }
}
