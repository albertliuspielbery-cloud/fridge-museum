# 冰箱美術館 交接文件

2026-10-28　星光工作室 Starlight Studio　著作權與 IP 屬於星光工作室 Starlight Studio

這份是給「新對話的 Claude」看的完整交接。新對話開始時先讀完這份和 DECISIONS.md（討論歷程與決策理由），再動手。

---

## 1. 目前狀態（2026-12-10 更新）

| 項目 | 狀態 |
|---|---|
| iOS App | **1.3.0** 已上架（家庭美術館、iCloud 同步、主畫面小工具、分享卡片、冰箱 5 色、兌換代碼）。**1.4.0** 已上架（11/11 送審，11/28 確認上架）：iPad 版、最近刪除、找重複作品、顏色自動標籤，全部免費；建置版本是 main `07bbe46` 那次上傳（標籤 `v1.4.0`），App 程式碼和 `a77a74e` 一樣。 |
| 1.5.0（整合中） | `fix/v1.5`：日文介面、學期制度、自動判斷畫作／勞作＋深度去背三個分支已合併，文字、UX（含 iPad，GO）、程式三輪審查的修正也併入；12/8 上線前獨立審查 GO，附帶的 A–G 修正也做了（見第 4 節「1.5」）。已在 main、已上傳 TestFlight，擁有者 12/8 實機測過自動判斷（見下一列）。沒有改資料模型，不用部署 CloudKit。 |
| 1.5 相機 1 倍（`fix/camera-1x`，12/8 開工） | 1.5.0 TestFlight 實機結果：有深度時判斷都對（盒子自動切勞作、貼紙書維持畫作），問題是 0.5 倍拿不到深度。擁有者同意：有深度的 iPhone 相機預設改 1 倍主鏡頭，加 0.5／1 切換；沒深度時「盒子放在白桌上」改成會問。版本仍是 1.5.0（建置號自動加）。整合在 `fix/v1.5-b2`：camera-1x＋日文兩輪稽核（含 1.5 日文文案、關鍵字）＋DECISIONS 四之五的中英日文案改寫＋中文隱私頁補一句；UX 審查 GO（`a9791b1`，含 44 pt 點擊範圍、找不到紙 5 秒後冰冰提示「點 .5」）；CI 綠；12/8 獨立審查 GO。還沒實機測 .5／1 切換；審查備註的深度說法和 What's New 的相機那句，等他實測後再改。 |
| 1.5 判斷修正＋相機改回 0.5 倍（`fix/kind-realdata`，12/9） | 擁有者 12/9 用 1 倍相機實測：兩個外帶紙杯都「不確定、沒問」，分數卡的 relief 全是 0.0%；近拍對不到焦。原因和修正見第 4 節「1.5 自動判斷」的 12/9 那幾條。相機**預設改回 0.5 倍**（和 1.4 一樣，近拍 iOS 會自己切微距），1 倍（有深度）由家長自己點，太近時冰冰說「太近了，退後一點或點 .5」。測試工具多了「匯出原始照片（含深度）」。版本仍 1.5.0，沒改資料模型、上架文字沒動。CI 綠（`c5d6eeb`），12/9 獨立審查 GO；審查建議的小修（「太近了」計時歸零、`acrossMaxIoU` 0.7→0.6）已做。**12/9 第二輪**（同一個分支，擁有者用這版拍了 5 張分數卡 A–E）：皮革小包被「對焦距離不合」壓在 0.70、不會自己切；杯子在假外框裡全算成「邊緣物體」；杯子前面有電扇和筆電時桌面 42.9% 被丟掉、什麼都沒問。已修（見第 4 節「12/9 第二輪」），CI 綠（`ce2ee55`，已推）。**12/9 第三輪**（擁有者用 `ce2ee55` 實測）：勞作都自動切對了（白杯、透明琥珀色塑膠杯、立在保護套裡的 iPad）；錯的是 Vision 找到紙的平面東西被問「勞作嗎」（夾在透明套裡的聯絡簿、孩子的拼貼畫），還有勞作去背把後面桌上的東西（小包、木托盤、盆栽）也貼進去。已修（見第 4 節「12/9 第三輪」），自動切換保留，上架文字不動。和 `fix/tap-focus` 合併成 `e989259`，CI 綠（run 48303832554）。獨立審查 NO-GO、一項必要修正（翹起的紙上的小勞作會被當成紙）已做（`3c4fb75`），CI 綠（run 48307269236），複審 GO。**12/9 第四輪**（擁有者用 `3c4fb75`／`d69ad8d` 實測，點畫面對焦有用）：冷氣遙控器、玩具娃娃自動切對、去背乾淨；布做的愛心抱枕（約 4–5 cm）被亮度偵測器的外框框住頂面，保持畫作、沒問，成品是被拉歪的一條布紋；MagSafe 充電器的去背把牆上插座、插頭、電線、檯燈和一部分牆都留下來。已修（見第 4 節「12/9 第四輪」，`654c6d4`）。`654c6d4` 的 CI（run 48333116698）編譯過，但測試行程在跑 `earlierAmberCupCardAsks` 時中斷（紀錄裡沒有任何「✘／recorded an issue」，最後只跑了 237 個測試，15:27 模擬器服務斷線；那個測試和場景從 `d69ad8d` 起都沒變），判斷是 CI 環境問題，沒改判斷；重跑兩次都等不到 macOS 機器被取消。獨立審查 NO-GO 的三項必要修正（愛心那條改看實際高度 3.5 cm、手拿著的畫照樣拉正、去背不拿掉被照片邊切到的勞作）已做（`dc9bef8`），CI 綠（run 48344825186），複審 GO。**12/10 第五輪**（擁有者在餐廳用 `a6c4519`、1 倍實測）：綠色美耐皿碗只問沒切、畫作預覽拉正了後面的店面；白瓷碗沒自動切；行動電源（約 3.2 cm）連問都沒問。已修（見第 4 節「12/10 第五輪」，`814b49b`）：外框被退回時中間夠乾淨就照常切、外框浮起來改看畫面中間、浮起 2–3.5 cm 一定問、這種外框不拿來拉正。CI 綠（run 48480398240）；獨立審查 NO-GO、一項必要修正（拇指壓著手拿的畫會被當成「彎的頂面」而問、預覽不拉正；`tallAtEdge` 也不該拿掉拉正）已做。`769b72a` CI 綠（run 48483045217），複審 GO。**12/10 第六輪**：擁有者拍了 10 張卡，**手機上還是 `a6c4519`（第四輪）**，第五輪沒上傳過；先用移植版把 10 張卡在第五輪程式（`2069f8d`）上跑過，再修第五輪仍然錯的（見第 4 節「12/10 第六輪」）：咖啡桌上的畫（偵測器把整個桌面當成紙）不再問、改拉正桌上那張紙；透明資料夾裡的一疊作業不再問；行動杯旁邊有東西碰到照片邊時也自動切；外框被退回、照片線索問「勞作嗎」時（梳子、地球儀）預覽也改用整張照片。`ea3ff79` CI 綠（run 48525083885），獨立審查 GO（取捨：16 cm 以上、頂面大或超出照片、被偵測器框到頂面的大盒子勞作不再自動切，也不會問；之後可改用外框實際寬度 ≥ 50 cm 才算桌面）。**12/11 第七輪**（擁有者用 `b2003df`，含第六輪）：一本 A5 的彩色摺頁（橘金色、有一條銀白斜帶）放在辦公桌上——0.5 倍站著拍時哪個偵測都沒找到紙，照片線索問「勞作嗎」、預覽是整張照片；1 倍近拍時判斷對（平的、不問），但亮度偵測器只框到摺頁的橘色那一塊，拉正成一條轉了 90° 的長條。已修（見第 4 節「12/11 第七輪」，`ac483f5`）：用 Vision 前景遮罩找「填滿一個四邊形、比例像紙」的那一塊當紙；亮度偵測器的外框弱或不像紙時，換成包住它的那張紙；前景是平平的長方形時，沒找到紙也不問。CI 綠（run 48715383299）；獨立審查 NO-GO、一項必要修正已做：形狀像紙、只是分數弱（0.4–0.5）的偵測外框，原本會被換成底下的 A3 餐墊（Vision 框到的、比它大 2.56 倍），現在只准「同一張紙重新框」（0.9–1.3 倍），長條才可以長到 4 倍；另外前景遮罩的四邊形量測統一用固定解析度（照片線索用 200 px 格、找紙一律用 640 px 的 Vision 遮罩，不再受勞作預覽有沒有先跑影響）。`0ee73d2` CI 綠（run 48717575585），複審 GO。下一步：擁有者從 `fix/kind-realdata` 上傳 TestFlight 再實測（注意 Branch 要選 fix/kind-realdata，不是預設的 main）。 |
| 1.5 點畫面對焦（`fix/tap-focus`，12/9） | 擁有者問「不能按畫面對焦嗎？」。加了：點預覽哪裡就對焦哪裡，出現品牌黃的小方框（有深色陰影，白紙上也看得到），一秒多後淡掉；場景一變（iOS 的 subject area change）、切 .5／1、關相機，就回到 iOS 自己的連續對焦。**只動對焦、不動亮度**（點在白紙上測光會讓整張變暗）。測試工具的相機紀錄多一個 `tap focus`。UI/UX 審查 GO（建議的控制列吃點擊、定焦鏡頭不畫方框、方框不出畫面、切鏡頭收方框、暫停時回自動都已做）；審查順帶發現一個舊問題：`CameraModel` 的 quad／light handler 強引用 self，每開一次相機漏一組 CameraModel＋CameraController，要另開分支修。從 `fix/kind-realdata` 的 `ce2ee55` 開，已併進 `fix/kind-realdata`，和第三輪判斷修正同一個測試版。沒改資料模型、上架文字沒動。 |
| 1.5.0 送審（12/11） | 擁有者 12/11 實測第七輪後說「好像可以」並要送審，What's New 要寫優化了什麼、截圖不換。送審建置：1.5.0（202612111050），是 `fix/kind-realdata` `a63a1f3` 上傳的那個（擁有者測過）；之後只改了 `appstore/` 文字和 `ios-metadata.yml` 預設版本，App 程式一樣。What's New（中英日）加上點畫面對焦、超廣角 iPhone 用「1」拍勞作更準、找紙更準（彩色紙、對摺卡片、桌墊）、去背較少帶到後面的東西；審查備註更新（深度來自相機「1」、點畫面對焦、測試工具只在 sandbox 出現），3963/4000；文案經獨立審查。資料模型沒改（`Models.swift` 只改計算屬性），不用跑 CloudKit 流程。12/11 擁有者同意後已快轉合併到 main（`41a58eb`）。`v1.5.0` 標籤從雲端工作環境推不上去（git 推標籤時連線被切斷，GitHub API 寫入被代理擋下），還沒有；要補的話打在 `a63a1f3`（送審建置的程式）或 main `41a58eb`（App 程式相同，只多了上架文字）。擁有者要做：上架資料流程（版本 1.5.0、不勾上傳截圖）→ ASC 選建置、勾新地區（紐西蘭、馬來西亞、菲律賓、印度、南非、澳門、日本）→ 送審。上架資料流程 12/11 在 main 跑成功（fix 分支那次沒啟動，原因不明）。內購「完整版」的銷售地區也要跟著加，`ci/ci_iap.py` 的 `TERRITORIES` 已改成 14 個地區，擁有者跑「App 內購買」流程（Branch main）。日文頁面這次沒上傳截圖，會沿用主要語言的截圖。 |
| repo | main 以 `git log origin/main` 為準。新工作一律 `git fetch` 後從 `origin/main` 開 `fix/<名稱>` 分支；本機只留 main 一個分支，舊分支 11/27 已清掉（都已合併，GitHub 上還在）。11/3 有其他對話直接推過 main，合併前先看 origin/main 有沒有新的 commit。 |
| 審查紀錄 | 1.1.0：10/29 連同內購送審，11/4 通過。1.2.x 只上 TestFlight。1.3.0：11/5 送審，11/6 前上架。1.4.0：11/11 送審，有兩個建置，送的是較新的那個（main `07bbe46` 上傳），11/28 前上架。到目前沒有被退件過。 |
| 商店識別碼 | App Store App ID `6827847598`（版本頁 https://appstoreconnect.apple.com/apps/6827847598/distribution/ios/version/inflight ）；內購「完整版」Apple ID `6827913603`。 |
| CloudKit | 正式環境已部署到 1.4.0 的資料結構（`deletedAt`、`autoTags`）。 |
| 上架資料 | `appstore/listing.json`、`appstore/metadata.md` 已改成 1.5.0 的內容（中英日）；截圖還是 1.4.0 的 iPhone 6.9 吋 9 張和 iPad 13 吋 7 張，日文截圖還沒拍。 |

下面這列是 10/28 的舊紀錄，留著當歷史：

| 項目 | 狀態 |
|---|---|
| iOS App（10/28） | **1.1.0** 已送審（2026-10-29，App＋「完整版」內購，等待審查；手動發布；`v1.1.0` 標籤＝送審版本）。**1.2.2** 已上傳 TestFlight（2026-11-03；1.2.1 在 10-30）：iCloud 同步（完整版）、分享卡片、拍照自動轉正（1.2.1 修平放／連拍方向）、筆刷放大、美術館大圖／小圖／一次轉向、新手教學。1.2.2 加強昏暗／白桌紙張偵測（先跑 1.2.1 原判斷，找不到才救援）＋相機手電筒。1.2.x 還要實機測（平放拍照、手電筒；iCloud 後台看得到 10/30 上傳約 220 MB）。**1.3.0** 已上傳 TestFlight（2026-11-04，已合併 main）：家庭美術館＋主畫面小工具；要用兩個 Apple 帳號實機測。上架憑證已滿且都 <14 天時，上傳自動改用 Apple 雲端簽名（先匯出檢查 iCloud／推播／App Group entitlements 才上傳）；小工具 App ID 一定要在 App Groups 裡指派 group.tw.starlight.fridgemuseum，否則雲端簽名回 Authentication failed。**1.2.2**（`fix/1.2.2`，未合併）：暗光／白桌子找紙、相機手電筒 |
| App 內購買 | `tw.starlight.fridgemuseum.full`「完整版 / Full Version」已建立：NT$190、家人共享開、地區 TW/HK/US/CA/GB/AU/SG。審查截圖已上傳（10/28 第 2 次執行成功），但流程結束時讀到的狀態仍是 MISSING_METADATA，要到 ASC 確認是否已變 Ready to Submit |
| 網頁測試版 | **0.9.0** 上線中：https://claude.ai/artifact/MQTbRzJLuHZUzNpgRvADPf （只有擁有者看得到）。原始碼在 `web/` |
| repo | `albertliuspielbery-cloud/fridge-museum`（**公開**）。main = App 1.2.2（1.1.0 在審查中，修正請從 `v1.1.0` 標籤開分支）。開發分支用 `fix/**`（push 也會跑模擬器測試） |
| 隱私／支援頁 | GitHub Pages：`docs/privacy.html`、`docs/support.html` → https://albertliuspielbery-cloud.github.io/fridge-museum/privacy.html 、…/support.html |

