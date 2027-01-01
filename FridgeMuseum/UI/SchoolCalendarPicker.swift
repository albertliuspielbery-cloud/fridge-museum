import SwiftUI

/// Settings › 學期制度 (1.5.0): one row per preset, its terms listed one per line with their months lined up (the same
/// month text the museum's term headers show), so three- and four-term years never wrap in the middle of a term.
/// Picking one only regroups the museum: the value lives in UserDefaults on this device, never in the synced data, and
/// no artwork is changed.
struct SchoolCalendarPicker: View {
    @AppStorage(SchoolCalendar.storageKey) private var selection = SchoolCalendar.taiwan.rawValue

    var body: some View {
        List {
            Section {
                ForEach(SchoolCalendar.allCases) { system in
                    let selected = selection == system.rawValue
                    Button {
                        selection = system.rawValue
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: system.title)
                                    .font(.fmCallout(true))
                                    .foregroundStyle(Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                terms(of: system)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "checkmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Palette.teal)
                                .opacity(selected ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            } footer: {
                ClauseText(key: "作品依日期分到學期，換制度不會改到作品的日期。").kitchenListFooter()
            }
            .kitchenListRows()
        }
        .font(.fmCallout())
        .listSectionSpacing(20)
        .tint(Palette.teal)
        .padSheetBottomFade()
        .scrollContentBackground(.hidden)
        .background(Wallpaper())
        .fmNavigationTitle(Text("學期制度"))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selection)
        .overlay(alignment: .topLeading) { if DemoMode.scene("school-calendar") { ReadyMarker() } }
    }

    /// 「上學期　8 月 – 1 月」 / “Fall　Aug – Jan” / 「前期　8月〜1月」, one term per line, the months in one column.
    private func terms(of system: SchoolCalendar) -> some View {
        let language = TermLanguage.current
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 2) {
            ForEach(0..<system.termCount, id: \.self) { index in
                let term = SchoolTerm(system: system, startYear: 2025, index: index)
                GridRow {
                    Text(verbatim: term.nameText(language))
                    Text(verbatim: term.monthsText(language))
                        .monospacedDigit()
                }
            }
        }
        .font(.fmCaption())
        .foregroundStyle(Palette.muted)
    }
}
