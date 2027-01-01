import StoreKit
import SwiftUI
import UIKit

/// The Full Version paywall (sheet). Kind-aware copy, Bibi holding a ticket, StoreKit's localized price.
/// Needs `PurchaseStore` in the environment. Calls `onUnlocked` once when the Full Version becomes unlocked while it is
/// open (purchase, restore, Ask to Buy approval, family sharing), then dismisses itself. See StoreKit/API.md.
struct PaywallView: View {
    let kind: ArtworkKind
    var onUnlocked: @MainActor () -> Void

    @Environment(PurchaseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?
    @State private var messageIsError = false
    @State private var didFinish = false

    init(kind: ArtworkKind, onUnlocked: @escaping @MainActor () -> Void = {}) {
        self.kind = kind
        self.onUnlocked = onUnlocked
    }

    private var isCraft: Bool { kind == .craft }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(title)
                        .font(.fmHero)
                        .tracking(AppLanguage.isChinese ? 0.5 : 0)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    bibi
                    sentenceLines(subtitle)
                        .font(.fmCallout())
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    perks
                    ticket
                    if isUnavailable { unavailableNotice }
                    if let message {
                        ClauseText(message, japaneseClauses: false)
                            .font(.fmFootnote(true))
                            .foregroundStyle(messageIsError ? Palette.warn : Palette.muted)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 4)
                // Clears the 24 pt fade above the buttons when scrolled to the end (T8).
                .padding(.bottom, 28)
                .frame(maxWidth: 520)  // iPad: a readable column, centered
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .background(Palette.surface)
            .safeAreaInset(edge: .bottom) { buttons.frame(maxWidth: 520).frame(maxWidth: .infinity) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { closeGlyph }
                        .accessibilityLabel(PaywallText.close)
                }
            }
            .toolbarBackground(Palette.surface, for: .navigationBar)
        }
        .task {
            if store.product == nil { await store.load() }
            if store.isFullUnlocked { finishUnlocked() }
        }
        .onChange(of: store.isFullUnlocked) { _, unlocked in
            if unlocked { finishUnlocked() }
        }
        .onChange(of: store.isPending) { _, pending in
            if pending { show(PaywallText.pending, error: false) }
        }
    }

    // MARK: Pieces

    /// T8: one layer. iOS 26+ puts the bar button in a glass circle already (a cream disc inside it was a circle in a
    /// circle); iOS 18 has no glass, so it keeps the `surface2` disc.
    @ViewBuilder private var closeGlyph: some View {
        let glyph = Image(systemName: "xmark")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(Palette.ink)
        if #available(iOS 26, *) {
            glyph
        } else {
            glyph
                .frame(width: 36, height: 36)
                .background(Circle().fill(Palette.surface2))
        }
    }

    /// T6: Bibi's line breaks after its first clause when it doesn't fit on one line (「有了完整版，」), and the rest
    /// wraps into even lines (「一整個抽屜的畫」／「也能一次收完～」) instead of leaving two characters alone. English is
    /// unchanged. VoiceOver reads the line as written.
    @ViewBuilder private var bibiLine: some View {
        let line = PaywallText.bibiSays
        if AppLanguage.isCJK {
            ViewThatFits(in: .horizontal) {
                Text(line)
                BalancedLines { Text(CJKType.breakAfterFirstClause(line)) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(line))
        } else {
            Text(line)
        }
    }

    /// T6: a perk that doesn't fit on one line puts its name on the first (「全家共享：」) and the rest on the second, when
    /// the rest then fits; otherwise it wraps as before. (The badge column made the line 12 pt shorter, which left 「用」
    /// alone on a second line.) English is unchanged. Round 4: Chinese then tries its other clauses (iPhone SE:
    /// 「家庭美術館：邀請家人一起收藏，」／「加入的家人也是完整版」).
    private func perkLine(_ text: String) -> some View {
        let named = CJKType.breakAfterFirstClause(text)
        return ViewThatFits(in: .horizontal) {
            Text(text)
            Text(named)
            ForEach(CJKType.clauseBreaks(text).filter { $0 != named }, id: \.self) { Text($0) }
            Text(CJKType.wrapping(text))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
    }

    /// T6: a Chinese / Japanese paragraph of two or three sentences breaks only between sentences (after ； or 。) when
    /// it can — on the fewest lines where every line fits (iPhone SE: 「這張作品還在。」/「…存下或收進來；」/「也可以…」,
    /// not 「收進」/「來」) — otherwise it wraps as usual. English is unchanged; VoiceOver reads the text as written.
    /// Round 4: a Chinese sentence too long for a line then breaks between its clauses (the craft paywall:
    /// 「解鎖完整版就能繼續收勞作，」／「平面畫作每天仍有免費額度。」).
    private func sentenceLines(_ text: String) -> some View {
        let sentences = AppLanguage.isCJK ? Self.sentenceBreaks(text) : []
        let variants = sentences + CJKType.clauseBreaks(text).filter { !sentences.contains($0) }
        return ViewThatFits(in: .horizontal) {
            Text(text)
            ForEach(variants, id: \.self) { Text($0) }
            Text(CJKType.wrapping(text))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(text))
    }

    /// `text` with one line break after each inner ； / 。 in turn, then after all of them.
    private static func sentenceBreaks(_ text: String) -> [String] {
        let marks: Set<Character> = ["\u{FF1B}", "\u{3002}"]
        let cuts = text.indices.filter { marks.contains(text[$0]) && text.index(after: $0) < text.endIndex }
        func broken(at points: [String.Index]) -> String {
            var out = ""
            for i in text.indices {
                out.append(text[i])
                if points.contains(i) { out.append("\n") }
            }
            return out
        }
        var variants = cuts.map { broken(at: [$0]) }
        if cuts.count > 1 { variants.append(broken(at: cuts)) }
        return variants
    }

    private var bibi: some View {
        HStack(alignment: .center, spacing: 10) {
            Group {
                if UIImage(named: "bibi-ticket") != nil {
                    Image("bibi-ticket").resizable().scaledToFit()
                } else {
                    Image(systemName: "ticket.fill")
                        .resizable().scaledToFit()
                        .padding(22)
                        .foregroundStyle(.tint)
                }
            }
            .frame(width: 120, height: 120)
            .accessibilityHidden(true)
            bibiLine
                .font(.fmSubhead(true))
                .foregroundStyle(Palette.bubbleInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 24).padding(.trailing, 14).padding(.vertical, 12)
                .background(SpeechBubble().fill(Palette.card))
                .overlay(SpeechBubble().stroke(Palette.cardLine, lineWidth: Border.hairline))
        }
    }

    private var perks: some View {
        let flat = Perk(symbol: "scribble.variable", tint: Palette.accentBlue,
                        text: PaywallText.perkFlat(QuotaTracker.freeFlatPerDay))
        let craft = Perk(symbol: "cube.fill", tint: Palette.accentRed, text: PaywallText.perkCraft(QuotaTracker.craftFreeTrial))
        // The limit the person just hit comes first.
        let items: [Perk] = (isCraft ? [craft, flat] : [flat, craft]) + [
            Perk(symbol: "icloud.fill", tint: Palette.accentTeal, text: PaywallText.perkICloud),
            Perk(symbol: "house.fill", tint: Palette.accentGold, text: PaywallText.perkFamilyMuseum),
            Perk(symbol: "person.2.fill", tint: Palette.accentGreen, text: PaywallText.perkFamily),
            Perk(symbol: "sparkles", tint: Palette.accentPink, text: PaywallText.perkUpdates),
        ]
        return VStack(alignment: .leading, spacing: 14) {
            Text(PaywallText.perksTitle)
                .font(.fmSubhead(true))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.offset) { _, perk in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    PerkBadge(symbol: perk.symbol, tint: perk.tint)
                    perkLine(perk.text)
                        .font(.fmCallout())
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ticket: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PaywallText.ticketKicker)
                .font(.fmCaption(true))
                .tracking(2)
                .foregroundStyle(Palette.cardMuted)
            HStack(alignment: .firstTextBaseline) {
                Text(PaywallText.productName)
                    .font(.fmTitle)
                    .foregroundStyle(Palette.cardInk)
                Spacer(minLength: 8)
                priceText
                    .font(.fmFigure)
                    .foregroundStyle(Palette.cardInk)
                    .monospacedDigit()
            }
            Line()
                .stroke(Palette.red, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(height: 1)
            Text(PaywallText.oneTime)
                .font(.fmFootnote())
                .foregroundStyle(Palette.cardMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(TicketShape().fill(Palette.card))
        .overlay(TicketShape().stroke(Palette.cardLine, lineWidth: Border.hairline))
        .environment(\.colorScheme, .light)
        // T8: the ticket lifts off the sheet like the app's paper cards. Outside the light look, so it casts a night
        // shadow at night; one composited layer, so only the ticket's outline casts it (not each line of text).
        .compositingGroup()
        .elevation(.card)
        .accessibilityElement(children: .combine)
    }

    /// Price never loaded (offline / product not available): explain it full width under the ticket.
    private var isUnavailable: Bool {
        store.displayPrice == nil && store.hasLoaded && !store.isLoading
    }

    @ViewBuilder private var priceText: some View {
        if let price = store.displayPrice {
            Text(price)
        } else if isUnavailable {
            Text(verbatim: "—").accessibilityHidden(true)
        } else {
            ProgressView().accessibilityLabel(PaywallText.priceLoading)
        }
    }

    private var unavailableNotice: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.warn)
            ClauseText(PaywallText.priceUnavailable, japaneseClauses: false)
                .font(.fmSubhead())
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 4)
            Button { Task { await store.load() } } label: {
                Text(PaywallText.retry)
                    .font(.fmSubhead(true))
                    .foregroundStyle(Palette.tealInk)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .background(Capsule().fill(Palette.tealSoft))
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(Palette.surface2))
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Button(action: buy) {
                Group {
                    if store.isPurchasing {
                        ProgressView()
                    } else if let price = store.displayPrice {
                        Text(PaywallText.unlock(price: price))
                    } else if isUnavailable {
                        Text(PaywallText.purchaseUnavailable)
                    } else {
                        Text(PaywallText.priceLoading)
                    }
                }
            }
            .buttonStyle(store.displayPrice == nil
                         ? PrimaryCapsuleStyle(tint: Palette.surface2, deep: Palette.line, ink: Palette.muted, dimsWhenDisabled: false)
                         : PrimaryCapsuleStyle())
            .disabled(store.displayPrice == nil || store.isPurchasing)

            // T8: the app's second capsule (face, base, 1 pt edge, top light), the same family as 收進這次.
            Button { dismiss() } label: {
                Text(isCraft ? PaywallText.laterCraft : PaywallText.laterFlat)
            }
            .buttonStyle(SecondaryCapsuleStyle(ink: Palette.ink))

            Button(action: restore) {
                Text(PaywallText.restore).underline()
            }
            .font(.fmSubhead(true))
            .foregroundStyle(Palette.muted)
            .disabled(store.isPurchasing)
        }
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Palette.surface.ignoresSafeArea(edges: .bottom))
        .background(alignment: .top) {
            // T8: what scrolls under the buttons fades out over 24 pt (the ticket used to be cut by a hard edge).
            LinearGradient(colors: [Palette.surface.opacity(0), Palette.surface], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
                .offset(y: -24)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Copy

    private var title: String {
        isCraft ? PaywallText.titleCraft : PaywallText.titleFlat(QuotaTracker.freeFlatPerDay)
    }

    private var subtitle: String {
        isCraft ? PaywallText.subtitleCraft(QuotaTracker.craftFreeTrial) : PaywallText.subtitleFlat(QuotaTracker.freeFlatPerDay)
    }

    // MARK: Actions

    private func buy() {
        message = nil
        Task {
            do {
                if try await store.purchaseFull() {
                    finishUnlocked()
                } else if store.isPending {
                    show(PaywallText.pending, error: false)
                }
            } catch {
                show(PaywallText.failed, error: true)
            }
        }
    }

    private func restore() {
        message = nil
        Task {
            do {
                if try await store.restore() {
                    finishUnlocked()
                } else {
                    show(PaywallText.noPurchase, error: false)
                }
            } catch StoreKitError.userCancelled {
                // The person closed the Apple Account sign-in: nothing to say.
            } catch {
                show(PaywallText.failed, error: true)
            }
        }
    }

    private func show(_ text: String, error: Bool) {
        message = text
        messageIsError = error
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    private func finishUnlocked() {
        guard !didFinish else { return }
        didFinish = true
        onUnlocked()
        dismiss()
    }
}

/// Admission-ticket outline: rounded card with a half-circle notch on each side.
private struct TicketShape: Shape {
    func path(in r: CGRect) -> Path {
        let card = Path(roundedRect: r, cornerRadius: Radius.m, style: .continuous)
        let notch: CGFloat = 9
        var holes = Path()
        holes.addEllipse(in: CGRect(x: r.minX - notch, y: r.midY - notch, width: notch * 2, height: notch * 2))
        holes.addEllipse(in: CGRect(x: r.maxX - notch, y: r.midY - notch, width: notch * 2, height: notch * 2))
        return card.subtracting(holes)
    }
}

private struct Line: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        }
    }
}