---

## 2. 一定要遵守的規則（擁有者 Albert 定的，沿用星光小冒險）

**溝通**
- 一律繁體中文，簡潔、白話，不要 AI 腔。
- Albert 多用手機。要他做事時給簡短步驟，每一步附可以直接點的連結。
- 背景工作不要一直回報，完成或需要他決定時才說。
- 大工作拆給多個代理平行做，再找沒參與的代理獨立審查。
- 樣圖和截圖要傳圖片檔（手機上看不到對話裡內嵌的圖；單檔上限 30 MB）。
- 每一步都寫清楚要選哪個、成功時會看到什麼（他常問「我怎知道好沒」「勾啥」）；要他決定時一次只問一件事。

**發布**
- 每次交付升版本號（網頁：`APP_VERSION` + `CHANGELOG`；App：`project.yml` 的 `MARKETING_VERSION`）。
- 上線前跑全部測試 → 沒參與製作的代理獨立審查 → 拿到 GO → 給 Albert 看，他回「可以」才部署。有問題修好再審一輪。
- iOS「上傳」由 Albert 自己按。**一次只上傳一個 App**：冰箱美術館、星光小冒險、日本自駕道場共用同一個 Apple 開發者帳號、API 金鑰和上架憑證額度。
  - `ci/ci_sign.py` 每次上傳都會新建一張上架憑證。Apple 回「已滿」（409）時，才刪最舊、而且至少 14 天前建立的一張；全部都不到 14 天，就改用 Apple 雲端簽名。
  - 刪掉憑證，可能讓同帳號其他 App 審查中的建置變成無效簽章（ITMS-90035，2026-10-22 發生過）。所以按上傳前，先確認沒有別的 App 的舊建置正在審查。
- 送審（提交以供審查）前一定先問 Albert。
- 新美術（角色、插圖、圖示）先給 Albert 看，同意了才用。
- 自動模式下，Claude 不能替 Albert 執行會改 Apple 帳號設定的 workflow（例如 ios-iap.yml），也不能建 GitHub repo；這些給連結請他按。
- 他明說「你幫我操作」、而且已經自己登入時，Claude 可以在內建瀏覽器代按 App Store Connect 或 CloudKit Console 的設定。以前做過：價格與供應狀況、隱私問卷、App Group、建兌換代碼、CloudKit 部署。
  - 密碼、法律聲明、個人資料一律由他自己填。
  - 內建瀏覽器不能上傳檔案。

**內容**
- 不可以有任何有版權的角色或品牌。吉祥物冰冰（英文 Bibi）、小橘貓橘子、所有插圖都是原創。
- 著作權寫「星光工作室 Starlight Studio」。支援信箱 starlight.kids.app@gmail.com。
- 處理全部在裝置上，照片不上傳。不用生成式 AI 改動孩子的作品。
- 不放在「兒童」類別。不在歐盟、中國上架。
- 範例照片（Albert 孩子的畫作、國旗勞作）Albert 同意公開使用（2026-10-28 選 C）。

---

## 3. 產品定案

- 名稱：冰箱美術館 / **My Fridge Museum**。
- 風格：B「暖暖廚房 × 冰冰」，借 A 的蠟筆手寫字、C 的紙膠帶與門票。角色設定：`web/styles/bingbing.html`、`bingbing-sprite.svg`；App 圖示用方案 ①（冰冰大臉）`web/styles/appicon-1024.png`。
- 免費額度：平面畫作每天 3 張（當地午夜重置），立體勞作終身試用 3 件；作品真的收進或存到手機才算，每件只算一次，範例不算。
- 完整版：一次買斷 NT$190，全家共享。上架第一個月早鳥 NT$150（到時在 ASC 排價格，`ios-iap.yml` 預設不會覆蓋，要強制改回才勾 force_price）。**2026-11-27 查對話紀錄：早鳥價從沒排過**，要不要做先問 Albert。
- 付費頁文案「之後的更新都免費」（Albert 接受）；「勞作不限件數」。
- 分類：多個孩子、每個孩子的美術館、畫作／勞作、學期（1.5.0 起設定裡可選「學期制度」，台灣是上學期 8–1 月、下學期 2–7 月，見第 4 節「1.5.0 學期制度」）、年齡、標籤、最愛；存照片時依孩子分相簿（要完整照片權限，拒絕就只加入照片）。
- 匯出：畫作最長 4096px、勞作 3072px；處理用 2400px。

---

## 4. iOS App（`/`）

- Bundle ID `tw.starlight.fridgemuseum`，iOS 18+，Swift 6，Xcode 27（iOS 27 SDK，Albert 12/8 指定；雲端用 GitHub 的 `xcode-27` 映像）。XcodeGen：`project.yml`。
- 結構：`FridgeMuseum/App`（AppModel、RootView、DemoMode 只在 Debug）、`UI/`、`ArchiveKit/`（SwiftData：Child、Artwork；1.2.0 起完整版可開 iCloud 同步，見「1.2.0 iCloud 同步」）、`CaptureKit/`、`ProcessingKit/`（API 見 `ProcessingKit/API.md`）、`StoreKit/`（API 見 `StoreKit/API.md`）、`Resources/`（素材、字型 Huninn + Chiron GoRound TC 子集，OFL）。
- 字串：`Localizable.xcstrings`、`InfoPlist.xcstrings`、`StoreKit/Paywall.xcstrings`、小工具的 `Localizable.xcstrings`（zh-Hant + en + ja；ja 是 1.5 加的）。工具：`tools/make_strings.py`、`tools/l10n_scan.py`、`tools/sprite_to_assets.py`、`tools/subset_fonts.py`。
- 日文（1.5）：不在字串目錄裡的文字（示範資料、學期、年級、建議標籤、語言名稱）用 `AppLanguage.pick(zh:en:ja:)` 或 `isJapanese`；標點、「」引號、不空格這類排版用 `AppLanguage.isCJK`（中日都算）。內附的 Huninn／Chiron 是繁中子集、沒有假名，所以日文介面改用系統的 Hiragino Maru Gothic（粗體 Hiragino Sans W6），在 `FMFont`。Hiragino 的行高比較擠，日文換行的文字多 4 pt 行距（`FMFont.wrappedLineSpacing`，在 App 最外層設一次；中英文是 0，和以前一樣）。
- 勞作去背用 Apple `VNGenerateForegroundInstanceMaskRequest`（每個 instance = 一個可點選部件），失敗退回顏色法，再退回原照片。

### GitHub Actions（都在 main，手動 Run workflow）

| 流程 | 連結 | 誰按 |
|---|---|---|
| iOS App（勾「上傳」才上傳 TestFlight） | https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/ios.yml | 上傳由 Albert |
| App 內購買項目 | https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/ios-iap.yml | Albert |
| App Store 上架資料（文字、類別、年齡分級、審查備註、截圖；不送審；可勾「只預覽」） | https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/ios-metadata.yml | Albert |
| 準備 App 識別碼 | https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/bundle-id.yml | 已完成 |
| iOS Screenshots（模擬器拍 18 畫面 × 中英（`langs` 填 ja 才拍日文）× 淺深，推到 `ci-shots` 分支） | https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/ios-shots.yml | Claude 可跑 |

- Secrets（Albert 設的）：
  - `ASC_KEY_ID`、`ASC_ISSUER_ID`、`ASC_KEY_P8`：App Store Connect API 金鑰（Admin 權限）。上傳、上架資料、內購、準備識別碼都用這組。
  - `APPLE_TEAM_ID`：上傳和 CloudKit 用。
  - `CLOUDKIT_MANAGEMENT_TOKEN`：CloudKit 流程用，約一年到期，到期要請 Albert 在 CloudKit Console 重發。
  - `GITHUB_TOKEN` 是 GitHub 自動給的。變數 `APP_BUNDLE_ID` 可以不設。
- `tools/gh_ci.py`：看執行結果（runs）、等跑完（wait）、讀錯誤（notes）、重跑（rerun）、觸發截圖（dispatch ios-shots.yml）、取截圖（shots）。token 用 GH_TOKEN 或 `git credential fill`。
- 其他流程：「CloudKit 資料結構（開發環境）」`cloudkit-schema.yml`（Albert 按，之後到 CloudKit Console 部署到正式環境）。
- 沒有 Mac：CI 是唯一的編譯器。在 Albert 的 Windows 電腦上可以用 API 讀 log、annotations 和 artifact（`tools/gh_ci.py`）。以前的雲端環境 proxy 會擋 log，那時才只看 annotations（`ci/annotate_log.py`）。看畫面用 `git fetch origin ci-shots`。
- 這台電腦沒有設 git 身分：commit 要用 `git -c user.name=Claude -c user.email=noreply@anthropic.com commit …`。
- Git Bash 裡用 `git show <ref>:<路徑>` 時，前面要加 `MSYS_NO_PATHCONV=1`。
- 改 App 文字：直接改 `.xcstrings`，key 就是中文原文，所以 Swift 裡的 `Text("…")` 和 key 要一起改。
  - **不要再跑 `tools/make_strings.py`**：它停在 1.3，會蓋掉 iPad 的裝置變化，也會把 InfoPlist 的「這台裝置」改回「手機」。
  - 新增含「手機／phone」的字串後，對 Localizable 和 `StoreKit/Paywall.xcstrings` 跑 `tools/ipad_strings.py`。
- push 到 main 會自動跑模擬器編譯＋單元測試（2026-12-08 `fix/v1.5`：`FridgeMuseumTests` 裡有 429 個 `@Test`（`fix/camera-1x` 434 個，`fix/kind-realdata` 454 個，12/9 第二輪 461 個，第三輪 468 個，加上 `fix/tap-focus` 的 `TapFocusTests` 4 個和審查修正 1 個，共 473 個，第四輪 478 個，第四輪審查修正 481 個，12/10 第五輪 486 個，第五輪審查修正 487 個，12/10 第六輪 495 個，12/11 第七輪 498 個，第七輪審查修正 499 個），帶 `arguments:` 的會再展開成多個）。

### TestFlight 還要做的（10/28 的清單，2026-11 已全部做完，留著當歷史）
1. ~~再跑一次「App 內購買項目」~~（10/28 已跑）。到 ASC 確認商品是否已是 Ready to Submit（沙盒才拿得到價格）。之後最好換成實機付費頁截圖（存成 `ci/iap_review.png` 重跑）。
2. App Store Connect →「價格與供應狀況」：App 本身的地區只勾 TW/HK/US/CA/GB/AU/SG。
3. ~~TestFlight 內部測試群組加 Albert~~（已完成，1.0 已安裝）。
4. 第一次送審時，在版本頁把「完整版」加進去；英文名稱 My Fridge Museum、截圖、說明、關鍵字還沒做（可比照星光的 ios-metadata.yml）。

### 實機要測的（審查員列的）
重拍／刪除不閃退；12MP/48MP/ProRAW 匯出 4096 的記憶體（舊機 4GB RAM）；照片權限四種狀態（每次只跳一個系統視窗、每個孩子的相簿）；沙盒購買／恢復／Ask to Buy／退款；相機權限與中斷；語音轉文字；跨午夜額度；Dynamic Type、VoiceOver；Vision instance 去背實際效果。

### 已知小問題（nit）
- （1.0.1 已修：語音轉文字寫入前檢查作品是否還在；中文首頁副標掉字。1.1.0 已修：空冰箱範例卡被流理台切到。）

### 1.1.0 新功能重點
- 重複提醒：`ArchiveKit/ArtFingerprint.swift`（v2：soft pHash + 格子 + 色相，門檻 0.40），只提醒不擋。
- 重的處理一次只做一張：編輯中、連拍中、匯入中都會暫停背景輸出（AppModel claim/defer/drain）；存到照片的 4096 輸出走 `App/ExportGate.swift` 排隊。
- 資料模型新增（都是 optional）：`Artwork.fingerprintData`、`Child.avatarImageData`。

### 1.1.0 連拍與備份提醒（`feat/burst`）
- 連拍：相機快門上方「連拍」開關。每張直接成為待收作品（給目前「拍給」的孩子），不開編輯器；照樣找紙角，匯出等連拍結束才一張一張跑（AppModel `beginBurst/endBurst`，沿用 deferral；`runDeferred` 現在一次只跑一張、編輯器一開就暫停）。「完成」回廚房，便利貼「繼續」從最舊的一張開始，收進／存到手機／不要這張後自動開下一張（逐張時上一張的完整算圖排到佇列，等沒有編輯器開著才跑；改過的作品標成 processingState = pending，App 被關掉時下次開啟會重算）。開 App 時沒處理完的作品也走同一個佇列。「全部存到照片」在編輯器開著時暫停，單張存到手機排在批次目前那張後面（`ExportGate`，先來先做，一次只做一張 4096 匯出）。
- 備份提醒：首頁沒有便利貼時，若有 ≥10 件沒存到照片、或最舊的一件超過 14 天，顯示「還有 N 張只在 App 裡」；「之後再說」隱藏 14 天（UserDefaults `backupSnoozedUntil`）；這次開 App 才收的作品不算（第一次使用不會跳）。設定頁「備份到照片」顯示已存 X／Y 件。用既有的 `Artwork.lastSavedToPhotosAt`，沒改資料模型。

