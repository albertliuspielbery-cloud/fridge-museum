import SwiftData
import SwiftUI
import UIKit

enum EditTool: String, CaseIterable, Identifiable {
    case crop, adjust, brush, label

    var id: String { rawValue }
    var title: String {
        switch self {
        case .crop: String(localized: "裁切")
        case .adjust: String(localized: "調整")
        case .brush: String(localized: "筆刷")
        case .label: String(localized: "說明牌")
        }
    }
    var panelTitle: String {
        switch self {
        case .crop: String(localized: "裁切四角")
        case .adjust: String(localized: "調整")
        case .brush: String(localized: "筆刷")
        case .label: String(localized: "作品說明牌")
        }
    }
    var systemImage: String {
        switch self {
        case .crop: "crop"
        case .adjust: "slider.horizontal.3"
        case .brush: "paintbrush.pointed"
        case .label: "text.below.photo"
        }
    }
}

/// The studio: the artwork on a mint stage, compare slider, tools (裁切 / 調整 / 筆刷 / 說明牌) and
/// 收進這次 / 存到手機. The quota is only checked when keeping or saving — never mid-edit.
struct EditView: View {
    /// Repaints the fridge door when 冰箱顏色 changes in Settings.
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue
    @Bindable var artwork: Artwork
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model: EditModel
    @State private var tool: EditTool?
    @State private var showLabel = false
    @State private var brushMode: BrushStroke.Mode = .erase
    @State private var brushSize: Double = 3
    @State private var compare = false
    @State private var split: CGFloat = 0.5
    /// The stroke being drawn, in artwork-normalized points (so zoom / pan never moves it).
    @State private var liveStroke: [CGPoint] = []
    /// Its radius (fraction of the output's long edge), fixed when the stroke starts: slider size ÷ zoom.
    @State private var liveStrokeRadius: Double = 0
    /// Output mapping when the live stroke began (its points are in that picture's coordinates).
    @State private var liveStrokeMapping: OutputMapping?
    /// 筆刷 / 對比: two-finger pinch & pan, double tap (view only — strokes stay in artwork space).
    @State private var stageZoom = StageZoom()
    @State private var pinchStart: PinchStart?
    /// Ring showing the brush size for a moment after the slider moves.
    @State private var showsSizePreview = false
    @State private var sizePreviewToken = 0
    /// 「兩指可以放大、移動」 rides on the brush hint the first time the brush is opened.
    @State private var showsZoomHint = false
    @AppStorage("brushZoomHintShown") private var brushZoomHintShown = false
    @State private var isSaving = false
    @State private var kindSelection: ArtworkKind
    @State private var activeCorner: Int?
    /// 1.2.2: no paper outline was found (the whole photo is used): the crop tool shows these corners dashed — the best
    /// weak outline, else an inset frame — so the handles start away from the screen edges. Nothing changes until a
    /// handle is dragged (opening 裁切 just to turn the picture must not crop it).
    @State private var suggestedCorners: Quad?
    /// After 向左轉 / 向右轉 / 拉直 the crop tool shows the turned result; tapping 裁切 again returns to the corners.
    @State private var cropShowsResult = false
    @State private var pickingParts = false
    /// 重拍 / 不要這張: the capture is thrown away only after the editor is gone, so nothing renders a deleted model.
    @State private var discardOnDisappear = false
    /// 重拍 reopens the camera after discarding; 不要這張 just goes back.
    @State private var retakeAfterDiscard = false
    @State private var confirmDiscard = false
    /// Closed by 收進這次 / 存到手機 / 不要這張: when stepping through pending captures (繼續), the next one opens.
    @State private var advancesPendingWalk = false
    /// 這張好像收過了: a kept artwork that looks like this capture (checked when the preview is ready, once per kind).
    @State private var duplicate: Artwork?
    @State private var duplicateCheckedKind: ArtworkKind?
    @State private var peekDuplicate = false
    /// 不要這張 tapped in the peek sheet: ask (the usual discard dialog) once the sheet is gone.
    @State private var discardAfterPeek = false
    /// 1.5 自動判斷畫作／勞作: what the automatic check did here (a switch with 改回, or a gentle question).
    @State private var kindAdvice: KindAdvice?
    /// The parent changed the kind in this editor, or answered the question (保持…): the automatic check never
    /// overrides that, nor asks again.
    @State private var kindTouched = false
    /// The card has been on screen. An automatic switch the parent never saw doesn't stick (see `onDisappear`).
    @State private var kindAdviceSeen = false
    /// 收進這次 / 存到手機 wait a moment after an automatic switch to 勞作 shows up (free version): when stepping
    /// through captures, a tap meant for the previous one must not spend a craft trial before the card can be read.
    @State private var kindAdviceHold = false
    /// A kind change made by the check (so `onChange(of: kindSelection)` doesn't count it as the parent's).
    @State private var autoKindChange: ArtworkKind?
    /// The check's numbers, for the TestFlight diagnostics card.
    @State private var kindDiagnostics: KindSuggestion?
    /// fix/kind-realdata (測試工具): 「匯出原始照片（含深度）」 — the files being shared, and the export in progress.
    @State private var diagnosticsExport: DiagnosticsExportFiles?
    @State private var exportingDiagnostics = false
    @AppStorage(Diagnostics.enabledKey) private var diagnosticsOn = false
    @AppStorage(Diagnostics.kindScoresKey) private var showsKindScores = false
    /// 1.6 冰冰動畫: bumped once when this capture's first preview is ready — Bibi hops in the hint line (`hintHop`).
    @State private var readyHop = 0
    /// The first preview has been seen (the hop was decided then, whether or not it played).
    @State private var hoppedForReady = false
    /// Round 3 (P1-5): the parent's taps on a tool knob and on 對比. The haptic ticks follow these counts, so a tool
    /// opened or 對比 turned on by the app itself (DemoMode, closing a tool on a kind change) never buzzes.
    @State private var toolTaps = 0
    @State private var compareTaps = 0
    /// Round 4 (B4): a panel just opened or closed and the tool knobs moved down or up, so something else is under the
    /// finger now: the panel (裁切's 整張 knob) or 收進這次 / 存到手機. For a moment those take no taps — a second tap meant
    /// for a knob must not reset the corners or keep the artwork.
    @State private var controlsSettling = false
    @State private var settleToken = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Grow with Dynamic Type: a tool knob's name, a panel's title row, a stage pill's word.
    @ScaledMetric(relativeTo: .caption) private var toolNameHeight: CGFloat = 16
    @ScaledMetric(relativeTo: .title3) private var panelTitleHeight: CGFloat = 24
    @ScaledMetric(relativeTo: .subheadline) private var pillTextSize: CGFloat = 15

    init(artwork: Artwork) {
        _artwork = Bindable(artwork)
        _model = State(initialValue: EditModel(artwork: artwork))
        _kindSelection = State(initialValue: artwork.kind)
    }

    private var tools: [EditTool] {
        model.recipe.kind == .flat ? EditTool.allCases : [.adjust, .brush, .label]
    }

    /// The editor's size; wide and landscape (iPad) puts the controls beside the artwork.
    @State private var pageSize: CGSize = .zero

    private var isSideBySide: Bool { pageSize.width >= 1000 && pageSize.width > pageSize.height }

    /// 裁切 / 調整 / 筆刷 is open (說明牌 is a sheet, never `tool`).
    private var panelOpen: Bool { tool != nil && tool != .label }

    /// 收進這次 / 存到手機 are on screen (round 4, B4: they step aside while a panel is open, see EditLayout).
    private var showsActions: Bool { EditLayout.showsActions(panelOpen: panelOpen, sideBySide: isSideBySide) }

    private var stageView: some View {
        stage
            // With a panel open and accessibility text on a small phone there can be less than the usual 190 pt.
            .frame(maxWidth: .infinity, minHeight: panelOpen ? 120 : 190, maxHeight: .infinity)
            .padding(.bottom, panelOpen && !isSideBySide ? EditLayout.panelGap : 0)
            .padding(.horizontal, Metrics.gutter)
            .padding(.trailing, 8)
    }

