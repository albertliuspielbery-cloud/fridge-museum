import CoreGraphics
import Foundation
import Testing
@testable import FridgeMuseum

/// 美術館 view modes (大圖 / 標準 / 小圖): columns, persistence and pinch steps (MuseumLayout.swift).
struct MuseumLayoutTests {
    @Test func columnsOnPhones() {
        for width: CGFloat in [375, 390, 393, 402] {
            #expect(MuseumViewMode.standard.columns(forWidth: width) == 2)
            #expect(MuseumViewMode.small.columns(forWidth: width) == 4)
            #expect(MuseumViewMode.large.columns(forWidth: width) == 1)
        }
        // Plus / Pro Max widths get a fifth 小圖 column; the other modes stay the same.
        for width: CGFloat in [428, 430, 440] {
            #expect(MuseumViewMode.small.columns(forWidth: width) == 5)
            #expect(MuseumViewMode.standard.columns(forWidth: width) == 2)
            #expect(MuseumViewMode.large.columns(forWidth: width) == 1)
        }
        // Before the width is measured (0) the phone layout is used.
        #expect(MuseumViewMode.small.columns(forWidth: 0) == 4)
        #expect(MuseumViewMode.standard.columns(forWidth: 0) == 2)
    }

    @Test func wideScreensGetMoreColumns() {
        #expect(MuseumViewMode.small.columns(forWidth: 700) == 6)
        #expect(MuseumViewMode.standard.columns(forWidth: 700) == 3)
        #expect(MuseumViewMode.large.columns(forWidth: 700) == 2)
        // iPad landscape (1.4.0)
        #expect(MuseumViewMode.small.columns(forWidth: 1180) == 8)
        #expect(MuseumViewMode.standard.columns(forWidth: 1180) == 4)
        #expect(MuseumViewMode.large.columns(forWidth: 1180) == 3)
    }

    @Test func smallerModesAreDenser() {
        for width: CGFloat in [375, 430, 700] {
            let small = MuseumViewMode.small.columns(forWidth: width)
            let standard = MuseumViewMode.standard.columns(forWidth: width)
            let large = MuseumViewMode.large.columns(forWidth: width)
            #expect(small > standard && standard > large)
            #expect(MuseumViewMode.small.tileWidth(containerWidth: width) < MuseumViewMode.standard.tileWidth(containerWidth: width))
            #expect(MuseumViewMode.standard.tileWidth(containerWidth: width) < MuseumViewMode.large.tileWidth(containerWidth: width))
        }
        #expect(MuseumViewMode.small.tileWidth(containerWidth: 0) == 0)
    }

    @Test func phoneSpacingIsOnTheGrid() {
        // UI polish phase 2: 標準 16 / 24 (was 18 / 28), 大圖 24 / 40 unchanged; 小圖 stays tight. Round 4 (the approved
        // mock): 標準 12 between two prints, and the wall's sides 18 / 20 (were 22 / 26).
        for width: CGFloat in [0, 375, 402, 440, 700] {
            #expect(MuseumViewMode.standard.columnSpacing(forWidth: width) == 12)
            #expect(MuseumViewMode.standard.rowSpacing(forWidth: width) == 24)
            #expect(MuseumViewMode.large.columnSpacing(forWidth: width) == 24)
            #expect(MuseumViewMode.large.rowSpacing(forWidth: width) == 40)
            #expect(MuseumViewMode.small.columnSpacing(forWidth: width) == 5)
            #expect(MuseumViewMode.standard.horizontalPadding(forWidth: width) == 18)
            #expect(MuseumViewMode.large.horizontalPadding(forWidth: width) == 20)
        }
        for mode in [MuseumViewMode.standard, .large] {
            #expect(mode.columnSpacing(forWidth: 402).truncatingRemainder(dividingBy: 4) == 0)
            #expect(mode.rowSpacing(forWidth: 402).truncatingRemainder(dividingBy: 4) == 0)
        }
    }