### 1.5.0 學期制度（`fix/term-system`，已併入 `fix/v1.5`）
- 設定 › 學期制度：6 種，每個月份都固定屬於一個（學年、學期），不會有漏掉的月份。

  | 制度 | 學年 | 學期 |
  |---|---|---|
  | 台灣 | 8–7 月（民國學年） | 上學期 8–1 月、下學期 2–7 月（1.4 以前唯一的制度） |
  | 香港、澳門 | 9–8 月（顯示「2025/26 學年」） | 上學期 9–1 月、下學期 2–8 月 |
  | 日本、印度、菲律賓 | 4–3 月（年度） | 1 学期 4–8 月、2 学期 9–12 月、3 学期 1–3 月 |
  | 美國、加拿大 | 8–7 月 | 秋季 8–12 月、春季 1–7 月 |
  | 英國 | 9–8 月 | 秋季 9–12 月、春季 1–3 月、夏季 4–8 月 |
  | 澳洲、紐西蘭、新加坡等 | 1–12 月 | 第 1–4 學期，每 3 個月一個 |

- 存在 UserDefaults `schoolCalendar`（每台裝置各自設定），**沒有改資料模型、不用部署 CloudKit**。改了只會重新分組，作品不會被改動。
- 預設：第一次開 1.5 時決定一次就存起來。已經有作品（不算範例）的人一律維持「台灣」，美術館不會自己重新分組；新使用者依裝置地區（TW → 台灣，HK/MO → 香港、澳門，JP/IN/PH → 日本，US/CA → 美國，GB → 英國，AU/NZ/SG/MY/ZA → 澳洲等，其他 → 美國）。決定的地方是 `App/Onboarding.swift` 的 `evaluate()`（資料庫打不開時不決定）。截圖模式不存；截圖測試拍日文時自動帶 `-schoolCalendar japan`，中英文帶 `taiwan`（`FridgeMuseumUITests/ScreenshotTests.swift`）。
- 學期、學年、年級一律用西曆算（`Calendar.schoolYearCalendar`，時區照手機）：iPhone 的曆法設成民國、和暦或佛曆時也一樣，不會出現「-1797學年」。西曆的手機結果和以前完全相同。
- 美術館「依年份」（和「依年齡」裡沒填生日的那組）的標題也一律是西元年：曆法設成民國或和暦的手機，以前顯示「115 年」「8 年」，現在是「2026 年」。分組不變（民國年和西元年同一天換年；只有和暦 2019 年改元那年，以前會拆成平成 31、令和 1 兩組，現在是一組）。`UI/MuseumView.swift` 的 `groupKey`。
- 改了制度，美術館、大圖模式、作品頁說明牌馬上跟著變（都讀同一個 `@AppStorage`）；分享卡片每次打開時才產生，本來就是新的。
- 程式：`ArchiveKit/SchoolCalendar.swift`（制度、月份、預設、各語言的學期名稱和年級）、`ArchiveKit/AgeCalculator.swift`（`SchoolTerm`）、`UI/SchoolCalendarPicker.swift`（設定頁）。學期、學年、年級的文字在程式裡依語言組（中文的民國學年和英文的西元年不同，放不進同一個字串）；設定頁的文字在 `Localizable.xcstrings`（中英日）。測試：`FridgeMuseumTests/SchoolCalendarTests.swift`，台灣制度逐日對照 1.4 的結果。
- 年級跟著制度：台灣、美國用 9/1 的年齡，日本用 4/1（年少、年中、年長、小1…），英國用 8/31（Nursery、Reception、Year 1…），香港、澳門用 12/31（K1–K3、小一…中三；英文、日文是 P1…S3，依教育局小一入學的出生年規定），澳洲等不顯示年級。
- 英文介面一律用「Term」（By Term、All Terms…），不用「Semester」；美國制度的學期名稱照舊是 Fall／Spring。
- 已和日文版一起合併（單獨上架的話，日文 iPhone 會只有幾句日文）。`Localizable.xcstrings` 裡的「8 月 – 1 月」「2 月 – 7 月」已經刪掉，改成程式產生，中文結果一樣。

### 1.4.0 iPad、最近刪除、找重複作品、自動標籤（2026-11-11 送審，已上架）
- 四項都免費。設計、擁有者的決定和兩次 UI/UX 複核記錄在 `PLAN-1.4.md`。
- CloudKit：`schema.ckdb` 新增了 `deletedAt`、`autoTags` 兩個欄位，2026-11-10 已匯入開發環境並部署到正式環境。
- 上架資料：iPhone 9 張截圖，另有一組新的 iPad 13 吋截圖 7 張，放在 `appstore/screenshots/<語言>/ipad/`。
  - `listing.json` 的 `screenshots` 改成多組格式，`ci/ci_metadata.py` 會逐組同步。
  - 截圖用 `tools/compose_store_shots.py [--ipad]` 合成，已經有的檔案不會覆蓋（加 `--force` 才會）。
  - 原始截圖的拍法：把要拍的 commit 推到 `store/<版本>` 分支，dispatch「iOS Screenshots」，`device` 填 iphone 或 ipad。
- iPad 上提到手機的字串會依裝置顯示不同文字，用 `tools/ipad_strings.py` 產生。
- **只能實機驗證**：
  - iPad 相機：轉向、分割畫面時相機暫停的提示。
  - 家人之間的刪除和復原、30 天後自動清掉。
  - 自動標籤：在實機上分類準不準。
  - 主體標籤（人物、動物…）還沒做，等實機測過再決定。

### 1.5 自動判斷畫作／勞作＋深度去背（`fix/depth-kind`，已併入 `fix/v1.5`；12/8 用 TestFlight 1.5.0 實機測過一輪）
- 擁有者已同意 1.5 做這項。深度只放在原圖檔案裡（HEIC 的輔助影像），**沒有改資料模型，不用部署 CloudKit**。`ingest` 原樣存相機給的位元組（查過：匯入、iCloud、家庭美術館的複製都不重新編碼），所以每次重算都讀到同一張深度圖。
- 相機（`CaptureKit/CameraController.swift` 的 `configureDepthIfNeeded`／`switchLens`／`updateDepth`、`CaptureKit/DepthCapture.swift`）：照片輸出支援深度、目前格式有深度格式，而且**目前的變焦**在裝置允許深度的範圍內，才開深度。
  - 1.5.0 TestFlight 實機（擁有者 12/8）：開 1 倍測試時有深度（576×768、約 0.4 m），盒子判成勞作並自動切換、貼紙書維持畫作，都對；0.5 倍沒有深度。所以**問題是拿不到深度，不是判斷**。
  - `fix/camera-1x`（12/8）曾把相機預設改成 1 倍。**`fix/kind-realdata`（12/9）改回 0.5 倍**：擁有者實測 1 倍近拍對不到焦（深度開著時 iOS 不切微距，主鏡頭最近對焦距離不夠近）。現在：雙廣角／三鏡頭、1 倍給得到深度的 iPhone，打開相機是 **0.5 倍**（zoom 1.0，和 1.4 一樣，近拍 iOS 自己切微距；這個倍率通常沒有深度）。快門上方「連拍」左邊的「.5｜1」小切換保留（`CameraScreen.lensToggle`）：家長自己點 1 倍（`videoZoomFactor` = `virtualDeviceSwitchOverVideoZoomFactors` 第一個，目前 iPhone 是 2.0）才開深度。每次打開相機都回到 0.5 倍（不記住）。
  - 1 倍時相機看鏡頭的對焦位置（`CaptureKit/DepthCapture.swift` 的 `CloseFocusDetector`）：鏡頭停在最近對焦位置（lensPosition ≤ 0.03）0.8 秒，或一直在對焦 2.5 秒 → 冰冰提示「太近了，退後一點或點 .5」（中英日，優先於其他提示，連拍中也顯示）。鏡頭離開最近位置、穩定 0.6 秒就收回。「畫太大放不進來？點「.5」」只在 1 倍時出現（本來就是）。
  - 點畫面對焦（`fix/tap-focus`）：`PreviewUIView` 收點擊 → `CameraModel.focus(at:)` → `CameraController.focus(at:)`：`focusPointOfInterest` 設在點的位置、`focusMode = .autoFocus`（對一次就停住）、開 subject area 監看；`subjectAreaDidChangeNotification`、切鏡頭、`stop()` 都會 `resetTapFocus()` 回到畫面中間的連續對焦。曝光不動。手機太近時點了也對不到（鏡頭有最近距離）。點完焦點會鎖住，所以 1 倍太近時「太近了」提示要等場景一變、回到自動對焦才收回（實機要測：太近 → 點紙 → 提示有沒有出現 → 退後 → 有沒有收回）。相機沒在跑、被系統暫停、拍照中、切鏡頭中，或現在用的鏡頭不能對焦（iPhone 11–15 非 Pro 的超廣角是定焦），點了沒反應、也不畫方框。上方、下方、iPad 右側的控制列自己吃點擊，差一點沒按到快門不會對到桌緣。相機被系統暫停時也會回到自動對焦。
  - iPad、單鏡頭 iPhone（SE、16e、Air）、1 倍沒有深度的裝置：和 1.4／1.5.0 完全一樣（zoom 1.0、沒有切換鈕）。判斷在 `DepthCapturePolicy.lensChoice`。
  - 切到 0.5 倍時**一定先關深度再變焦**：深度開著時，虛擬裝置只允許深度的倍率，範圍是 2…2 這種單點時設別的倍率會丟例外（閃退）。回 1 倍時先變焦再開深度（運作中的相機重設一次，預覽可能頓一下）。關相機時也把深度關掉，下次開相機才能自由變焦。變焦一律先查 `min/maxAvailableVideoZoomFactor`（開深度時會縮小），不在範圍內就不動。
  - 近拍（macro）：仍用虛擬裝置。0.5 倍時太近 iOS 會自己切微距（通常沒有深度，判斷退回照片線索，只問不切）。1 倍開著深度時，12/9 實測 iOS 不切微距、主鏡頭對不到焦，所以才改回 0.5 倍預設。
  - 1 倍的取景比 0.5 倍窄一半：整張放進畫面（留一點邊），A4 約要拿到 25–30 cm 高，八開約 35 cm，四開約 45–50 cm（主鏡頭 24–26 mm 估算）。