    @ViewBuilder private var controls: some View {
        if diagnosticsOn, showsKindScores, !DemoMode.isActive {
            KindDiagnosticsCard(suggestion: kindDiagnostics, originalBytes: model.originalData.count, current: model.recipe.kind,
                                capture: CaptureLog.record(for: artwork.id), onExport: exportOriginal,
                                exporting: exportingDiagnostics)
                .padding(.horizontal, Metrics.gutter)
        }
        if let kindAdvice, showsKindAdvice {
            KindAdviceBanner(advice: kindAdvice, quotaNote: kindQuotaNote(kindAdvice),
                             onUndo: { kindSelection = kindAdvice.from },
                             onAccept: { kindSelection = kindAdvice.to },
                             onDismiss: {
                                 // 保持…: answered — the later, slower check must not ask again.
                                 kindTouched = true
                                 withAnimation(.easeInOut(duration: 0.2)) { self.kindAdvice = nil }
                             },
                             playsIntro: !kindAdviceSeen)
                .padding(.horizontal, Metrics.gutter)
                .transition(.opacity)
                .onAppear { kindAdviceAppeared(kindAdvice) }
        } else if let duplicate, showsDuplicateNotice {
            DuplicateNotice(existing: duplicate, onPeek: { peekDuplicate = true }, onDiscard: { confirmDiscard = true })
                .padding(.horizontal, Metrics.gutter)
                .transition(.opacity)
        } else if !panelOpen {
            // Round 4 (B4): while a panel is open the line steps aside; 裁切 and 筆刷 say what to do under their titles.
            BibiHint(text: hintText, motionKey: hintMessage, waiting: hintIsWaiting, hop: hintHop,
                     breathes: BibiMotion.mayBreathe(toolOpen: tool != nil, comparing: compare, pickingParts: pickingParts,
                                                     waiting: hintIsWaiting))
                // VoiceOver reads the line without HintLine's word joiners (the figure is hidden anyway).
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: hintSpoken))
                .accessibilityAddTraits(.isStaticText)
                .padding(.horizontal, Metrics.gutter + 4)
                .animation(.easeInOut(duration: 0.2), value: hintText)
                .transition(.opacity)
        }
        if let tool, tool != .label {
            panel(for: tool)
                .allowsHitTesting(!controlsSettling)
                .padding(.horizontal, Metrics.gutter)
                // Reduce Motion: the panel only fades (round 3, P1-12).
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
        toolBar
            .padding(.bottom, showsActions ? 0 : 6)
        if showsActions {
            actionBar
                .allowsHitTesting(!controlsSettling)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// The layout with its page chrome (title, kind switch, toolbar).
    private var chrome: some View {
        layout
        .onGeometryChange(for: CGSize.self) { $0.size } action: { pageSize = $0 }
        .ignoresSafeArea(.keyboard)  // the 說明牌 sheet's keyboard must not flip the layout underneath
        .padding(.top, 4)
        .background(Wallpaper())
        .navigationTitle(Text(verbatim: artwork.placardTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                KindSwitch(kind: $kindSelection, long: false, compact: true)
            }
            ToolbarItem(placement: .topBarTrailing) {
                trailingButton
            }
        }
    }

    var body: some View {
        let _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        chrome
        // Reduce Motion: the panel, the hint line and the buttons swap at once (round 4, B4).
        .animation(reduceMotion ? nil : .spring(duration: 0.3), value: tool)
        .onChange(of: kindSelection) { _, newKind in kindSelectionChanged(newKind) }
        .confirmationDialog(Text("不要這張作品？"), isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button(role: .destructive) {
                retakeAfterDiscard = false
                discardOnDisappear = true
                advancesPendingWalk = true
                dismiss()
            } label: {
                Text("不要這張")
            }
            Button(role: .cancel) {} label: { Text("取消") }
        } message: {
            Text("這張會從 App 裡刪掉，不會存到手機。")
        }
        .onChange(of: tool) { _, newTool in toolChanged(newTool) }
        .sensoryFeedback(.selection, trigger: toolTaps)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: compareTaps)
        .onChange(of: compare) { _, _ in resetZoom() }
        .onChange(of: artwork.id) { _, _ in resetZoom() }
        .onChange(of: brushSize) { _, _ in flashSizePreview() }
        // The picture turned under a stroke in progress (the automatic upright turn landed): its points
        // were recorded on the old picture, so drop it rather than paint in the wrong place.
        .onChange(of: model.recipe.quarterTurns) { _, _ in liveStroke = [] }
        .onAppear { app.beginEditing(artwork.id) }
        .task { await startEditing() }
        .sheet(isPresented: $showLabel) {
            LabelSheet(artwork: artwork, model: model)
        }
        .sheet(isPresented: $peekDuplicate, onDismiss: {
            if discardAfterPeek {
                discardAfterPeek = false
                confirmDiscard = true
            }
        }) {
            if let duplicate {
                DuplicatePeekSheet(existing: duplicate, onDiscard: {
                    discardAfterPeek = true
                    peekDuplicate = false
                })
            }
        }
        .onChange(of: model.output != nil) { _, ready in
            if ready {
                checkDuplicate()
                hopWhenReady()
            }
        }
        .onDisappear { finishEditing() }
        .sheet(item: $diagnosticsExport) { files in
            ActivityShareSheet(items: files.urls)
        }
        .overlay(alignment: .topLeading) {
            if demoReady { ReadyMarker() }
        }
    }

    /// The page layout: side by side on a wide iPad, stacked otherwise (split out of `body` to keep type-checking fast).
    private var layout: some View {
            Group {
                if isSideBySide {
                    // iPad landscape: the artwork on the left, hint / tools / actions in a 340 pt column.
                    HStack(alignment: .top, spacing: 12) {
                        stageView
                        VStack(spacing: 10) {
                            Spacer(minLength: 0)
                            controls
                        }
                        .frame(width: 340)
                        .padding(.trailing, 8)
                    }
                } else {
                    VStack(spacing: 10) {
                        stageView
                        controls
                            .frame(maxWidth: 560)  // iPad portrait: tools stay together instead of spreading edge to edge
                    }
                }
            }
    }

    private func kindSelectionChanged(_ newKind: ArtworkKind) {
        if autoKindChange == newKind {
            autoKindChange = nil
        } else {
            // The parent's own choice (the switch, 改回, 改成…): it stands, and the banner has done its job.
            kindTouched = true
            if kindAdvice != nil { withAnimation(.easeInOut(duration: 0.2)) { kindAdvice = nil } }
        }
        if newKind == .craft, tool == .crop { tool = nil }
        compare = false
        resetZoom()
        pickingParts = false
        Task { await model.setKind(newKind) }
    }

    private func toolChanged(_ newTool: EditTool?) {
        resetZoom()
        if !isSideBySide { settleControls() }
        suggestedCorners = nil
        if newTool == .crop, !DemoMode.isActive {
            Task {
                let s = await model.suggestedCropCorners()
                if tool == .crop { suggestedCorners = s }
            }
        }
        if newTool == .brush {
            if !brushZoomHintShown, !DemoMode.isActive {
                brushZoomHintShown = true
                showsZoomHint = true
            }
        } else {
            showsZoomHint = false
        }
    }

    /// No taps on what just arrived under the finger (`controlsSettling`).
    private func settleControls() {
        controlsSettling = true
        settleToken += 1
        let token = settleToken
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if token == settleToken { controlsSettling = false }
        }
    }

    private func startEditing() async {
        if DemoMode.isActive {
            model.render()
            DemoMode.configure(editor: model, tool: $tool, compare: $compare, activeCorner: $activeCorner, showLabel: $showLabel)
            if let advice = DemoMode.kindAdvice {
                kindAdviceSeen = true   // a still picture: no announcement, no hold
                kindAdvice = advice
            }
            return
        }
        // 1.5 自動判斷畫作／勞作, once per capture / import of this launch, before anything is kept. With a depth map
        // it is quick and lands before the first preview (which then already shows the right kind).
        let checksKind = app.claimKindCheck(artwork.id) && !artwork.isKept && !artwork.isSample
        if checksKind, let s = await model.depthKindSuggestion(), !Task.isCancelled {
            applyKindSuggestion(s, beforePreview: true)
        }
        // First preview first (awaited, so the check's warp doesn't get onto the processor ahead of it); then the
        // one-time upright check, re-rendering only if it turned the artwork.
        await model.renderAndWait()
        if await model.autoOrient(), !Task.isCancelled { model.render() }
        // No answer from depth: the photo's own cues — only ever a question. (TestFlight scores card: always.)
        if Task.isCancelled { return }
        if checksKind, kindAdvice == nil, !kindTouched {
            let suggestion = await model.fullKindSuggestion()
            if !Task.isCancelled { applyKindSuggestion(suggestion, beforePreview: false) }
        } else if diagnosticsOn, showsKindScores, kindDiagnostics == nil {
            kindDiagnostics = await model.fullKindSuggestion()
        }
        // 測試工具: the card and the export get every cue, also those the answer didn't need.
        if diagnosticsOn, showsKindScores, !Task.isCancelled, let known = kindDiagnostics {
            let scores = await model.withAllCues(known.scores)
            kindDiagnostics?.scores = scores
        }
    }

    /// 測試工具: the original exactly as stored (with its depth map) + a JSON of how it was taken and what the check said.
    private func exportOriginal() {
        guard !exportingDiagnostics else { return }
        exportingDiagnostics = true
        let data = model.originalData, id = artwork.id, kind = model.recipe.kind, suggestion = kindDiagnostics
        let capture = CaptureLog.record(for: id)
        let appVersion = "\(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))"
        let system = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        Task {
            let detection = await model.cachedPaperDetection()
            let urls = await Task.detached(priority: .userInitiated) {
                try? DiagnosticsExport.write(original: data, artworkID: id, kindNow: kind, suggestion: suggestion,
                                             capture: capture, detection: detection, device: DiagnosticsExport.machine,
                                             app: appVersion, system: system, directory: DiagnosticsExport.freshDirectory())
            }.value
            exportingDiagnostics = false
            if let urls {
                diagnosticsExport = DiagnosticsExportFiles(urls: urls)
            } else {
                app.show(String(localized: "匯出失敗，再試一次"), style: .problem)
            }
        }
    }

    private func finishEditing() {
        // Capture everything now: environment values must not be read after the view is gone.
        let model = self.model, artwork = self.artwork, app = self.app, context = modelContext
        // Stepping through pending captures: this one's full-size render waits in the queue (it runs after the
        // walk) instead of alongside the next editor's previews. Read before continuePendingWalk ends the walk.
        let rendersLater = advancesPendingWalk && app.isWalkingPending
        // Before endEditing: the next capture is claimed first, so held exports don't start in between.
        if advancesPendingWalk {
            app.continuePendingWalk(after: artwork.id, context: context)
        } else {
            app.endPendingWalk()
        }
        app.endEditing(artwork.id, context: context)
        if discardOnDisappear {
            app.delete(artwork, context: context)
            if retakeAfterDiscard { app.cameraRequest += 1 }
            Task { await model.evictCaches() }
            return
        }
        // An automatic switch whose card never showed (the editor closed first) doesn't stick: the capture keeps
        // the kind it was taken as — what 全部收進 counts — and the check runs again when it next opens here.
        if let advice = kindAdvice, advice.mode == .switched, !kindAdviceSeen, !kindTouched, !artwork.isKept,
           model.recipe.kind == advice.to {
            model.recipe.kind = advice.from
            app.rearmKindCheck(artwork.id)
        }
        Task {
            if rendersLater {
                let edited = model.isDirty
                await Self.commit(model: model, artwork: artwork, app: app, context: context, render: false)
                app.renderLater(artwork, context: context, stale: edited)
            } else {
                await Self.commit(model: model, artwork: artwork, app: app, context: context)
            }
            await model.evictCaches()
        }
    }

    private var demoReady: Bool {
        if DemoMode.scene("edit-flat") { return compare && model.output != nil }
        if DemoMode.scene("crop-loupe") { return activeCorner != nil && model.source != nil }
        if DemoMode.scene("crop") { return tool == .crop && model.source != nil }
        if DemoMode.scene("edit-craft", "adjust", "adjust-craft", "adjust-wide", "brush", "brush-craft") { return model.output != nil || model.failed }
        if DemoMode.scene("kind-switched", "kind-ask") { return model.output != nil && kindAdvice != nil }
        return false
    }

    @ViewBuilder
    private var trailingButton: some View {
        if !artwork.isKept && !artwork.isSample {
            Button {
                retakeAfterDiscard = true
                discardOnDisappear = true
                dismiss()
            } label: {
                // Icon + text as a plain HStack: toolbars collapse a `Label` to its icon, which hid what 重拍 does. The
                // word alone on a 375 pt phone in English, or the switch beside it says 「Dra…」.
                HStack(spacing: 5) {
                    if AppLanguage.isCJK || pageSize.width == 0 || pageSize.width >= 385 {
                        Image(systemName: "camera").fontWeight(.semibold)
                    }
                    Text("重拍")
                }
                .font(.fmCallout(true))
                .foregroundStyle(Palette.ink)
                .fixedSize()
            }
            .accessibilityLabel(Text("重拍"))
        } else if artwork.isKept {
            Button {
                artwork.isFavorite.toggle()
                artwork.touch()
                try? modelContext.save()
            } label: {
                Image(systemName: artwork.isFavorite ? "star.fill" : "star")
                    .fontWeight(.semibold)
                    .foregroundStyle(artwork.isFavorite ? Palette.yellow : Palette.ink)
            }
            .accessibilityLabel(artwork.isFavorite ? Text("取消最愛") : Text("加到最愛"))
        }
    }

    // MARK: Stage

    /// Stage pills (不要這張, 範例, 對比, 點選要留的部分, 全部保留) sit this far in from the stage's edge (round 3: 10 → 8)…
    static let stagePillMargin: CGFloat = 8
    /// …and are at least this tall (`StagePill`'s minimum height).
    static let stagePillHeight: CGFloat = 36
    /// Round 4: a pill takes taps this much above and below its edges (44 pt in all, `hintCardTapArea`). It comes out of
    /// the pill's margin, so the pills look and sit exactly as before and the taps stay clear of the artwork.
    static let stagePillTapSlop = CardPillStyle.tapSlop

    /// The artwork area's distance from the stage's top edge: room for the pills up there (不要這張 / 範例 and 對比 are
    /// there almost always), so they don't cover the artwork's corners (UI polish phase 2). Round 3 (P1-3): 48 → 54,
    /// so the pills keep 10 pt off the artwork (8 + 36 + 10) instead of 2.
    static let stageTopInset: CGFloat = 54

    /// …and from its bottom edge: 36, or 54 when this craft can pick parts (點選要留的部分 / 全部保留 sit down there).
    /// Decided by `canPickParts` alone, not by whether a pill shows right now, so the artwork doesn't jump when
    /// 對比 turns on or off.
    static func stageBottomInset(canPickParts: Bool) -> CGFloat { canPickParts ? 54 : 36 }

    /// 裁切 with the corners showing (flat): no pill above the photo, so it sits evenly, 24 pt above and below (round 4,
    /// B4; round 3 had 44). A corner handle on the photo's very edge (15 pt around it while dragged) still lies on the
    /// stage, inside its rounded corners. With 範例's pill up there the usual top inset stays.
    static let cropStageInset: CGFloat = 24

    /// The artwork area's top and bottom insets on the stage right now. While a panel is open nothing sits under the
    /// artwork, and above it only 範例 (對比 has its own rule: EditLayout.openPlacement).
    static func stageInsets(cropping: Bool, samplePill: Bool, canPickParts: Bool,
                            panelOpen: Bool = false) -> (top: CGFloat, bottom: CGFloat) {
        if cropping && !samplePill { return (cropStageInset, cropStageInset) }
        if panelOpen { return (samplePill ? stageTopInset : EditLayout.openTopInset, EditLayout.openBottomInset) }
        return (stageTopInset, stageBottomInset(canPickParts: canPickParts))
    }

    /// The crop stage (the original photo and its corners) is showing.
    private var showsCropStage: Bool { tool == .crop && model.recipe.kind == .flat && !cropShowsResult }

    /// 對比 sits in the stage's top right corner (not over the crop corners, nor while painting or picking parts).
    private var showsComparePill: Bool {
        tool != .brush && !(tool == .crop && !cropShowsResult) && !pickingParts && model.before != nil
    }

    /// 對比's width with and without its word (StagePill: 14 pt at both ends, a 21 pt symbol, 6 pt to the word).
    private var comparePillWidths: (title: CGFloat, icon: CGFloat) {
        let icon: CGFloat = 28 + pillTextSize * 1.4
        let font = UIFont(name: FMFont.bold, size: pillTextSize) ?? .boldSystemFont(ofSize: pillTextSize)
        let word = (String(localized: "對比") as NSString).size(withAttributes: [.font: font]).width
        return (icon + 6 + word.rounded(.up), icon)
    }

    /// Where the artwork (or the photo being cropped) goes on a stage of this size, and whether 對比 keeps its word.
    private func stagePlacement(in stage: CGSize) -> EditLayout.Placement {
        let image = (showsCropStage ? model.source?.size : model.output?.size) ?? CGSize(width: 3, height: 4)
        if panelOpen, tool != .brush, !showsCropStage, !artwork.isSample {
            let pill = comparePillWidths
            return EditLayout.openPlacement(of: image, stage: stage, titlePill: pill.title, iconPill: pill.icon,
                                            pillMargin: Self.stagePillMargin, belowPill: Self.stageTopInset)
        }
        let insets = Self.stageInsets(cropping: showsCropStage, samplePill: artwork.isSample,
                                      canPickParts: model.canPickParts, panelOpen: panelOpen)
        return EditLayout.placement(of: image, stage: stage, top: insets.top, bottom: insets.bottom)
    }

    private var stage: some View {
        GeometryReader { geo in
            let place = stagePlacement(in: geo.size)
            let area = place.viewport
            let still = reduceMotion
            ZStack {
                if showsCropStage {
                    cropStage(size: area.size)
                } else {
                    resultStage(size: area.size, fit: place.artwork)
                }
            }
            .frame(width: area.width, height: area.height)
            .position(x: area.midX, y: area.midY)
            // Reduce Motion: the artwork doesn't slide when 裁切 changes the insets (round 3, P1-3); it just swaps.
            .transaction(value: area.minY) { if still { $0.animation = nil } }
        }
        .background { StageDoor(cropping: tool == .crop) }
        // Stage pills (UI polish 12/31): StagePill — 36 pt minimum, 1.5 pt outline, 8 pt from the stage edge (round
        // 3); 對比 / 完成選取 while on are teal with `onAccent` text.
        .overlay(alignment: .topLeading) {
            if artwork.isSample {
                Text("範例")
                    .font(.fmSubhead(true))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(Palette.chip))
                    .padding(Self.stagePillMargin)
            } else if !artwork.isKept, tool == nil, !pickingParts, !compare {
                // 不要這張: throw a capture away without reopening the camera (asks first).
                Button { confirmDiscard = true } label: {
                    StagePill(title: Text("不要這張"), ink: Palette.red, accent: Palette.red) {
                        Image(systemName: "trash")
                    }
                    .hintCardTapArea()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("不要這張"))
                .modifier(StagePillPlace())
            }
        }
        .overlay(alignment: .bottomLeading) {
            if model.canPickParts, tool == nil, !compare {
                Button {
                    withAnimation(.spring(duration: 0.3)) { pickingParts.toggle() }
                } label: {
                    StagePill(title: pickingParts ? Text("完成選取") : Text("點選要留的部分"), on: pickingParts) {
                        Image(systemName: pickingParts ? "checkmark" : "hand.tap")
                    }
                    .hintCardTapArea()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(pickingParts ? Text("完成選取") : Text("點選要留的部分"))
                .modifier(StagePillPlace())
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if pickingParts, tool == nil {
                Button { model.keepAllParts() } label: {
                    StagePill(title: Text("全部保留"), ink: Palette.ink, accent: nil)
                        .hintCardTapArea()
                }
                .buttonStyle(.plain)
                .modifier(StagePillPlace())
            }
        }
        .overlay {
            if showsComparePill {
                GeometryReader { geo in
                    Button {
                        compareTaps += 1
                        withAnimation(.easeInOut(duration: 0.2)) { compare.toggle() }
                    } label: {
                        // Round 4 (B4): beside an upright drawing, with a panel open, the icon alone — the word would
                        // push the drawing down and make it smaller. VoiceOver says 對比 either way.
                        StagePill(title: Text("對比"), on: compare, showsTitle: !stagePlacement(in: geo.size).iconPill) {
                            Image(systemName: "rectangle.split.2x1")
                        }
                        .hintCardTapArea()   // 44 pt for the finger; its 4 pt come out of the margin below
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("對比"))
                    .accessibilityAddTraits(compare ? .isSelected : [])
                    .padding(.horizontal, Self.stagePillMargin)
                    .padding(.vertical, Self.stagePillMargin - 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
        }
    }

    @ViewBuilder
    private func resultStage(size: CGSize, fit: CGRect) -> some View {
        if let out = model.output {
            // Where the artwork is drawn: the fit rect, zoomed / panned while 筆刷 or 對比 is on.
            let rect = stageZoom.displayRect(fit: fit)
            let visible = rect.intersection(CGRect(origin: .zero, size: size))
            let shown = visible.isNull ? rect : visible
            // 對比: the visible part of the left (原圖) side, drawn through a plain clip (no offscreen mask).
            let beforeClip = CGRect(x: rect.minX, y: rect.minY, width: rect.width * split, height: rect.height)
                .intersection(CGRect(origin: .zero, size: size))
            let touchSurface = usesStageTouches
            ZStack(alignment: .topLeading) {
                Image(uiImage: out)
                    .resizable()
                    .frame(width: rect.width, height: rect.height)
                    // Zoomed (up to 6×) the image is far bigger than the stage: no shadow then, so nothing renders
                    // an offscreen shadow pass of the whole enlarged print.
                    .modifier(PrintShadow(enabled: !stageZoom.isZoomed))
                    .offset(x: rect.minX, y: rect.minY)
                if compare, let before = model.before {
                    if !beforeClip.isNull, beforeClip.width > 0, beforeClip.height > 0 {
                        Image(uiImage: before)
                            .resizable()
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX - beforeClip.minX, y: rect.minY - beforeClip.minY)
                            .frame(width: beforeClip.width, height: beforeClip.height, alignment: .topLeading)
                            .clipped()
                            .offset(x: beforeClip.minX, y: beforeClip.minY)
                    }
                    CompareDivider(height: shown.height)
                        .offset(x: rect.minX + rect.width * split - 22, y: shown.minY)
                    // A narrow drawing (a small phone with a panel open): smaller chips rather than chips over its edges.
                    ViewThatFits(in: .horizontal) {
                        compareChips(small: false)
                        compareChips(small: true)
                    }
                    .frame(width: shown.width, height: shown.height, alignment: .bottom)
                    .offset(x: shown.minX, y: shown.minY)
                    .allowsHitTesting(false)
                }
                if pickingParts {
                    ForEach(model.parts) { part in
                        let r = CGRect(x: rect.minX + part.bounds.minX * rect.width, y: rect.minY + part.bounds.minY * rect.height,
                                       width: part.bounds.width * rect.width, height: part.bounds.height * rect.height)
                            .intersection(rect)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(part.isRemoved ? Palette.red : Palette.mark,
                                          style: StrokeStyle(lineWidth: 3, dash: part.isRemoved ? [7, 6] : []))
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(part.isRemoved ? Palette.red.opacity(0.12) : Color.clear))
                            .overlay(alignment: .topLeading) {
                                Image(systemName: part.isRemoved ? "minus.circle.fill" : "checkmark.circle.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(part.isRemoved ? Palette.red : Palette.teal)
                                    .background(Circle().fill(.white).padding(2))
                                    .offset(x: -8, y: -8)
                            }
                            .frame(width: max(24, r.width), height: max(24, r.height))
                            .offset(x: r.minX, y: r.minY)
                            .allowsHitTesting(false)
                    }
                }
                if !liveStroke.isEmpty {
                    let points = liveStroke.map { stageZoom.viewPoint(fromImage: $0, fit: fit) }
                    let radius = CGFloat(liveStrokeRadius) * max(rect.width, rect.height)
                    Path { p in p.addLines(points) }
                        .stroke(liveStrokeColor,
                                style: StrokeStyle(lineWidth: max(2, radius * 2), lineCap: .round, lineJoin: .round))
                    if let last = points.last {
                        BrushRing(radius: radius)
                            .position(last)
                    }
                } else if tool == .brush, showsSizePreview {
                    BrushRing(radius: StageZoom.screenRadius(sliderSize: brushSize, fit: fit))
                        .position(x: size.width / 2, y: size.height / 2)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            // Zoomed: keep the artwork inside the stage (at 1× the print's shadow may spill over as before).
            .clipShape(Rectangle().inset(by: stageZoom.isZoomed ? 0 : -40))
            .contentShape(Rectangle())
            .gesture(stageGesture(rect: rect))
            .allowsHitTesting(!touchSurface)
            .overlay {
                if touchSurface {
                    StageTouchSurface { event in
                        handleStageTouch(event, fit: fit, viewport: size)
                    }
                    .accessibilityHidden(true)
                }
            }
            .overlay {
                if model.isRendering {
                    ProgressView()
                        .padding(10)
                        .background(Circle().fill(Palette.surface))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if touchSurface, stageZoom.isZoomed {
                    zoomResetChip
                        .padding(6)
                        .transition(.opacity)
                }
            }
        } else if model.failed {
            VStack(spacing: 12) {
                Image("bibi-oops").resizable().scaledToFit().frame(height: 150)
                Text("這張照片處理不了").font(.fmTitle3).foregroundStyle(Palette.doorInk)
                Text(model.recipe.kind == .flat ? "可以試試「裁切」對準紙張四角，或改成勞作。" as LocalizedStringKey : "可以試試改成畫作，或重拍一張。")
                    .font(.fmFootnote()).foregroundStyle(Palette.doorMuted).multilineTextAlignment(.center)
                Button { model.render() } label: {
                    Label("再試一次", systemImage: "arrow.clockwise")
                }
                .buttonStyle(SecondaryCapsuleStyle())
                .frame(width: 200)
            }
            .frame(width: size.width, height: size.height)
        } else {
            VStack(spacing: 14) {
                Image("bibi-think").resizable().scaledToFit().frame(height: 160)
                HStack(spacing: 10) {
                    ProgressView().tint(Palette.teal)
                    Text(model.recipe.kind == .craft ? "AI 去背中…" as LocalizedStringKey : "處理中…")
                        .font(.fmBody(true))
                        .foregroundStyle(Palette.ink)
                }
                .padding(.horizontal, 22)
                .frame(minHeight: 50)
                .background(Capsule().fill(Palette.surface).elevation(.card))
            }
            .frame(width: size.width, height: size.height)
        }
    }

    /// 原圖 / 處理後 along the bottom of the artwork while 對比 is on.
    private func compareChips(small: Bool) -> some View {
        HStack(spacing: 4) {
            StageChip.label(String(localized: "原圖"), small: small)
            Spacer(minLength: 0)
            StageChip.label(String(localized: "處理後"), small: small)
        }
        .padding(small ? 6 : 10)
    }

    private var liveStrokeColor: Color {
        if model.recipe.kind == .flat { return .white.opacity(0.9) }
        return brushMode == .restore ? Palette.green.opacity(0.5) : Palette.red.opacity(0.5)
    }

    /// 筆刷 and 對比 take the stage's touches through `StageTouchSurface` (one finger draws / drags the split line,
    /// two fingers zoom and pan, double tap zooms); otherwise the SwiftUI gesture below (part picking).
    private var usesStageTouches: Bool { tool == .brush || compare }

    /// Part picking (taps on the craft parts). 筆刷 / 對比 go through `handleStageTouch` instead.
    private func stageGesture(rect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onEnded { value in
                if pickingParts, rect.width > 0, rect.height > 0 {
                    let p = CGPoint(x: (value.location.x - rect.minX) / rect.width, y: (value.location.y - rect.minY) / rect.height)
                    if model.togglePart(atOutputPoint: p) == false {
                        app.show(String(localized: "至少要留下一個部分喔"), style: .problem)
                    }
                }
            }
    }

    private func handleStageTouch(_ event: StageTouchEvent, fit: CGRect, viewport: CGSize) {
        switch event {
        case .strokeBegan(let p):
            if tool == .brush {
                liveStrokeRadius = StageZoom.strokeRadius(sliderSize: brushSize, scale: stageZoom.scale)
                liveStrokeMapping = model.result?.mapping
                liveStroke = [stageZoom.imagePoint(fromView: p, fit: fit)]
            } else if compare {
                split = stageZoom.imagePoint(fromView: p, fit: fit).x.clamped(0, 1)
            }
        case .strokeMoved(let p):
            if tool == .brush {
                guard !liveStroke.isEmpty else { return }
                liveStroke.append(stageZoom.imagePoint(fromView: p, fit: fit))
            } else if compare {
                split = stageZoom.imagePoint(fromView: p, fit: fit).x.clamped(0, 1)
            }
        case .strokeEnded:
            if tool == .brush { commitStroke() } else { liveStroke = [] }
        case .strokeCancelled:
            liveStroke = []
        case let .transformBegan(centroid, distance):
            pinchStart = PinchStart(zoom: stageZoom, centroid: centroid, distance: distance)
        case let .transformChanged(centroid, distance):
            guard let start = pinchStart else { return }
            stageZoom = start.zoom.pinched(startCentroid: start.centroid, startDistance: start.distance,
                                           centroid: centroid, distance: distance, fit: fit, viewport: viewport)
        case .transformEnded:
            pinchStart = nil
        case .doubleTap(let p):
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                stageZoom = stageZoom.toggled(at: p, fit: fit, viewport: viewport)
            }
        }
    }

    private func commitStroke() {
        let points = liveStroke
        liveStroke = []
        // The mapping of the picture the stroke was drawn on (a craft's crop box follows the mask after each stroke).
        guard !points.isEmpty, let mapping = liveStrokeMapping ?? model.result?.mapping else { return }
        // Points are output-normalized; strokes live unturned (flat: corrected sheet, craft: original photo).
        let norm = points.map { v -> NormPoint in
            let s = mapping.toStrokeSpace(v)
            return NormPoint(x: Double(s.x), y: Double(s.y))
        }
        let radius = mapping.strokeRadius(fromOutputRadius: liveStrokeRadius)
        model.addStroke(BrushStroke(mode: model.recipe.kind == .flat ? .paintWhite : brushMode, radius: radius, points: norm))
    }

    private func resetZoom() {
        stageZoom = StageZoom()
        pinchStart = nil
        liveStroke = []
    }

    /// Brush size ring at the stage center for a moment after the slider moves (the real on-screen size).
    private func flashSizePreview() {
        guard tool == .brush else { return }
        sizePreviewToken += 1
        let token = sizePreviewToken
        withAnimation(.easeOut(duration: 0.15)) { showsSizePreview = true }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            guard token == sizePreviewToken else { return }
            withAnimation(.easeOut(duration: 0.3)) { showsSizePreview = false }
        }
    }

    /// 「100%」: back to the whole artwork. Shows the current zoom.
    private var zoomResetChip: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { stageZoom = StageZoom() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                Text(verbatim: "\(Int((stageZoom.scale * 100).rounded()))%")
            }
            .font(.fmFootnote(true))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(Capsule().fill(Palette.chip))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("恢復原尺寸"))
    }

    @ViewBuilder
    private func cropStage(size: CGSize) -> some View {
        if let src = model.source {
            let rect = fitRect(src.size, in: size)
            let quad = cropBase
            let pts = quad.points.map { toView($0, rect) }
            ZStack(alignment: .topLeading) {
                Image(uiImage: src)
                    .resizable()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                QuadOutline(points: pts, dashed: suggestedCorners != nil)
                ForEach(0..<4, id: \.self) { i in
                    CornerHandle(active: activeCorner == i)
                        .position(pts[i])
                        .gesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("cropStage"))
                                .onChanged { value in
                                    activeCorner = i
                                    // A tap on a dashed (suggested) corner must not apply the suggestion: only a
                                    // real drag (a few points) adopts it.
                                    if suggestedCorners != nil,
                                       abs(value.translation.width) + abs(value.translation.height) < 4 { return }
                                    var q = cropBase
                                    suggestedCorners = nil
                                    q[i] = NormPoint(x: Double((value.location.x - rect.minX) / rect.width),
                                                     y: Double((value.location.y - rect.minY) / rect.height)).clampedToUnit()
                                    model.recipe.corners = q
                                }
                                .onEnded { _ in
                                    activeCorner = nil
                                    // only a tap on a suggested corner: nothing was changed
                                    if suggestedCorners != nil { return }
                                    model.cornersChanged()
                                }
                        )
                        .accessibilityElement()
                        .accessibilityLabel(Text(cornerName(i)))
                        .accessibilityAdjustableAction { direction in
                            var q = cropBase
                            suggestedCorners = nil
                            let d = direction == .increment ? 0.01 : -0.01
                            q[i] = NormPoint(x: q[i].x + (i == 0 || i == 3 ? d : -d), y: q[i].y + (i < 2 ? d : -d)).clampedToUnit()
                            model.recipe.corners = q
                            model.cornersChanged()
                        }
                }
                if let i = activeCorner {
                    let focus = pts[i]
                    let loupeSize: CGFloat = 124
                    let onRight = focus.x < size.width / 2
                    let atBottom = focus.y < loupeSize + 30
                    Loupe(image: src, imageRect: rect, focus: focus, quad: pts, size: loupeSize)
                        .position(x: onRight ? size.width - loupeSize / 2 - 6 : loupeSize / 2 + 6,
                                  y: atBottom ? size.height - loupeSize / 2 - 6 : loupeSize / 2 + 6)
                        .allowsHitTesting(false)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .coordinateSpace(.named("cropStage"))
            .animation(.easeOut(duration: 0.15), value: activeCorner)
        } else {
            ProgressView()
                .frame(width: size.width, height: size.height)
                .task { await model.loadSource() }
        }
    }

    /// The corners the crop stage shows and a drag starts from.
    private var cropBase: Quad { suggestedCorners ?? model.recipe.corners ?? .full }

    private func cornerName(_ i: Int) -> String {
        switch i {
        case 0: String(localized: "左上角")
        case 1: String(localized: "右上角")
        case 2: String(localized: "右下角")
        default: String(localized: "左下角")
        }
    }

    private func toView(_ p: NormPoint, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + CGFloat(p.x) * rect.width, y: rect.minY + CGFloat(p.y) * rect.height)
    }

    // MARK: 1.5 自動判斷畫作／勞作

    /// The banner shows where the hint line is, while nothing else needs that line, until the parent answers.
    private var showsKindAdvice: Bool {
        !artwork.isKept && !artwork.isSample && tool == nil && !compare && !pickingParts && model.output != nil
    }

    /// 「勞作免費試用剩 N 次」 on a card about 勞作 — an automatic switch to it, or the question — in the free version.
    private func kindQuotaNote(_ advice: KindAdvice) -> String? {
        guard advice.to == .craft, craftTrialsCount else { return nil }
        return app.store.bubbleText(for: .craft)
    }

    /// Keeping a 勞作 here would use one of the free version's craft trials.
    private var craftTrialsCount: Bool { !app.store.isUnlocked && app.store.quota.isTracking }

    /// 收進這次 / 存到手機 count the kind on screen: not while a kind change is still on its way from the switch to the
    /// editor's model (a split second), nor during the moment after an automatic switch to 勞作 appears.
    private var keepBlocked: Bool { model.recipe.kind != kindSelection || kindAdviceHold }

    /// 收進這次 / 存到手機 before an automatic switch's card has been on screen — a tool panel opened while the first
    /// preview rendered hides it, and for one frame the buttons are enabled before the card's onAppear: close the
    /// panels so the card shows (and its hold starts), and count nothing this time. Returns true when it did.
    private func revealUnseenKindSwitch() -> Bool {
        guard !artwork.isKept, !artwork.isSample, KindAdvice.keepWaitsForCard(kindAdvice, seen: kindAdviceSeen) else {
            return false
        }
        tool = nil
        compare = false
        pickingParts = false
        return true
    }

    /// The card is on screen (the first time): VoiceOver hears it — queued, so the editor's own screen change doesn't
    /// cut it off — and after a switch to 勞作 in the free version, 收進這次 / 存到手機 wait a second.
    private func kindAdviceAppeared(_ advice: KindAdvice) {
        guard !kindAdviceSeen else { return }
        kindAdviceSeen = true
        let said: String
        switch (advice.mode, advice.to) {
        case (.switched, .craft): said = String(localized: "看起來是立體勞作，已切換成「勞作」")
        case (.switched, .flat): said = String(localized: "看起來是平面畫作，已切換成「畫作」")
        case (.suggested, .craft): said = String(localized: "這張像是立體勞作嗎？")
        case (.suggested, .flat): said = String(localized: "這張像是平面畫作嗎？")
        }
        UIAccessibility.post(notification: .announcement,
                             argument: NSAttributedString(string: said, attributes: [.accessibilitySpeechQueueAnnouncement: true]))
        if advice.mode == .switched, advice.to == .craft, craftTrialsCount {
            kindAdviceHold = true
            Task {
                try? await Task.sleep(for: .seconds(1))
                kindAdviceHold = false
            }
        }
    }

    /// Applies the check's verdict: switch (depth, sure) with the banner and 改回, or just ask. Never after the parent
    /// touched the kind switch here (or answered), never on a kept artwork or a sample.
    private func applyKindSuggestion(_ suggestion: KindSuggestion, beforePreview: Bool) {
        kindDiagnostics = suggestion
        guard !kindTouched, !artwork.isKept, !artwork.isSample else { return }
        let current = model.recipe.kind
        switch suggestion.action(current: current) {
        case .keep:
            return
        case .switchTo(let kind):
            // Before the first preview: set it on the model directly, so that preview renders it (the switch's
            // onChange → setKind is then a no-op). Later: the onChange renders it like a tap would.
            if beforePreview { model.recipe.kind = kind }
            // The card has to be seen: a tool panel opened in the first moment would hide it (and the hint line).
            tool = nil
            if kindSelection != kind {
                autoKindChange = kind
                kindSelection = kind
            }
            kindAdviceSeen = false
            withAnimation(.easeInOut(duration: 0.2)) { kindAdvice = KindAdvice(mode: .switched, from: current, to: kind) }
        case .suggest(let kind):
            kindAdviceSeen = false
            withAnimation(.easeInOut(duration: 0.2)) { kindAdvice = KindAdvice(mode: .suggested, from: current, to: kind) }
        }
    }

    /// 1.6 冰冰動畫: the first finished preview of a capture is on screen and calls for a hop. Counted into `hintHop`
    /// in the very render where the ready message appears, so Bibi hops once instead of bouncing for the new text first.
    private var hopIsDue: Bool {
        model.output != nil && !cornersUnsure
            && BibiMotion.hopsWhenReady(isKept: artwork.isKept, notes: model.notes, alreadyHopped: hoppedForReady)
    }

    private var hintHop: Int { readyHop + (hopIsDue ? 1 : 0) }

    /// The first finished preview: the hop is decided once, here (not over a problem note; the hint line may be hidden
    /// by a card, then nothing shows). `hintHop` keeps the same value afterwards. Purely visual: nothing waits for it.
    private func hopWhenReady() {
        guard !hoppedForReady else { return }
        let due = hopIsDue
        hoppedForReady = true
        if due { readyHop += 1 }
    }

    /// 1.6 冰冰動畫: a small copy of the preview (long edge 150 px) for the banner, where it shrinks into Bibi. nil when
    /// Bibi can't move (Reduce Motion, screenshots): nothing would fly.
    static func flyThumbnail(of preview: UIImage?, motionAllowed: Bool) -> UIImage? {
        guard motionAllowed, let preview else { return nil }
        return preview.preparingThumbnail(of: BibiMotion.flyThumbnailSize(for: preview.size))
    }

    // MARK: 這張好像收過了

    /// The notice takes the hint line's place while no tool, compare or part picking needs that line.
    private var showsDuplicateNotice: Bool {
        !artwork.isKept && !artwork.isSample && tool == nil && !compare && !pickingParts
            && model.output != nil && duplicate.map { AppModel.isAlive($0) } == true
    }

    /// Compares this capture's preview with the kept artworks of the same kind. Only a reminder: 收進這次 and
    /// 存到手機 stay exactly the same (no extra question when the parent keeps it anyway).
    private func checkDuplicate() {
        guard !artwork.isKept, !artwork.isSample, !DemoMode.isActive, let cg = model.output?.cgImage else { return }
        let kind = model.recipe.kind
        guard duplicateCheckedKind != kind else { return }
        duplicateCheckedKind = kind
        duplicate = nil
        let preview = RenderedImage(cgImage: cg)
        // Environment values are read now, not after the await (the editor may be gone by then).
        let model = self.model, artwork = self.artwork, app = self.app, context = modelContext
        Task {
            let fingerprint = await Task.detached(priority: .userInitiated) {
                ArtFingerprint.make(cgImage: preview.cgImage)
            }.value
            guard let fingerprint, AppModel.isAlive(artwork), !artwork.isKept, model.recipe.kind == kind else { return }
            let match = app.likelyDuplicate(of: fingerprint, kind: kind, childID: artwork.child?.id,
                                            excluding: artwork.id, context: context)
            withAnimation(.easeInOut(duration: 0.2)) { duplicate = match }
        }
    }

    // MARK: Hint / tools / actions

    /// The hint line as shown: the main message, then its extras (「兩指可以放大、移動」, 「已自動清掉 N 個小黑點」), with
    /// Chinese / Japanese line breaks kept between phrases (HintLine).
    private var hintText: String {
        HintLine.compose(hintMessage, extras: hintExtras, language: HintLine.Language.current)
    }

    /// The same line without the invisible line-break marks, for VoiceOver.
    private var hintSpoken: String {
        BibiMotion.joinHint(hintMessage, extras: hintExtras, cjk: AppLanguage.isCJK)
    }

    /// A hand-held photo whose found corners don't sit on the paper's edges, with nothing better found (PaperEdgeCheck,
    /// round 4): the hint line says where to drag them. Gone once a corner is dragged (then the corners are the parent's).
    private var cornersUnsure: Bool { model.recipe.kind == .flat && model.result?.cornersUnsure == true }

    /// 1.6 冰冰動畫: the hint line is 「冰冰正在整理這張作品…」 (no preview yet) — Bibi stays still meanwhile.
    private var hintIsWaiting: Bool {
        tool != .crop && tool != .brush && model.output == nil
    }

    /// The extras at the end of the hint line (or of 筆刷's caption). The speck count changes as 調整 re-renders, so Bibi
    /// doesn't react to them (BibiHint's motionKey is `hintMessage`); with a panel open only 調整's own row says it.
    private var hintExtras: [String] {
        var extras: [String] = []
        if tool == .brush, showsZoomHint { extras.append(String(localized: "兩指可以放大、移動")) }
        if model.recipe.kind == .flat, !panelOpen, !pickingParts, model.recipe.removeSpecks, model.specksRemoved > 0,
           model.output != nil {
            extras.append(String(localized: "已自動清掉 \(model.specksRemoved) 個小黑點"))
        }
        return extras
    }

    /// The hint line's main message, without the extras.
    private var hintMessage: String {
        var t: String
        switch tool {
        case .crop:
            t = Self.cropMessage(turned: cropShowsResult)
        case .brush:
            t = Self.brushMessage(kind: model.recipe.kind, mode: brushMode)
        default:
            if model.output == nil { t = String(localized: "冰冰正在整理這張作品，請稍等一下。") }
            else if pickingParts { t = String(localized: "點一下要留下或拿掉的部分，至少要留一個。") }
            else if cornersUnsure, !compare { t = String(localized: "四個角可能不準，到「裁切」拖一下。") }
            else if model.isAutoTurned, !artwork.isKept, model.notes.first != .paperNotFound {
                t = String(localized: "已自動轉正，不對的話到「裁切」轉一下。")
            }
            else if let note = model.notes.first { t = note.localizedText }
            else if model.recipe.kind == .flat, model.result?.paperMode == .paintCovered, !compare {
                t = String(localized: "顏料幾乎蓋滿紙，只輕調光線")
            }
            else if compare { t = String(localized: "左右拖曳白線，比較前後") }
            else if artwork.isKept && !artwork.isSample { t = String(localized: "改好了就存到手機或分享。修改會自動保存。") }
            else { t = String(localized: "看起來可以了，就存到手機或收進這次。") }
        }
        return t
    }

    private static func cropMessage(turned: Bool) -> String {
        turned ? String(localized: "已轉向。再按一次「裁切」可回到四角。")
            : String(localized: "拖曳四個白點對準紙張四角，放開後會自動重新處理。")
    }

    private static func brushMessage(kind: ArtworkKind, mode: BrushStroke.Mode) -> String {
        if kind == .flat { return String(localized: "在髒點上塗抹，會塗成白色。只建議用在空白紙面。") }
        return mode == .restore ? String(localized: "塗抹被誤刪的作品部分，把它補回來。") : String(localized: "塗抹要去掉的背景部分。")
    }

    /// 裁切 / 筆刷: what to do, in one small line under the panel's title (round 4, B4 — the hint line steps aside while a
    /// panel is open). Every line it may turn into is there for its height, so the stage never jumps when it changes.
    private func panelCaption(for tool: EditTool) -> PanelCaption? {
        let messages: [String]
        switch tool {
        case .crop: messages = [Self.cropMessage(turned: false), Self.cropMessage(turned: true)]
        case .brush: messages = [BrushStroke.Mode.erase, .restore].map { Self.brushMessage(kind: model.recipe.kind, mode: $0) }
        default: return nil
        }
        let extras = hintExtras, language = HintLine.Language.current
        return PanelCaption(text: hintText, spoken: hintSpoken,
                            heights: messages.map { HintLine.compose($0, extras: extras, language: language) })
    }

    private var toolBar: some View {
        HStack(alignment: .top) {
            ForEach(tools) { t in
                Button {
                    if t == .label {
                        showLabel = true
                        return
                    }
                    toolTaps += 1
                    if t == .crop, tool == .crop, cropShowsResult {
                        cropShowsResult = false          // 再按一次「裁切」回到四角
                        return
                    }
                    tool = (tool == t) ? nil : t
                    cropShowsResult = false
                    pickingParts = false
                    if tool == .crop { compare = false; Task { await model.loadSource() } }
                    if tool == .brush { compare = false }
                } label: {
                    VStack(spacing: 6) {
                        RoundKnob(systemImage: t.systemImage, selected: tool == t, size: 54)
                        Text(verbatim: t.title)
                            .font(.fmCaption(true))
                            .foregroundStyle(tool == t ? Palette.tealInk : Palette.muted)
                            // Accessibility text sizes: smaller on one line, never broken inside a word.
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(KnobPressStyle())
                .accessibilityAddTraits(tool == t ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
    }

    private var actionBar: some View {
        // Accessibility text sizes: the words alone, side by side, a little smaller before they would be cut.
        let big = dynamicTypeSize.isAccessibilitySize
        return HStack(spacing: 12) {
            if artwork.isKept && !artwork.isSample {
                if let shareItem {
                    ShareLink(item: shareItem, preview: SharePreview(artwork.placardTitle, image: shareImage)) {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(SecondaryCapsuleStyle())
                    .frame(maxWidth: 150)
                }
            } else {
                Button(action: keep) {
                    if big { Text("收進這次").minimumScaleFactor(0.5) } else { Label("收進這次", systemImage: "plus") }
                }
                .buttonStyle(SecondaryCapsuleStyle())
                .frame(maxWidth: big ? .infinity : 160)
                .disabled(model.output == nil || isSaving || keepBlocked)
            }
            Button(action: save) {
                HStack(spacing: 8) {
                    if isSaving { ProgressView().tint(Palette.primaryInk) } else if !big { Image(systemName: "square.and.arrow.down") }
                    Text("存到手機").minimumScaleFactor(big ? 0.5 : 0.8)
                }
            }
            .buttonStyle(PrimaryCapsuleStyle())
            .disabled(isSaving || model.output == nil || keepBlocked)
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 6)
    }

    private var shareImage: Image {
        if let out = model.output { return Image(uiImage: out) }
        return Image("bibi-idle")
    }

    private var shareItem: ShareableArtwork? {
        ShareableArtwork(artwork: artwork, recipe: model.recipe, app: app)
    }

    private func keep() {
        guard !keepBlocked else { return }
        if revealUnseenKindSwitch() { return }
        let model = self.model, artwork = self.artwork, app = self.app, context = modelContext
        // Stepping through pending captures: the commit (and its render) happens when the editor closes, queued
        // behind the walk (onDisappear → AppModel.renderLater).
        if !app.isWalkingPending {
            Task { await Self.commit(model: model, artwork: artwork, app: app, context: context) }
        }
        // The kind on screen counts for the free quota (the commit above writes it back a moment later).
        let preview = Self.flyThumbnail(of: model.output, motionAllowed: BibiMotion.isAllowed(reduceMotion: reduceMotion))
        if app.keep(artwork, kind: model.recipe.kind, context: context, preview: preview) {
            advancesPendingWalk = true
            dismiss()
        }
    }

    private func save() {
        guard !keepBlocked else { return }
        if revealUnseenKindSwitch() { return }
        isSaving = true
        let model = self.model, artwork = self.artwork, app = self.app, context = modelContext
        let wasPending = !artwork.isKept
        let motionAllowed = BibiMotion.isAllowed(reduceMotion: reduceMotion)   // read now, not after the awaits
        Task {
            // The one-time upright check lands first, so the saved picture and the editor agree.
            if await model.autoOrient() { model.render() }
            // Only write edits back here. A fresh capture with no working copy gets it from the save's own export
            // (AppModel.finalJPEG), so the tap runs one heavy render, not two.
            if model.isDirty {
                await Self.commit(model: model, artwork: artwork, app: app, context: context,
                                  render: artwork.renderedImageData != nil)
            }
            let preview = wasPending ? Self.flyThumbnail(of: model.output, motionAllowed: motionAllowed) : nil
            let ok = await app.saveToPhotos(artwork, context: context, preview: preview)
            isSaving = false
            if ok && wasPending {
                advancesPendingWalk = true
                dismiss()
            }
        }
    }

    private func redetectCorners() {
        cropShowsResult = false
        suggestedCorners = nil
        Task { await model.redetectCorners() }
    }

    private func panel(for tool: EditTool) -> some View {
        let isCrop = tool == .crop
        let icon: String? = isCrop ? "viewfinder" : nil
        let action: (() -> Void)? = isCrop ? { redetectCorners() } : nil
        let caption = panelCaption(for: tool)
        return PanelCard(title: tool.panelTitle, caption: scrollsPanel ? nil : caption, onDone: { self.tool = nil },
                         accessoryIcon: icon, accessoryLabel: String(localized: "重新自動找四角"), onAccessory: action) {
            // Round 4 (B4): at the usual text sizes every control fits, so nothing scrolls; with accessibility sizes the
            // line and the controls scroll inside the card and the artwork keeps a third of the page.
            if scrollsPanel {
                FittedScroll(cap: panelContentCap) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let caption { PanelCaptionLine(caption: caption) }
                        panelContent(for: tool)
                    }
                    .padding(.top, 4)
                }
            } else {
                panelContent(for: tool)
            }
        }
    }

    private var scrollsPanel: Bool {
        dynamicTypeSize.isAccessibilitySize || (dynamicTypeSize >= .xxLarge && pageSize.height < 640)
    }

    /// See `EditLayout.panelContentCap`: under the stage are the knobs (54 pt) with their names, the card's title row
    /// (44 pt or more) and padding, and the gaps.
    private var panelContentCap: CGFloat {
        let knobs = 54 + 6 + toolNameHeight + 6, card = max(44, panelTitleHeight) + 18
        return EditLayout.panelContentCap(pageHeight: pageSize.height, chrome: knobs + card + 20 + EditLayout.panelGap)
    }

    @ViewBuilder
    private func panelContent(for tool: EditTool) -> some View {
        switch tool {
        case .crop:
            CropPanel(model: model, onTurn: { cropShowsResult = true }, onCorners: { cropShowsResult = false; suggestedCorners = nil })
        case .adjust:
            AdjustPanel(model: model,
                        showsNotes: EditLayout.showsProtectNote(pageHeight: pageSize.height, sideBySide: isSideBySide))
        case .brush:
            BrushPanel(model: model, brushMode: $brushMode, brushSize: $brushSize)
        case .label:
            EmptyView()
        }
    }

    /// Writes the recipe back and re-renders the full-size output if anything changed. A fresh capture has no
    /// full-size render yet (the background export waits while the editor is open), so it gets its one render here.
    /// `render: false` only writes the recipe back (存到手機 on a capture with no working copy: the save's export
    /// stores one; if the save stops early, the commit on disappear still renders because `needsRender` is true).
    static func commit(model: EditModel, artwork: Artwork, app: AppModel, context: ModelContext,
                       render: Bool = true) async {
        guard AppModel.isAlive(artwork) else { return }
        // Keep / save right after opening: let the one-time upright check land first, so the editor's recipe and
        // the stored one agree (rerender / finalJPEG would otherwise pay it on the stored recipe alone).
        await model.autoOrient()
        guard AppModel.isAlive(artwork) else { return }
        if model.isDirty {
            artwork.recipe = model.recipe
            artwork.kind = model.recipe.kind
            // Saved (and synced) together with the new recipe: the stored render is outdated until the render below
            // finishes and sets .done — another device never sees the new recipe with the old render marked done.
            artwork.processingState = .pending
            artwork.touch()
            model.markSaved()
            if render {
                await app.rerender(artwork, context: context)
            } else {
                try? context.save()
            }
        } else if render, app.needsRender(artwork) {
            await app.rerender(artwork, context: context)
        }
    }
}

// MARK: 這張好像收過了 — notice card + peek sheet

/// Gentle reminder under the stage: the kept artwork this capture looks like, with 看一下 / 不要這張.
/// Keeping it anyway is still the one 收進這次 tap.
struct DuplicateNotice: View {
    let existing: Artwork
    let onPeek: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ArtworkImage(artwork: existing)
                .frame(width: 50, height: 58)
                .clipped()
                .padding(3)
                .background(Palette.print)
                .rotationEffect(.degrees(-4))
                .elevation(.printSmall)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("這張好像收過了")
                    .font(.fmSubhead(true))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: existing.duplicateCaption)
                    .font(.fmCaption())
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                // Side by side when they fit; stacked on narrow phones / long English labels. (The pills carry their
                // own 4 pt of tap area above and below, so no extra gap here.)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        peekButton
                        discardButton
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        peekButton
                        discardButton
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)   // + the pills' 4 pt tap margin = 12
        .surfaceCard()
        // .contain so VoiceOver reaches 看一下 and 不要這張 separately.
        .accessibilityElement(children: .contain)
    }

    private var peekButton: some View {
        Button(action: onPeek) { Text("看一下") }
            .buttonStyle(CardPillStyle(look: .filled(Palette.teal)))
    }

    private var discardButton: some View {
        Button(action: onDiscard) { Text("不要這張") }
            .buttonStyle(CardPillStyle(look: .outlined(Palette.red, fill: nil)))
    }
}

/// 看一下: the kept artwork, big, with its placard. 不要這張 hands back to the editor's usual discard question.
struct DuplicatePeekSheet: View {
    let existing: Artwork
    let onDiscard: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                // Round 3 (P1-10): the sheets' rhythm — 22 pt sides, 24 pt between blocks.
                VStack(spacing: 24) {
                    ArtworkImage(artwork: existing)
                        .padding(6)
                        .background(Palette.print)
                        .elevation(.print)
                        .frame(maxHeight: 340)
                    Placard(artwork: existing)
                        .padding(.horizontal, 22)
                    Text("已經在美術館裡了。兩張都想留，就按「收進這次」。")
                        .font(.fmFootnote())
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onDiscard) {
                        Label("不要這張", systemImage: "trash")
                    }
                    .buttonStyle(SecondaryCapsuleStyle(ink: Palette.red))
                    .frame(maxWidth: 220)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
            .background(Palette.surface)
            .fmNavigationTitle(Text("已經收過的作品"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("關閉").font(.fmBody(true)) }
                        .tint(Palette.tealInk)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(Palette.surface)
    }
}

extension Artwork {
    /// “小明 · 2026/03/14” — who and when, for 這張好像收過了.
    var duplicateCaption: String {
        let name = child.map(\.displayName) ?? String(localized: "小畫家")
        return "\(name) · \(AppLanguage.placardDate(capturedAt))"
    }
}

// MARK: Stage pieces

/// A stage pill's button in its corner of the stage: the margin, less the tap area already around the pill.
private struct StagePillPlace: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, EditView.stagePillMargin)
            .padding(.vertical, EditView.stagePillMargin - EditView.stagePillTapSlop)
    }
}