    @Test func wideWallsGetExhibitionSpacing() {
        // iPad (≥ 760 pt): more air between prints and around the wall; columns don't change.
        #expect(!MuseumViewMode.isWide(759) && MuseumViewMode.isWide(760))
        for width: CGFloat in [760, 820, 1032, 1180] {
            #expect(MuseumViewMode.standard.columnSpacing(forWidth: width) == 28)
            #expect(MuseumViewMode.standard.rowSpacing(forWidth: width) == 44)
            #expect(MuseumViewMode.standard.horizontalPadding(forWidth: width) == 40)
            #expect(MuseumViewMode.large.columnSpacing(forWidth: width) == 36)
            #expect(MuseumViewMode.large.rowSpacing(forWidth: width) == 56)
            #expect(MuseumViewMode.large.horizontalPadding(forWidth: width) == 48)
            #expect(MuseumViewMode.small.columnSpacing(forWidth: width) == 5)
            #expect(MuseumViewMode.small.horizontalPadding(forWidth: width) == 16)
        }
        #expect(MuseumViewMode.standard.columns(forWidth: 1032) == 4)
        // A 13-inch iPad in portrait (1032 pt): four 標準 prints of (1032 − 80 − 84) / 4 = 217 pt.
        #expect(MuseumViewMode.standard.tileWidth(containerWidth: 1032) == 217)
        // Split View at 700 pt keeps the phone spacing: (700 − 36 − 24) / 3 = 213⅓.
        #expect(abs(MuseumViewMode.standard.tileWidth(containerWidth: 700) - 640 / 3) < 0.01)
    }

    @Test func storedValueRoundTrips() {
        for mode in MuseumViewMode.allCases {
            #expect(MuseumViewMode(stored: mode.rawValue) == mode)
        }
        // Stored contract: renaming these would reset everyone's choice.
        #expect(MuseumViewMode.storageKey == "museumViewMode")
        #expect(MuseumViewMode.allCases.map(\.rawValue).sorted() == ["large", "small", "standard"])
    }

    @Test func unknownOrMissingValueFallsBackToStandard() {
        #expect(MuseumViewMode(stored: nil) == .standard)
        #expect(MuseumViewMode(stored: "") == .standard)
        #expect(MuseumViewMode(stored: "huge") == .standard)
    }

    @Test func persistsThroughUserDefaults() throws {
        let suite = "MuseumLayoutTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(MuseumViewMode(stored: defaults.string(forKey: MuseumViewMode.storageKey)) == .standard)
        defaults.set(MuseumViewMode.small.rawValue, forKey: MuseumViewMode.storageKey)
        #expect(MuseumViewMode(stored: defaults.string(forKey: MuseumViewMode.storageKey)) == .small)
    }

    @Test func pinchStepsOneModeAtATime() {
        #expect(MuseumViewMode.standard.afterPinch(scale: 0.6) == .small)
        #expect(MuseumViewMode.standard.afterPinch(scale: 1.6) == .large)
        #expect(MuseumViewMode.large.afterPinch(scale: 0.5) == .standard)
        #expect(MuseumViewMode.small.afterPinch(scale: 2.0) == .standard)
        // Already at the end.
        #expect(MuseumViewMode.small.afterPinch(scale: 0.3) == .small)
        #expect(MuseumViewMode.large.afterPinch(scale: 3.0) == .large)
        // Small wobbles don't switch.
        #expect(MuseumViewMode.standard.afterPinch(scale: 0.9) == .standard)
        #expect(MuseumViewMode.standard.afterPinch(scale: 1.1) == .standard)
    }

    @Test func menuListsEveryModeOnce() {
        #expect(Set(MuseumViewMode.menuOrder) == Set(MuseumViewMode.allCases))
        #expect(MuseumViewMode.menuOrder.count == MuseumViewMode.allCases.count)
        #expect(MuseumViewMode.byDensity == [.small, .standard, .large])
    }

    @Test func largeDecodeSizeFitsTheScreenAndNeverExceedsTheRender() {
        // 1:2 portrait, 340 pt wide on a 3× phone: long edge = 340 / 0.5 × 3 = 2040 px.
        #expect(MuseumViewMode.largePixelSize(widthPoints: 340, aspect: 0.5, scale: 3) == 2040)
        // Landscape: the width is the long edge.
        #expect(MuseumViewMode.largePixelSize(widthPoints: 340, aspect: 1.5, scale: 3) == 1020)
        // Very tall works are capped at the 2400 px render.
        #expect(MuseumViewMode.largePixelSize(widthPoints: 400, aspect: 0.3, scale: 3) == 2400)
        // Unknown width → nothing to decode yet; unknown aspect → 3:4.
        #expect(MuseumViewMode.largePixelSize(widthPoints: 0, aspect: 0.75, scale: 3) == 0)
        #expect(MuseumViewMode.largePixelSize(widthPoints: 300, aspect: 0, scale: 2) == 800)
    }