- 判斷（`ProcessingKit/KindClassifier.swift`、`TablePlane.swift`、`DepthMap.swift`）：有深度時先找桌面（固定種子的 RANSAC＋加權最小平方，斜拍也可以），再看紙張範圍（沒找到紙就用畫面中間）裡的東西高出桌面多少。門檻和理由見 `ProcessingKit/API.md`「1.5 Depth」。
  - **12/9 兩個紙杯的根本原因（`fix/kind-realdata`）**：分數卡的 relief 0.0% 不是量到 0，是**根本沒量**。亮度偵測器把白色紙杯當成「紙」（外框 23%／40%），程式在這個外框周圍一圈找桌面，那一圈大多是後面的牆（所以顯示 `rel ~1.01m`，是牆的距離），桌面點只有 12%／28%，低於 45% 就直接放棄，relief 那幾個數字沒算，卡片印出預設值 0。照片線索也沒問：第一個杯子外框壓在杯子上（IoU 0.48，舊規則要 < 0.3）；第二個外框 39.9% 剛好不到杯子 13.3% 的 3 倍。另外也查了深度圖方向、單位、外框座標對應，沒找到錯（深度圖依 EXIF 轉正、轉成 disparity、比例有檢查）；「深度圖的視角和照片不同」（例如換了鏡頭）無法從現有資料排除，所以加了檢查（下面）。
  - 修正：卡片沒量到的數字顯示「relief not measured」；比主體遠 2 倍以上的讀數（牆、房間、桌子外的地板）不拿來找桌面，也不算高出的東西；外框那圈找不到桌面時改看畫面中間，**只問不切**（卡片「outline rejected」）；外框說「平的」但畫面中間有高的東西 → 不下「平面」結論（`outlineDisagrees`）。
  - 深度可信度檢查：整張深度圖幾乎同一個值（差異 < 0.3%）→ 不用深度；深度相機的焦距和照片 EXIF 的焦距差 1.25 倍以上（視角不同）→ 不看外框、只問。（原本還有「檔案裡的對焦距離和深度差 2 倍以上 → 只問」，12/9 第二輪拿掉：那個 maker note 欄位不是對焦距離。）
  - 深度沒有可用的答案（不確定、太弱、或說「平的」但不到自動切換的把握）→ 照片線索照樣可以問。新規則 `objectAcrossOutline`：亮度偵測器的外框只蓋到一個東西的一部分（東西有 ≥ 12% 在外框外、外框有 ≥ 20% 不在東西上）、一個東西、不碰照片邊、不像方紙（fill < 0.8）→ 問「這張像是立體勞作嗎？」，不會自己切。兩個杯子的真實數字都會問；貼紙書封面、整張紙、紙上畫的圖都不問（單元測試）。
  - **12/9 第二輪（擁有者用這個分支的版本拍的 5 張分數卡）**：
    - A 皮革小包（1 倍、有深度、沒找到紙）：判成勞作 0.92，但被「對焦距離不合」壓到 0.70，永遠不會自己切。三張卡的 Apple maker note 0x000C 都是 1.0–2.4，深度量到的都是 0.20–0.22 m，所以**那個欄位不是對焦距離**。已拿掉這個檢查，卡片只印原始數字 `makernote 0x0C 1.00–1.62 (raw, unused)`；鏡頭那行不再寫 focus。
    - B 杯子（外框是亮度偵測器在桌上找的假紙，杯子插進外框）：relief 很大，但 edgeObj 28.6% 等於全部的 high、obj 0.0%：程式說杯子那塊「伸到照片邊緣」。杯子本身沒碰到照片邊（Vision 前景 sides 0），所以最可能是它在照片裡和後面伸到照片邊的東西（筆電、電扇之類，C 那張就有）相連，原本的 4 連通把它們算成一個東西，深度說不確定，只靠照片線索問。現在高起來的東西在深度跳一大段的地方（相鄰兩點差 8% 以上）就分開（`linkedComponents`）：杯子是自己的東西 → 勞作 0.92、會自己切。原本相連、靠深度才分開的那塊，要有主體範圍 2% 以上才算數（小碎塊仍算邊緣）；沒有外框時這種東西只問不切。
    - 另外加一層保險：亮度偵測器的外框、有很高的東西（≥ 外框 10%、高出桌面 ≥ 距離 35%，約 35 cm 拍時 12 cm）從照片邊緣伸進來 → 問（`tallAtEdge`）。手拿紙通常只高幾公分，維持「不判斷」；Vision 找到的紙也維持不判斷。
    - C 同一個杯子、後面有電扇和筆電：外框那圈只有 17% 是桌面 → 改看畫面中間；畫面四周只有 42.9% 是桌面（低於 45% 就放棄），照片線索也沒中（IoU 0.03、外框只有杯子的 1.5 倍）→ 什麼都沒問。現在：只看畫面中間、四周不到 45% 時，改用**四周的下半部**找桌面（直拍時下半部是近處的桌面，不會是後面的牆）；下半部要乾淨（≥ 45%、雜訊 ≤ 1%）、整圈至少 35%、主體範圍裡至少 15% 在這個桌面上、整圈在桌面後面的 ≤ 20%，才採用，而且**只問不切**。照片線索也放寬：東西幾乎都在外框外面（≥ 85%）、外框至少和它一樣大、一個東西不碰照片邊、整張照片沒有 Vision 的文件外框 → 問（`objectOnTable` 的「在旁邊」）。
    - D（0.5 倍、沒深度）會問、E（信封，Vision 找到紙）不問：照舊。
  - **12/9 第三輪（擁有者用 `ce2ee55` 拍的分數卡）**：
    - 對的（都是 craft 0.92 自動切）：白杯放淺色木桌（0.26 m、peak 53.9%）；透明琥珀色塑膠杯（0.22 m，亮度偵測器外框 86.1%、後面的盆栽在深度跳一段的地方分開 `split`、peak 51.6%）；立在保護套裡的 iPad（0.35 m，外框 78.6%、peak 49.5%）。同一個琥珀色杯子在舊版的卡片（外框落在後面的盆栽上、`unsure (edgeObject)`）用 `ce2ee55` 的規則會問（`tallAtEdge`；照片線索 `objectOnTable` 也會問）。
    - 錯的：Vision 找到紙的**平面**東西被問「這張像是立體勞作嗎？」——夾在透明套裡的學校聯絡簿（`craft 0.60 someRelief`：peak 9.7%、high 3.0%、rim 79%、sheet p98 1.6%）、孩子的拼貼畫（剪紙一層層貼上去、邊翹起來；`craft 0.60 someRelief`：peak 7.0%、high 3.0%、sheet p98 1.7%；更早一張舊版是 `craft 0.70 tall`：peak 9.0%、high 4.6%、sheet p98 2.5%）。原因：本子的厚度、透明套的邊、翹起來的紙層，高度剛好過「有點高」的線，舊規則就問。
    - 判斷修正（`KindClassifier.liftedPaper`）：**只在 Vision 找到紙時**，同時符合：紙上每一個高起來的東西（不碰照片邊的）最高點都低於距離的 12%（35 cm 拍約 4 cm，`tallest`）、高起來的部分和最大的那塊都 ≤ 紙的 6%、紙有 ≥ 15% 被墊高（一層層的紙、捲邊會墊高一大片；平紙上放一個東西不會）、用紙本身的平滑曲面扣掉後剩下的高度連第 99.5 百分位都低於 4.5%（`sheetP995`），而且第 98 百分位 < 3%（或：墊高的部分大多在紙的外圈 ≥ 50%、p90 < 5%、第 98 百分位低於 4.5%）→ 當成紙（平面 0.65，畫作不問；拍成勞作的話會問「平面畫作嗎？」）。單獨一本 1 cm 的筆記本也算紙（以前會問）。黏土（高起來 16%）、紙上一顆小黏土球（只佔紙 2%、紙沒被墊高）照樣會切或問。亮度偵測器的外框不適用這條（可能是桌子或盒子）。分數卡多了 `liftedPaper` 這個理由。
    - 去背修正（`DepthCutout.union`）：iPad 和透明杯子的去背結果把**後面同一張桌上的東西**（小包、木托盤、盆栽）也貼進去：它們在照片裡和勞作相連，舊的「高出桌面的區域」是一整塊，又在去背範圍 3% 內，就整塊加進來（還算成同一個部件，點選也拿不掉）。現在：高出桌面的區域在深度跳一段（相鄰差 5% 以上）的地方分開；只補「不比主體最遠那部分（去背範圍裡高起來的讀數的第 10 百分位）再遠 8% 以上」的；每一塊至少 25% 要落在去背範圍（放大 1%）上才補；很遠的背景（比畫面中間的桌面遠 2 倍）和桌面地平線以外的讀數不算高出。沒有 Vision、顏色法也失敗時的「只用深度去背」也一樣分塊，比最大那塊站得更後面的不要。
    - 整合者 12/9 原本想把自動切換改成「只問不切」，看到這輪結果（勞作都切對，錯在問到平面）改成**保留自動切換**（深度 ≥ 0.75），上架文字不動。
    - **審查修正（NO-GO 的必要項目）**：`704b5db` 比的是「面積最大那塊」的最高點和扣掉紙面後的第 98 百分位，紙被墊高時，上面的小勞作會被當成紙：聯絡簿或拼貼上放 3 cm 黏土、1 cm 筆記本上放 3 cm 黏土或 2.5 cm 小盒子（`ce2ee55` 都會自動切）、聯絡簿上立一根 10 cm 細柱（`ce2ee55` 會問），全部變成不問。現在改看**最高的那塊**（`KindScores.tallest`，分數卡 `top`）和第 99.5 百分位（`sheetP995`，分數卡 `sheet … p99.5`），這五個都回到 `ce2ee55` 的結果；三張平面卡照樣不問（p99.5 分別 4.0%、3.0%、2.2%，線是 4.5%，最早那張拼貼比較接近線）。
    - 已知取捨：Vision 找到紙、紙又被墊高一大片時，上面高出紙面不到距離 4.5%（35 cm 拍約 1.6 cm）、又比距離 12% 矮的小東西不會問（佔紙面不到約 0.5% 的極小東西，4.5%–12% 之間也可能不問）；去背時 Vision 只抓到物體近處一部分、遠的那部分比它再遠 8% 以上的，不會補（以前會）。
    - 已知限制（審查記下，這次不改）：`outlineTrusted` 來自 `method == .vision`，但 `PaperCandidates.swift`（`decide` 的補救那段）也把「有把握的 Vision 矩形補救」標成 `.vision`，所以「Vision 找到的就是紙」不完全對：一個盒子的頂面被矩形補救當成紙時，上面約 1.6 cm 以下的東西可能被當成紙層。
    - 回歸測試：`KindRealDataTests.swift` 的 `Round3Scene`／`KindRound3Tests`（三張平面卡不問、亮度偵測器外框不適用、黏土和小黏土球照樣、審查修正的五個小勞作（`smallCraftsOnALiftedSheetAreNotHidden`）、單獨的筆記本不問、三個勞作自動切、舊琥珀杯卡會問、麥克筆盒照樣、iPad 去背不含小包和托盤），`DepthKindTests.swift` 的 `objectStandingBehindIsNotPasted`（前面 6 cm 的盒子、後面 2 cm 的小包相連）。`tools/kind_port/check.py` 印出這幾張卡的舊規則和新規則結果，去背的移植在 `tools/kind_port/cutout.py`。
  - **12/9 第四輪（擁有者用 `3c4fb75`／`d69ad8d` 拍的分數卡，有 `top`、`p99.5`）**：
    - 對的：灰色床單上的冷氣遙控器（亮度偵測器外框 25.4%、0.22 m、raised 39.8%、peak 7.2%）、黑桌上的玩具娃娃（外框 22.2%、0.34 m、peak 21.7%），都是 craft 0.92 自動切，去背乾淨（娃娃頭髮之間有幾小塊黑桌子，小事，不追）。
    - **愛心抱枕（最嚴重）**：亮度偵測器把外框放在抱枕頂面（8.1%），深度很清楚——整個外框浮在桌面上方約距離的 14%（約 4.5 cm，桌面那圈 87.7% 對得很好，p50 14.0%、raised 97%）。舊規則把它當成「整張墊在書上的紙」（`raisedSheet`），畫面中間說是勞作 → 「外框和中間意見不合」不判斷 → 照片線索也沒問（物體在外框正中間、IoU 0.85、fill 0.57，對照片線索來說和「斜放的紙」一模一樣，這點只記下，不改）→ 保持畫作、拉歪外框裡的布紋。修正（`KindClassifier.objectTopHeight`，審查後改成看真的高度）：**亮度偵測器的外框**裡 ≥ 80% 都高出桌面，而且高度中位數 × 桌面距離 ≥ **3.5 cm**（抱枕約 4.5 cm）→ 外框是某個東西的頂面，不做「紙」的檢查，直接當成那個東西判（craft 0.92，自動切）。深度不是公尺單位、算不出距離時，改用「中位數 ≥ 距離 10%」而且**只問不切**。分數卡多一行 `outline floats above the table ~4.5cm → an object's top, not a sheet`。第一版用「距離的 10%」，審查發現 1 倍近拍（0.20–0.26 m）時，放在 2.5–3 cm 書或盒子上的畫就有 10–12%，會被自動切成勞作，所以改成實際高度：0.22 m 拍 2.5 cm、0.25 m 拍 3 cm、0.20 m 拍 2 cm 都不切（和第四輪以前一樣）。聯絡簿、拼貼、1 cm 筆記本更低。Vision 找到的紙不適用這條（畫放在盒子上，照舊只問）。
    - 這種外框也**不拿來拉正**（`ImageProcessor.renderDetection`）：只有深度對它的判斷是「有把握的勞作、而且是頂面」（第四輪的 `KindClassifier.outlineIsObjectTop`：craft、tall、≥ 0.75；第五輪改成 `flatRenderSkipsOutline`，見下面）時，畫作的成品才改用整張照片，「裁切」的四角從這個外框開始（`cachedCropSuggestion`）；家長按「改回畫作」也不會看到拉歪的布紋。審查發現第一版只看「外框浮起來」：手拿著畫、手伸到照片邊時，深度不下結論，但外框也浮起來，畫就不會被拉正，所以加了這個條件。判斷本身照樣讀原本的偵測結果。
    - **充電器去背（`DepthCutout.trimBackground`）**：問題在 Vision 的去背範圍本身就把插座、插頭、電線、檯燈、一部分牆都包進來（電線把它們連成一片），深度補洞的修正管不到。現在有深度時，先從去背範圍拿掉「站在後面的東西」：主體是去背範圍裡**最近的、不碰照片邊**的高起物（這張是充電器）；高起物如果碰到照片邊（或在深度分開前和碰邊的東西相連）、又比主體最遠的部分再遠 8% 以上，或不管碰不碰邊、比主體最遠的部分再遠 25% 以上，就拿掉（審查後改：第一版是「比主體的中間遠 2%」，被照片邊切到的勞作本身也會被拿掉，例如兩塊黏土、左邊那塊超出照片；或一大片 2 cm 的低勞作超出邊緣、旁邊有一塊 5 cm 的小零件）；很遠的背景、桌面地平線以外的讀數也拿掉；被拿掉的東西留下、只靠細細一條（平放的電線、檯燈的平底座）連到主體的部分也拿掉（侵蝕一格就斷的連接不算）。主體周圍一圈有一半以上是高起物（坐在別的東西上面，例如盤子上的毛球）、或沒有不碰邊的主體（勞作佔滿畫面），一律不動。之後才補勞作本身的高起部分（第三輪的 `union`）。
    - 已知取捨：在照片裡、離主體不遠、又沒碰到照片邊的東西（盒子後面的小包）不會拿掉（可能是勞作的一部分）；如果最近的高起物不是勞作（例如勞作前面放著一枝筆），後面的勞作在碰到照片邊、或比那枝筆最遠的部分再遠 25% 以上時，可能被誤拿掉（可用「補回筆刷」）。
    - 回歸測試：`KindRealDataTests.swift` 的 `Round4Scene`／`KindRound4Tests`（愛心會自動切、近拍放在 2–3 cm 盒子上的畫不切、深度沒有距離時只問、手拿著的畫照樣拉正、Vision 外框不適用、照片線索照舊不問；聯絡簿、兩張拼貼、筆記本、書上的畫都不是「頂面」；遙控器和娃娃照樣自動切；充電器只留下充電器、補洞也不會加回來；iPad 連小包和托盤一起被包進去時只留 iPad；只有 iPad、勞作超出兩邊、手拿著、大勞作超出邊緣加旁邊的小東西、盤子上的毛球、盒子後面的小包、被照片邊切到的黏土、超出邊緣的低勞作都不動）。`tools/kind_port/check.py` 跑同樣的場景，去背的移植在 `tools/kind_port/cutout.py`（`trim_keep`）。
  - **12/10 第五輪（擁有者在餐廳用 `a6c4519`、1 倍拍的分數卡）**：
    - **A 綠色美耐皿碗**：亮度偵測器的外框（20.1%）放在後面的店裡，外框那圈不是桌面（noPlane）→ 改看畫面中間；中間很乾淨（桌面一圈 ≥ 70%、edgeObj 0、大東西、好幾公分高），但「外框被退回就只問」把它壓在 0.70；畫作預覽還拉正了那條店面。修正：退回後中間的判斷**夠乾淨就照常自動切**（`KindClassifier.isStrongMiddle`：tall、≥ 0.75、桌面不是弱桌面且 ≥ `strongInliers` 70%、照片邊的高東西 < 1%、最大的東西 ≥ `strongObject` 5%、最高點 × 桌面距離 ≥ `strongHeight` 3.5 cm，新欄位 `KindScores.peakHeight`）；不夠乾淨照舊只問（`fallbackCapped`，分數卡 `outline rejected (noPlane ring …%) → middle of photo, ask only`；皺床單上的畫：皺摺跑到照片邊）。`fallback` 現在連外框那圈的 inliers 一起印。
    - **B 白瓷碗**：外框（12.2%）落在碗裡，整片浮起約 5–6 cm。外框是頂面時，外框裡面的判斷不是勞作就改用**畫面中間對整個東西的判斷**（`judgedOnMiddle`，分數卡 `judged on the middle of the photo`）：中間說 tall → 照常自動切，說別的勞作理由 → 只問。實際的碗和旁邊的黑盤子在深度上連到照片邊（卡上 edgeObj 很高），這時外框和中間都不下結論（和手拿著的畫一樣），不能切；所以加 `floatingTop`：浮起來的那一面本身是彎的（湯面、碗壁：`sheetP995` ≥ `curvedTop` 3%，**而且彎的部分 `sheetRaised` ≥ `curvedTopArea` 8%**；碗約 16%）→ craft 0.6、**只問**。審查（`814b49b`，NO-GO）：手拿著的紙只有沒手指壓著時才是平的（約 0.7%），拇指壓在紙前面（約佔紙 1–2%、高 1–1.5 cm、0.3–0.4 m）會把 p99.5 推到 3–6.5%，12 種組合有 11 種變成「問、預覽用整張照片」；加了面積條件後都回到「不判斷、照樣拉正」。合成場景：碗單獨放 → 自動切；碗連到超出照片的盤子 → 問。
    - **C 行動電源**：外框（8.8%）落在頂面，浮起約 3.2 cm，比 3.5 cm 低，舊規則什麼都沒問。修正（`KindClassifier.floatBand`）：浮起 `floatMinHeight` 2 cm 到 3.5 cm、外框或中間說勞作（中間要 ≥ 0.55）→ **只問**（上限 0.7），分數卡 `outline floats ~3.2cm → middle of photo, ask only`；≥ 3.5 cm 同第四輪；2 cm 以下照舊。
    - **拉正**：`KindClassifier.flatRenderSkipsOutline`（取代 `outlineIsObjectTop`）：深度說是勞作（自動切或問，≥ 0.55）、理由不是 `tallAtEdge`（那是問從照片邊伸進來的東西；拿高 10 cm 的畫照舊問、照舊拉正，審查修正），而且外框被退回（noPlane／noisy／holes）或浮起（頂面、或 ≥ 2 cm）→ 畫作預覽用整張照片，外框只當「裁切」的起點。深度問「勞作嗎」時按「保持畫作」（或自動切後按「改回畫作」），不會再看到拉歪的一條或一片空白頂面。手拿著的畫（深度不下結論）照樣拉正；Vision 的外框、沒有深度的照片照舊。
    - 已知取捨：1 倍近拍時放在 2–3.5 cm 盒子／書上、被亮度偵測器框到的畫，以前不問，現在會問（不會自動切），按「保持畫作」後預覽是整張照片，要自己按「裁切」（四角已在外框上）。外框被退回、中間很乾淨時，桌上高東西（杯子）旁邊的畫可能被自動切成勞作（以前只問）。B 這種碗連到照片邊的東西時只問、不自動切。
    - 回歸測試：`KindRealDataTests.swift` 的 `Round5Scene`／`KindRound5Tests`（A 自動切、不拉正；B 單獨的碗自動切、連到盤子時問、都不拉正；C 問、不拉正；1.5 cm 書上的畫照舊、2.5／3 cm 盒子上的畫可以問但不切；手拿著的畫、愛心、聯絡簿、拼貼、筆記本照舊），`KindRealDepthTests.rejectedOutlineFallsBackToTheMiddle`（紙杯：中間乾淨會切，加一條跑出照片的皺摺就只問）、`KindRound4Tests.handHeldDrawingKeepsItsOutline`（深度只問時也不拉正）、審查修正的 `KindRound5Tests.thumbOnAHeldDrawingIsNoCurvedTop`（拇指壓著的畫 12 種組合都不判斷、照樣拉正；連到盤子的碗照樣問；拿高 10 cm 的畫問、照樣拉正）。`tools/kind_port/check.py` 跑同樣的場景（170 項，0 失敗）。
  - **12/10 第六輪（10 張卡，拍的時候手機上是 `a6c4519`＝第四輪；第五輪沒上傳過）**：先用 `tools/kind_port` 把每張卡做成合成場景，在第五輪程式（`2069f8d`）上跑，再修第五輪仍然錯的。（卡片原圖有家裡的貓、孩子的畫、有版權的布偶和資料夾圖案，只看、不進 repo。）
    - 對的、照舊：(1) 黏了棉花的畫（Vision 14%、liftedPaper）不問、拉正；(3) 同一張聖誕畫 0.5 倍沒深度、Vision 找到紙、拉正；(4) 地毯上的貓 craft 0.92 自動切；(6) 闔上的 iPad 保護套 flat 0.70 level、拉正；(8) 雲朵抱枕 craft 0.92 自動切。
    - **(2) 咖啡桌上的 A4 聖誕畫**（站著拍、1 倍）：亮度偵測器把**整個桌面**（57%）當成紙，外框那圈是地板，「紙」浮起約 27 cm、碰到照片邊 → 第四輪 tallAtEdge 問「勞作嗎」、預覽整張照片；第五輪一樣會問，而且 tallAtEdge 照樣拉正，預覽會是拉正的桌面。修正（`KindClassifier.tableTopHeight`）：浮起來的外框是**家具大小**（高 ≥ 15 cm，而且面積 ≥ 40% 或碰到照片邊 `highAtEdge` ≥ 50%）→ 是桌面，不是東西的頂面；改用桌面自己的平面判斷桌上的東西（plane `top`，分數卡 `outline floats ~27.7cm, furniture-sized → a table top: judged on its own plane`）→ 畫是平的，不問。拉正（`ImageProcessor.sheetOnTable`）：在桌面裡找一張紙——Vision 的候選，或把桌面以外塗成桌面的顏色、偵測器再跑一次（`PaperDetector.detectInside`）——要在桌面裡、≤ 桌面 85%、≥ 照片 3%、像紙的比例（`PaperCandidateScoring.sheetsOnTable`），而且深度說它平平地躺在桌上，就拉正那張紙；找不到就照舊拉正整個桌面（桌面拉正後，上面的畫也是正的，只是沒裁切）。桌上站著的勞作照樣自動切；愛心、手拿的畫、18 cm 盒子勞作的頂面都不算桌面。
    - **(10) 透明資料夾裡的一疊作業**（約 1 cm，Vision 20.5%）：被問「勞作嗎」，因為 `top 21.7%`——紙上「最高的東西」把只有一兩個讀數的東西也算進去。卡片看不出那是資料夾上的反光雜點，還是旁邊的東西（盆栽、袋子）擠進外框一角；兩種都修：最高的東西要**大半在外框裡**（`tallestInside` 50%）而且**至少佔外框 0.1%**（`tallestMinShare`）。合成場景：反光雜點 → liftedPaper；旁邊 10 cm 的袋子 → 畫面中間說勞作、外框說紙 → outlineDisagrees；都不問。第三輪審查的 10 cm 細柱（約 0.14%）、3 cm 黏土照樣算。
    - **(9) 廚房檯面上的行動杯**（約 20 cm），左邊透明杯、右邊玻璃罐碰到照片邊：中間的判斷說 tall，但杯子在平面上和後面碰到邊的杯子連在一起、只靠深度跳開（split）→ 沒找到紙時一律只問（0.70）。修正：靠深度跳開的那塊**夠大（≥ 10%）而且真的高（最高點 ≥ 5 cm）**就照常自動切（`splitSureObject`、`splitSureHeight`，分數卡 `split (sure)`）；只有碰到邊的東西、或小塊的 → 照舊不切。
    - **(5) 梳子、(7) 地球儀**：亮度偵測器的外框被退回（那圈不是桌面），深度不下結論，照片線索問「勞作嗎」——問是對的，但預覽是拉歪的一條，因為第五輪只看深度的判斷。修正：外框被退回、而且最後的答案（**含照片線索**）是勞作時，畫作預覽用整張照片，外框只當「裁切」起點（`renderDetection` 這時會跑一次 `suggestKind`；`flatRenderSkipsOutline` 對照片線索的答案只看「外框被退回」）。一般的畫、手拿著的畫照舊拉正。
    - 已知取捨：家具大小的判斷只看高度、面積、碰邊，一個 15 cm 以上、頂面佔照片 40% 以上或超出照片的大勞作被偵測器框到頂面時，會改看它頂面上的東西（多半平的 → 不問）——很少見，以前會自動切。0.1% 的門檻離 10 cm 細柱（0.14%）不遠；如果卡 (10) 的高點其實是 4 個讀數以上、而且整個在外框裡，這條修不到，要看實機。
    - 回歸測試：`KindRealDataTests.swift` 的 `Round6Scene`／`KindRound6Tests`（桌面不是頂面、桌上的勞作照切、桌上的畫外框平平的；愛心、手拿的畫、盒子頂面不算桌面；行動杯自動切、只有碰邊的或小塊的不切；資料夾不問；五張對的卡照舊；梳子、地球儀照片線索問時用整張照片、外框沒被退回或手拿的畫照樣拉正；桌面裡的紙的篩選；偵測器在桌面裡找到白紙、空桌面找不到）。`tools/kind_port/check.py` 跑同樣的場景（198 項，0 失敗，也印出第五輪的結果）。
  - **12/11 第七輪（擁有者用 `b2003df`，含第六輪；同一本 A5 彩色摺頁，約 2 mm、橘金色、一條銀白斜帶、白色大標題，一半在深灰桌墊、一半在木紋桌面上）**：
    - **A（0.5 倍、沒深度、站著拍，摺頁約佔照片 5%）**：Vision 的文件和長方形偵測、亮度偵測器都沒找到紙（亮度偵測器的分數有一項面積 4–12% 的門檻，5% 的紙幾乎是 0；Vision 長方形要 ≥ 畫面短邊 20%），照片線索「一個前景、沒找到紙」（`objectNoSheet`）就問「勞作嗎」，預覽是整張照片。修正：(1) 沒找到紙時，看 Vision 前景遮罩的主要那一塊（`PaperDetector.maskSheet`）：取它外殼上最大的四邊形（和偵測器同一套 `hullQuad`／`orderQuad`），它填滿四邊形 ≥ 88%（交集／聯集；紙約 0.95，圓盤約 0.64）、用鏡頭焦距（EXIF）算出來的真實比例像紙（A4／A5／Letter／4:3／正方形／八開／四開，`aspectScore` ≥ 0.9）、≥ 照片 2%（`PaperCandidateScoring.isSheet`）→ 就是紙，邊角用 Vision 外框那套 `refine` 貼到邊上，拉正。外框來源記成 `foreground`（分數卡 `paper foreground`），和亮度偵測器一樣「不可信」：有深度時照樣量深度（盒子頂面一樣會被認出來），沒深度時不再跑照片線索（不問）。(2) 萬一沒當成紙：前景這一塊填滿四邊形（≥ 0.88）又不是長條（比例 ≤ 2:1，`ForegroundCues.looksLikeASheet`，分數卡 `fg … quad 0.95 1.50:1`）時，`objectNoSheet` 不問；圓的、不規則的照樣問。
    - **B（1 倍有深度、近拍）**：判斷對（flat 0.80 lowRelief，不問），但亮度偵測器的外框（7.8%、det 0.42）是摺頁的橘色那一塊（銀白那一角被切掉），拉正成 2.7:1 的長條、轉了 90°。1.2.1 的規則是「偵測器分數 ≥ 0.4 就用它」，其他候選根本沒被看。修正：偵測器的外框**可疑**（分數 < 0.5，或比例不像紙）時（`PaperDecision.detectorIsDoubtful`），找**包住它**（容差 6%）、不比它小、最多大 4 倍（不是底下的桌墊）、像紙的外框——前景遮罩那張紙，或 Vision 的文件／長方形（比例像紙、分數 ≥ 建議門檻）——取最小的那個（`sheetAroundDetector`）。審查（`ac483f5` NO-GO）修正：如果偵測外框本身形狀像紙、只是分數低，替換的只能是「同一張紙重新框」（0.9–1.3 倍，`aroundSameSheet`／`aroundMinShare`）——A4 畫放在 A3 餐墊上、偵測外框 det 0.45 時，原本會被換成餐墊；比例不像紙的長條（B）才可以長到 4 倍。方向照偵測器一向的排法（最水平的邊當上邊；平手時依照片直橫），之後自動轉正照舊。
    - 前景遮罩的四邊形量測：照片線索在 `measure` 的 200 px 格上算；找紙一律用 640 px 的 Vision 遮罩（`visionForeground`），不用勞作預覽的大遮罩，結果不會因為勞作預覽先跑而不同。**連拍收進時，每張沒找到紙的照片會多跑一次 Vision 前景**（640 px）。
    - 取捨：沒深度時，填滿四邊形、比例像紙的前景會被當成紙、不問——一個從正上方拍、頂面方方正正的盒子勞作不會被問（協調者決定：沒深度時，薄薄的長方形幾乎都是紙）；有深度時照樣會認出是勞作。這兩種情況（沒找到紙、偵測器外框可疑）多跑一次 Vision 前景（640 px，和照片線索共用快取）。
    - 回歸測試：`PaperCandidateTests.swift` 的 `Round7Masks`／`PaperRound7Tests`（A5 斜放的遮罩是紙、長邊在上；卡 A 的摺頁在透視下用 0.5 倍焦距是 A5；圓盤、3:1 長條、雪人不是紙；平平的長方形前景不問、圓的和雪人照樣問、沒有四邊形量測時照舊；沒找到紙 → 前景那張紙；可疑的長條 → 包住它的摺頁，不是桌墊；有把握的 A4 偵測外框、Vision 外框不動）。`tools/kind_port/paper.py` 是這幾條的 Python 移植，`check.py` 跑同樣的遮罩和外框（215 項，0 失敗；審查修正加了 A4 畫放在 A3 餐墊上）。真照片只在本機看過（用簡單的顏色門檻當作 Vision 遮罩：A 的摺頁 fit 0.91、0.5 倍焦距下 1.40:1；B 的 fit 0.96、1.48:1），不進 repo。
    - 回歸測試在 `KindRealDataTests.swift` 的 `KindCardTests`（用卡片的幾何做的合成場景；原圖是孩子的照片，不放 repo）；`tools/kind_port/check.py` 會印出舊規則和新規則的結果。門檻還是只用這幾張卡片和合成資料定的，下一輪請擁有者用「匯出原始照片（含深度）」傳原圖再調。
  - 有把握（≥ 0.75，只有深度能到）才自動切換；0.55–0.75 只問；沒有深度只問，不會自己切。
  - 貼紙、棉花算畫作；黏土算勞作；捲起或折起的紙、整張放在書上的畫只問不切；從畫面邊緣伸進來的手不算；Vision 找到紙時，本子的厚度、透明套的邊、一層層翹起來的拼貼算畫作（12/9 第三輪 `liftedPaper`）。
  - 沒有深度、拍成畫作時的新線索（`fix/camera-1x`，`KindClassifier.looksLikeObjectOnTable`）：1.5.0 實機的「白大理石桌上的麥克筆盒」沒有深度時，亮度偵測器把半張白桌子（47.5%）當成紙、整片刷白，盒子擠在角落，也沒問。現在：外框只有亮度偵測器找到（Vision 的文件外框沒給）、Vision 前景是一個小東西（1–35% 畫面、≤ 3 塊、最多碰到照片一邊）、不是外框本身（IoU < 0.3）而且外框至少大 3 倍、它不在外框正中間（縮成 75% 的外框裡不到 90%）、也沒有 Vision 文件外框（≥ 0.5）對上它（那是白桌上的白紙）→ 問「這張像是立體勞作嗎？」，不會自己切。故意保守：Vision 找到紙的畫（包括 15–20% 的貼紙著色本）、畫在紙中間的圖、盒子剛好在白桌正中間，都不問。