/// Where a two-finger gesture started (zoom, finger centroid and distance).
struct PinchStart {
    var zoom: StageZoom
    var centroid: CGPoint
    var distance: CGFloat
}

/// The print's drop shadow on the stage; left off while zoomed (see `resultStage`).
struct PrintShadow: ViewModifier {
    var enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.elevation(.print)
        } else {
            content
        }
    }
}

/// Brush size outline (white with a dark edge so it shows on any artwork).
struct BrushRing: View {
    var radius: CGFloat

    var body: some View {
        Circle()
            .strokeBorder(Color.black.opacity(0.35), lineWidth: 3.5)
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
            .frame(width: max(6, radius * 2), height: max(6, radius * 2))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct StageChip: View {
    var text: String
    var small = false

    var body: some View { Self.label(text, small: small) }

    /// The chip itself, for the candidates of a ViewThatFits (see RowOrStack).
    static func label(_ text: String, small: Bool = false) -> some View {
        Text(verbatim: text)
            .font(small ? .fmCaption2(true) : .fmFootnote(true))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, small ? 8 : 12)
            .frame(minHeight: small ? 24 : 32)
            .background(Capsule().fill(Palette.chip))
    }
}

/// White split line with a round ‹ › knob.
struct CompareDivider: View {
    var height: CGFloat