    @Test func wallInsetLinesUpWithThePrints() {
        // Round 3 (P1-7): the children, chips and titles start where the grid starts on a wide wall…
        for width: CGFloat in [820, 1024, 1180] {
            for mode in MuseumViewMode.allCases {
                #expect(mode.wallInset(forWidth: width) == mode.horizontalPadding(forWidth: width))
                #expect(mode.titleInset(forWidth: width) == mode.wallInset(forWidth: width))
            }
        }
        #expect(MuseumViewMode.standard.wallInset(forWidth: 1024) == 40)
        #expect(MuseumViewMode.large.wallInset(forWidth: 1024) == 48)
        #expect(MuseumViewMode.small.wallInset(forWidth: 1024) == 16)
        // …and everything goes back to the phone's gutter together below 760 pt (iPhone, narrow Split View): the titles'
        // marker (3 pt past the text) starts there too, and the prints 2–4 pt further in (a tilted corner reaches out).
        for width: CGFloat in [0, 375, 402, 700, 759] {
            for mode in MuseumViewMode.allCases {
                #expect(mode.wallInset(forWidth: width) == 16)
                #expect(mode.titleInset(forWidth: width) == (mode == .small ? 16 : 19))
                #expect((16...20).contains(mode.horizontalPadding(forWidth: width)))
            }
        }
    }

    @Test func phonePrintsFillTheirColumns() {
        // UI round 4, as in the approved mock: two prints of 177 pt on a 402 pt wall (they were 171).
        #expect(MuseumViewMode.standard.tileWidth(containerWidth: 402) == 177)
        #expect(MuseumViewMode.large.tileWidth(containerWidth: 402) == 362)
        #expect(MuseumViewMode.standard.tileWidth(containerWidth: 375) >= 163)
        // Two neighbours leaning towards each other (1.2° each, an A4 sheet) still don't touch.
        let lean: CGFloat = 177 * 1.414 / 2 * sin(1.2 * .pi / 180)
        #expect(MuseumViewMode.standard.columnSpacing(forWidth: 402) > 2 * lean + 4)
    }

    @Test func theFirstPrintsStartInTheUpperThird() {
        // UI round 4 (B1): on an iPhone 18 Pro (navigation bar down to 116 pt) the first prints used to start at 429 pt;
        // the goal was 285.
        #expect(116 + MuseumViewMode.standard.firstPrintTop(forWidth: 402) <= 285)
        #expect(116 + MuseumViewMode.large.firstPrintTop(forWidth: 402) <= 285)
        // iPhone SE (bar down to 74 pt).
        #expect(74 + MuseumViewMode.standard.firstPrintTop(forWidth: 375) <= 245)
    }

    @Test func sectionsStandFurtherApartThanTheirRows() {
        for width: CGFloat in [375, 402, 700, 820, 1180] {
            for mode in MuseumViewMode.allCases {
                let first = mode.sectionSpacing(isFirst: true, forWidth: width), next = mode.sectionSpacing(isFirst: false, forWidth: width)
                #expect(first < next)
                #expect(next > mode.rowSpacing(forWidth: width))
                // A magnet reaches 16 pt above its print, towards the title.
                if mode != .small { #expect(mode.titleSpacing(forWidth: width) > 16) }
            }
        }
    }

    @Test func veryLongNamesAreShortenedOnPills() {
        #expect(MuseumViewMode.pillName("小明") == "小明")
        #expect(MuseumViewMode.pillName("Alexander") == "Alexander")
        #expect(MuseumViewMode.pillName("Bartholomew Jr") == "Bartholomew Jr")   // 14
        #expect(MuseumViewMode.pillName("Bartholomew the 3rd") == "Bartholomew t…")
        #expect(MuseumViewMode.pillName("") == "")
    }

    @Test func viewerDecodeSizeIsTheScreenLongEdge() {
        #expect(MuseumViewMode.viewerPixelSize(for: CGSize(width: 393, height: 852), scale: 3) == 2400)
        #expect(MuseumViewMode.viewerPixelSize(for: CGSize(width: 375, height: 667), scale: 2) == 1334)
        #expect(MuseumViewMode.viewerPixelSize(for: .zero, scale: 3) == 0)
    }
}