- 編輯器（`UI/KindAdviceBanner.swift`、`UI/EditView.swift`）：
  - 自動切換時，提示列換成「看起來是立體勞作，已切換成「勞作」」＋「改回畫作」，免費版多一行「勞作免費試用剩 N 次」。不確定時是「這張像是立體勞作嗎？」＋「改成勞作」「保持畫作」。
  - 只在這次開 App 拍或匯入的作品、第一次打開編輯器、還沒收進時判斷一次（`AppModel.claimKindCheck`）。使用者自己按過切換就不再動。連拍後在便利貼按「全部收進」不判斷，所以不會在沒看到的情況下用掉勞作試用。
  - 免費版：卡片是關於勞作時（自動切換或問句）都顯示勞作剩餘次數。自動切成勞作的卡片出現後，「收進這次」「存到手機」要等 1 秒才能按，避免逐張看便利貼時，給上一張的連點用掉勞作試用。
  - 自動切換的卡片還沒出現過（第一張預覽出來前就打開了調整／筆刷，卡片被面板蓋住；或按鈕剛能按、卡片的 onAppear 還沒跑的那一格畫面）時按「收進這次」「存到手機」：只關掉面板、讓卡片出現（1 秒等待從這時開始），這一下不收也不存、不算額度（`EditView.revealUnseenKindSwitch`、`KindAdvice.keepWaitsForCard`）。
  - 自動切成勞作後按「改回畫作」（或拍的時候是勞作、在編輯器改成畫作）：畫作預覽出來後補跑一次自動轉正（`EditModel.setKind`）。以前編輯器第一次檢查時是勞作就記成「做過了」，編輯器不轉、存檔時卻會轉，兩邊不一樣。
  - 卡片還沒出現就離開編輯器：自動切換不算數，改回原本的類型，下次打開這張再判斷一次（`AppModel.rearmKindCheck`）。
  - 按「保持畫作／保持勞作」算回答過，之後比較慢的那次判斷不會再問。
