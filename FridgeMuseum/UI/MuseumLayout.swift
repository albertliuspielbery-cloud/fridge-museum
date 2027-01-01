import SwiftUI
import UIKit

/// 美術館的顯示方式：大圖（一行一件，像逛展覽）、標準（兩欄掛畫，預設）、小圖（密密的縮圖，快速找作品）.
/// The layout numbers are pure functions so they can be unit-tested (MuseumLayoutTests).
enum MuseumViewMode: String, CaseIterable, Identifiable, Sendable {
    case standard, small, large

    var id: String { rawValue }

    /// UserDefaults key (@AppStorage in MuseumView). The raw values above are the stored contract: don't rename them.
    static let storageKey = "museumViewMode"

    /// The stored value, or 標準 when nothing (or something unknown) is stored.
    init(stored raw: String?) {
        self = raw.flatMap(Self.init(rawValue:)) ?? .standard
    }

    /// Menu order: biggest prints first.
    static let menuOrder: [MuseumViewMode] = [.large, .standard, .small]
    /// Smallest prints first (pinch in → left, pinch out → right).
    static let byDensity: [MuseumViewMode] = [.small, .standard, .large]

    var title: String {
        switch self {
        case .standard: String(localized: "標準")
        case .small: String(localized: "小圖")
        case .large: String(localized: "大圖")
        }
    }

    var systemImage: String {
        switch self {
        case .standard: "square.grid.2x2"
        case .small: "square.grid.3x3"
        case .large: "rectangle.portrait"
        }
    }

    /// Grid columns for a content width in points (iPhone portrait is 375–440 pt).
    /// iPad (1.4.0): 600 pt and up is an iPad (or a wide Split View pane), 1000 pt and up an iPad in landscape.
    func columns(forWidth width: CGFloat) -> Int {
        switch self {
        case .standard: return width >= 1000 ? 4 : width >= 600 ? 3 : 2
        case .large: return width >= 1000 ? 3 : width >= 600 ? 2 : 1
        case .small:
            if width >= 1000 { return 8 }
            if width >= 600 { return 6 }
            return width >= 428 ? 5 : 4
        }
    }

    /// From this width (iPad, a wide Split View pane) the wall gets exhibition spacing: more air between prints and
    /// around the wall (UI polish phase 2). iPhone and narrow windows keep the phone spacing.
    static let wideWallWidth: CGFloat = 760

    static func isWide(_ width: CGFloat) -> Bool { width >= wideWallWidth }

    /// Space between columns (4-pt grid; 小圖 stays tight).
    func columnSpacing(forWidth width: CGFloat) -> CGFloat {
        let wide = Self.isWide(width)
        switch self {
        case .standard: return wide ? 28 : 12
        case .small: return 5
        case .large: return wide ? 36 : 24
        }
    }

    /// Space between rows.
    func rowSpacing(forWidth width: CGFloat) -> CGFloat {
        let wide = Self.isWide(width)
        switch self {
        case .standard: return wide ? 44 : 24
        case .small: return 5
        case .large: return wide ? 56 : 40
        }
    }

    /// Side padding of the grid. On the phone a tilted print's corners reach 2–3 pt further out, about to the gutter
    /// (round 4: 18 / 20 instead of 22 / 26, and 12 pt between two prints — the prints are 7 / 12 pt wider).
    func horizontalPadding(forWidth width: CGFloat) -> CGFloat {
        let wide = Self.isWide(width)
        switch self {
        case .standard: return wide ? 40 : Metrics.gutter + 2
        case .small: return Metrics.gutter
        case .large: return wide ? 48 : Metrics.gutter + 4
        }
    }

    /// The wall's left / right inset for everything above and between the grids — the children's pills, the filter
    /// chips and notices (round 3, P1-7): on a wide wall (≥ 760 pt, not 小圖) the grid's own side padding (40 標準, 48
    /// 大圖), so they all start on the prints' left edge; otherwise the page's gutter, under the bar's back button (round
    /// 4). Split View below 760 pt switches everything back together (the same `isWide`).
    func wallInset(forWidth width: CGFloat) -> CGFloat {
        Self.isWide(width) && self != .small ? horizontalPadding(forWidth: width) : Metrics.gutter
    }