    var body: some View {
        ZStack {
            Rectangle().fill(.white).frame(width: 3, height: height).elevation(.overImage)
            Circle().fill(.white).frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color(0x2B2E4A, 0x2B2E4A), lineWidth: 2))
                .overlay(
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Color(0x2B2E4A, 0x2B2E4A))
                )
                .elevation(.overImage)
        }
        .frame(width: 44, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The paper outline in crop mode: yellow marker line with a dark edge so it shows on any table.
struct QuadOutline: View {
    var points: [CGPoint]
    /// A suggestion that is not applied yet (1.2.2: no paper found).
    var dashed = false

    var body: some View {
        let path = Path { p in
            p.addLines(points)
            p.closeSubpath()
        }
        let dash: [CGFloat] = dashed ? [10, 7] : []
        ZStack {
            path.fill(Palette.mark.opacity(dashed ? 0.04 : 0.08))
            path.stroke(Palette.markEdge, style: StrokeStyle(lineWidth: 5.5, lineJoin: .round, dash: dash))
            path.stroke(Palette.mark, style: StrokeStyle(lineWidth: 3, lineJoin: .round, dash: dash))
        }
        .allowsHitTesting(false)
    }
}

struct CornerHandle: View {
    var active = false

    var body: some View {
        Circle()
            .fill(.white)
            .frame(width: active ? 30 : 26, height: active ? 30 : 26)
            .overlay(Circle().strokeBorder(Palette.mark, lineWidth: 5))
            .overlay(Circle().strokeBorder(Palette.markEdge, lineWidth: 1).padding(-1))
            .elevation(.overImage)
            .frame(width: 52, height: 52)
            .contentShape(Circle())
    }
}

/// Magnifier shown while a corner is dragged, so the finger doesn't hide the paper edge.
struct Loupe: View {
    let image: UIImage
    let imageRect: CGRect
    let focus: CGPoint
    let quad: [CGPoint]
    var size: CGFloat = 124
    var zoom: CGFloat = 2.6

    var body: some View {
        let c = CGPoint(x: size / 2, y: size / 2)
        func map(_ p: CGPoint) -> CGPoint { CGPoint(x: c.x + (p.x - focus.x) * zoom, y: c.y + (p.y - focus.y) * zoom) }
        let outline = Path { p in
            p.addLines(quad.map(map))
            p.closeSubpath()
        }
        return ZStack(alignment: .topLeading) {
            Color(0x2B2E4A, 0x14131C)
            Image(uiImage: image)
                .resizable()
                .frame(width: imageRect.width * zoom, height: imageRect.height * zoom)
                .position(map(CGPoint(x: imageRect.midX, y: imageRect.midY)))
            outline.stroke(Palette.markEdge, lineWidth: 4)
            outline.stroke(Palette.mark, lineWidth: 2.2)
            Path { p in
                p.move(to: CGPoint(x: c.x - 11, y: c.y)); p.addLine(to: CGPoint(x: c.x + 11, y: c.y))
                p.move(to: CGPoint(x: c.x, y: c.y - 11)); p.addLine(to: CGPoint(x: c.x, y: c.y + 11))
            }
            .stroke(.white, lineWidth: 1.6)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white, lineWidth: 4))
        .elevation(.floating)
        .accessibilityHidden(true)
    }
}