- 額度：「收進這次」改成用畫面上的類型計算（以前在編輯器切了類型馬上按收進，會算成舊的類型）。
- 深度去背（`ProcessingKit/DepthCutout.swift`）：只用在 1.5 建立的作品（`ProcessingRecipe.version` 2，1.5 一律明寫）；舊作品重算結果完全不變。recipe 沒寫 `version`、或作品的 recipe 是空的／讀不到時，一律當 1.4（版本 1，不用深度）。高出桌面、和 Vision 去背範圍連在一起的部分補進來（白勞作放白桌子），只加不減；12/9 第三輪起在深度跳一段的地方分塊、不補比主體站得更後面的東西、每塊至少 25% 要在去背範圍上（見上面「12/9 第三輪」）。Vision 和顏色法都失敗時，改用高度去背。
- 匯入：照片 App 的人像照片如果帶深度就用；沒有就只看照片本身的線索（只問不切）。深度圖的格式轉不成 disparity（`availableDepthDataTypes` 沒列）的怪檔案當成沒有深度，不會閃退。
- 檔案大小：開深度的照片多一張深度圖（約 768×576，HEIC 裡壓縮存放），估計每張多 0.1–0.5 MB（約 5–20%）。iCloud 同步的原圖也跟著變大；成品圖、縮圖不變。測試工具會顯示原圖大小，實機量過再更新這裡。
- **測試工具**（只有 TestFlight 和 Debug 版）：設定 → 關於 → 連點「版本」7 下 → 出現「測試工具」區。
  - 12/9（`fix/kind-realdata`）：分數卡第一行是 EXIF 的鏡頭（例如 `lens "back triple camera 6.765mm f/1.78" · 24mm`），工具開著時拍的照片多一行相機紀錄 `shot by WideAngleCamera · zoom 2.0 (1×) · depth on→WITH · lensPos 0.12`（哪一顆鏡頭真的拍的；存在 App 裡的 `Diagnostics/captures.json`，最多 80 筆，關掉測試工具就清掉；App Store 版不寫）。分數卡最下面「匯出原始照片（含深度）」：用系統分享把原圖（相機原樣的 HEIC，含深度圖）和一個 JSON（裝置、鏡頭、倍率、深度、對焦、判斷分數）傳出去。**這些原圖是孩子的照片，不要放進公開 repo**，只放在本機或專案附件。
  - 「相機改用 1 倍（測試用）」取代「相機改用 0.5 倍（測試用）」：有切換鈕的 iPhone 打開相機時從 1 倍開始（有深度），測深度用。
  - 「顯示畫作／勞作判斷的分數」：編輯器提示列上方的黑底小字，相機上方幾行深度狀態：ON 或為什麼沒開、`zoom 2.0 = 1×`、`switch auto/restricted/locked`（虛擬裝置的鏡頭切換設定）、`now WideAngleCamera／UltraWideCamera`（iOS 現在用哪顆，近拍時會變）、`last photo WITH/NO depth`（剛拍的那張有沒有深度）。編輯器的分數卡多了 `paper detector area 47.5% det 0.62`（area 是外框面積，不是信心；det 是亮度偵測器自己的分數）和 `fg … mid … doc …`（下面「判斷」）。
  - （`fix/camera-1x` 的「相機改用 0.5 倍（測試用）」已經拿掉，換成上面的「相機改用 1 倍（測試用）」；舊開關的設定值打開或關掉測試工具時會清掉。）
  - App Store 版連點沒有反應；從 TestFlight 換成 App Store 版時，開 App 會自動清掉（只在 StoreKit 確定是 App Store 版時才清；沒網路、查不到就保留）。
- 沒有 Swift 編譯器時：`python3 tools/kind_port/check.py`（numpy、scipy）用判斷程式的 Python 逐行移植跑同樣的深度場景和預期，改門檻前先在這裡試；改了 Swift 的 `KindClassifier` 要同步改 `tools/kind_port/classify.py`（12/9 第二輪起照片線索也移植了；只有視角檢查沒移植）。
- 單元測試：`FridgeMuseumTests/KindRealDataTests.swift`（12/9：紙杯場景的回歸測試——外框在杯子上、後面有牆，舊程式找到牆、放棄；新程式量得到 relief、判成勞作；外框退回畫面中間、外框說平但中間有高東西、沒量到不印 0、整張同值、視角不同、maker note 0x0C 只是診斷（12/9 第二輪改：以前測「對焦距離不合只問」）、兩個杯子的真實數字會問、畫作不問、用遮罩量的杯子、深度沒答案時照片線索照樣問、「太近了」偵測、相機紀錄、EXIF 鏡頭、匯出檔案；12/9 第二輪的 `KindCardTests`：卡片 A 小包會切、B 杯子插進假外框會切、C 杯子前有電扇筆電會問、D 會問、E 不問、「在外框旁邊」不問貼紙書／整張紙／斜放的紙／從旁邊伸進來的手臂、從照片邊伸進假外框的高東西會問、深度跳一段就分開；12/9 第三輪的 `KindRound3Tests`，見上面）。`FridgeMuseumTests/DepthKindTests.swift`（合成深度圖：平面、傾斜、凸起、雜訊加破洞、貼紙和棉花、黏土、捲紙、書上的畫、手、地板、去背補洞、相機開深度的規則；`fix/camera-1x` 加了 0.5／1 倍的規則、白桌上的盒子會問、畫作不會問（合成數值和合成遮罩各一組））。
- **只能實機驗證**（12/9 起多了）：第七輪：Vision 前景遮罩在真的摺頁上是不是乾淨的一塊（銀白斜帶、白字有沒有被挖掉；fit 門檻 0.88）、從正上方拍的方盒子勞作沒深度時會不會被當成紙；第六輪：偵測器在真的大理石桌面上找不找得到那張畫（`detectInside`，只用合成圖測過）、家具大小的門檻（15 cm、40%、碰邊 50%）、資料夾那張的高點到底是什麼（0.1% 門檻）、行動杯那條（10%、5 cm）會不會讓「碰邊的東西前面的小擺設」被切；第五輪的「中間夠乾淨」門檻（桌面 70%、照片邊 < 1%、最大的東西 5%、3.5 cm）會不會讓「外框被退回、旁邊有杯子的畫」被自動切；「浮起來的面是彎的」（3%）會不會把手拿著、彎得厲害的畫判成要問；2–3.5 cm 那段會不會常問到放在書上的畫；第四輪的去背修剪（`trimBackground`）在真的照片上會不會把勞作本身切掉一塊（例如勞作前面放著別的東西、勞作很大又超出照片邊）；愛心那條（高 ≥ 3.5 cm、≥ 80% 高出）會不會把放在 3.5 cm 以上的盒子上、被亮度偵測器框到的畫判成勞作；去背時去背範圍底下高出桌面的讀數不到 16 個就不用深度補（`DepthCutout.union` 的 `minSubjectReadings`）——例如 Vision 只抓到平平的底座、白勞作在去背範圍的洞裡，以前會補，現在不補，要看實機會不會常遇到；第三輪的 `liftedPaper` 門檻（只用三張卡和合成資料定）在別的本子、作業簿、厚卡紙、立體卡片上會不會漏問或多問；去背分塊（深度跳 5%、遠 8%、25% 在去背範圍上）在真的深度圖上會不會把勞作本身切掉一塊（例如很長、往後延伸的勞作）；「太近了」提示的門檻（lensPosition 0.03／0.8 秒、一直對焦 2.5 秒）在真機上會不會太敏感或太遲鈍；12/9 第二輪的新門檻（深度跳 8% 就分開、下半部桌面、`tallAtEdge`、「在外框旁邊」）在真的深度圖上準不準，尤其是背景很亂、沒找到紙時會不會多問；深度相機焦距（calibration）和照片焦距的比例實際是多少。以下是原本的：哪些手機真的拿得到深度；開深度後的快門延遲、發熱、近拍鏡頭切換（近拍時那張有沒有深度、會不會糊）；0.5／1 切換時預覽頓多久、手電筒會不會被關掉、連拍中切換；真實深度的雜訊和門檻；照片變多大；人像照片匯入；「白桌上的盒子會問」的門檻（只用合成數值測過）。
- iPad：編輯器提示列的位置多了一張卡片（和「這張好像收過了」同一個位置），UI/UX 專家代理審過（GO）。卡片上的按鈕點擊範圍 44 pt。
- 截圖：「iOS Screenshots」的 `only` 填 `kind-switched`（自動切成勞作）、`kind-ask`（問句）、`school-calendar`（學期制度設定頁）才拍，預設清單沒有。
- 上架文字（12/8 審查後改，`appstore/metadata.md`、`docs/support.html`、`docs/privacy.html`，中英日）：只說「帶有深度資訊的照片（例如人像模式拍的）」有把握時才自動切換，不說「拍得到深度的 iPhone」；What's New 拿掉「勞作去背更準」，描述只留一句「和桌面顏色很像的部分比較不會被去掉」。實機測過、相機真的拿得到深度後，再決定要不要寫回相機（`fix/camera-1x` 先不改上架文字，等擁有者用新版實測）。審查備註加了一句：連點「版本」7 下會出現給 TestFlight 測試者的測試工具，App Store 版不會出現（2.3.1）。

