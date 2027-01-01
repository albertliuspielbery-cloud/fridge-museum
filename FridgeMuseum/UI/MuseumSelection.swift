import SwiftData
import SwiftUI

/// 美術館「選取」: the checkmark on a selected print.
struct SelectionMark: View {
    let selected: Bool
    /// Sized per museum view mode (小圖 20 / 標準 26 / 大圖 30).
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(selected ? Palette.teal : Color.white)
            .background(Circle().fill(selected ? Color.white : Color.black.opacity(0.28)))
            .elevation(.raised)
            .padding(size < 24 ? 5 : 10)
            .accessibilityHidden(true)
    }
}

/// The bottom action bar while selecting: 設定孩子 / 加標籤 / 日期 / 最愛 / 轉向 / 存到手機 / 刪除.
struct MuseumSelectionBar: View {
    let count: Int
    let children: [Child]
    var saving = false
    let onChild: (Child?) -> Void
    let onTags: () -> Void
    let onDate: () -> Void
    let onFavorite: (Bool) -> Void
    /// 轉向: clockwise?
    let onRotate: (Bool) -> Void
    let onSave: () -> Void
    let onDelete: () -> Void

    /// The bar's own width, whatever is in it.
    @State private var width: CGFloat = 0
    /// The symbols are not equally tall; the words under them stand on one line (also while 存到手機 shows its spinner).
    @ScaledMetric(relativeTo: .title3) private var symbolHeight: CGFloat = 26
    private static let side: CGFloat = 8

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Palette.line).frame(height: 1)
            // The items share the whole bar; with large text they are longer than that and scroll sideways. One row in both
            // cases, not a choice of ViewThatFits (LayoutThreadRuleTests: 設定孩子's menu has a ForEach).
            ScrollView(.horizontal, showsIndicators: false) {
                SharedRowLayout { items }
                    .frame(minWidth: max(width - 2 * Self.side, 0))
                    .disabled(count == 0 || saving)
            }
            .contentMargins(.horizontal, Self.side, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(.vertical, 6)
            .background(Palette.counter.ignoresSafeArea(edges: .bottom))
        }
    }

    @ViewBuilder
    private var items: some View {
        Menu {
            ForEach(children) { c in
                Button { onChild(c) } label: { Text(verbatim: c.displayName) }
            }
            Button { onChild(nil) } label: { Text("未分類") }
        } label: {
            barLabel("設定孩子", systemImage: "person.crop.circle")
        }
        Button(action: onTags) { barLabel("加標籤", systemImage: "tag") }
            .buttonStyle(.plain)
        Button(action: onDate) { barLabel("日期", systemImage: "calendar") }
            .buttonStyle(.plain)
        Menu {
            Button { onFavorite(true) } label: { Label("加到最愛", systemImage: "star") }
            Button { onFavorite(false) } label: { Label("取消最愛", systemImage: "star.slash") }
        } label: {
            barLabel("最愛", systemImage: "star")
        }
        Menu {
            Button { onRotate(false) } label: { Label("向左轉", systemImage: "rotate.left") }
            Button { onRotate(true) } label: { Label("向右轉", systemImage: "rotate.right") }
        } label: {
            barLabel("轉向", systemImage: "rotate.right")
        }
        Button(action: onSave) {
            if saving {
                VStack(spacing: 4) {
                    ProgressView().frame(height: symbolHeight)
                    Text("存到手機").font(.fmCaption(true)).lineLimit(1)
                }
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 54)
            } else {
                barLabel("存到手機", systemImage: "square.and.arrow.down")
            }
        }
        .buttonStyle(.plain)
        Button(action: onDelete) { barLabel("刪除", systemImage: "trash", tint: Palette.warn) }
            .buttonStyle(.plain)
    }

    private func barLabel(_ title: LocalizedStringKey, systemImage: String, tint: Color = Palette.ink) -> some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(.title3, weight: .semibold))
                .frame(height: symbolHeight)
                .accessibilityHidden(true)
            Text(title)
                .font(.fmCaption(true))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 54)
        .contentShape(Rectangle())
    }
}

/// A row whose items are all equally wide, except those that need more for their words: an HStack gives each the same
/// share and cuts the longer labels off.
struct SharedRowLayout: Layout {
    /// The items' widths in a row `width` wide (nil: as wide as they are).
    static func widths(_ own: [CGFloat], in width: CGFloat?) -> [CGFloat] {
        guard let width, width > own.reduce(0, +) else { return own }
        var share = width / CGFloat(own.count)
        while true {
            let wide = own.filter { $0 > share }
            let rest = (width - wide.reduce(0, +)) / CGFloat(max(own.count - wide.count, 1))
            if rest >= share { break }
            share = rest
        }
        return own.map { max($0, share) }
    }