/// One line of 完整版包含 (T8).
private struct Perk {
    let symbol: String
    let tint: Color
    let text: String
}

/// T8: a perk's icon badge (it used to be an 18 pt dot whose colour meant nothing): a 30 pt circle of the accent at
/// 14 % (22 % at night) with the symbol in the accent, 15 pt semibold — every accent is ≥ 3 : 1 on its own tint.
/// Scales with the perk's text; its centre sits on the first line's middle.
private struct PerkBadge: View {
    let symbol: String
    let tint: Color
    @ScaledMetric(relativeTo: .callout) private var size: CGFloat = 30
    @ScaledMetric(relativeTo: .callout) private var glyph: CGFloat = 15
    /// The middle of a 16 pt line is about 5.5 pt above its baseline.
    @ScaledMetric(relativeTo: .callout) private var lift: CGFloat = 5.5
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let lift = lift
        Image(systemName: symbol)
            .font(.system(size: glyph, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(tint.opacity(scheme == .dark ? 0.22 : 0.14)))
            .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + lift }
            .accessibilityHidden(true)
    }
}

/// T6: wraps one text at the narrowest width that still takes as many lines as it would at the full width, so its
/// lines come out about even. A text that fits on its lines as it is keeps its own width.
private struct BalancedLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let width = balancedWidth(text, available: proposal.width)
        return CGSize(width: width, height: text.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    private func balancedWidth(_ text: LayoutSubview, available: CGFloat?) -> CGFloat {
        let ideal = text.sizeThatFits(.unspecified).width
        guard let available, available.isFinite, ideal > available else { return ideal }
        let lines = text.sizeThatFits(ProposedViewSize(width: available, height: nil)).height
        var lo: CGFloat = 0, hi = available
        for _ in 0..<12 {
            let mid = (lo + hi) / 2
            if text.sizeThatFits(ProposedViewSize(width: mid, height: nil)).height <= lines + 0.5 { hi = mid } else { lo = mid }
        }
        return min(available, hi.rounded(.up))
    }
}

