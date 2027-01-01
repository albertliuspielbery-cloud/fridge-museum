import SwiftData
import SwiftUI

/// 裁切四角 (Crop & Rotate): auto-detect / whole photo / rotate left / rotate right, and a straighten slider.
struct CropPanel: View {
    @Bindable var model: EditModel
    var onTurn: () -> Void = {}
    var onCorners: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // One row; with accessibility text sizes the slider goes under the knobs (its name needs the width).
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                knobs
                straighten
            }
        } else {
            HStack(alignment: .center, spacing: 14) {
                knobs
                straighten
            }
        }
    }

    private var knobs: some View {
        HStack(spacing: 10) {
            knob("arrow.up.left.and.arrow.down.right", String(localized: "用整張照片")) {
                onCorners()
                model.useWholePhoto()
            }
            knob("rotate.left", String(localized: "向左轉")) {
                model.rotate(clockwise: false)
                onTurn()
            }
            knob("rotate.right", String(localized: "向右轉")) {
                model.rotate(clockwise: true)
                onTurn()
            }
        }
    }

    private var straighten: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("拉直").font(.fmSubhead(true)).foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                ValueBadge(text: "\(Int(model.recipe.straightenDegrees.rounded()))°")
            }
            .accessibilityHidden(true)   // the slider says both
            Slider(value: Binding(get: { model.recipe.straightenDegrees },
                                  set: { model.straighten($0.rounded()); onTurn() }),
                   in: -15...15, step: 1)
                .tint(Palette.track)
                .accessibilityLabel(Text("拉直"))
                .accessibilityValue(Text(verbatim: "\(Int(model.recipe.straightenDegrees))°"))
        }
    }

    private func knob(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RoundKnob(systemImage: icon, size: 46)
        }
        .buttonStyle(KnobPressStyle())
        .accessibilityLabel(Text(verbatim: label))
    }
}

/// One slider of a panel (SliderRows).
struct SliderRow: Identifiable {
    let id: String
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step: Double? = nil
    /// The number in the badge (and what VoiceOver says).
    var display: (Double) -> String = { "\(Int(($0 * 100).rounded()))" }
    /// What it does, when the name isn't enough: VoiceOver's hint, and a small line under the row when `showsNote`.
    var note: String? = nil
    var showsNote = false
}

/// A panel's sliders, one row each: name, slider, value (round 4, B4: 44 pt a row, so three sliders and a switch fit
/// without scrolling and the artwork keeps its room). The names share one column, so the sliders start together. When
/// the longest name leaves the sliders less than `EditLayout.minInlineSlider`, every name goes above its slider. The
/// value's column never changes width, so a row can't switch layout while it is dragged. (`SliderRowsLayout` does this, not a
/// ViewThatFits: see RowOrStack.)
struct SliderRows: View {
    let rows: [SliderRow]

    var body: some View {
        SliderRowsLayout {
            ForEach(rows) { row in
                name(row).sliderRowPart(.name)
                slider(row).sliderRowPart(.slider)
                value(row).sliderRowPart(.value)
                if let note = row.note, row.showsNote { noteText(note).sliderRowPart(.note) }
            }
        }
    }

    private func name(_ row: SliderRow) -> some View {
        Text(verbatim: row.title)
            .font(.fmCallout(true))
            .foregroundStyle(Palette.ink)
            .accessibilityHidden(true)   // the slider says it
    }

    @ViewBuilder
    private func slider(_ row: SliderRow) -> some View {
        Group {
            if let step = row.step {
                Slider(value: row.$value, in: row.range, step: step)
            } else {
                Slider(value: row.$value, in: row.range)
            }
        }
        .tint(Palette.track)
        .accessibilityLabel(Text(verbatim: row.title))
        .accessibilityValue(Text(verbatim: row.display(row.value)))
        .accessibilityHint(Text(verbatim: row.note ?? ""))
    }

    private func value(_ row: SliderRow) -> some View {
        ValueBadge(text: row.display(row.value))
            .fixedSize()
            .accessibilityHidden(true)
    }

    private func noteText(_ note: String) -> some View {
        Text(verbatim: note)
            .font(.fmCaption())
            .foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 4)
            .accessibilityHidden(true)   // the slider's hint
    }
}

private enum SliderRowPart: Sendable { case name, slider, value, note }

private struct SliderRowPartKey: LayoutValueKey {
    static let defaultValue: SliderRowPart = .note
}

private extension View {
    func sliderRowPart(_ part: SliderRowPart) -> some View { layoutValue(key: SliderRowPartKey.self, value: part) }
}

