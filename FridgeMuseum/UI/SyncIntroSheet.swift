import SwiftUI

/// Shown once to Full Version users (after buying, or the first 1.2.0 launch of an existing buyer): what iCloud sync
/// does, before it starts. 開啟 starts it at the next launch; 先不要 leaves it off (Settings can turn it on later).
struct SyncIntroSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            // P1-10: 22 pt sides, 24 pt between blocks; Bibi and the title are one block, the two buttons another.
            VStack(spacing: 24) {
                VStack(spacing: 12) {
                    Image("bibi-wave").resizable().scaledToFit().frame(width: 116, height: 116)
                        .accessibilityHidden(true)
                    Text("iCloud 同步").font(.fmHero).foregroundStyle(Palette.title)
                        .tracking(AppLanguage.isChinese ? 0.5 : 0)
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(alignment: .leading, spacing: 14) {
                    point("arrow.triangle.2.circlepath",
                          "作品會同步到你自己的 iCloud，用同一個 Apple 帳號的 iPhone、iPad 都看得到，換手機也不怕。")
                    point("lock",
                          "照片還是只在手機上處理；作品存在你自己的 iCloud，開發者看不到。")
                    point("icloud",
                          "會用到你的 iCloud 空間。下次打開 App 時開始同步，隨時可以在「設定」關掉；關掉不會刪掉手機上的作品。")
                }
                VStack(spacing: 14) {
                    Button {
                        app.sync.answerIntro(enable: true)
                        dismiss()
                    } label: {
                        Text("開啟 iCloud 同步")
                    }
                    .buttonStyle(PrimaryCapsuleStyle.teal)
                    // The second capsule, like 明天再收 on the paywall (one family of buttons in every sheet).
                    Button {
                        app.sync.answerIntro(enable: false)
                        dismiss()
                    } label: {
                        Text("先不要")
                    }
                    .buttonStyle(SecondaryCapsuleStyle(ink: Palette.ink))
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 24)
        }
        .background(Palette.surface)
        .interactiveDismissDisabled()
        .presentationDetents([.large])
        .presentationBackground(Palette.surface)
        // It must be answered (開啟 / 先不要): no grabber.
        .kitchenSheet(dragIndicator: .hidden)
    }

    /// - Parameter key: the text's catalog key.
    private func point(_ systemImage: String, _ key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.teal)
                .frame(width: 26)
                .accessibilityHidden(true)
            ClauseText(key: key)
                .font(.fmCallout())
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