    /// The section titles' left inset: on the phone the marker under a title reaches 3 pt past its text, so the stroke
    /// starts on the pills' and chips' edge. 小圖's titles are plain text on the tiles' edge.
    func titleInset(forWidth width: CGFloat) -> CGFloat {
        Self.isWide(width) || self == .small ? wallInset(forWidth: width) : Metrics.gutter + 3
    }

    // MARK: The top of the wall (UI round 4, B1)

    /// Above and below the children's 44 pt pills (their shadow, and the navigation bar's fade).
    static let headerRowPadding: CGFloat = 4
    /// Between the children's row and the chips' row (44 pt around 36 pt chips): 8 pt to the eye. Accessibility text sizes
    /// fill the chips' 44 pt, so the rows need some of their own (`headerRowSpacingBig`).
    static let headerRowSpacing: CGFloat = 0
    static let headerRowSpacingBig: CGFloat = 8
    /// iPad: the chips share the children's row when they get at least this much of it (about 排序 to 學期).
    static let minFilterWidth: CGFloat = 420

    /// Above a section: the first sits close under the chips, the others stand apart from the prints above them (more
    /// than the rows of one section do).
    func sectionSpacing(isFirst: Bool, forWidth width: CGFloat) -> CGFloat {
        let wide = Self.isWide(width)
        switch self {
        case .small: return isFirst ? 8 : 20
        case .standard: return isFirst ? (wide ? 24 : 16) : (wide ? 52 : 32)
        case .large: return isFirst ? (wide ? 24 : 16) : (wide ? 64 : 48)
        }
    }

    /// From a section's title to its prints: a magnet reaches 16 pt above its print.
    func titleSpacing(forWidth width: CGFloat) -> CGFloat {
        if self == .small { return 8 }
        return Self.isWide(width) ? 26 : 20
    }

    /// Where the first section's prints start, below the navigation bar, when the title takes one line.
    /// `titleHeight`: the title row (24 pt type: about 28 pt).
    func firstPrintTop(forWidth width: CGFloat, titleHeight: CGFloat = 28) -> CGFloat {
        let children = Self.headerRowPadding * 2 + 44
        let chips: CGFloat = Self.headerRowSpacing + 44
        return children + chips + sectionSpacing(isFirst: true, forWidth: width) + titleHeight + titleSpacing(forWidth: width)
    }

    /// A child's name on a pill: a very long one ends in “…” (VoiceOver still reads all of it).
    static func pillName(_ name: String, limit: Int = 14) -> String {
        name.count > limit ? String(name.prefix(limit - 1)) + "…" : name
    }

    /// The 選取 checkmark, sized to the tile.
    var selectionMarkSize: CGFloat {
        switch self {
        case .standard: 26
        case .small: 20
        case .large: 30
        }
    }

    /// Width of one tile for a container width.
    func tileWidth(containerWidth: CGFloat) -> CGFloat {
        let n = CGFloat(columns(forWidth: containerWidth))
        let w = containerWidth - horizontalPadding(forWidth: containerWidth) * 2
            - columnSpacing(forWidth: containerWidth) * (n - 1)
        return max(0, w / n)
    }

    /// After a pinch on the grid: pinch in (scale < 1) → smaller prints, pinch out → bigger. One step per gesture;
    /// small wobbles don't change anything.
    func afterPinch(scale: CGFloat) -> MuseumViewMode {
        let order = Self.byDensity
        guard let i = order.firstIndex(of: self) else { return self }
        if scale < 0.8 { return order[max(0, i - 1)] }
        if scale > 1.25 { return order[min(order.count - 1, i + 1)] }
        return self
    }

    /// Long edge (pixels) to decode for a 大圖 print `widthPoints` wide: enough for the screen, never more than the
    /// 2400 px rendered image. 0 when the width isn't known yet.
    static func largePixelSize(widthPoints: CGFloat, aspect: CGFloat, scale: CGFloat) -> Int {
        guard widthPoints > 0, scale > 0 else { return 0 }
        let a = aspect > 0 ? aspect : 0.75
        let longEdgePoints = a >= 1 ? widthPoints : widthPoints / a
        return min(2400, Int((longEdgePoints * scale).rounded(.up)))
    }

