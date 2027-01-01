import SwiftData
import SwiftUI

/// 美術館 — every kept artwork, per child or all, filterable by 畫作/勞作, school year & semester, age, tags and ⭐,
/// grouped into semester sections with crayon headers.
struct MuseumView: View {
    /// Repaints the fridge door when 冰箱顏色 changes in Settings.
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue
    enum ChildFilter: Hashable {
        case all
        case unassigned
        case child(UUID)
    }

    enum Grouping: String, CaseIterable, Identifiable {
        case term, age, year, none
        var id: String { rawValue }
        var title: String {
            switch self {
            case .term: String(localized: "依學期")
            case .age: String(localized: "依年齡")
            case .year: String(localized: "依年份")
            case .none: String(localized: "不分組")
            }
        }
    }

    struct Section: Identifiable {
        let id: String
        let title: String
        var subtitle: String?
        var sortKey: Int
        var items: [Artwork]
    }

    let open: (Route) -> Void
    let showSettings: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Artwork.capturedAt, order: .reverse) private var allArtworks: [Artwork]
    @Query(sort: \Child.createdAt) private var children: [Child]

    @State private var childFilter: ChildFilter = .all
    @State private var kindFilter: ArtworkKind?
    @State private var favoritesOnly = false
    @State private var termFilter: SchoolTerm?
    /// 學期制度 (Settings): the wall regroups when it changes.
    @AppStorage(SchoolCalendar.storageKey) private var schoolCalendarRaw = SchoolCalendar.taiwan.rawValue
    @State private var ageFilter: Int?
    @State private var tagFilter: String?
    @AppStorage("museumGrouping") private var groupingRaw = Grouping.term.rawValue
    @AppStorage("museumNewestFirst") private var newestFirst = true
    /// 大圖 / 標準 / 小圖 (MuseumLayout.swift).
    @AppStorage(MuseumViewMode.storageKey) private var viewModeRaw = MuseumViewMode.standard.rawValue
    @State private var contentWidth: CGFloat = 0
    /// The scroll view's top on screen = the navigation bar's bottom edge (round 3: WallTopBand).
    @State private var barBottom: CGFloat = 0
    @State private var showTrash = false
    @State private var showDuplicates = false
    @AppStorage(AutoTags.settingKey) private var showAutoTags = true
    /// 找重複作品 notice: how many look-alike pairs the wall has, and how many there were when the parent closed it.
    @State private var duplicatePairs = 0
    @AppStorage("duplicateNoticeDismissedAt") private var duplicateNoticeDismissedAt = 0
    nonisolated static let maxWallWidth: CGFloat = 1180
    @State private var viewer: MuseumViewerStart?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var editingChild: Child?
    @State private var showNewChild = false
    // 選取: change several artworks at once.
    @State private var selecting = false
    @State private var selection: Set<UUID> = []
    @State private var batchSheet: BatchSheet?
    @State private var confirmBatchDelete = false
    @State private var batchSaving = false
    /// Counts the parent's own taps on the child shelf and the filter chips (round 3, P1-5): the selection haptic follows
    /// these, never a filter changed by code.
    @State private var filterTaps = 0

    enum BatchSheet: String, Identifiable {
        case tags, date
        var id: String { rawValue }
    }

    private var grouping: Grouping { Grouping(rawValue: groupingRaw) ?? .term }
    /// Same value as `SchoolCalendar.current`, read through @AppStorage so the wall follows a change.
    private var schoolCalendar: SchoolCalendar { SchoolCalendar(rawValue: schoolCalendarRaw) ?? .taiwan }
    /// Demo screenshots pin their own mode, so a mode left over from another scene never leaks in.
    private var viewMode: MuseumViewMode { DemoMode.museumViewMode ?? MuseumViewMode(stored: viewModeRaw) }
    /// `isAlive` first: a batch delete must never make a view read a deleted model.
    private var artworks: [Artwork] { allArtworks.filter { AppModel.isAlive($0) && $0.isInMuseum } }

    /// Artworks matching the child filter only (drives the other menus' options).
    private var childScoped: [Artwork] {
        artworks.filter { a in
            switch childFilter {
            case .all: true
            case .unassigned: a.child == nil
            case .child(let id): a.child?.id == id
            }
        }
    }

    private var filtered: [Artwork] {
        let system = schoolCalendar
        var list = childScoped.filter { a in
            if let k = kindFilter, a.kind != k { return false }
            if favoritesOnly && !a.isFavorite { return false }
            if let t = termFilter, a.term(in: system) != t { return false }
            if let y = ageFilter, a.ageAtCreation?.years != y { return false }
            if let t = tagFilter, !a.tags.contains(t), !(showAutoTags && a.autoTagNames.contains(t)) { return false }
            return true
        }
        if !newestFirst { list.reverse() }
        return list
    }

    /// Selected artworks that the current filter shows (only these are changed).
    private var selectedArtworks: [Artwork] { filtered.filter { selection.contains($0.id) } }

    private var allVisibleSelected: Bool {
        let list = filtered
        return !list.isEmpty && list.allSatisfy { selection.contains($0.id) }
    }

    private var hasFilters: Bool {
        kindFilter != nil || favoritesOnly || termFilter != nil || ageFilter != nil || tagFilter != nil
    }

    /// The wall's inset for the children, the chips and notices (round 3, P1-7): on iPad the prints' own left edge (40
    /// 標準 / 48 大圖), on iPhone the gutter (16).
    private func wallInset(_ mode: MuseumViewMode) -> CGFloat { mode.wallInset(forWidth: contentWidth) }

    var body: some View {
        let _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        let list = filtered
        ScrollView {
            // Round 4 (B1): the children, the filters and the first title sit close together (MuseumViewMode's
            // headerRow… numbers), so the first prints start in the upper third of the screen.
            VStack(alignment: .leading, spacing: 0) {
                if duplicatePairs > duplicateNoticeDismissedAt && !selecting && !DemoMode.isActive {
                    duplicateNotice.padding(.vertical, Space.xs)
                }
                wallHeader
                if artworks.isEmpty {
                    emptyMuseum
                } else if list.isEmpty {
                    noMatches
                } else {
                    let mode = viewMode
                    let groups = sections(list)
                    ForEach(groups) { section in
                        sectionView(section, mode: mode, isFirst: section.id == groups.first?.id)
                    }
                }
                // 最近刪除 (1.4.0): only when something is in it.
                let trashedCount = allArtworks.filter(\.isTrashed).count
                if trashedCount > 0 {
                    Button { showTrash = true } label: {
                        Label("最近刪除（\(trashedCount)）", systemImage: "trash")
                            .font(.fmSubhead(true))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(Palette.surface))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.lift)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                }
            }
            .padding(.bottom, 32)
            // iPad landscape: the wall stops at 1180 pt and sits centered, so prints keep a sensible size.
            .frame(maxWidth: Self.maxWallWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onGeometryChange(for: CGFloat.self) { min($0.size.width, Self.maxWallWidth) } action: { contentWidth = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barBottom = $0 }
        // Pinch the wall: in → smaller prints, out → bigger (one step per pinch). A UIKit pinch recognizer that
        // recognizes alongside the scroll view's pan, instead of a SwiftUI MagnifyGesture on the ScrollView
        // (reported to break scrolling on iOS 18).
        .gesture(WallPinchGesture { scale in
            let next = viewMode.afterPinch(scale: scale)
            if next != viewMode { setViewMode(next) }
        })
        .sensoryFeedback(.selection, trigger: viewModeRaw)
        .sensoryFeedback(.selection, trigger: filterTaps)
        // A term picked under the old 學期制度 matches nothing under the new one.
        .onChange(of: schoolCalendarRaw) { termFilter = nil }
        .background(Wallpaper())
        // Round 3 (merger's note): under the navigation bar the lit wall itself (WallTopBand), not a flat wall colour —
        // the wall is brighter at the top and glows on the left, so the flat bar showed as a step once prints scrolled
        // under it. The system bar background is hidden while the band is up (before the first measurement: as before).
        .overlay(alignment: .top) {
            // It fades out over the 4 pt above the children's pills, so at rest it doesn't touch them (round 4).
            if barBottom > 0 { WallTopBand(height: barBottom, fade: MuseumViewMode.headerRowPadding) }
        }
        // `navigationTitle` stays for the back button, VoiceOver and the app switcher (as `fmNavigationTitle`).
        .navigationTitle(selecting ? Text("已選 \(selectedArtworks.count) 件") : Text("美術館"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(selecting)
        .toolbarBackground(Palette.wall, for: .navigationBar)
        .toolbarBackground(barBottom > 0 ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            // Round 4 (B1): the title in the display font with how many works the filters show (it was a row of its own).
            ToolbarItem(placement: .principal) { barTitle(count: list.count) }
            ToolbarItem(placement: .topBarLeading) {
                if selecting {
                    Button {
                        if allVisibleSelected { selection = [] } else { selection = Set(filtered.map(\.id)) }
                    } label: {
                        Text(allVisibleSelected ? "全不選" as LocalizedStringKey : "全選").font(.fmBody(true))
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                viewModeMenu
                    .disabled(artworks.isEmpty)
                if selecting {
                    Button {
                        withAnimation { endSelection() }
                    } label: {
                        Text("完成").font(.fmBody(true))
                    }
                } else {
                    Button {
                        withAnimation { selecting = true }
                    } label: {
                        Text("選取").font(.fmBody(true))
                    }
                    .disabled(artworks.isEmpty)
                    // Round 3 (P1-11): semibold, like 選取 / 完成 beside it.
                    Button(action: showSettings) { Image(systemName: "gearshape").fontWeight(.semibold) }
                        .accessibilityLabel(Text("設定"))
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selecting {
                MuseumSelectionBar(
                    count: selectedArtworks.count,
                    children: children,
                    saving: batchSaving,
                    onChild: batchAssign,
                    onTags: { batchSheet = .tags },
                    onDate: { batchSheet = .date },
                    onFavorite: batchFavorite,
                    onRotate: batchRotate,
                    onSave: batchSave,
                    onDelete: { confirmBatchDelete = true }
                )
                // iPad: the dialog's popover points at the selection bar, not the middle of the wall.
                .confirmationDialog(Text("刪除這 \(selectedArtworks.count) 件作品？"), isPresented: $confirmBatchDelete,
                                    titleVisibility: .visible) {
                    Button(role: .destructive) {
                        batchDelete()
                    } label: {
                        Text("刪除 \(selectedArtworks.count) 件")
                    }
                } message: {
                    Text("會移到「最近刪除」，30 天內可以復原。已存到照片的不受影響。")
                }
                // Round 3 (P1-12): Reduce Motion fades it in instead of sliding it up.
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $batchSheet) { sheet in
            switch sheet {
            case .tags:
                BatchTagSheet(count: selectedArtworks.count, existing: allTags) { tags in
                    let n = app.addTags(tags, to: selectedArtworks, context: modelContext)
                    if n > 0 { app.show(String(localized: "已幫 \(n) 件作品加上標籤")) }
                }
            case .date:
                BatchDateSheet(count: selectedArtworks.count, initial: selectedArtworks.first?.capturedAt ?? Date()) { date in
                    let n = app.setCapturedAt(date, for: selectedArtworks, context: modelContext)
                    if n > 0 { app.show(String(localized: "已改 \(n) 件作品的日期，學期和年齡也更新了")) }
                }
            }
        }
        .sheet(isPresented: $showTrash) { RecentlyDeletedView() }
        .sheet(isPresented: $showDuplicates, onDismiss: { Task { await countDuplicates() } }) {
            // iPad: a page-sized sheet, so two prints, their labels and both buttons fit (a form sheet cut them off in English).
            DuplicatesView().presentationSizing(.page)
        }
        .task(id: artworks.count) { await countDuplicates() }
        .task {
            // Screenshots (1.4.0): open 最近刪除 / 找重複作品 over the museum.
            try? await Task.sleep(for: .seconds(1))
            if DemoMode.scene("trash") { showTrash = true }
            if DemoMode.scene("duplicates") { showDuplicates = true }
        }
        .sheet(item: $editingChild) { child in
            ChildEditorView(child: child)
        }
        .sheet(isPresented: $showNewChild) {
            ChildEditorView(child: nil)
        }
        .fullScreenCover(item: $viewer) { start in
            MuseumViewer(artworks: start.artworks, startID: start.id) { id in
                viewer = nil
                open(.detail(id))
            }
        }
        .task {
            if let preset = DemoMode.museumPreset(children: children) {
                childFilter = preset.child.map { .child($0) } ?? .all
                kindFilter = preset.kind
                favoritesOnly = preset.favorites
            }
        }
        .overlay(alignment: .topLeading) {
            if DemoMode.scene("museum", "museum-filter", "museum-small", "museum-large", "museum-long"), artworks.count >= 6, artworks.allSatisfy({ $0.thumbnailData != nil }) { ReadyMarker() }
        }
    }

    /// 美術館 and its count, or 已選 N 件 while selecting.
    @ViewBuilder
    private func barTitle(count: Int) -> some View {
        if selecting {
            NavigationTitleText(title: Text("已選 \(selectedArtworks.count) 件"))
        } else {
            MuseumTitle(count: artworks.isEmpty ? nil : count)
        }
    }

    // MARK: Children and filters (round 4, B1)

    /// The children's pills, then the sort menu and the filter chips. iPad: one row when the children leave the chips
    /// enough room (MuseumViewMode.minFilterWidth; the chips scroll in what is left, so choosing a filter never turns
    /// one row into two); otherwise, and on iPhone, two rows.
    @ViewBuilder
    private var wallHeader: some View {
        let inset = wallInset(viewMode), middle: CGFloat = 14
        // The chips' row is as tall as a finger (44 pt) around 36 pt chips, so the two rows look 8 pt apart.
        let rows = dynamicTypeSize.isAccessibilitySize ? MuseumViewMode.headerRowSpacingBig : MuseumViewMode.headerRowSpacing
        if MuseumViewMode.isWide(contentWidth) {
            RowOrStack(gap: 1, stackGap: rows - MuseumViewMode.headerRowPadding, secondNeeds: MuseumViewMode.minFilterWidth,
                       stackedInset: inset - middle) {
                FadingHScroll {
                    childPills
                        .padding(.leading, inset)
                        .padding(.trailing, middle)
                        .padding(.vertical, MuseumViewMode.headerRowPadding)
                }
                Capsule().fill(Palette.line)
                    .frame(maxWidth: 1, maxHeight: 26)
                    .accessibilityHidden(true)
                FadingHScroll {
                    filterChips
                        .padding(.leading, middle)
                        .padding(.trailing, inset)
                        .padding(.vertical, MuseumViewMode.headerRowPadding)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: rows) {
                FadingHScroll {
                    childPills
                        .padding(.horizontal, inset)
                        .padding(.vertical, MuseumViewMode.headerRowPadding)   // room for the pills' shadow
                }
                FadingHScroll {
                    filterChips
                        .padding(.horizontal, inset)
                }
            }
        }
    }

    /// 全部, each child, 未分類 and ＋: 44 pt pills with a 34 pt avatar; the chosen one is solid teal. How many works a child
    /// has is left to VoiceOver (the title's badge counts what is on the wall).
    private var childPills: some View {
        HStack(spacing: 8) {
            childPill(selected: childFilter == .all, title: String(localized: "全部"), count: artworks.count) {
                // Ringed and bright at night too, like the children's avatars beside it (AvatarDot).
                Image("bibi-face-smile").resizable().scaledToFit().frame(width: 26)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Palette.door))
                    .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 2.5))
                    .environment(\.colorScheme, .light)
            } action: {
                childFilter = .all
            }
            ForEach(children) { c in
                childPill(selected: childFilter == .child(c.id), title: c.displayName,
                          count: artworks.filter { $0.child?.id == c.id }.count) {
                    ChildAvatar(child: c, size: 34)
                } action: {
                    childFilter = .child(c.id)
                }
                .contextMenu {
                    Button { editingChild = c } label: { Label("編輯 \(c.displayName)", systemImage: "pencil") }
                }
            }
            if artworks.contains(where: { $0.child == nil }) {
                childPill(selected: childFilter == .unassigned, title: String(localized: "未分類"),
                          count: artworks.filter { $0.child == nil }.count) {
                    Image(systemName: "questionmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Palette.surface2))
                } action: {
                    childFilter = .unassigned
                }
            }
            Button { showNewChild = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Palette.tealInk)
                    .frame(width: 44, height: 44)
                    .background(Circle().strokeBorder(Palette.teal, style: StrokeStyle(lineWidth: Border.outline, dash: [4, 3.5])))
                    .contentShape([.interaction, .hoverEffect], Circle())
            }
            .buttonStyle(KnobPressStyle())
            .hoverEffect(.lift)
            .accessibilityLabel(Text("新增小朋友"))
        }
    }

    private func childPill<Avatar: View>(selected: Bool, title: String, count: Int, @ViewBuilder avatar: () -> Avatar,
                                         action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.25)) { action() }
            termFilter = nil
            ageFilter = nil
            filterTaps += 1
        } label: {
            HStack(spacing: 7) {
                avatar()
                Text(verbatim: MuseumViewMode.pillName(title))
                    .font(.fmSubhead(true))
                    .foregroundStyle(selected ? Palette.onAccent : Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.leading, 5)
            .padding(.trailing, 14)
            .frame(minHeight: 44)
            .background { Capsule().fill(selected ? Palette.accentTeal : Palette.surface).elevation(.raised) }
            .overlay {
                if !selected { Capsule().strokeBorder(Palette.line, lineWidth: Border.hairline) }
            }
            .contentShape([.interaction, .hoverEffect, .contextMenuPreview], Capsule())
        }
        .buttonStyle(KnobPressStyle())
        .hoverEffect(.lift)
        .accessibilityLabel(Text(verbatim: "\(title), \(String(localized: "\(count) 件"))"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Filters

    private var terms: [SchoolTerm] {
        let system = schoolCalendar
        return Array(Set(childScoped.map { $0.term(in: system) })).sorted(by: >)
    }

    private var ages: [Int] {
        Array(Set(childScoped.compactMap { $0.ageAtCreation?.years })).sorted()
    }

    private var tags: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for a in childScoped {
            for t in a.tags + (showAutoTags ? a.autoTagNames : []) where !seen.contains(t) {
                seen.insert(t)
                out.append(t)
            }
        }
        return out.sorted()
    }

    /// The sort menu first, then 畫作, 勞作, 最愛, 學期, 年齡, 標籤 and 清除. 36 pt to the eye, 44 pt to the finger.
    private var filterChips: some View {
        HStack(spacing: 8) {
            sortMenu
            ForEach(ArtworkKind.allCases) { k in
                Chip(title: k.title, systemImage: nil, selected: kindFilter == k, tint: Palette.accent(for: k), tapHeight: 44) {
                    kindFilter = kindFilter == k ? nil : k
                    filterTaps += 1
                }
            }
            Chip(title: String(localized: "最愛"), systemImage: "star.fill", selected: favoritesOnly, tint: Palette.accentGold,
                 tapHeight: 44) {
                favoritesOnly.toggle()
                filterTaps += 1
            }
            Menu {
                Button { termFilter = nil; filterTaps += 1 } label: { Text("全部學期") }
                ForEach(terms, id: \.self) { t in
                    Button { termFilter = t; filterTaps += 1 } label: {
                        if termFilter == t { Label(t.localizedLabel, systemImage: "checkmark") } else { Text(verbatim: t.localizedLabel) }
                    }
                }
            } label: {
                ChipLabel(title: termFilter?.localizedLabel ?? String(localized: "學期"),
                          selected: termFilter != nil, tint: Palette.accentBlue, showsMenuIndicator: true)
                    .chipTapArea()
            }
            .disabled(terms.isEmpty)
            if !ages.isEmpty {
                Menu {
                    Button { ageFilter = nil; filterTaps += 1 } label: { Text("全部年齡") }
                    ForEach(ages, id: \.self) { y in
                        let label = ChildAge(years: y, months: 0).localizedYearLabel
                        Button { ageFilter = y; filterTaps += 1 } label: {
                            if ageFilter == y { Label(label, systemImage: "checkmark") } else { Text(verbatim: label) }
                        }
                    }
                } label: {
                    ChipLabel(title: ageFilter.map { ChildAge(years: $0, months: 0).localizedYearLabel } ?? String(localized: "年齡"),
                              selected: ageFilter != nil, tint: Palette.accentPink, showsMenuIndicator: true)
                        .chipTapArea()
                }
            }
            if !tags.isEmpty {
                Menu {
                    Button { tagFilter = nil; filterTaps += 1 } label: { Text("全部標籤") }
                    ForEach(tags, id: \.self) { t in
                        Button { tagFilter = t; filterTaps += 1 } label: {
                            if tagFilter == t { Label(String("#\(t)"), systemImage: "checkmark") } else { Text(verbatim: "#\(t)") }
                        }
                    }
                } label: {
                    ChipLabel(title: tagFilter.map { "#\($0)" } ?? String(localized: "標籤"),
                              selected: tagFilter != nil, tint: Palette.accentGreen, showsMenuIndicator: true)
                        .chipTapArea()
                }
            }
            if hasFilters {
                Button {
                    withAnimation {
                        kindFilter = nil; favoritesOnly = false; termFilter = nil; ageFilter = nil; tagFilter = nil
                    }
                    filterTaps += 1
                } label: {
                    Label("清除", systemImage: "xmark.circle.fill")
                        .font(.fmFootnote(true))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 36)
                        .chipTapArea()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker(selection: $newestFirst) {
                Text("新的在前").tag(true)
                Text("舊的在前").tag(false)
            } label: {
                Text("排序")
            }
            Picker(selection: $groupingRaw) {
                ForEach(Grouping.allCases) { Text(verbatim: $0.title).tag($0.rawValue) }
            } label: {
                Text("分組")
            }
        } label: {
            // Teal: it arranges the wall, the chips after it filter it.
            ChipLabel(title: newestFirst ? String(localized: "新的在前") : String(localized: "舊的在前"),
                      systemImage: "arrow.up.arrow.down", selected: false, ink: Palette.tealInk)
                .chipTapArea()
        }
        .accessibilityLabel(Text("排序"))
        .accessibilityValue(newestFirst ? Text("新的在前") : Text("舊的在前"))
    }

    // MARK: View mode (大圖 / 標準 / 小圖)

    private var viewModeMenu: some View {
        Menu {
            Picker(selection: Binding(get: { viewMode }, set: { setViewMode($0) })) {
                ForEach(MuseumViewMode.menuOrder) { m in
                    Label(m.title, systemImage: m.systemImage).tag(m)
                }
            } label: {
                Text("顯示方式")
            }
            SwiftUI.Section {
                Button { showDuplicates = true } label: {
                    Label("找重複作品", systemImage: "square.on.square")
                }
                Button { showTrash = true } label: {
                    Label("最近刪除", systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: viewMode.systemImage).fontWeight(.semibold)
        }
        .accessibilityLabel(Text("顯示方式"))
        .accessibilityValue(Text(verbatim: viewMode.title))
    }

    /// 有 N 組作品很像: shown when there are more look-alike pairs than when the parent last closed the notice
    /// (e.g. after family members sync the same drawing).
    private var duplicateNotice: some View {
        HStack(spacing: 12) {
            Image("bibi-think").resizable().scaledToFit().frame(height: 52)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("有 \(duplicatePairs) 組作品很像").font(.fmCallout(true)).foregroundStyle(Palette.cardInk)
                ClauseText(key: "可能拍了兩次，或家人也收了同一張。").font(.fmCaption()).foregroundStyle(Palette.cardMuted)
            }
            Spacer(minLength: 0)
            Button { showDuplicates = true } label: { Text("看看") }
                .buttonStyle(CardPillStyle(look: .filled(Palette.teal)))
            Button {
                duplicateNoticeDismissedAt = duplicatePairs
            } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.cardMuted)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("不用了"))
        }
        .padding(Space.card)
        .paperCard()
        .padding(.horizontal, wallInset(viewMode))
    }

    private func countDuplicates() async {
        // Debounced: deleting or adding several works in a row recounts once (the task restarts on each change).
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        let entries = artworks.compactMap { a -> DuplicateFinder.Entry? in
            guard let fp = ArtFingerprint(data: a.fingerprintData) else { return nil }
            return DuplicateFinder.Entry(id: a.id, kindRaw: a.kindRaw, fingerprint: fp)
        }
        let ignored = DuplicateIgnoreList.load()
        let count = await Task.detached(priority: .utility) {
            DuplicateFinder.pairs(among: entries, ignoring: ignored).count
        }.value
        duplicatePairs = count
        // Fewer pairs than when it was closed (some were sorted out): lower the bar, so new ones show again.
        if count < duplicateNoticeDismissedAt { duplicateNoticeDismissedAt = count }
    }

    private func setViewMode(_ mode: MuseumViewMode) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { viewModeRaw = mode.rawValue }
    }

    @ViewBuilder
    private func tile(_ a: Artwork, mode: MuseumViewMode) -> some View {
        let processing = app.processingIDs.contains(a.id) || app.isQueuedForRender(a.id)
        switch mode {
        case .standard:
            MuseumTile(artwork: a, processing: processing, showChild: childFilter == .all,
                       wide: MuseumViewMode.isWide(contentWidth))
        case .small:
            MuseumSmallTile(artwork: a, processing: processing, showChild: childFilter == .all)
        case .large:
            // Print width minus HungPrint's 10 pt mat on each side.
            MuseumLargeTile(artwork: a, processing: processing,
                            pixelSize: MuseumViewMode.largePixelSize(
                                widthPoints: mode.tileWidth(containerWidth: contentWidth) - 20,
                                aspect: a.aspectRatio, scale: displayScale))
        }
    }

    // MARK: Sections

    private func sections(_ list: [Artwork]) -> [Section] {
        var out: [Section] = []
        var index: [String: Int] = [:]
        let singleChild: Child? = {
            if case .child(let id) = childFilter { return children.first { $0.id == id } }
            return nil
        }()
        for a in list {
            let (key, title, subtitle, sortKey) = groupKey(a, singleChild: singleChild)
            if let i = index[key] {
                out[i].items.append(a)
            } else {
                index[key] = out.count
                out.append(Section(id: key, title: title, subtitle: subtitle, sortKey: sortKey, items: [a]))
            }
        }
        if grouping != .none {
            out.sort { newestFirst ? $0.sortKey > $1.sortKey : $0.sortKey < $1.sortKey }
        }
        return out
    }

    private func groupKey(_ a: Artwork, singleChild: Child?) -> (String, String, String?, Int) {
        let year = Calendar.current.schoolYearCalendar.component(.year, from: a.capturedAt)   // AD year even on 民國 / 和暦 devices
        switch grouping {
        case .term:
            let term = a.term(in: schoolCalendar)
            let language = TermLanguage.current
            var subtitle: String?
            if let b = singleChild?.birthday, let g = term.localizedGrade(birthday: b) {
                let name = singleChild?.displayName ?? ""
                subtitle = language == .en ? "\(name) · \(g)" : "\(name)・\(g)"
            } else if language == .en {
                subtitle = term.localizedYear      // “2025–26 school year” (the title is “Fall 2025”)
            } else {
                subtitle = term.localizedMonths    // 「8 月 – 1 月」 (the title already has the year)
            }
            return ("term-\(term.sortKey)", term.localizedLabel, subtitle, term.sortKey)
        case .age:
            if let age = a.ageAtCreation {
                let name = singleChild == nil ? (a.child?.displayName ?? "") : nil
                return ("age-\(a.child?.id.uuidString ?? "")-\(age.years)", age.localizedYearLabel, name, year * 100 + age.years)
            }
            return ("year-none-\(year)", String(localized: "\(String(year)) 年"), String(localized: "還沒填生日"), year * 100)
        case .year:
            return ("year-\(year)", String(localized: "\(String(year)) 年"), nil, year)
        case .none:
            return ("all", String(localized: "全部作品"), nil, 0)
        }
    }

    private func sectionView(_ section: Section, mode: MuseumViewMode, isFirst: Bool) -> some View {
        let width = contentWidth
        return VStack(alignment: .leading, spacing: mode.titleSpacing(forWidth: width)) {
            // The title starts on the pills' and chips' edge, its badge ends on the prints' right edge.
            Group {
                if mode == .small {
                    CompactSectionHeader(title: section.title, subtitle: section.subtitle, count: section.items.count)
                } else {
                    // English on a phone: 「2 artworks」 would push the school year under some titles and not under others.
                    CrayonHeader(title: section.title, subtitle: section.subtitle, count: section.items.count,
                                 ink: Palette.title, size: 24, shortCount: !AppLanguage.isCJK && !MuseumViewMode.isWide(width))
                }
            }
            .padding(.leading, mode.titleInset(forWidth: width))
            .padding(.trailing, mode.horizontalPadding(forWidth: width))
            // Prints hang from one line: each row is top-aligned.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: mode.columnSpacing(forWidth: width),
                                                         alignment: .top),
                                     count: mode.columns(forWidth: width)),
                      alignment: .leading, spacing: mode.rowSpacing(forWidth: width)) {
                ForEach(section.items) { a in
                    let isSelected = selection.contains(a.id)
                    Button {
                        if selecting { toggleSelection(a.id) } else { open(.detail(a.id)) }
                    } label: {
                        tile(a, mode: mode)
                            .overlay(alignment: .topLeading) {
                                if selecting { SelectionMark(selected: isSelected, size: mode.selectionMarkSize) }
                            }
                            .opacity(selecting && !isSelected ? 0.8 : 1)
                    }
                    .buttonStyle(PaperPressStyle())
                    .hoverEffect(.lift)  // iPad pointer
                    .overlay(alignment: .topTrailing) {
                        if mode == .large && !selecting {
                            // Wall order (grouping can reorder sections, e.g. 依年齡 with several children).
                            FullScreenButton { viewer = MuseumViewerStart(id: a.id, artworks: sections(filtered).flatMap(\.items)) }
                                .padding(10)   // the 36 pt disc sits 14 pt in (its 44 pt tap area 10)
                        }
                    }
                    .accessibilityAddTraits(selecting && isSelected ? .isSelected : [])
                    .contextMenu {
                        if !selecting {
                            Button {
                                a.isFavorite.toggle()
                                a.touch()
                                try? modelContext.save()
                            } label: {
                                Label(a.isFavorite ? "取消最愛" as LocalizedStringKey : "加到最愛", systemImage: a.isFavorite ? "star.slash" : "star")
                            }
                            Button { open(.edit(a.id)) } label: { Label("編輯", systemImage: "slider.horizontal.3") }
                            Button {
                                Task { _ = await app.saveToPhotos(a, context: modelContext) }
                            } label: {
                                Label("存到手機", systemImage: "square.and.arrow.down")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, mode.horizontalPadding(forWidth: width))
        }
        .padding(.top, mode.sectionSpacing(isFirst: isFirst, forWidth: width))
    }

    // MARK: Selection (選取)

    /// Every tag used in the museum (suggestions in 加標籤).
    private var allTags: [String] {
        Array(Set(artworks.flatMap(\.tags))).sorted()
    }

    private func toggleSelection(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    private func endSelection() {
        selecting = false
        selection = []
    }

    private func batchAssign(_ child: Child?) {
        let n = app.assignChild(child, to: selectedArtworks, context: modelContext)
        guard n > 0 else { return }
        if let child {
            app.show(String(localized: "已把 \(n) 件作品設為「\(child.displayName)」"))
        } else {
            app.show(String(localized: "已把 \(n) 件作品設為未分類"))
        }
    }

    private func batchFavorite(_ on: Bool) {
        let n = app.setFavorite(on, for: selectedArtworks, context: modelContext)
        guard n > 0 else { return }
        app.show(on ? String(localized: "已把 \(n) 件作品加到最愛") : String(localized: "已把 \(n) 件作品取消最愛"))
    }

    /// 轉向: a quarter turn for every selected artwork; the new pictures render one at a time in the background.
    private func batchRotate(_ clockwise: Bool) {
        let n = app.rotateAll(selectedArtworks, clockwise: clockwise, context: modelContext)
        guard n > 0 else { return }
        app.show(String(localized: "已把 \(n) 件作品轉向"))
        endSelection()
    }

    /// Same path as saving one artwork (quota, Photos primer / permission, per-child albums). saveAll stops at the
    /// first artwork that needs the parent (paywall, album explanation, Photos access) and toasts 已存 N 張到照片.
    private func batchSave() {
        let list = selectedArtworks
        guard !list.isEmpty, !batchSaving else { return }
        batchSaving = true
        Task {
            // Museum artworks are already hung: don't put them on 這次收的作品.
            await app.saveAll(list, context: modelContext, addsToSession: false)
            batchSaving = false
        }
    }

    private func batchDelete() {
        let list = selectedArtworks
        withAnimation { endSelection() }
        let n = app.deleteAll(list, context: modelContext)
        if n > 0 { app.show(String(localized: "已把 \(n) 件作品移到最近刪除")) }
    }

    // MARK: Empty states

    private var emptyMuseum: some View {
        VStack(spacing: 12) {
            Image("bibi-empty").resizable().scaledToFit().frame(height: 160)
            Text("美術館還是空的").font(.fmTitle).foregroundStyle(Palette.title)
            ClauseText(key: "回到廚房拍下第一張作品，按「收進這次」就會掛到這裡。")
                .font(.fmSubhead()).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 30)
        .padding(.top, 40)
    }

    private var noMatches: some View {
        VStack(spacing: 12) {
            Image("bibi-think").resizable().scaledToFit().frame(height: 150)
            Text("沒有符合的作品").font(.fmTitle3).foregroundStyle(Palette.title)
            Button {
                withAnimation {
                    kindFilter = nil; favoritesOnly = false; termFilter = nil; ageFilter = nil; tagFilter = nil
                }
            } label: {
                Text("清除篩選")
            }
            .buttonStyle(SecondaryCapsuleStyle())
            .frame(width: 200)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}

/// The museum's navigation title (round 4, B1): 美術館 in the display font and how many works the filters show. It gets
/// what the bar's buttons leave, so it steps down: a smaller title, the bare number, the title alone. VoiceOver reads
/// both as one header. The bar doesn't grow with Dynamic Type, so neither does this beyond XL.
struct MuseumTitle: View {
    /// nil: an empty museum has nothing to count.
    var count: Int?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(.fmTitle, badge: .full)
            row(.fmTitle3, badge: .full)
            row(.fmTitle3, badge: .number)
            row(.fmHeadlineD, badge: .number)
            row(.fmHeadlineD, badge: .none)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isHeader)
    }

    private enum Badge { case full, number, none }

    private var spoken: Text {
        let title = String(localized: "美術館")
        guard let count else { return Text(verbatim: title) }
        return Text(verbatim: "\(title), \(String(localized: "\(count) 件"))")
    }

    private func row(_ font: Font, badge: Badge) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text("美術館")
                .font(font)
                .tracking(AppLanguage.isChinese ? 0.6 : 0)
                .foregroundStyle(Palette.title)
                .lineLimit(1)
                .fixedSize()
            if let count, badge != .none {
                CountBadge.label(count, numberOnly: badge == .number)
                    .fixedSize()
            }
        }
    }
}

/// A print on the museum wall: taped/magnet print, crayon title, child + date.
struct MuseumTile: View {
    let artwork: Artwork
    var processing = false
    var showChild = true
    /// The iPad wall (≥ 760 pt): bigger labels for the bigger prints (18 / 14, 10 pt under the print).
    var wide = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var magnet: String? {
        let w = wobble(artwork.id, salt: 11)
        if w > 0.45 { return ["mag-tomato", "mag-lemon", "mag-berry", "mag-cloud"][Int((w - 0.45) / 0.55 * 3.99)] }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: wide ? 10 : 8) {
            // Round 4: 1.2° (it was 2°), so neighbours 12 pt apart keep their distance at the corners.
            HungPrint(id: artwork.id, tilt: 1.2, magnet: magnet, padding: 6) {
                ArtworkImage(artwork: artwork)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(artwork.aspectRatio, contentMode: .fit)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 4) {
                    if processing { ProgressView().controlSize(.small) }
                    if artwork.isFavorite {
                        FavoriteBadge(size: 13)
                    }
                }
                .padding(8)
            }
            // Accessibility text sizes: two lines, a name of four characters doesn't fit one.
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: artwork.placardTitle)
                    .font(wide ? .fmHeadlineD : .fmCardTitle)
                    .foregroundStyle(Palette.title)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                HStack(spacing: 5) {
                    Circle().fill(Palette.color(for: artwork.kind)).frame(width: 7, height: 7)
                    Text(verbatim: subtitle).font(wide ? .fmFootnote() : .fmCaption()).foregroundStyle(Palette.muted)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                }
            }
            .padding(.horizontal, 2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(artwork.placardTitle), \(artwork.placardArtist), \(artwork.kind.title)"))
    }

    private var subtitle: String {
        var parts: [String] = []
        if showChild, let c = artwork.child { parts.append(c.displayName) }
        if let age = artwork.ageAtCreation { parts.append(age.localizedLabel) } else { parts.append(AppLanguage.placardDate(artwork.capturedAt)) }
        return parts.joined(separator: " · ")
    }
}

/// A horizontal row that scrolls (the child shelf, the filter chips) and fades out at an edge where more is hidden
/// (round 3, P1-8: 20 pt on the left once scrolled, 24 pt on the right while more follows), instead of cutting a chip in
/// half. When everything fits (iPad, mostly) nothing fades. The mask doesn't affect taps.
/// Round 4: scrolling only writes state when a fade turns on or off (HScrollEnds), not on every frame.
private struct FadingHScroll<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var ends = HScrollEnds()
    @State private var contentWidth: CGFloat = 0
    @State private var width: CGFloat = 0

    var body: some View {
        let leading = ends.scrolled
        let trailing = contentWidth > width + 1 && !ends.atEnd
        ScrollView(.horizontal, showsIndicators: false) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onScrollGeometryChange(for: HScrollEnds.self) { geo in
            HScrollEnds(offset: geo.contentOffset.x, width: geo.containerSize.width, contentWidth: geo.contentSize.width)
        } action: { _, new in
            ends = new
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: leading ? 20 : 0)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: trailing ? 24 : 0)
            }
        }
    }
}