/// Where the editor's hint line may wrap (UI polish phase 2). Chinese has no spaces, so a line could break inside a
/// word (「…已自動清／掉 3 個小黑點」). Here the line may only break after a clause mark (，、。；：！？) or at a space:
/// a word joiner (U+2060, no width) goes between the other neighbouring characters.
/// - Chinese: the whole line (its phrases are at most about 14 characters, so each still fits on an iPhone SE).
/// - Japanese: only the extras (「小さな黒い点を3個、」「自動で消しました」); the main messages have phrases longer than a
///   line and keep Japanese's usual break-anywhere wrapping.
/// - English: unchanged (it breaks at spaces).
/// The 「 · 」 before an extra keeps its dot on the first line. Numbers are bound by BibiHint (CJKType.bindNumbers);
/// VoiceOver gets the plain line.
enum HintLine {
    enum Language {
        case chinese, japanese, other

        static var current: Language {
            AppLanguage.isChinese ? .chinese : AppLanguage.isJapanese ? .japanese : .other
        }
    }

    static func compose(_ message: String, extras: [String], language: Language) -> String {
        let line: String
        switch language {
        case .chinese:
            line = BibiMotion.joinHint(keepPhrases(message), extras: extras.map(keepPhrases), cjk: true)
        case .japanese:
            line = BibiMotion.joinHint(message, extras: extras.map(keepPhrases), cjk: true)
        case .other:
            return BibiMotion.joinHint(message, extras: extras, cjk: false)
        }
        return line.replacingOccurrences(of: " \u{00B7} ", with: "\u{00A0}\u{00B7} ")
    }

    /// Word joiners between neighbouring characters, except after a clause mark, next to a space, and inside a run of
    /// ASCII (numbers, Latin words: they never break inside anyway).
    static func keepPhrases(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count * 2)
        var previous: Character?
        for c in s {
            if let p = previous, !breaksAround(p), !breaksAround(c), !breaksAfter.contains(p), !(p.isASCII && c.isASCII) {
                out.append(wordJoiner)
            }
            out.append(c)
            previous = c
        }
        return out
    }

    private static let wordJoiner: Character = "\u{2060}"
    /// Full-width ， 、 。 ； ： ！ ？ (escaped, so the string scanner doesn't take them for UI text).
    private static let breaksAfter: Set<Character> = ["\u{FF0C}", "\u{3001}", "\u{3002}", "\u{FF1B}", "\u{FF1A}", "\u{FF01}", "\u{FF1F}"]

    /// Spaces (a break, or a no-break space already) and joiners already there.
    private static func breaksAround(_ c: Character) -> Bool {
        c.isWhitespace || c == wordJoiner
    }
}

extension ProcessingNote {
    /// Hint-line copy for a processing note (catalog keys `processing.note.*`).
    var localizedText: String {
        String(localized: String.LocalizationValue(localizationKey))
    }
}