    /// Long edge (pixels) for one page of the full-screen viewer: the screen's long edge, capped at 2400.
    static func viewerPixelSize(for size: CGSize, scale: CGFloat) -> Int {
        let longEdge = max(size.width, size.height) * max(scale, 1)
        guard longEdge > 0 else { return 0 }
        return min(2400, Int(longEdge.rounded(.up)))
    }
}

// MARK: Bigger decodes (大圖 prints, full-screen viewer)

/// Decodes `renderedImageData` (2400 px) downsampled to the size it is shown at, off the main actor (ImageIO
/// subsamples, the full bitmap is never decoded). A small cost-limited cache so scrolling back is instant, but only a
/// handful of big bitmaps ever stay in memory (4 GB phones); NSCache also drops them under memory pressure.
@MainActor
final class MuseumImageLoader {
    static let shared = MuseumImageLoader()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.totalCostLimit = 48 * 1024 * 1024
    }

    private func key(_ artwork: Artwork, _ maxPixel: Int) -> NSString {
        "\(artwork.id.uuidString)-\(artwork.renderVersion)-\(maxPixel)" as NSString
    }

    func cached(_ artwork: Artwork, maxPixel: Int) -> UIImage? {
        cache.object(forKey: key(artwork, maxPixel))
    }

    func image(for artwork: Artwork, maxPixel: Int) async -> UIImage? {
        guard maxPixel > 0, AppModel.isAlive(artwork) else { return nil }
        let k = key(artwork, maxPixel)
        if let img = cache.object(forKey: k) { return img }
        guard let data = artwork.renderedImageData ?? artwork.thumbnailData else { return nil }
        let decoded = await Task.detached(priority: .userInitiated) {
            ImageMetadata.uprightThumbnail(of: data, maxPixelSize: maxPixel).map { RenderedImage(cgImage: $0) }
        }.value
        guard let decoded else { return nil }
        let img = UIImage(cgImage: decoded.cgImage)
        cache.setObject(img, forKey: k, cost: decoded.width * decoded.height * 4)
        return img
    }

    /// Drop the big bitmaps (the full-screen viewer closed).
    func trim() {
        cache.removeAllObjects()
    }
}

// MARK: 小圖

/// 小圖: a square thumbnail only — a tiny ⭐ and the child's colour dot, no placard. Uses the ≤ 480 px thumbnail.
struct MuseumSmallTile: View {
    let artwork: Artwork
    var processing = false
    var showChild = true

    var body: some View {
        let image = ThumbnailCache.shared.image(for: artwork)
        Rectangle()
            .fill(Palette.surface2)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if artwork.processingState == .failed {
                    Image(systemName: "exclamationmark.triangle").font(.caption).foregroundStyle(Palette.red)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .padding(2.5)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.print))
            .elevation(.printSmall)
            .overlay(alignment: .bottomLeading) {
                if showChild, let c = artwork.child {
                    Circle().fill(Color(hex: c.avatarColorHex))
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                        .padding(6)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 2) {
                    if processing { ProgressView().controlSize(.mini) }
                    if artwork.isFavorite {
                        FavoriteBadge(size: 8)
                    }
                }
                .padding(5)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(artwork.placardTitle), \(artwork.placardArtist), \(artwork.kind.title)"))
            .accessibilityAddTraits(.isImage)
    }
}

/// Where a horizontal row is scrolled to, as far as its faded edges care (MuseumView's FadingHScroll).
struct HScrollEnds: Equatable, Sendable {
    /// Something is hidden past the leading edge.
    var scrolled = false
    /// The end of the content has come into view.
    var atEnd = false

    init() {}

    init(offset: CGFloat, width: CGFloat, contentWidth: CGFloat) {
        scrolled = offset > 1
        atEnd = offset + width >= contentWidth - 1
    }
}