/// Paywall copy from `Paywall.xcstrings` (zh-Hant source, en). Keys are `paywall.*`.
enum PaywallText {
    private static func text(_ value: String.LocalizationValue) -> String {
        String(localized: value, table: "Paywall")
    }

    static func titleFlat(_ n: Int) -> String { text("paywall.title.flat \(n)") }
    static var titleCraft: String { text("paywall.title.craft") }
    static func subtitleFlat(_ n: Int) -> String { text("paywall.subtitle.flat \(n)") }
    static func subtitleCraft(_ n: Int) -> String { text("paywall.subtitle.craft \(n)") }
    static var bibiSays: String { text("paywall.bibi") }
    static var perksTitle: String { text("paywall.perks.title") }
    static func perkFlat(_ n: Int) -> String { text("paywall.perk.flat \(n)") }
    static func perkCraft(_ n: Int) -> String { text("paywall.perk.craft \(n)") }
    static var perkICloud: String { text("paywall.perk.icloud") }
    static var perkFamily: String { text("paywall.perk.family") }
    static var perkFamilyMuseum: String { text("paywall.perk.familyMuseum") }
    static var perkUpdates: String { text("paywall.perk.updates") }
    static var ticketKicker: String { text("paywall.ticketKicker") }
    static var productName: String { text("paywall.productName") }
    static var oneTime: String { text("paywall.oneTime") }
    static func unlock(price: String) -> String { text("paywall.unlock \(price)") }
    static var laterFlat: String { text("paywall.later.flat") }
    static var laterCraft: String { text("paywall.later.craft") }
    static var restore: String { text("paywall.restore") }
    static var close: String { text("paywall.close") }
    static var priceLoading: String { text("paywall.priceLoading") }
    static var priceUnavailable: String { text("paywall.priceUnavailable") }
    static var retry: String { text("paywall.retry") }
    static var pending: String { text("paywall.pending") }
    static var failed: String { text("paywall.failed") }
    static var noPurchase: String { text("paywall.noPurchase") }
    static var restored: String { text("paywall.restored") }
    static var purchaseUnavailable: String { text("paywall.purchaseUnavailable") }
}

#Preview("Flat") {
    PaywallView(kind: .flat).environment(PurchaseStore())
}

#Preview("Craft") {
    PaywallView(kind: .craft).environment(PurchaseStore())
}
