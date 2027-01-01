import SwiftUI

/// TEMPORARY (only on a tmp/ branch): the same sentence written in every way, with its measured width.
struct PunctLab: View {
    @State private var ready = false
    private let en = Locale.Language(identifier: "en")
    private let zh = Locale.Language(identifier: "zh-Hant")
    private let ja = Locale.Language(identifier: "ja")
    private let und = Locale.Language(identifier: "und")
    private let k1 = "照片只在這支手機上處理，不會上傳"
    private let k2 = "一次買斷，不是訂閱。支援「家人共享」。"

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if DemoMode.scene("punct-a") { a.font(.custom("ChironGoRoundTC-Regular", fixedSize: 20)) }
            if DemoMode.scene("punct-b") { b.font(.custom("ChironGoRoundTC-Regular", fixedSize: 18)) }
            if DemoMode.scene("punct-c") { c }
            Spacer(minLength: 0)
        }
        .padding(.top, 70)
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) { if ready { ReadyMarker() } }
        .task { try? await Task.sleep(for: .seconds(1)); ready = true }
    }

    @ViewBuilder private var a: some View {
        Group {
            Row("1 plain") { Text(verbatim: k1) }
            Row("2 key") { Text("照片只在這支手機上處理，不會上傳") }
            Row("3 key.typesetting(en)") { Text("照片只在這支手機上處理，不會上傳").typesettingLanguage(en) }
            Row("4 key, env en") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(en) }
            Row("5 key, env und") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(und) }
            Row("6 key, env zh") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(zh) }
            Row("7 plain, env zh") { VStack { Text(verbatim: k1) }.typesettingLanguage(zh) }
            Row("8 plain, env en") { VStack { Text(verbatim: k1) }.typesettingLanguage(en) }
            Row("9 String(localized:)") { Text(String(localized: "照片只在這支手機上處理，不會上傳")) }
        }
        Group {
            Row("10 resource") { Text(LocalizedStringResource("照片只在這支手機上處理，不會上傳")) }
            Row("11 resource, env en") { VStack { Text(LocalizedStringResource("照片只在這支手機上處理，不會上傳")) }.typesettingLanguage(en) }
            Row("12 AttributedString(localized:)") { Text(AttributedString(localized: "照片只在這支手機上處理，不會上傳")) }
            Row("13 AttributedString, env en") { VStack { Text(AttributedString(localized: "照片只在這支手機上處理，不會上傳")) }.typesettingLanguage(en) }
            Row("14 key.kerning(0.001)") { Text("照片只在這支手機上處理，不會上傳").kerning(0.001) }
            Row("15 key.tracking(0.001)") { Text("照片只在這支手機上處理，不會上傳").tracking(0.001) }
            Row("16 Label, env en") { Label("照片只在這支手機上處理，不會上傳", systemImage: "lock").labelStyle(.titleOnly).typesettingLanguage(en) }
            Row("17 Button, env en") { Button("照片只在這支手機上處理，不會上傳") {}.buttonStyle(.plain).typesettingLanguage(en) }
            Row("18 key, env ja") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(ja) }
            Row("19 key, env en, not enabled") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(en, isEnabled: false) }
        }
    }

    @ViewBuilder private var b: some View {
        Group {
            Row("plain 19") { Text(verbatim: k2) }
            Row("key") { Text("一次買斷，不是訂閱。支援「家人共享」。") }
            Row("key, env en") { VStack { Text("一次買斷，不是訂閱。支援「家人共享」。") }.typesettingLanguage(en) }
            Row("plain") { Text(verbatim: "iCloud 同步（完整版）") }
            Row("key") { Text("iCloud 同步（完整版）") }
            Row("key, env en") { VStack { Text("iCloud 同步（完整版）") }.typesettingLanguage(en) }
            Row("plain") { Text(verbatim: "在「設定」中更改語言") }
            Row("key") { Text("在「設定」中更改語言") }
            Row("key, env en") { VStack { Text("在「設定」中更改語言") }.typesettingLanguage(en) }
        }
        let long: LocalizedStringKey = "照片只在這支手機上處理；開啟 iCloud 同步時，作品存在你自己的 iCloud，開發者看不到。App 不蒐集任何個人資料。"
        let longText = "照片只在這支手機上處理；開啟 iCloud 同步時，作品存在你自己的 iCloud，開發者看不到。App 不蒐集任何個人資料。"
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: longText).background(Color.yellow.opacity(0.35))
            Text(long).background(Color.orange.opacity(0.25))
            VStack { Text(long).background(Color.green.opacity(0.2)) }.typesettingLanguage(en)
        }
        .font(.custom("ChironGoRoundTC-Regular", fixedSize: 14))
        .frame(width: 330, alignment: .leading)
    }

    @ViewBuilder private var c: some View {
        ForEach(["Huninn-Regular", "ChironGoRoundTC-Bold"], id: \.self) { name in
            Group {
                Row(name + " plain") { Text(verbatim: k1) }
                Row(name + " key") { Text("照片只在這支手機上處理，不會上傳") }
                Row(name + " key, env en") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(en) }
                Row(name + " plain, env en") { VStack { Text(verbatim: k1) }.typesettingLanguage(en) }
            }
            .font(.custom(name, fixedSize: 20))
        }
        Group {
            Row("system plain") { Text(verbatim: k1) }
            Row("system key") { Text("照片只在這支手機上處理，不會上傳") }
            Row("system key, env en") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(en) }
        }
        .font(.system(size: 20))
        Group {
            Row("PingFang plain") { Text(verbatim: k1) }
            Row("PingFang key") { Text("照片只在這支手機上處理，不會上傳") }
            Row("PingFang key, env en") { VStack { Text("照片只在這支手機上處理，不會上傳") }.typesettingLanguage(en) }
        }
        .font(.custom("PingFangTC-Regular", fixedSize: 20))
    }

    private struct Row<Content: View>: View {
        let name: String
        let content: Content
        @State private var width: CGFloat = 0

        init(_ name: String, @ViewBuilder content: () -> Content) { self.name = name; self.content = content() }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(name)   \(String(format: "%.2f", width))").font(.system(size: 10)).foregroundStyle(.blue)
                content.lineLimit(1).fixedSize().foregroundStyle(.black)
                    .background(Color.yellow.opacity(0.35))
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }
        }
    }
}