/// Semester header for 小圖: one line, so more thumbnails fit on screen.
struct CompactSectionHeader: View {
    var title: String
    var subtitle: String?
    var count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: title)
                .font(.fmHeadlineD)
                .foregroundStyle(Palette.title)
                .lineLimit(1)
            if let subtitle {
                Text(verbatim: subtitle).font(.fmCaption()).foregroundStyle(Palette.muted).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text("\(count) 件").font(.fmCaption(true)).foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: 大圖

/// 大圖: one print across the width, its placard beneath (title, child · age, semester, 孩子說). The thumbnail shows
/// first; a sharper decode sized to the print replaces it while it is on screen and is released when it scrolls off.
struct MuseumLargeTile: View {
    let artwork: Artwork
    var processing = false
    /// Long edge to decode (MuseumViewMode.largePixelSize); 0 = keep the thumbnail.
    var pixelSize: Int = 0

    @State private var sharp: UIImage?
    /// 學期制度 (Settings): read in `body`, so the placard's term line follows a change.
    @AppStorage(SchoolCalendar.storageKey) private var schoolCalendar = SchoolCalendar.taiwan.rawValue

    private var snippet: String? {
        let note = artwork.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = note.isEmpty ? artwork.voiceTranscript.trimmingCharacters(in: .whitespacesAndNewlines) : note
        return text.isEmpty ? nil : text
    }

    private var lines: [String] {
        var out = [artwork.placardArtist, artwork.placardTerm]
        if let snippet { out.append(String(localized: "孩子說：「\(snippet)」")) }
        return out
    }

    var body: some View {
        let _ = schoolCalendar
        VStack(alignment: .leading, spacing: 18) {
            HungPrint(id: artwork.id, tilt: 0.8, tape: TapeStyle.pick(artwork.id), padding: 10) {
                Group {
                    if let sharp {
                        Image(uiImage: sharp).resizable().scaledToFit()
                    } else {
                        ArtworkImage(artwork: artwork)
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(artwork.aspectRatio, contentMode: .fit)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 6) {
                    if processing { ProgressView().controlSize(.small) }
                    if artwork.isFavorite {
                        FavoriteBadge(size: 16)
                    }
                }
                .padding(12)
            }
            Placard(title: artwork.placardTitle, lines: lines)
                .padding(.horizontal, 4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: accessibilityText))
        .task(id: "\(artwork.renderVersion)-\(pixelSize)") {
            guard pixelSize > 0 else { return }
            if let hit = MuseumImageLoader.shared.cached(artwork, maxPixel: pixelSize) {
                sharp = hit
                return
            }
            // Skip prints that are only flicked past.
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let img = await MuseumImageLoader.shared.image(for: artwork, maxPixel: pixelSize)
            if !Task.isCancelled { sharp = img }
        }
        .onDisappear { sharp = nil }
    }

    private var accessibilityText: String {
        var parts = [artwork.placardTitle, artwork.placardArtist, artwork.placardTerm, artwork.kind.title]
        if let snippet { parts.append(snippet) }
        return parts.joined(separator: ", ")
    }
}

/// 全螢幕看 — sits on a 大圖 print (outside the tile's own button, so both stay tappable).
/// Round 3 (P2-6): a cream disc with an ink glyph, a 1 pt edge and a small shadow — the favourite star's family (the
/// grey disc of black at 40 % looked dirty on white paper). 36 pt to the eye, 44 pt to the finger.
struct FullScreenButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.ink)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Palette.surface.opacity(0.92)))
                .overlay(Circle().strokeBorder(Palette.line, lineWidth: Border.hairline))
                .elevation(.raised)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(Text("全螢幕看"))
    }
}

/// Pinch on the museum wall (switch 大圖 / 標準 / 小圖). A UIPinchGestureRecognizer that never cancels touches and
/// recognizes simultaneously with everything, so the ScrollView keeps scrolling and the prints keep their taps.
struct WallPinchGesture: UIGestureRecognizerRepresentable {
    /// Called once when the pinch ends, with its final scale (< 1 pinch in, > 1 pinch out).
    let onEnded: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let recognizer = UIPinchGestureRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        if recognizer.state == .ended { onEnded(recognizer.scale) }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