/// See `SliderRows`: each row is a name, its slider, its value, and a note when it has one.
private struct SliderRowsLayout: Layout {
    private struct Plan {
        var frames: [CGRect]
        var size: CGSize
    }

    private func plan(width proposed: CGFloat?, subviews: Subviews) -> Plan {
        let parts = subviews.map { $0[SliderRowPartKey.self] }
        func widest(_ part: SliderRowPart) -> CGFloat {
            subviews.indices.filter { parts[$0] == part }.map { subviews[$0].sizeThatFits(.unspecified).width }.max() ?? 0
        }
        let gap = EditLayout.sliderGap, names = widest(.name), values = widest(.value)
        let width = proposed ?? names + values + 2 * gap + EditLayout.minInlineSlider
        let inline = EditLayout.slidersSitInline(width: width, names: names, values: values)
        // The slider between its name and its value, or under its name.
        let left = inline ? names + gap : 0, room = max(0, width - left - values - gap)
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        var y: CGFloat = 0
        for i in subviews.indices where parts[i] == .name && i + 2 < subviews.count {
            let top = y
            let name = subviews[i].sizeThatFits(ProposedViewSize(width: inline ? names : width, height: nil))
            let slider = subviews[i + 1].sizeThatFits(ProposedViewSize(width: room, height: nil))
            let value = subviews[i + 2].sizeThatFits(.unspecified)
            var height = max(slider.height, value.height)
            if inline {
                height = max(height, name.height, EditLayout.sliderRow)
                frames[i] = CGRect(x: 0, y: y + (height - name.height) / 2, width: name.width, height: name.height)
            } else {
                frames[i] = CGRect(x: 0, y: y, width: name.width, height: name.height)
                y += name.height
            }
            frames[i + 1] = CGRect(x: left, y: y + (height - slider.height) / 2, width: room, height: slider.height)
            frames[i + 2] = CGRect(x: width - values, y: y + (height - value.height) / 2, width: value.width, height: value.height)
            y = max(y + height, top + EditLayout.sliderRow)
            if i + 3 < subviews.count, parts[i + 3] == .note {
                let note = subviews[i + 3].sizeThatFits(ProposedViewSize(width: width, height: nil))
                frames[i + 3] = CGRect(x: 0, y: y, width: width, height: note.height)
                y += note.height
            }
            if !inline { y += 4 }
        }
        return Plan(frames: frames, size: CGSize(width: width, height: inline ? y : max(0, y - 4)))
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

struct AdjustPanel: View {
    @Bindable var model: EditModel
    /// iPad: room for the small line under 保護淡色 (EditLayout.showsProtectNote).
    var showsNotes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.recipe.kind == .flat {
                SliderRows(rows: [
                    SliderRow(id: "strength", title: String(localized: "紙張變白"), value: $model.recipe.strength),
                    SliderRow(id: "protect", title: String(localized: "保護淡色"), value: $model.recipe.protect,
                              note: String(localized: "淡黃蠟筆、水彩、鉛筆不會被洗掉"), showsNote: showsNotes),
                    SliderRow(id: "vivid", title: String(localized: "色彩鮮豔"), value: $model.recipe.vivid),
                ])
                Toggle(isOn: $model.recipe.removeSpecks) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("自動清掉紙上的小黑點").font(.fmCallout(true)).foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if model.recipe.removeSpecks && model.specksRemoved > 0 {
                            Text("這張清掉了 \(model.specksRemoved) 個").font(.fmCaption()).foregroundStyle(Palette.muted)
                        }
                    }
                }
                .tint(Palette.track)
                .frame(minHeight: 44)
            } else {
                SliderRows(rows: [
                    SliderRow(id: "sensitivity", title: String(localized: "去背範圍"), value: $model.recipe.sensitivity),
                ])
                // The swatches beside their name when they fit (Chinese, Japanese; level with the circles), else under it.
                RowOrStack(gap: 12, stackGap: 6, firstCentre: 18) {
                    backgroundName
                    swatches
                }
                .padding(.vertical, 4)
                Toggle(isOn: $model.recipe.shadow) {
                    Text("加上自然陰影").font(.fmCallout(true)).foregroundStyle(Palette.ink)
                }
                .tint(Palette.track)
                .frame(minHeight: 44)
            }
        }
        .onChange(of: [model.recipe.strength, model.recipe.protect, model.recipe.vivid]) {
            model.render(debounceMilliseconds: 120)
        }
        .onChange(of: model.recipe.sensitivity) { model.render(debounceMilliseconds: 200) }
        .onChange(of: model.recipe.removeSpecks) { model.render() }
        .onChange(of: model.recipe.shadow) { model.render() }
    }

    private var backgroundName: some View {
        Text("背景").font(.fmCallout(true)).foregroundStyle(Palette.ink)
            .lineLimit(1)
            .fixedSize()
    }

    private var swatches: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(CraftBackground.allCases) { bg in
                let selected = model.recipe.background == bg
                Button {
                    model.recipe.background = bg
                    model.render()
                } label: {
                    VStack(spacing: 4) {
                        Circle()
                            .fill(bg == .gradient
                                  ? AnyShapeStyle(RadialGradient(colors: [.white, Color(bg.edgeColor)], center: .center, startRadius: 2, endRadius: 20))
                                  : AnyShapeStyle(Color(bg.color)))
                            .frame(width: 36, height: 36)
                            .overlay(Circle().strokeBorder(selected ? Palette.teal : Palette.line,
                                                           lineWidth: selected ? Border.selection : Border.hairline))
                        Text(verbatim: bg.title)
                            .font(.fmCaption2(selected))
                            .foregroundStyle(selected ? Palette.ink : Palette.muted)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: bg.title))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Cream segmented control (擦掉背景 / 補回作品).
struct SoftSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let selected = selection == option.0
                Button {
                    withAnimation(.spring(duration: 0.25)) { selection = option.0 }
                } label: {
                    Text(verbatim: option.1)
                        .font(.fmSubhead(true))
                        .foregroundStyle(selected ? Palette.tealInk : Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background {
                            if selected { Capsule().fill(Palette.surface).elevation(.raised) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Palette.surface2))
    }
}

struct BrushPanel: View {
    let model: EditModel
    @Binding var brushMode: BrushStroke.Mode
    @Binding var brushSize: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.recipe.kind == .craft {
                SoftSegmented(selection: $brushMode, options: [
                    (BrushStroke.Mode.erase, String(localized: "擦掉背景")),
                    (BrushStroke.Mode.restore, String(localized: "補回作品")),
                ])
            }
            SliderRows(rows: [
                SliderRow(id: "size", title: String(localized: "筆刷大小"), value: $brushSize, range: 1...10, step: 1,
                          display: { "\(Int($0))" }),
            ])
            HStack(spacing: 10) {
                Button {
                    model.undoStroke()
                } label: {
                    Label("復原一筆", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(SoftPillStyle())
                .disabled(!model.hasActiveStrokes)
                Button("清除所有筆刷") { model.clearStrokes() }
                    .buttonStyle(SoftPillStyle())
                    .disabled(!model.hasActiveStrokes)
            }
        }
    }
}

// MARK: 作品說明牌 (museum label) — a sheet with detents

/// Round 3 (P1-10, P2-9): the sheets' common rhythm (22 pt sides, 24 pt between blocks, `surface` background) and
/// outlined fields (a `surface` field with a 1 pt `line` edge instead of a `surface2` box — the system date capsule
/// no longer sits in a box inside a box).
struct LabelSheet: View {
    @Bindable var artwork: Artwork
    @Bindable var model: EditModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @Query(sort: \Child.createdAt) private var children: [Child]
    @State private var showNewChild = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Placard(artwork: artwork)
                        .padding(.horizontal, 34)
                        .padding(.vertical, 26)
                        .frame(maxWidth: .infinity)
                        .background(FridgeDoorShape(top: 22, bottom: 22, handleHeight: 50).padding(.trailing, 10))
                        .overlay(alignment: .top) { Tape(style: .dots, width: 110, angle: -3).offset(y: 12) }
                    Text(app.sync.isActive ? "這是掛在冰箱上的作品說明牌。名字和生日只記在你的裝置和你自己的 iCloud，下次不用再填。" as LocalizedStringKey
                         : "這是掛在冰箱上的作品說明牌。名字和生日只會記在這支手機上，下次不用再填。")
                        .font(.fmFootnote()).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .top, spacing: 12) {
                        field("小朋友") { childMenu }
                        field("生日") { birthdayField }
                    }
                    HStack(alignment: .top, spacing: 12) {
                        field("作品名稱") {
                            TextField("例：我的家", text: edited(\.title)).kitchenField()
                        }
                        field("用什麼做的") {
                            TextField("例：蠟筆、紙", text: edited(\.medium)).kitchenField()
                        }
                    }
                    field("作品日期") {
                        DatePicker(selection: edited(\.capturedAt), in: ...Date(), displayedComponents: .date) {
                            Text(verbatim: artwork.placardTerm).font(.fmFootnote(true)).foregroundStyle(Palette.teal)
                        }
                        .tint(Palette.teal)
                    }
                    field("標籤") { TagEditor(tags: edited(\.tags)) }
                    field("備註") {
                        TextField("孩子說了什麼？", text: edited(\.note), axis: .vertical)
                            .lineLimit(2...5)
                            .kitchenField()
                    }
                    field("錄音") { VoiceNoteRow(artwork: artwork) }
                    Toggle(isOn: $model.recipe.caption) {
                        Text("在圖片下方加上名字、年齡、日期").font(.fmSubhead(true)).foregroundStyle(Palette.ink)
                    }
                    .tint(Palette.track)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.surface)
            .fmNavigationTitle(Text("作品說明牌"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("完成").font(.fmBody(true)) }
                        .tint(Palette.tealInk)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(Palette.surface)
        .overlay(alignment: .topLeading) { if DemoMode.scene("label") { ReadyMarker() } }
        // Edits are marked in the field bindings (`edited`); these only save.
        .onChange(of: artwork.capturedAt) { try? modelContext.save() }
        .onChange(of: artwork.title) { try? modelContext.save() }
        .onChange(of: artwork.medium) { try? modelContext.save() }
        .onChange(of: artwork.tags) { try? modelContext.save() }
        .onChange(of: artwork.note) { try? modelContext.save() }
        .onChange(of: model.recipe.caption) { _, on in
            // The caption band only matters on export, so persist it right away (no re-render needed).
            var r = artwork.recipe
            r.caption = on
            artwork.recipe = r
            artwork.touch()
            try? modelContext.save()
        }
        .sheet(isPresented: $showNewChild) {
            ChildEditorView(child: nil) { created in setChild(created) }
        }
    }

    private func field<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.fmFootnote()).foregroundStyle(Palette.muted)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var childMenu: some View {
        Menu {
            Button { setChild(nil) } label: { Text("小畫家（不指定）") }
            ForEach(children) { c in
                Button { setChild(c) } label: { Text(verbatim: c.displayName) }
            }
            Divider()
            Button { showNewChild = true } label: { Label("新增小朋友…", systemImage: "plus") }
        } label: {
            HStack(spacing: 8) {
                if let c = artwork.child { ChildAvatar(child: c, size: 24) }
                Text(verbatim: artwork.child?.displayName ?? String(localized: "選擇"))
                    .foregroundStyle(artwork.child == nil ? Palette.faint : Palette.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted)
            }
            .font(.fmCallout())
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .outlinedField()
        }
    }

    @ViewBuilder
    private var birthdayField: some View {
        if let child = artwork.child {
            BirthdayEditor(child: child)
        } else {
            Text("先選小朋友")
                .font(.fmSubhead()).foregroundStyle(Palette.faint)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .outlinedField()
        }
    }

    /// A placard field binding that marks the artwork edited when the parent actually changes the value (iCloud: the
    /// newer copy's edits win in SyncDedupe). Values arriving from another device don't go through it.
    private func edited<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<Artwork, Value>) -> Binding<Value> {
        let artwork = self.artwork
        return Binding(get: { artwork[keyPath: keyPath] }, set: { newValue in
            guard artwork[keyPath: keyPath] != newValue else { return }
            artwork[keyPath: keyPath] = newValue
            artwork.touch()
        })
    }

    private func setChild(_ child: Child?) {
        let changed = artwork.child?.persistentModelID != child?.persistentModelID
        artwork.child = child
        if changed { artwork.touch() }
        try? modelContext.save()
        // Picked for a fresh capture: the next captures go to this child too (拍給 on the home screen and camera).
        if !artwork.isKept, !artwork.isSample { app.setCaptureChild(child?.id) }
    }
}