    private func widths(_ subviews: Subviews, in width: CGFloat?) -> [CGFloat] {
        Self.widths(subviews.map { $0.sizeThatFits(.unspecified).width }, in: width)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let each = widths(subviews, in: proposal.width)
        let heights = zip(subviews, each).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
        return CGSize(width: each.reduce(0, +), height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(subviews, in: bounds.width)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

/// 加標籤 for the selected artworks: free tags, the common suggestions, and tags already used in the museum.
struct BatchTagSheet: View {
    let count: Int
    /// Tags already used in the museum (suggested first).
    let existing: [String]
    let onApply: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tags: [String] = []

    private var existingLeft: [String] { existing.filter { !tags.contains($0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                // P1-10: 22 pt sides, 24 pt between blocks.
                VStack(alignment: .leading, spacing: 24) {
                    Text("會加到選取的 \(count) 件作品，原本的標籤會保留。")
                        .font(.fmFootnote()).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if !existingLeft.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("美術館裡的標籤").font(.fmFootnote()).foregroundStyle(Palette.muted)
                            FlowLayout(spacing: 6) {
                                ForEach(existingLeft, id: \.self) { t in
                                    Chip(title: "#\(t)", systemImage: "plus", selected: false) { tags.append(t) }
                                        .accessibilityLabel(Text("加入標籤 \(t)"))
                                }
                            }
                        }
                    }
                    TagEditor(tags: $tags)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.surface)
            .fmNavigationTitle(Text("加標籤"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetBarButton(title: Text("取消"), role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    SheetBarButton(title: Text("套用"), role: .confirm) {
                        onApply(tags)
                        dismiss()
                    }
                    .disabled(tags.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Palette.surface)
        .kitchenSheet()
    }
}

/// 日期 for the selected artworks. The date made decides 學期 and 年齡, so the sheet says so before applying.
struct BatchDateSheet: View {
    let count: Int
    let onApply: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date

    init(count: Int, initial: Date, onApply: @escaping (Date) -> Void) {
        self.count = count
        self.onApply = onApply
        _date = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                // P1-10: 22 pt sides, 24 pt between blocks.
                VStack(alignment: .leading, spacing: 24) {
                    DatePicker(selection: $date, in: ...Date(), displayedComponents: .date) {
                        Text("作品日期")
                    }
                    .datePickerStyle(.graphical)
                    .tint(Palette.teal)
                    Label {
                        Text("選取的 \(count) 件會改成這天，學期和年齡也會跟著改（\(SchoolTerm.of(date).localizedLabel)）。")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .font(.fmFootnote())
                    .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
            .background(Palette.surface)
            .fmNavigationTitle(Text("日期"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetBarButton(title: Text("取消"), role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    SheetBarButton(title: Text("套用"), role: .confirm) {
                        onApply(date)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Palette.surface)
        .kitchenSheet()
    }
}

/// Which child new captures and imports go to (AppModel.currentChildID), with its own list of the children. Shown on the
/// home screen and the camera; hidden until there is at least one child profile.
struct CaptureChildMenu: View {
    var style: CaptureChildPicker.Style
    @Query(sort: \Child.createdAt) private var children: [Child]

    var body: some View {
        CaptureChildPicker(style: style, children: children)
    }
}

/// CaptureChildMenu for a screen that already has the children.
struct CaptureChildPicker: View {
    enum Style {
        /// The capsule in the phone's title row (round 4): avatar, name, chevron; offered less than that it goes without
        /// the name (TitleRowLayout). What it is for is the menu's title.
        case home
        /// 拍給：小明, in the iPad's title row.
        case pad
        /// Avatar + name beside the camera shutter.
        case camera
    }

    let style: Style
    let children: [Child]

    @Environment(AppModel.self) private var app

    private var current: Child? { children.first { $0.id == app.currentChildID } }
    private var name: String { current?.displayName ?? String(localized: "未分類") }

    var body: some View {
        if children.isEmpty {
            if style == .camera { Color.clear.frame(width: 72, height: 58) }
        } else {
            Menu {
                Section {
                    Button { app.setCaptureChild(nil) } label: {
                        if current == nil { Label("未分類", systemImage: "checkmark") } else { Text("未分類") }
                    }
                    ForEach(children) { c in
                        Button { app.setCaptureChild(c.id) } label: {
                            if current?.id == c.id { Label(c.displayName, systemImage: "checkmark") } else { Text(verbatim: c.displayName) }
                        }
                    }
                } header: {
                    Text("新作品的小朋友")
                }
            } label: {
                switch style {
                case .home:
                    ViewThatFits(in: .horizontal) {
                        homeLabel(named: true)
                        homeLabel(named: false)
                    }
                case .pad: padLabel
                case .camera: cameraLabel
                }
            }
            .accessibilityLabel(Text("新作品的小朋友"))
            .accessibilityValue(Text(verbatim: name))
        }
    }

    /// The child's avatar, or a blank person for 未分類.
    @ViewBuilder
    private func avatar(_ size: CGFloat) -> some View {
        if let c = current {
            ChildAvatar(child: c, size: size)
        } else {
            // (In the title row the symbol takes an avatar's place exactly; it is 1.2 × its point size wide.)
            let inRow = style == .home
            Image(systemName: "person.crop.circle")
                .font(.system(size: style == .camera ? 40 : 22, weight: .regular))
                .frame(width: inRow ? size : nil, height: inRow ? size : nil)
                .accessibilityHidden(true)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
    }

    private func homeLabel(named: Bool) -> some View {
        HStack(spacing: 6) {
            avatar(26)
            if named { Text(verbatim: name).lineLimit(1) }
            chevron
        }
        .font(.fmFootnote(true))
        .foregroundStyle(Palette.ink)
        .padding(.leading, 5)
        .padding(.trailing, 10)
        .frame(minHeight: 36)
        .background(Capsule().fill(Palette.surface))
        .overlay(Capsule().strokeBorder(Palette.line, lineWidth: Border.hairline))
        // 36 pt to the eye, 44 to the finger.
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var padLabel: some View {
        HStack(spacing: 6) {
            avatar(24)
            Text("拍給：\(name)").lineLimit(1)
            chevron
        }
        .font(.fmFootnote(true))
        .foregroundStyle(Palette.ink)
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .frame(minHeight: 36)
        .background(Capsule().fill(Palette.surface))
        .overlay(Capsule().strokeBorder(Palette.line, lineWidth: Border.hairline))
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var cameraLabel: some View {
        VStack(spacing: 4) {
            avatar(44)
            Text(verbatim: name)
                .font(.fmCaption(true))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .frame(width: 72)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(.black.opacity(0.45)))
        .contentShape(Rectangle())
    }
}
