import SwiftUI

/// 1.5 自動判斷畫作／勞作: what the automatic check did in this editor.
struct KindAdvice: Equatable {
    enum Mode: Equatable {
        /// Depth was sure, so the editor switched by itself: 「看起來是立體勞作，已切換成「勞作」」 + 改回.
        case switched
        /// Not sure enough to switch (or no depth): 「這張像是立體勞作嗎？」 + 改成… / 保持…
        case suggested
    }

    var mode: Mode
    /// The kind before the switch (switched) / the current kind (suggested).
    var from: ArtworkKind
    var to: ArtworkKind

    /// 收進這次 / 存到手機 count the kind on screen, so an automatic switch must have been seen first. Until its card has
    /// appeared (a tool panel opened in the first moment hides it, or it is just about to appear), a tap on either
    /// only brings the card up — which then starts its hold — instead of counting the switched kind unseen.
    static func keepWaitsForCard(_ advice: KindAdvice?, seen: Bool) -> Bool {
        advice?.mode == .switched && !seen
    }
}

/// Takes the hint line's place under the stage (like 這張好像收過了) until the parent answers, switches the kind by
/// hand, or leaves the editor. The kind switch at the top always shows the current kind as well.
struct KindAdviceBanner: View {
    let advice: KindAdvice
    /// 「勞作免費試用剩 N 次」 when the card is about 勞作 in the free version (a switch to it, or the question), so a
    /// trial is never spent unseen and the parent answers knowing what keeping it as 勞作 uses.
    var quotaNote: String?
    /// switched: back to `from`.
    let onUndo: () -> Void
    /// suggested: switch to `to`.
    let onAccept: () -> Void
    /// suggested: keep the current kind.
    let onDismiss: () -> Void
    /// 1.6: the first time the card shows for this answer, its icon turns into bibi-think for a moment (ThinkingKindIcon).
    var playsIntro = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ThinkingKindIcon(to: advice.to, playsIntro: playsIntro)
            VStack(alignment: .leading, spacing: 3) {
                title
                    .font(.fmSubhead(true))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let quotaNote {
                    Text(verbatim: quotaNote)
                        .font(.fmCaption())
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Side by side when they fit; stacked on narrow phones / long English labels. (The pills carry their
                // own 4 pt of tap area above and below, so no extra gap here.)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { buttons }
                    VStack(alignment: .leading, spacing: 0) { buttons }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)   // + the pills' 4 pt tap margin = 12
        .surfaceCard()
        .accessibilityElement(children: .contain)
    }

    /// Round 4: on two lines it breaks after its comma (iPhone SE left 「作」」 alone).
    private var title: ClauseText {
        switch (advice.mode, advice.to) {
        case (.switched, .craft): ClauseText(key: "看起來是立體勞作，已切換成「勞作」")
        case (.switched, .flat): ClauseText(key: "看起來是平面畫作，已切換成「畫作」")
        case (.suggested, .craft): ClauseText(key: "這張像是立體勞作嗎？")
        case (.suggested, .flat): ClauseText(key: "這張像是平面畫作嗎？")
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch advice.mode {
        case .switched:
            filled(advice.from == .flat ? Text("改回畫作") : Text("改回勞作"), action: onUndo)
        case .suggested:
            filled(advice.to == .craft ? Text("改成勞作") : Text("改成畫作"), action: onAccept)
            outlined(advice.from == .flat ? Text("保持畫作") : Text("保持勞作"), action: onDismiss)
        }
    }

    private func filled(_ label: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) { label }
            .buttonStyle(CardPillStyle(look: .filled(Palette.teal)))
    }

    private func outlined(_ label: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) { label }
            .buttonStyle(CardPillStyle(look: .outlined(Palette.tealInk)))
    }
}

extension View {
    /// The pills on cards (CardPillStyle: KindAdviceBanner, 這張好像收過了, the sticky note, 備份提醒) and on the editor
    /// stage (StagePill) look 36 pt tall but take taps over 44 pt, the HIG minimum: 4 pt more above and below, part of
    /// the button.
    func hintCardTapArea() -> some View {
        self.padding(.vertical, CardPillStyle.tapSlop).contentShape(Rectangle())
    }
}

/// 1.5 測試工具 (TestFlight / Debug only, Diagnostics): the numbers behind the automatic check, for the owner's
/// real-device test round. Tap to fold it. fix/kind-realdata: how the photo was taken (the camera's record: which
/// constituent camera, zoom, depth, focus) and 「匯出原始照片（含深度）」.
struct KindDiagnosticsCard: View {
    let suggestion: KindSuggestion?
    /// Size of the stored original (depth adds to it).
    let originalBytes: Int
    let current: ArtworkKind
    /// The camera's record of this photo (TestFlight capture log); nil for imports and photos taken without the tools.
    var capture: CaptureRecord? = nil
    /// Shares the original photo + a JSON (nil: no button).
    var onExport: (() -> Void)? = nil
    var exporting = false
    @State private var folded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: header)
            if !folded {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                }
                if let onExport {
                    Button(action: onExport) {
                        HStack(spacing: 6) {
                            if exporting {
                                ProgressView().controlSize(.mini).tint(.white)
                            } else {
                                Image(systemName: "square.and.arrow.up")
                            }
                            Text("匯出原始照片（含深度）")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.vertical, 6)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(exporting)
                }
            }
        }
        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
        .foregroundStyle(Color.white)
        .lineLimit(3)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous).fill(Color.black.opacity(0.72)))
        .contentShape(Rectangle())
        .onTapGesture { folded.toggle() }
    }

    private var header: String {
        let mb = String(format: "%.2f MB", Double(originalBytes) / 1_048_576)
        let verdict = suggestion?.verdict ?? "→ (checking…)"
        return "TEST · original \(mb) · now \(current.rawValue) \(verdict)"
    }

    private var lines: [String] {
        var out: [String] = []
        if let capture { out.append(capture.summary) }
        out += suggestion?.scores.lines ?? []
        return out
    }
}