### 1.3.0 主畫面小工具（已合併 main）
- 小／中／大三種尺寸。薄荷冰箱門底色、白相紙上的作品、水果磁鐵（依作品 id 固定 lemon/tomato/berry），下面是小朋友名字和日期（系統依語言顯示 zh-Hant／en 日期）。每 3 小時（00、03、06…點，當地時間）換一件；同一個時段一定是同一件（`WidgetSchedule`：第 n 個時段顯示第 n mod 件數件，一整天依序輪過去）。點作品打開 App 到那件作品頁（`fridgemuseum://artwork/<uuid>`）。美術館沒有作品（或 App 還沒寫過資料）：冰冰＋「拍第一張作品吧」。
- 選哪些：收進美術館的（`isKept && !isSample`）、有成品圖或小圖的，最多 24 件：最愛優先，其次最新（作品日期）；輪播順序是新到舊。
- 資料流：App 存檔（任何 ModelContext 的 `didSave`，包括編輯、刪除、同步整理）後最多 30 秒寫一次、開 App 寫一次、進背景立刻寫（`App/WidgetSnapshot.swift`，背景執行緒、自己的 ModelContext）。寫到 App Group `group.tw.starlight.fridgemuseum`：`WidgetImages/<id>-<renderVersion>.jpg`（長邊 ≤ 600、JPEG 0.85；已存在就不重做）＋ `widget.json`（原子寫入），寫完才刪沒用到的圖，內容有變才 `reloadAllTimelines()`。小工具不開資料庫。拿不到 App Group 容器（模擬器未簽名、描述檔沒有 App Group）就安靜跳過；單元測試、DemoMode 不寫。
- 程式：`Shared/WidgetModel.swift`（App 和小工具都編譯：路徑、JSON、選作品、時段；測試 `FridgeMuseumTests/WidgetModelTests.swift`）、`App/WidgetSnapshot.swift`、`FridgeMuseumWidget/`（extension、自己的 String Catalog、素材是 App 冰冰／磁鐵 SVG 的複本，沒有新美術；字型用系統圓體，不帶字型檔）。點小工具：`FridgeMuseumApp.onOpenURL` → `AppModel.widgetArtworkID` → RootView 關掉設定頁、回首頁再推作品頁（冷啟動也會開）。相機全螢幕或付費頁開著時，作品頁推在底下，關掉才看到（沒特別處理）。
- 簽名（只在「上傳」時跑，push 的模擬器測試驗證不到）：`ci/ci_sign.py` 多登記 `tw.starlight.fridgemuseum.widget`、兩個識別碼都開 `APP_GROUPS`、用同一張憑證做兩個描述檔（`FridgeMuseum AppStore CI`、`FridgeMuseum Widget AppStore CI`），並檢查兩個描述檔裡真的有這個 App Group，沒有就停下、印出下面的步驟。憑證規則沒改（不主動刪，608cebd）。`ios.yml` 不再傳全域 `PROVISIONING_PROFILE_SPECIFIER`，改傳 `FM_APP_PROFILE`／`FM_WIDGET_PROFILE`，由 `project.yml` 兩個 target 的 Release 設定各自取用；export.plist 的 `provisioningProfiles` 帶兩個識別碼。

**Albert 要手動做一次（Apple 沒有開放 API），上傳 1.3.0 之前：**
1. 打開 https://developer.apple.com/account/resources/identifiers/list/applicationGroup → 右上「＋」→ 選 **App Groups** → Continue → Description 填 `Fridge Museum`、Identifier 填 `group.tw.starlight.fridgemuseum` → Continue → Register。
2. 跑一次「準備 App 識別碼」https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/bundle-id.yml （會登記 `tw.starlight.fridgemuseum.widget` 並在兩個識別碼開 App Groups 功能）。
3. 打開 https://developer.apple.com/account/resources/identifiers/list → 點 **tw.starlight.fridgemuseum** → 在 App Groups 那一行按 Configure（或 Edit）→ 勾 `group.tw.starlight.fridgemuseum` → Continue → Save（問描述檔會失效選 Confirm）。
4. 回列表點 **tw.starlight.fridgemuseum.widget**，同樣勾 `group.tw.starlight.fridgemuseum` → Save。
5. 之後照常按「上傳」。沒做第 1、3、4 步時，上傳會停在「簽名準備」並顯示這些步驟（會多建立一張上架憑證，Apple 上限內沒關係）。

**只能實機驗證：** 三種尺寸在不同 iPhone（SE／mini／Pro Max）上的版面與深色模式；新增、刪除、改圖、轉向後小工具在 30 秒內更新；App 被關掉時（進背景那次寫入）是否來得及；3 小時輪播（Apple 會依電量排程，不一定準時）；點小工具冷啟動／熱啟動都打開那件作品；被刪掉的作品顯示「找不到這件作品」；小工具記憶體（30 MB 上限，圖 ≤ 600 px 應該很寬鬆）；上傳流程（兩個描述檔、App Group）第一次跑。

### 1.3.0 家庭美術館（已合併 main）
- 不同 Apple 帳號共用一個美術館。設計與實作時的調整見 `PLAN-1.3.md` §A（含「實作時定下或調整的」）。
- 程式：`ArchiveKit/FamilySyncPolicy.swift`（模式決策、變更比對、衝突、record 欄位對應，全部可單元測試）、`App/FamilySync.swift`（CKSyncEngine、建立／邀請／加入／離開／停止分享、接受邀請的 app／scene delegate）、`ArchiveKit/ArchiveStore.swift`（`family.store`、個人 ⇄ 家庭複製）、`UI/FamilyViews.swift`（設定頁區塊、加入確認頁）、`UI/StoreBridge.swift`（`FamilyAccess`：家庭模式大家都是完整版）。測試：`FridgeMuseumTests/FamilySyncTests.swift`。
- 每次開 App 只開一個資料庫（個人 `default.store` 或家庭 `family.store`），切換都是「重新打開 App」生效。**個人資料庫永遠不刪不清**：建立／加入是把作品複製進 family.store，離開／停止分享／被移除是複製回個人。
- 館長：私人資料庫 zone `FamilyMuseum` + zone-wide CKShare。家人：共享資料庫。只同步收進美術館的作品（`isKept && !isSample`）和小朋友。
- Info.plist 加了 `CKSharingSupported`（project.yml）。
- 審查（NO-GO）後修正：讀不到的圖檔不當成沒有圖（重抓，不套用、不上傳）；離開／停止分享前先送出本機變更，「直接離開」也一定把沒上傳的作品複製回個人美術館；停止分享沒做完會在下次開 App 接著做；邀請只開放受邀的人；防誤刪改成按比例；刪除小朋友時他的作品會同步成未分類。細節見 `PLAN-1.3.md`。

**擁有者要手動做的（上傳第一個 1.3.0 TestFlight 之前）**
1. 跑「CloudKit 資料結構（開發環境）」流程：https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/cloudkit-schema.yml （`schema.ckdb` 新增了 `FMArtwork`、`FMChild`、`cloudkit.share`，原有的不變）。**`cloudkit.share` 是 2026-11-04 補的**：第一次實機測試按建立家庭美術館跳「iCloud 暫時無法使用」，因為正式環境沒有分享的類型，存 CKShare 被拒。
2. https://icloud.developer.apple.com/dashboard/ → 選容器 → Development → Schema 確認有 `FMArtwork`、`FMChild`、`cloudkit.share` →「Deploy Schema Changes…」→ Deploy。TestFlight／App Store 用正式環境，沒部署的話建立家庭美術館後上傳會失敗（設定頁顯示「暫時無法同步」）。

**只能實機驗證的**（兩支手機、兩個 Apple 帳號）：建立 → 邀請（訊息、LINE＋加電話/email）→ 點連結打開 App（App 開著／沒開兩種）→ 加入確認頁 → 重新打開進入家庭美術館；雙向新增／編輯／刪除作品和小朋友、推播即時更新、大量作品第一次上傳；離線編輯後連線；兩支同時改同一件（衝突後圖片不會不見）；離線時「直接離開」（沒上傳的作品要出現在個人美術館）；停止分享時沒網路、下次開 App 自動接著停；家人離開（有／沒有複製）、館長停止分享（家人手機自動複製並提示）、在系統分享畫面「停止分享／移除我」；同步中登出 iCloud；館長 iCloud 空間不足；家人沒買也能用完整版、館長離開後回到免費版的額度；館長自己的 iPad 點邀請連結。CloudKit 本身沒辦法在 CI 測（模擬器版本沒簽名、沒有 Apple 帳號）。

### 1.2.2 暗光／白桌子找紙（`fix/1.2.2`）
- 擁有者回報：餐廳／家裡暗暗的暖光、白色大理石桌（紋路、反光）上常找不到紙邊。實測（他的照片貼一張白紙）：大理石本身的邊緣對比約 2.5–4.5，沒有影子的白紙邊約 5–9，有一點影子約 20–40；1.2.1 規定 Vision 外框底下對比要 ≥ 5，剛好把對的外框丟掉。
- 找紙：**先跑和 1.2.1 一模一樣的判斷**（`PaperDecision.legacy`），1.2.1 會裁的照片結果完全相同；只有 1.2.1 會用整張照片時，才用新的「多個偵測器提案、一個分數決定」補救（`PaperCandidateScoring.rescue`：Vision 文件偵測 ≥ 0.3、矩形偵測、移植偵測器沒把握的外框；形狀 × 證據）。補救只在外框像紙、≤ 95% 畫面、邊緣對比 ≥ 4，且有 1.2.1 等級的 Vision 文件（或邊緣在 4–8 的淡邊範圍）時才裁切，否則只當「裁切」的起始角。
- 找不到紙：仍用整張照片（紙填滿畫面時才不會被切到），提示改成「找不到紙的邊，可以拖四個角，或在白桌子上墊一張深色的紙」；打開「裁切」時四角先用虛線顯示在建議位置（弱外框，沒有就內縮 12%），拖了才生效（只為了轉向打開裁切不會被裁掉）。
- 相機：即時外框仍是 Vision 文件偵測約 8 次／秒；文件偵測不確定時才跑矩形偵測，最多每 0.3 秒一次（發熱）。暗光判斷用畫面 EXIF 亮度（Bv），沒有就用 ISO＋快門估、畫面太暗也算，進入要持續 1 秒、離開 1.5 秒（`CaptureKit/LowLight.swift`）。左上新增手電筒鈕（有手電筒的裝置才顯示；模擬器、DemoMode 截圖不會有），暗的時候變黃框，冰冰提示「有點暗，開手電筒會更清楚」。手電筒只由使用者打開；離開相機、App 進背景就關；系統自己關掉（過熱、中斷）就接受、不再打開。拍照閃光燈維持關閉。
- 只能實機驗證：暗光判斷的門檻（Bv < 0 進入、> 1 離開）在真實餐廳／家裡是否合適；手電筒在三鏡頭虛擬裝置上的行為與發熱；白大理石上 Vision 文件／矩形偵測的實際效果。

### 1.2.0 分享卡片（`feat/share-card`）
- 作品頁「分享」鈕改成選單：分享照片（原本的匯出）／分享卡片 直式 4:5／方形；「更多」選單也有分享卡片。免費、不算額度，只輸出一張 JPEG（不附文字，LINE 收到乾淨的圖）。
- 版面全在 `UI/ShareCardLayout.swift`（純計算，`ShareCardTests` 測）：薄荷冰箱門＋白相紙＋水果磁鐵（依作品 id 固定選 lemon/tomato/berry）＋奶油色說明牌＋冰冰標誌；說明牌優先，畫縮小、字不縮。繪製與 ImageRenderer（1080 寬、不透明、sRGB、JPEG 0.9）在 `UI/ShareCardView.swift`。
- 字型：Huninn／Chiron 是子集，**沒有全形空白 U+3000**——卡片文字一律把空白、換行、U+3000 換成半形空白；子集缺的字（罕見名字）靠 cascade list 退到系統圓體／PingFang，不會變豆腐。新增文字前先查字型 cmap。
- DemoMode 場景 `share-card`（全螢幕顯示卡片，給截圖用）。實機待測：分享選單在 SE／mini 與大字體下的樣子、LINE 收圖。

### 1.2.0 iCloud 同步（`feat/icloud`，已併入 `fix/1.2.0`）
- 完整版功能。只用使用者自己 Apple 帳號的 **CloudKit 私人資料庫**（容器 `iCloud.tw.starlight.fridgemuseum`），同一個 Apple 帳號的裝置之間同步；不同 Apple 帳號之間不分享（之後的版本再說）。免費版完全照舊只在手機上，設定頁有「iCloud 同步（完整版）」一行，點了開付費頁。
- 程式：`App/CloudSync.swift`（開店、帳號檢查、狀態、事件監看）、`ArchiveKit/SyncPolicy.swift`（決策、待收作品歸屬、重複合併，全部可單元測試）、`UI/SyncIntroSheet.swift`（第一次說明）、`ArchiveKit/ArchiveStore.swift`（`.private(容器)` 或 `.none`，同一個檔案）。測試：`FridgeMuseumTests/CloudSyncTests.swift`。
- **每次開 App 只決定一次**要不要同步（完整版 + 開關 + 看過說明 + iCloud 帳號可用）；開關、購買、退款、登入登出都是「下次打開 App 生效」。同一個檔案不會同時有兩個 container。關掉同步＝同一個檔案用 `.none` 開，手機上的資料一筆都不刪。
- 已知、改不了的 Apple 行為：同步開著而 App 正在執行時登出 iCloud（或在 iOS 設定關掉這個 App 的 iCloud），NSPersistentCloudKitContainer 會把已同步的資料從手機移除（Apple 說是隱私設計），重新登入同一個帳號會回來；還沒上傳的修改可能遺失。啟動前先查帳號狀態，能避開「App 關著時登出」這種情況。隱私權頁、支援頁有寫。
- 待收作品（還沒收進的）也會同步，但只屬於拍它的那台裝置（`originDeviceID`）：別台的便利貼、全部不要、全部收進、繼續都不會碰它；超過 7 天沒人處理才當成無主。帶著成品圖同步過來的作品不會重算；沒帶成品圖的，10 分鐘後在這台算一次。
- 重複：新手機用舊手機備份還原、兩台都開同步，會各上傳一份（同 id）→ 依「裝置 id 字串最小的那份」留下那筆紀錄（固定順序，避免兩台各刪一份），但欄位內容取「最後編輯」的那份（`modifiedAt`，每次家長編輯都會 `touch()`；標籤取新的那組，不聯集）；兩台各自新增同名的小朋友（生日相同或其中一個沒填）也會合併。
- 帳號檢查：同步過的手機每次開 App 都要確認還是同一個 Apple 帳號（帳號狀態和使用者一起查，最多等 3 秒）；帳號不同或沒網路確認不了 → 這次不同步（設定頁顯示原因）。換了帳號只能換回原本的帳號才會繼續——**沒有「改用新帳號」的按鈕**：清掉記住的帳號、用新帳號開同步時，NSPersistentCloudKitContainer 會把舊帳號同步過的資料從手機刪掉，做不到安全；支援頁請使用者關閉同步並來信。之後要做的話，得先把資料搬到另一個沒有同步紀錄的新資料庫再開同步。上傳失敗（空間不足等）時設定頁一直顯示問題，直到上傳成功才顯示「已同步」。
- 已知限制（實機測試時注意）：用「從沒同步過」的舊手機備份還原到新手機、而舊手機也繼續用時，兩台的副本 id 相同；如果新手機的 UserDefaults 沒跟著還原（例如只還原 App 資料），兩份會被標成同一台裝置，重複合併不會處理（同一台裝置的副本永遠不刪），美術館會看到重複的作品。
- 編輯器套用修改時，新的處理參數和 processingState = pending 一起存；成品圖算完才改成 done。別台不會看到「新參數＋舊成品圖＋done」。同步過來、超過 10 分鐘還沒完成的作品（含合併後成品圖對不上參數的）會在這台重算。
- **資料結構（`ci/cloudkit/schema.ckdb`）在 review 後改過**（新增 `CD_modifiedAt`、字串欄位的 `_ckAsset`）：部署到正式環境前要重跑「CloudKit 資料結構（開發環境）」流程再部署；如果已經部署過舊版，也要再跑一次＋再部署一次（只會新增欄位）。