struct BirthdayEditor: View {
    @Bindable var child: Child
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            if let b = child.birthday {
                DatePicker("生日", selection: Binding(get: { b }, set: { if child.birthday != $0 { child.birthday = $0; child.touch() }; try? modelContext.save() }),
                           in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    .tint(Palette.teal)
            } else {
                Button {
                    child.birthday = Calendar.current.date(byAdding: .year, value: -4, to: Date())
                    child.touch()
                    try? modelContext.save()
                } label: {
                    Label("填生日", systemImage: "birthday.cake")
                        .font(.fmSubhead(true))
                        .foregroundStyle(Palette.tealInk)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 48)
        .outlinedField()
    }
}

extension View {
    /// Cream rounded field (the web's form inputs).
    func kitchenField() -> some View {
        self
            .font(.fmCallout())
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .outlinedField()
    }

    /// A form field's box (round 3, P2-9): `surface` with a 1 pt `line` edge, Radius.s.
    fileprivate func outlinedField() -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
        return self
            .background(shape.fill(Palette.surface))
            .overlay(shape.strokeBorder(Palette.line, lineWidth: Border.hairline).allowsHitTesting(false))
    }
}

/// Free tags + suggested common ones (家人 / 動物 / 節日 / 母親節 …).
struct TagEditor: View {
    @Binding var tags: [String]
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Chip(title: "#\(tag)", systemImage: "xmark", selected: true, tint: Palette.accentGreen) {
                            tags.removeAll { $0 == tag }
                        }
                        .accessibilityLabel(Text("移除標籤 \(tag)"))
                    }
                }
            }
            HStack(spacing: 8) {
                TextField("新增標籤", text: $draft)
                    .kitchenField()
                    .onSubmit(addDraft)
                    .submitLabel(.done)
                Button(action: addDraft) {
                    // Own key: 加入 alone is the Family Museum's Join (en Join / ja 参加). zh-Hant still shows 加入.
                    Text("tag.add").font(.fmSubhead(true))
                }
                .buttonStyle(SoftPillStyle())
                .frame(width: 80)
                .disabled(TagSuggestions.normalize(draft) == nil)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(TagSuggestions.localizedCommon.filter { !tags.contains($0) }, id: \.self) { tag in
                        Chip(title: tag, systemImage: "plus", selected: false) { tags.append(tag) }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func addDraft() {
        guard let t = TagSuggestions.normalize(draft) else { return }
        if !tags.contains(t) { tags.append(t) }
        draft = ""
    }
}

extension TagSuggestions {
    /// Suggested tags in the UI language (stored as typed; tags are free text).
    static var localizedCommon: [String] {
        if AppLanguage.isChinese { return common }
        if AppLanguage.isJapanese {
            return ["家族", "動物", "行事", "母の日", "父の日", "誕生日", "学校", "自画像",
                    "風景", "恐竜", "乗りもの", "クリスマス", "お正月", "花"]
        }
        return ["Family", "Animals", "Holidays", "Mother’s Day", "Father’s Day", "Birthday", "School", "Self-Portrait",
                "Landscape", "Dinosaurs", "Vehicles", "Christmas", "Lunar New Year", "Flowers"]
    }
}

/// Simple wrapping layout for tag chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > maxW {
                y += rowH + spacing
                x = 0
                rowH = 0
            }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX {
                y += rowH + spacing
                x = bounds.minX
                rowH = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

struct VoiceNoteRow: View {
    @Bindable var artwork: Artwork
    @Environment(\.modelContext) private var modelContext
    @State private var recorder = VoiceNoteRecorder()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    if recorder.isRecording {
                        recorder.finish(for: artwork, context: modelContext)
                    } else {
                        Task { await recorder.start() }
                    }
                } label: {
                    Label(recorder.isRecording ? "停止錄音" as LocalizedStringKey : "錄下孩子的介紹",
                          systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.fill")
                        .font(.fmSubhead(true))
                        .foregroundStyle(recorder.isRecording ? Palette.onAccent : Palette.ink)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(recorder.isRecording ? Palette.accentRed : Palette.surface2))
                }
                .buttonStyle(.plain)

                if let data = artwork.voiceNoteData, !recorder.isRecording {
                    Button {
                        if recorder.isPlaying { recorder.stopPlaying() } else { recorder.play(data) }
                    } label: {
                        Image(systemName: recorder.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(Palette.teal)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(recorder.isPlaying ? Text("暫停") : Text("播放錄音"))
                }
                if recorder.isTranscribing { ProgressView() }
            }
            if !artwork.voiceTranscript.isEmpty {
                Text(verbatim: "「\(artwork.voiceTranscript)」").font(.fmFootnote()).foregroundStyle(Palette.muted)
            }
            if let msg = recorder.message {
                Text(verbatim: msg).font(.fmCaption()).foregroundStyle(Palette.warn)
            }
        }
    }
}

extension VoiceNoteRecorder {
    /// Stops recording and keeps the sound with the artwork, then the words in it when the phone can make them out
    /// (`onWords`). Shared by 作品說明牌's 錄音 row and 作品頁's card (ChildWords).
    func finish(for artwork: Artwork, context: ModelContext, onWords: @escaping () -> Void = {}) {
        guard let data = stop() else { return }
        artwork.voiceNoteData = data
        artwork.touch()
        try? context.save()
        Task {
            // The artwork may have been thrown away (不要這張 / 重拍) while the speech was being transcribed.
            if let text = await self.transcribe(data), AppModel.isAlive(artwork) {
                artwork.voiceTranscript = text
                artwork.touch()
                try? context.save()
                onWords()
            }
        }
    }
}
