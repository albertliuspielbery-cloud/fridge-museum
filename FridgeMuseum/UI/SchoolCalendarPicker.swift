import SwiftUI

/// Settings › 學期制度 (1.5.0): one row per preset with its months (SchoolCalendar.summary). Picking one only regroups the
/// museum: the value lives in UserDefaults on this device, never in the synced data, and no artwork is changed.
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
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: system.title)
                                    .font(.fm(16, bold: true))
                                    .foregroundStyle(Palette.ink)
                                Text(verbatim: system.localizedSummary)
                                    .font(.fm(13.5))
                                    .foregroundStyle(Palette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "checkmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Palette.teal)
                                .opacity(selected ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            } footer: {
                Text("作品依日期分到學期，換制度不會改到作品的日期。")
            }
        }
        .font(.fm(16))
        .tint(Palette.teal)
        .scrollContentBackground(.hidden)
        .background(Wallpaper())
        .navigationTitle(Text("學期制度"))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