**擁有者要手動做的（送 1.2.0 之前，照順序；做過一次就好）**
1. 建 iCloud 容器：https://developer.apple.com/account/resources/identifiers/list/cloudContainer → 右上「＋」→ 選「iCloud Containers」→ Continue → Description 填 `Fridge Museum`、Identifier 填 `iCloud.tw.starlight.fridgemuseum` → Continue → Register。
2. App 識別碼開 iCloud 和推播：（已完成）跑「準備 App 識別碼」流程https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/bundle-id.yml ，`ci_sign.py` 會用 API 打開 iCloud（含 CloudKit）和 Push Notifications。（或手動：下一步的頁面勾 iCloud、Push Notifications）
3. 把容器指派給 App（Apple 沒有開放 API）：https://developer.apple.com/account/resources/identifiers/list → 點 `tw.starlight.fridgemuseum` → iCloud 那一列按「Edit」（或 Configure）→ 勾 `iCloud.tw.starlight.fridgemuseum` → Continue → Save（會提示描述檔失效，沒關係，雲端打包每次重做）。
4. 建 CloudKit 資料結構到「開發」環境（沒有 Mac 的做法）：
   - https://icloud.developer.apple.com/dashboard/ → 右上帳號 → Settings → Tokens → 新增 Management Token → 複製（只顯示一次）
   - 貼到 GitHub Secret `CLOUDKIT_MANAGEMENT_TOKEN`：https://github.com/albertliuspielbery-cloud/fridge-museum/settings/secrets/actions
   - 跑「CloudKit 資料結構（開發環境）」流程：https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/cloudkit-schema.yml
   - （有 Mac 的話更準：Debug 版加啟動參數 `-FMInitCloudKitSchema`，用 SwiftData 模型自動建立。）
5. 部署到「正式」環境：https://icloud.developer.apple.com/dashboard/ → 選容器 → Development → Schema 確認有 `CD_Artwork`、`CD_Child` → 「Deploy Schema Changes…」→ Deploy。**TestFlight 和 App Store 版本都用正式環境**，所以要在上傳第一個 1.2.0 TestFlight 之前做完，不然同步會失敗（設定頁顯示「暫時無法同步」）。之後只要改了資料模型（新增欄位）就要重做 4、5；已部署的欄位不能改名或刪除。
6. 照常跑「iOS App」上傳 TestFlight。1–3 沒做完的話打包會因描述檔缺 iCloud 容器而失敗——**合併到 main 之後，連 1.1.x 的修正版也會受影響**，所以 1–3 要在合併前做。

**只能實機驗證的**：兩台裝置同一個 Apple 帳號互相出現作品、刪除同步、推播即時更新；從 1.1.0 升級後舊作品是否全部上傳；關同步後資料還在、再開能補上傳關閉期間的作品；iCloud 未登入／空間不足的狀態顯示；購買後說明頁、退款後下次開 App 停止同步；備份還原的新手機重複合併；同步中登出 iCloud 的行為。CloudKit 本身沒辦法在 CI 測（模擬器版本沒簽名、沒有 Apple 帳號）。

---

## 5. 網頁測試版（`web/`）

- `web/index.html` = 測試網頁原始碼（artifact 的 kidart.html，0.9.0）。發布到 artifact 時要一起附檔：`samples/flat.jpg`、`samples/craft.jpg`、`ml/ort-wasm-simd-threaded.wasm`、`ml/ort-wasm-simd-threaded.mjs`、`ml/ort.wasm.min.js`，以及 **`ml/u2netp-onnx.wasm`（內容就是 `ml/u2netp.onnx`，因為 artifact 不收 .onnx 副檔名）**。
- 用 Artifact 工具更新同一個網址：`url = https://claude.ai/artifact/MQTbRzJLuHZUzNpgRvADPf`，先 read 再 publish。capabilities 有 `downloads`。
- 除錯：網址加 `#mldebug` 會在提示列顯示 AI 去背走哪條路（例如 `ML on · worker+cdn · 480ms`）。Albert 實機測過 0.48 秒。
- AI 去背：U²-Netp（Apache-2.0）+ onnxruntime-web 1.31.1（MIT），授權全文在 `web/ml/`。說明：`web/ml/INTEGRATION.md`。網頁版專用，App 不用。
- 演算法重點：找紙（多候選＋邊緣吸附）、紙張比例（Zhang & He + 吸附 A4/Letter/八開/四開/4:3/1:1）、三種紙張模式、去小黑點（>14 個當圖案保留）、紙角補白、旋轉／拉直、勞作 ML+顏色融合、點一下選主體。
- 中英對照表與審稿紀錄：`web/i18n-zh-en.md`。
- 測試：`web/tests/`（Playwright 腳本，路徑是當時雲端環境寫死的 `/tmp/claude-0/…` 和 `/home/user/kidart`，要先改路徑）。`run.js`＋`gen.js` 是 22 個合成難拍情況的回歸；`realrun.js` 跑真實照片（請 Albert 提供）；`aspect.js` 是斜拍比例回歸。
- 真實測試照片：沒有放進公開 repo（木桌、大理石畫作，國旗、杯子勞作）。在 Albert 手上，新對話需要時請他附加。

### 網頁版版本紀錄
0.1.0 第一版 → 0.2.0 拍照 App 式介面 → 0.3.0 配色與圓體 → 0.4.0 改名冰箱美術館、難拍情況 → 0.5.0 大理石、紙角、轉向、真實範例 → 0.6.0 斜拍比例 → 0.7.0 勞作 AI 去背 → 0.8.0 冰箱門介面、中英文、免費額度測試 → **0.9.0** 暖暖廚房＋冰冰、點一下選主體、小螢幕裁切放大鏡、杯子雜物修正。

---

### 1.0.1 陰影去除（`ProcessingKit/ShadowEstimator.swift`）
- 只在找到紙或手動設角（quad != .full）時啟用；沒偵測到陰影時輸出和 1.0 完全相同。
- 只處理從紙邊伸進來（3 格內）或接在已確認陰影旁（4 格內）的陰影：避免把畫裡平塗的灰色（大象、烏雲）當成陰影變白。取捨：完全在紙中間的陰影不處理；塗到紙邊的大片灰色仍有小機率被調亮。
- 彩色紙增益上限 2.5×。測試照片（Albert 的實拍）只在本機，沒進 repo；其中一張是有版權角色的著色本，**永遠不要放進 repo 或範例**。

## 6. 待辦與未決

- [x] Albert：iPhone 安裝 TestFlight 1.0，回報問題 → 1.0.1 修正：放棄儲存（不要這張／全部不要）、陰影去除、降低發熱、設定齒輪移到右上角。
- [x] 1.1.0（Albert 10/28 要求）：重複作品提醒、小朋友頭像、美術館多選批次設定、拍給（新照片的小朋友）、連拍、備份提醒、付費頁新文案（Albert 已同意）。三輪獨立審查 GO。
- [x] Albert：實機測 1.1.0（10/29 回報「我測過了」）。
- [x] 上架資料：`appstore/listing.json`＋`appstore/screenshots/`（加標題截圖），用「App Store 上架資料」流程寫入 ASC；隱私「不收集資料」、免費＋7 地區、內容版權、審查聯絡人都已填。2026-10-29 送審。
- [x] 1.1.0 審查：11/4 通過並上架。1.3.0：11/6 前上架。1.4.0：11/11 送審，11/28 前上架（標籤 `v1.4.0`）。
- [ ] 早鳥價 NT$150：**從沒排過**（11/27 查對話紀錄）。先問 Albert 還要不要；不要的話，刪掉第 3 節、DECISIONS 三和 metadata.md 第 4 節註解裡的早鳥說法。
- [x] 內購商品 11/4 跟 1.1.0 一起通過；銷售地區 7 個已設定（10/29）。
- [x] App Store 上架資料、隱私問卷（不收集資料）：10/29 起每版都用「App Store 上架資料」流程寫入。
- [x] 兌換碼：11/4 已建好一批 500 組（細節在交接包 02，不放公開 repo）。App 設定裡有「兌換代碼」（1.3.0 起）。
- [ ] 之後的方向：
  - 語音小故事強化。
  - 年度作品書印刷（主要營收）。
  - 去年今日（一年前的今天）：Claude 提過 4 次，Albert 都沒選。理由是使用者還沒用滿一年，現在做效益不大。
  - 11/6 他沒選的候選功能：成長時間軸、學期作品集 PDF、電子相框、家人按愛心（不開留言，避開使用者內容審查）、鎖定畫面小工具、全部匯出。Claude 當時建議 1.5 做作品集和電子相框。
  - 已經做好的：iCloud 同步（1.2.0）、分享卡片可以傳 LINE（1.2.0）、家庭美術館（1.3.0）。
- [ ] 家庭邀請附說明文字：Albert 11/5 反映「邀請只有給出連結」。
  - 現在用的是 Apple 內建的分享畫面：用「訊息」寄會帶標題，用 LINE 寄只有連結。
  - Claude 提議改成 App 自己附一段說明再分享（小改版，要實機測 LINE 會不會帶出文字），他還沒回覆要不要做。
  - 暫時的做法：請他寄出連結後，在 LINE 自己補一句說明。
- [ ] 家庭邀請的分享畫面上，圖示是 Apple 預設的文件圖，因為沒給 `CKShare` 縮圖。可以換成 App 圖示。
- [ ] PLAN-1.4 ① 寫的「家人還在 1.3 時，提示他更新到最新版」沒有做。
- [x] 1.5.0 學期制度：上架文字（`appstore/listing.json`、`metadata.md`）已改成 1.5 的說法（12/8）。
- [ ] 1.5.0（`fix/v1.5`）：推上去跑 CI（三個分支合併後第一次編譯）→ 獨立審查 GO → 截圖給 Albert 看 → TestFlight（已上傳，12/8 實機測過）。日文截圖還沒拍；日本要不要加進銷售地區由 Albert 決定（見 `appstore/metadata.md`）。
- [x] 1.5 自動判斷畫作／勞作：擁有者 12/8 用 TestFlight 1.5.0 實測（有深度時都對），同意相機改用 1 倍主鏡頭。
- [x] `fix/camera-1x`＋日文稽核＋文案改寫 → `fix/v1.5-b2`：CI 綠、UX 審查 GO、獨立審查 GO（12/8）。
- [ ] 下一步（`fix/kind-realdata`，第七輪）：推上去跑 CI → 獨立審查 GO → 擁有者從 `fix/kind-realdata` 上傳 TestFlight（版本仍 1.5.0）→ 他實機測：第七輪的摺頁——0.5 倍站著拍、1 倍近拍都不問、拉正成整本 A5、字是正的；再拍一張彩色紙、一個方盒子勞作（有沒有深度各一）。第六輪的：第六輪的卡重拍——咖啡桌上的畫站著拍不問、拉正那張畫（不是整個桌面）；透明資料夾裡的作業不問；行動杯旁邊有東西碰到照片邊也自動切；梳子、地球儀照樣問，但預覽是整張照片；棉花畫、貓、iPad 保護套、雲朵抱枕照舊。第五輪的：綠色美耐皿碗（外框在後面的店裡）自動切、畫作預覽不再是拉正的店面；白瓷碗自動切或至少會問；行動電源至少會問；按「保持畫作」時預覽是整張照片、不是拉歪的一條或空白頂面；放在書上、被框到的畫最多只問、不會自動切；手拿著的畫（拇指壓在紙上也一樣）不問、照樣拉正。第四輪的照舊要測：愛心抱枕自動切成勞作、去背乾淨；充電器的去背只留充電器；遙控器、娃娃照舊；開相機是 0.5 倍、近拍清楚；點 1 倍拍勞作會自動切／會問、太近時冰冰提示；小包、白杯、透明杯子、iPad 照樣自動切成勞作，**勞作去背不再帶到後面桌上的東西**；夾在透明套裡的聯絡簿、拼貼畫（Vision 找到紙）不再問；C（杯子前有電扇、筆電）至少會問，D 會問，E 的信封不問；貼紙書、白紙畫作、手拿著的畫不會被問。每種拍完在分數卡按「匯出原始照片（含深度）」傳到電腦，下一輪用真資料調門檻。
- [ ] 上架文字：相機改回 0.5 倍預設，**12/8 計畫的「App 相機開在 1 倍」審查備註和 What's New 那句不要寫**；目前的保守說法（帶有深度資訊的照片才自動切換）照舊是對的。
- 未決：無。
