# 冰箱美術館 交接文件

2026-10-28　星光工作室 Starlight Studio　著作權與 IP 屬於星光工作室 Starlight Studio

這份是給「新對話的 Claude」看的完整交接。新對話開始時先讀完這份和 DECISIONS.md（討論歷程與決策理由），再動手。

---

## 1. 目前狀態（2027-01-01 更新）

| 項目 | 狀態 |
|---|---|
| iOS App | **1.3.0** 已上架（家庭美術館、iCloud 同步、主畫面小工具、分享卡片、冰箱 5 色、兌換代碼）。**1.4.0** 已上架（11/11 送審，11/28 確認上架）：iPad 版、最近刪除、找重複作品、顏色自動標籤，全部免費；建置版本是 main `07bbe46` 那次上傳（標籤 `v1.4.0`），App 程式碼和 `a77a74e` 一樣。 |
| 1.5.0（整合中） | `fix/v1.5`：日文介面、學期制度、自動判斷畫作／勞作＋深度去背三個分支已合併，文字、UX（含 iPad，GO）、程式三輪審查的修正也併入；12/8 上線前獨立審查 GO，附帶的 A–G 修正也做了（見第 4 節「1.5」）。已在 main、已上傳 TestFlight，擁有者 12/8 實機測過自動判斷（見下一列）。沒有改資料模型，不用部署 CloudKit。 |
| 1.5 相機 1 倍（`fix/camera-1x`，12/8 開工） | 1.5.0 TestFlight 實機結果：有深度時判斷都對（盒子自動切勞作、貼紙書維持畫作），問題是 0.5 倍拿不到深度。擁有者同意：有深度的 iPhone 相機預設改 1 倍主鏡頭，加 0.5／1 切換；沒深度時「盒子放在白桌上」改成會問。版本仍是 1.5.0（建置號自動加）。整合在 `fix/v1.5-b2`：camera-1x＋日文兩輪稽核（含 1.5 日文文案、關鍵字）＋DECISIONS 四之五的中英日文案改寫＋中文隱私頁補一句；UX 審查 GO（`a9791b1`，含 44 pt 點擊範圍、找不到紙 5 秒後冰冰提示「點 .5」）；CI 綠；12/8 獨立審查 GO。還沒實機測 .5／1 切換；審查備註的深度說法和 What's New 的相機那句，等他實測後再改。 |
| 1.5 判斷修正＋相機改回 0.5 倍（`fix/kind-realdata`，12/9） | 擁有者 12/9 用 1 倍相機實測：兩個外帶紙杯都「不確定、沒問」，分數卡的 relief 全是 0.0%；近拍對不到焦。原因和修正見第 4 節「1.5 自動判斷」的 12/9 那幾條。相機**預設改回 0.5 倍**（和 1.4 一樣，近拍 iOS 會自己切微距），1 倍（有深度）由家長自己點，太近時冰冰說「太近了，退後一點或點 .5」。測試工具多了「匯出原始照片（含深度）」。版本仍 1.5.0，沒改資料模型、上架文字沒動。CI 綠（`c5d6eeb`），12/9 獨立審查 GO；審查建議的小修（「太近了」計時歸零、`acrossMaxIoU` 0.7→0.6）已做。**12/9 第二輪**（同一個分支，擁有者用這版拍了 5 張分數卡 A–E）：皮革小包被「對焦距離不合」壓在 0.70、不會自己切；杯子在假外框裡全算成「邊緣物體」；杯子前面有電扇和筆電時桌面 42.9% 被丟掉、什麼都沒問。已修（見第 4 節「12/9 第二輪」），CI 綠（`ce2ee55`，已推）。**12/9 第三輪**（擁有者用 `ce2ee55` 實測）：勞作都自動切對了（白杯、透明琥珀色塑膠杯、立在保護套裡的 iPad）；錯的是 Vision 找到紙的平面東西被問「勞作嗎」（夾在透明套裡的聯絡簿、孩子的拼貼畫），還有勞作去背把後面桌上的東西（小包、木托盤、盆栽）也貼進去。已修（見第 4 節「12/9 第三輪」），自動切換保留，上架文字不動。和 `fix/tap-focus` 合併成 `e989259`，CI 綠（run 48303832554）。獨立審查 NO-GO、一項必要修正（翹起的紙上的小勞作會被當成紙）已做（`3c4fb75`），CI 綠（run 48307269236），複審 GO。**12/9 第四輪**（擁有者用 `3c4fb75`／`d69ad8d` 實測，點畫面對焦有用）：冷氣遙控器、玩具娃娃自動切對、去背乾淨；布做的愛心抱枕（約 4–5 cm）被亮度偵測器的外框框住頂面，保持畫作、沒問，成品是被拉歪的一條布紋；MagSafe 充電器的去背把牆上插座、插頭、電線、檯燈和一部分牆都留下來。已修（見第 4 節「12/9 第四輪」，`654c6d4`）。`654c6d4` 的 CI（run 48333116698）編譯過，但測試行程在跑 `earlierAmberCupCardAsks` 時中斷（紀錄裡沒有任何「✘／recorded an issue」，最後只跑了 237 個測試，15:27 模擬器服務斷線；那個測試和場景從 `d69ad8d` 起都沒變），判斷是 CI 環境問題，沒改判斷；重跑兩次都等不到 macOS 機器被取消。獨立審查 NO-GO 的三項必要修正（愛心那條改看實際高度 3.5 cm、手拿著的畫照樣拉正、去背不拿掉被照片邊切到的勞作）已做（`dc9bef8`），CI 綠（run 48344825186），複審 GO。**12/10 第五輪**（擁有者在餐廳用 `a6c4519`、1 倍實測）：綠色美耐皿碗只問沒切、畫作預覽拉正了後面的店面；白瓷碗沒自動切；行動電源（約 3.2 cm）連問都沒問。已修（見第 4 節「12/10 第五輪」，`814b49b`）：外框被退回時中間夠乾淨就照常切、外框浮起來改看畫面中間、浮起 2–3.5 cm 一定問、這種外框不拿來拉正。CI 綠（run 48480398240）；獨立審查 NO-GO、一項必要修正（拇指壓著手拿的畫會被當成「彎的頂面」而問、預覽不拉正；`tallAtEdge` 也不該拿掉拉正）已做。`769b72a` CI 綠（run 48483045217），複審 GO。**12/10 第六輪**：擁有者拍了 10 張卡，**手機上還是 `a6c4519`（第四輪）**，第五輪沒上傳過；先用移植版把 10 張卡在第五輪程式（`2069f8d`）上跑過，再修第五輪仍然錯的（見第 4 節「12/10 第六輪」）：咖啡桌上的畫（偵測器把整個桌面當成紙）不再問、改拉正桌上那張紙；透明資料夾裡的一疊作業不再問；行動杯旁邊有東西碰到照片邊時也自動切；外框被退回、照片線索問「勞作嗎」時（梳子、地球儀）預覽也改用整張照片。`ea3ff79` CI 綠（run 48525083885），獨立審查 GO（取捨：16 cm 以上、頂面大或超出照片、被偵測器框到頂面的大盒子勞作不再自動切，也不會問；之後可改用外框實際寬度 ≥ 50 cm 才算桌面）。**12/11 第七輪**（擁有者用 `b2003df`，含第六輪）：一本 A5 的彩色摺頁（橘金色、有一條銀白斜帶）放在辦公桌上——0.5 倍站著拍時哪個偵測都沒找到紙，照片線索問「勞作嗎」、預覽是整張照片；1 倍近拍時判斷對（平的、不問），但亮度偵測器只框到摺頁的橘色那一塊，拉正成一條轉了 90° 的長條。已修（見第 4 節「12/11 第七輪」，`ac483f5`）：用 Vision 前景遮罩找「填滿一個四邊形、比例像紙」的那一塊當紙；亮度偵測器的外框弱或不像紙時，換成包住它的那張紙；前景是平平的長方形時，沒找到紙也不問。CI 綠（run 48715383299）；獨立審查 NO-GO、一項必要修正已做：形狀像紙、只是分數弱（0.4–0.5）的偵測外框，原本會被換成底下的 A3 餐墊（Vision 框到的、比它大 2.56 倍），現在只准「同一張紙重新框」（0.9–1.3 倍），長條才可以長到 4 倍；另外前景遮罩的四邊形量測統一用固定解析度（照片線索用 200 px 格、找紙一律用 640 px 的 Vision 遮罩，不再受勞作預覽有沒有先跑影響）。`0ee73d2` CI 綠（run 48717575585），複審 GO。下一步：擁有者從 `fix/kind-realdata` 上傳 TestFlight 再實測（注意 Branch 要選 fix/kind-realdata，不是預設的 main）。 |
| 1.5 點畫面對焦（`fix/tap-focus`，12/9） | 擁有者問「不能按畫面對焦嗎？」。加了：點預覽哪裡就對焦哪裡，出現品牌黃的小方框（有深色陰影，白紙上也看得到），一秒多後淡掉；場景一變（iOS 的 subject area change）、切 .5／1、關相機，就回到 iOS 自己的連續對焦。**只動對焦、不動亮度**（點在白紙上測光會讓整張變暗）。測試工具的相機紀錄多一個 `tap focus`。UI/UX 審查 GO（建議的控制列吃點擊、定焦鏡頭不畫方框、方框不出畫面、切鏡頭收方框、暫停時回自動都已做）；審查順帶發現一個舊問題：`CameraModel` 的 quad／light handler 強引用 self，每開一次相機漏一組 CameraModel＋CameraController，要另開分支修。從 `fix/kind-realdata` 的 `ce2ee55` 開，已併進 `fix/kind-realdata`，和第三輪判斷修正同一個測試版。沒改資料模型、上架文字沒動。 |
| 1.5.0 送審（12/11） | 擁有者 12/11 實測第七輪後說「好像可以」並要送審，What's New 要寫優化了什麼、截圖不換。送審建置：1.5.0（202612111050），是 `fix/kind-realdata` `a63a1f3` 上傳的那個（擁有者測過）；之後只改了 `appstore/` 文字和 `ios-metadata.yml` 預設版本，App 程式一樣。What's New（中英日）加上點畫面對焦、超廣角 iPhone 用「1」拍勞作更準、找紙更準（彩色紙、對摺卡片、桌墊）、去背較少帶到後面的東西；審查備註更新（深度來自相機「1」、點畫面對焦、測試工具只在 sandbox 出現），3963/4000；文案經獨立審查。資料模型沒改（`Models.swift` 只改計算屬性），不用跑 CloudKit 流程。12/11 擁有者同意後已快轉合併到 main（`41a58eb`）。`v1.5.0` 標籤從雲端工作環境推不上去（git 推標籤時連線被切斷，GitHub API 寫入被代理擋下），還沒有；要補的話打在 `a63a1f3`（送審建置的程式）或 main `41a58eb`（App 程式相同，只多了上架文字）。擁有者要做：上架資料流程（版本 1.5.0、不勾上傳截圖）→ ASC 選建置、勾新地區（紐西蘭、馬來西亞、菲律賓、印度、南非、澳門、日本）→ 送審。上架資料流程 12/11 在 main 跑成功（fix 分支那次沒啟動，原因不明）。內購「完整版」的銷售地區也要跟著加，`ci/ci_iap.py` 的 `TERRITORIES` 已改成 14 個地區，擁有者跑「App 內購買」流程（Branch main）。日文頁面這次沒上傳截圖，會沿用主要語言的截圖。 |
| 1.6 相機預設 1 倍＋太近自動切 .5（`fix/v16-camera`，12/30） | 擁有者同意。有超廣角的 iPhone（雙廣角／三鏡頭、1 倍給得到深度）打開相機改回 **1 倍**（有深度，判斷畫作／勞作幾乎都對）；1 倍拍太近、鏡頭停在最近對焦位置（`CloseFocusDetector`）時，**相機自己切到 .5**（先關深度再變焦，和手動切同一條路），冰冰說「太近了，已切到 .5」3 秒（中英日，VoiceOver 也會念）。切過去後這次相機畫面一直維持 .5，不會自己跳回；家長點「1」就回 1 倍，之後又太近會再切。拍照中、切鏡頭中、相機被系統暫停時先等，結束後還太近才切；切換時按快門會等切完再拍（不再跳「拍照失敗」）。**獨立審查 NO-GO 後的修正**（同一分支）：背景／來電／鎖屏回來不會誤切（偵測器兩格間隔 > 0.5 秒就重來、暫停結束 1 倍重新等 1 秒）；偵測器每次重新開始的 1 秒內不累計；「一直在對焦」但鏡頭平均不近（> 0.2）只提示不切；超廣角要比主鏡頭能更近對焦才切（11–15 非 Pro 的定焦超廣角只提示）；VoiceOver 切成功才念；點「1」被拒時不誤顯示 auto；等切換時關相機不跳「拍照失敗」；手電筒切換後恢復。測試工具：相機紀錄多 `auto .5 (too close at 1×)`、相機上方狀態列多 `(auto)`、`lens change N ms`（切換花多久，預覽可能頓這麼久）、`minFocus`／`auto .5 off`；「相機改用 1 倍（測試用）」換成「相機改用 0.5 倍（測試用）」（和 1.5.0 一樣從 .5 開，對照用）。iPad、單鏡頭 iPhone、1 倍沒深度的機型照舊。沒改資料模型、沒改 MARKETING_VERSION（整合時統一改）、上架文字和審查備註沒動。單元測試 `CloseUpLensSwitchTests`、`CloseFocusDetectorTests`（審查修正後共 519 個 `@Test`）。詳見第 4 節「1.6 相機」。 |
| 1.6 評分提示（`fix/v16-rating`，12/30） | 擁有者同意加 App 評分。只用 Apple 官方評分視窗（`AppStore.requestReview(in:)`），不自製「給五星」彈窗、不用任何獎勵換評分（審查指南 5.6.1）。什麼時候請求：收進或存好作品、美術館累計滿 5 件（範例不算）之後的成功時刻，或剛分享完分享卡片（範例的卡片不算）。不請求：安裝未滿 2 天（1.5 升上來的不受影響）、10 分鐘內出過錯、這次開 App 看過付費頁或按過「兌換代碼」、截圖模式；相機、連拍、逐張看、編輯器、提示（「已掛上冰箱！」）、任何彈出畫面還在時先等，空下來約 1.2 秒後才請求；空下來之後又被占用就放棄這次。同一個版本最多一次、兩次至少隔 120 天；真的會不會跳由 Apple 決定（TestFlight 不會跳）。設定 › 關於多一列「給冰箱美術館評分」，開 App Store 撰寫評論頁，按了也算這版請求過。測試工具多了評分紀錄（上次請求、觸發原因、最近一次跳過、重設），請求時冰冰說「（測試）這裡會請求評分」。程式審查、UI/UX 審查 GO，12/30 依審查建議修正（見第 4 節）。沒改資料模型（記錄放 UserDefaults），不用部署 CloudKit；版本號沒動（整合時再升）。細節見第 4 節「1.6 評分提示」，理由見 DECISIONS「四之六」。 |
| 1.6 冰冰動畫（`fix/v16-bibi`，12/30） | 擁有者同意「冰冰加動畫，但不影響使用」，全部只用現有的冰冰圖（沒有新美術），只做位移、縮放、旋轉、透明度、換現有姿勢。① 編輯頁提示列的小冰冰（bibi-mini）：出現或主訊息改變時輕彈一下（小黑點數、「兩指可以放大」這種尾巴不算，「冰冰正在整理…」也不彈）；主訊息出現後最多「呼吸」3 次（縱向放大 3%），開著工具、比較、選部分時不呼吸。② 拍完第一次預覽好、提示是「看起來可以了…」這類時小跳一下（找不到紙、可能被切到、沒能分開這三種提示不跳；已在美術館的作品重新編輯也不跳）。③ 自動判斷的卡片第一次出現時，圖示換成 bibi-think 歪頭想一下再換回來（切換和問句兩種都播）。④「已掛上冰箱！／已存到手機！」橫幅：從編輯頁收進或存到手機時，作品縮圖（縮到 150 px）從橫幅下方縮小飛進冰冰，冰冰輕抖一下；其他時候（全部收進、作品頁存到手機）只抖。⑤ 美術館（不算範例、待收、最近刪除）第 10、50、100 件時，橫幅的冰冰換成 bibi-wave 揮手＋SwiftUI 畫的彩帶，並多一行「美術館第 10 件作品！」（中英日，減少動態效果時照樣顯示），每台裝置每個里程碑只播一次。橫幅在 iPad（regular 寬度）最寬 560 pt、置中；開減少動態效果時橫幅淡入、不從上方滑下。每段 ≤ 1 秒、不擋按鈕、不延遲任何流程、不推擠版面；開「減少動態效果」或截圖模式（DemoMode）冰冰完全不動。沒改資料模型（不用跑 CloudKit 流程）、沒改 `MARKETING_VERSION`。12/30 程式審查 GO、UI/UX 審查 NO-GO（1 項必修：拖「調整」時冰冰一直彈），必修和建議項目都已改（見第 4 節），等 UI/UX 複審。 |
| 1.6 辨識優化（`fix/v16-kind`，12/30） | 從 main `b41a8e4` 開。三件事：(1) 第六輪的取捨「大盒子勞作被當成桌面」：浮起來的外框是不是桌面，也看外框的**實際大小**（深度距離＋鏡頭視角換算：沒碰邊、< 40 cm 不是桌面；佔照片 < 40% 的只有 ≥ 65 cm 才新算桌面；其他照第六輪）→ 30 cm 寬、16–20 cm 高的紙箱從正上方拍會自動切成勞作；70 cm 咖啡桌照樣是桌面，站著拍整張在照片裡時也是（以前會被切成勞作）；55–60 cm 紙箱和 1.5 一樣是勞作。桌面上的「平的」判斷只問、不自動切。獨立審查第一次 NO-GO（拍成勞作會被切成畫作），已修（見第 4 節「1.6」）。之前各輪的卡片和審查反例結果不變。(2) `tools/kind_port/run_real.py`：擁有者匯出的實拍 HEIC 在他自己的電腦上離線跑判斷、出 CSV／Markdown 表、對照答案算正確率（用法見第 4 節「1.6 實拍照片離線測試」；照片不進 repo）。12/30 擁有者第一批 16 張（畫作 8、勞作 8，App 1.5.0）跑過：有深度的 5 張讀出的深度尺寸、距離和 App 一模一樣，16 張的判斷全部和 App 一致；沒深度的規則看過後**沒改**（漏掉的 4 張勞作，和「畫作不能問」的保護條件數字一樣，見第 4 節「1.6 第一批實拍」）。(3) `ci/ci_iap.py` 加「完整版」的日文名稱「フル版」和說明；**內購已核准（APPROVED），腳本會跳過不改**，日文要到 App Store Connect 手動加（步驟見第 4 節「1.6」）。沒改資料模型、版本號、相機、上架文字、試用計數、自動切換門檻 0.75。 |
| 1.6.0 整合（`fix/v16-release`，12/30） | 四個 1.6 分支用 merge commit 併在一起（各自的歷史都留著），每個分支都已各自獨立審查、CI 綠：`fix/v16-camera` `737892f`（相機預設 1 倍＋太近自動切 .5）、`fix/v16-rating` `f460f43`（評分提示＋設定列＋測試工具紀錄）、`fix/v16-bibi` `01192d8`（冰冰動畫、里程碑橫幅）、`fix/v16-kind` `36f17de`（桌面看實際大小 40／65 cm、`run_real.py`、內購日文名稱）。版本 **1.6.0**（`project.yml` 的 `MARKETING_VERSION`、`ios-metadata.yml` 的預設版本）。**沒改資料模型**（`ci/cloudkit/schema.ckdb` 不用動、不用跑 CloudKit 流程）。整合時加的小修（審查建議）：評分——已經有作品的老用戶（1.1 直接升上來、或 iOS 預先啟動時讀不到旗標）不當新用戶；「畫面空過」要連續約 0.5 秒，分享到「訊息／郵件」中間切畫面不算打斷。冰冰——測試確認里程碑都是 0 結尾（英文 %lldth）；日文里程碑改短「美術館の作品が%lld点に！」。DECISIONS 的冰冰動畫改成「四之七」（評分是「四之六」）。單元測試 599 個 `@Test`；CI 綠（run 52727182386，`dc2e608`）。截圖：「iOS Screenshots」iPhone run 52730112877（`milestone`、`settings-about`、`success`，中英日淺色）、iPad run 52737587043（`milestone`、`settings-about`，中文淺色），文字沒截斷、設定頁版本顯示 1.6.0（1）。上架文字（What's New、審查備註）還是 1.5.0 的內容，這次沒改；「完整版」內購的日文名稱要到 ASC 手動加（第 4 節 GitHub Actions 下面）。**擁有者上傳 TestFlight**：Actions「iOS App」→ Run workflow → **Branch 選 `fix/v16-release`**（不是預設的 main）→ 勾「上傳」。**實機要測**（測試工具打開比較好看：設定 › 關於連點「版本」7 下）：相機（有超廣角的 iPhone）① 開相機是「1」，A4 正常距離（25–30 cm）不會自己跳 .5；② 靠很近拍小東西，1–2 秒內自己切到 .5、冰冰說「太近了，已切到 .5」，切完近拍清楚，預覽頓多久、會不會閃黑；③ 點「1」回得去，退到正常距離維持 1 倍；④ 白紙白桌、暗一點的地方正常距離不誤切（只出提示可以）；⑤ 回桌面、鎖屏、來電後回到相機不誤切；⑥ 手電筒開著時切換，切完還亮著；切換那一刻按快門照樣拍成功。編輯頁 ⑦ 小冰冰彈一下、最多呼吸 3 次，拖「調整」時不動，不會讓人分心；⑧ 自動判斷卡片冰冰歪頭一下。收進 ⑨ 作品縮小飛進冰冰；第 10 件有彩帶和「美術館第 10 件作品！」（新裝的收 10 張試）；開「減少動態效果」時不動、字還在。評分（TestFlight 不會跳系統視窗，看冰冰說「（測試）這裡會請求評分」）⑩ 美術館滿 5 件後收進一張，「已掛上冰箱！」消失約 1 秒後出現（裝好未滿 2 天不會，1.5 升上來的不用等）；分享卡片到 LINE 或「訊息」送出回來後也會；收進後馬上開相機就不會；⑪ 設定 › 關於「給冰箱美術館評分」打得開 App Store 評論頁。辨識 ⑫ 約 30 cm 的紙箱從正上方拍會自動切成勞作；⑬ 茶几（整張咖啡桌）上的畫不會被切成勞作；整張兒童桌站著拍仍和 1.5 一樣會切成勞作（分數卡看 `~…×…cm`）。 |
| UI 質感提升（`fix/ui-polish`，12/31） | 擁有者說「介面優化一下 質感」，範圍選了首頁冰箱、美術館牆、作品頁＋編輯頁、整體一起。從 `fix/v16-release` `3552f00` 開（1.6.0 還沒進 main），之後要等 1.6.0 合併再 rebase 或一起合。原則：**不換風格**（奶油牆、青綠冰箱、冰冰、紙膠帶、蠟筆字都留）、**不新增美術**、不改功能／流程／資料模型／文案意思，分享卡片的輸出不動。設計規格是設計師給工程師的文件，不放 repo。**第一階段：全域設計基準**（`4e1c219`＋`27f5c16`，`4e1c219` CI 綠 run 52805713319；`@Test` 608 個）：`UI/Theme.swift` 加 token——選中狀態 `Palette.onAccent`＋`accentTeal／Blue／Red／Gold／Pink／Green`（淺色白字、深色深藍字都 ≥ 4.5:1；`accent(for:)` 給畫作／勞作）、`surfaceBase`（奶油鈕的底座，深色比鈕面暗）、`tealDeep`、`highlighter`（標題螢光筆）、`noteAction`；`Radius`（xs 8／s 12／m 16／l 24／xl 32）、`Border`（hairline 1／outline 1.5／selection 2.5／虛線 [4,3]）、`Space`（4 的倍數，卡片內距 16×14、緊湊 12×10）；兩層陰影 `Elevation`（raised／card／floating／print／printSmall／overImage，深色另一組透明度），UI 和 `RootView` 裡的 `.shadow` 全部改走 `.elevation(_:)`（例外：冰冰動畫、分享卡片）；字級 token `fmLargeTitle／fmHero／fmTitle／fmTitle3／fmHeadlineD／fmCardTitle`（Huninn）和 `fmBody／fmCallout／fmSubhead／fmFootnote／fmCaption／fmCaption2(bold)`（Chiron），各帶自己的 Dynamic Type 樣式，原本 16 種 `.fm` 大小收成這些（例外：磁鐵字、`CrayonText`、iPad 首頁的大標題和泡泡）；`CJKType.bindNumbers`（中日文數字和前後的字不拆行，冰冰泡泡、編輯頁提示列用）。共用元件：`.paperCard()`（奶油紙卡：圓角 16、1 pt `cardLine`、card 陰影在強制淺色外面）、`.surfaceCard()`（牆上／舞台下的卡）、`.fmNavigationTitle(_:)`（導覽列標題用 App 字型：iOS 26+ 玻璃導覽列不套 `UINavigationBarAppearance` 的字型，所以加 principal 標題，`navigationTitle` 照留；編輯頁的 principal 是畫作／勞作切換，不用）、說明牌、計數徽章（不再有陰影）、區段標題螢光筆、編輯面板、提示橫幅、`CardPillStyle`（卡片小膠囊：看起來 36 pt、點擊 44 pt）、`StagePill`（舞台籤：最小 36 pt、1.5 pt 外框、開著時 `onAccent` 字）、`FavoriteBadge`、`ChipLabel(suggested:)`（自動標籤改虛線，不再 60% 透明）。按鈕：次要膠囊改成和主鈕同結構（面＋`surfaceBase` 底座＋1 pt 邊，按下會沉）、主鈕底座 4→3 pt、圓鈕底座 2.5 pt 且深色不再比鈕面亮、選中圓鈕／籤／對比用 `onAccent`；系統的 `.borderedProminent` 青綠鈕（看看、復原、開啟 iCloud 同步、加入、好）改用 App 的按鈕（深色白字對比不足）。牆紙間距 32、圖樣 0.85 倍、60% 透明。籤和小按鈕的固定高度改最小高度。頭像下件數改 `muted`。截圖：iPhone 18 Pro 中文淺色／深色（「iOS Screenshots」run 52816250586，`4e1c219`，沒有 `-notready`）；和改之前對照看過：文字沒截斷、深色圓鈕不再有亮邊底座、選中的「調整」鈕和「對比」在深色是深藍字、導覽列標題是圓體棕字。iPad 和英日文這階段沒拍，畫面階段做完一起拍。空冰箱標題因為字級 19→18 讓「吧」落單，已改成放不下一行時在第一個「，／。」後換行（`CJKType.breakAfterFirstClause`，`27f5c16`）。**接下來的畫面階段**（另外兩位工程師在這個分支上做，規格 4.2–4.6）：首頁範例卡等高、冰箱門內距與格線、美術館格子靠上對齊與區段節奏、作品頁底部淡出與左緣對齊、編輯頁舞台留白、調整面板淡出、iPad 的 P1。上線前照流程：獨立審查 GO → before／after 截圖給擁有者看 → 他說「可以」才合併；版本號由協調者和擁有者決定（併進 1.6.0 或另開版本）。**第二階段（12/31）**：先做 **P0 拆檔**（`cb11c9b`，純搬移、畫面不變，CI 綠 run 52866002037）：`Components.swift` 拆出 `Kitchen.swift`（牆、冰箱門、編輯舞台的門）、`PaperViews.swift`（膠帶、相紙、區段標題、件數）、`PlacardView.swift`、`Controls.swift`（按鈕、圓鈕、籤、畫作／勞作開關），兩位工程師平行做：**A 包**（`fix/ui-polish-a` `f570b74`，首頁＋美術館）琺瑯冰箱門（光影、上緣高光、把手、門縫帶）、相紙微翹（角落影）＋膠帶光澤＋磁鐵影、木頭檯面＋快門凹槽＋方鈕底座＋貓和蠟筆杯落地、牆面打光（上亮下微暖、左上窗光、標題後圖樣變淡）、展覽牆標題（細線連到件數、副標小字）、美術館區段 32／16、格子靠上、範例卡不拉長、iPad 美術館間距（≥ 760 pt）、`surfaceBase` 淺色 #F1E0C6→#E6CCA6、iOS 26 返回鍵 ink 色；**B 包**（`fix/ui-polish-b` `6e8b975`，作品頁＋編輯頁）主／次鈕、圓鈕、舞台籤的漸層＋上緣高光＋字壓印、畫作／勞作開關凹槽、說明牌雙線框＋紅橫線＋第一行粗、作品頁底部 20 pt 淡出、說明牌左緣對齊、編輯舞台上 48／下 36（可選部分 48）、調整面板 32 pt 淡出、提示列只在詞與詞之間換行（`HintLine`）。**合併**：`52329d4`（A）、`45133bc`（B），沒有衝突；整合修正 `bae22f0`（兩包新加的陰影都收成 `Elevation` 等級＋掃原始碼的單元測試 `ShadowRuleTests`；作品頁按鈕列和淡出改用牆面光 `WallBand`，原本平的牆色會比打光後的牆亮一條）、`ca66527`（奶油色圓鈕、次要膠囊的底座白天陰影調淡（α .24→.10）：A 的底座變深＋B 的陰影疊起來比紅色主鈕還重）。CI 綠：`bae22f0` run 52899753404、`ca66527` run 52906629146。截圖：iPhone 中文淺深 run 52899906970（`bae22f0`，17 個畫面，沒有 `-notready`）、run 52914424548（`ca66527`，作品頁／編輯／調整重拍）＋iPad（見第 4 節「UI 質感提升」），整理在雲端工作環境 `/mnt/user-data/outputs/ui-polish/final/`（不進 repo）。擁有者看了初稿要「再精緻與優化」，還會有第三輪。**第三輪（12/31）**：規格（不放 repo）逐張放大找出第一屏最常見的破綻，三包從 `86b5f02` 平行做、檔案不重疊：**A**（`fix/ui-polish-3a` `dc1b328`，首頁＋美術館＋材質）相紙改純白、翹角影看得見；快門柔光高光＋外圈光邊＋凹槽內陰影；標題馬克筆拿掉顆粒（門上改淺色、中文字距）；冰冰泡泡一體成形（沒有縫、尾巴柔和）；`CJKType.bindQuoted`（引號裡 ≤ 8 字的按鈕名稱不拆行）、`bindNumbers(leading: false)`（「今天還能再收／1 張畫作喔！」）、`ClauseText`（範例卡、便利貼在第一個子句後換行）；冰箱機身 `FridgeCabinet`（門縫和門的內側圓角看到機身，修 iPad 橫向雙門階差）；iPad 美術館左緣對齊、標題細線到牆邊；篩選籤／頭像列左右淡出；檯面投在門上的影；iPad 冷凍庫泡泡貼冰冰、名字磁鐵到門把旁、檯面放大、兩顆並排等高；空冰箱範例卡放範例照片（重用 10/28 同意公開的範例，**要先給擁有者看**）；便利貼紙感；大圖全螢幕鈕改白圓；載入中佔位像白紙；方鈕按壓（`KeyPressStyle`）＋篩選觸感；手機首頁第一列相紙和說明牌收在檯面之上（相紙 156 pt，最小縮到 128 pt；SE 放不下照舊可捲）；美術館導覽列底下改畫打光的牆（`WallTopBand`）；截圖多 `home-butter`（奶油黃冰箱的 home-full，`only` 有寫才拍）。**B**（`fix/ui-polish-3b` `49524be`，控制項＋作品頁＋編輯頁）主按鈕飽滿漸層＋上緣柔光帶＋1 pt 邊線；深色奶油鈕邊線改比鈕面暗（沒有淡紫亮圈）；`KnobPressStyle`（圓鈕按下沉 1.5 pt）＋使用者點才震的觸感；說明牌一行放不下時在「·」拆行；作品頁導覽列標題等說明牌捲到導覽列底下才淡入；編輯舞台籤離作品 10 pt、裁切上下對稱（`EditStageInsetTests`）；說明牌 Sheet 欄位改描邊；iPad 作品頁門把不被蓋住、右欄按鈕接在內容下面。**C**（`fix/ui-polish-3c` `eb96455`，Sheet＋設定＋付費頁＋提示）設定頁奶油色列、分隔線、14 pt 區段標題與頁尾、28 pt 圖示欄（`kitchenListRows`／`kitchenListHeader`／`kitchenListFooter`）；付費頁權益圖示徽章、底部淡出、單層關閉鈕、「明天再收」改次按鈕、入場券卡片影、冰冰的話依子句斷成平均的行（`BalancedLines`）、副標只在句子之間換行；「已掛上冰箱！」後方淡出（`ToastScrim`）；所有 Sheet 統一（圓角、拖曳條、完成／取消：`kitchenSheet`、`SheetBarButton`）；截圖新增 `device: iphone-small`（iPhone SE 第 3 代 375 pt，`ci/pick_small_iphone.py`）。**合併**：`0ef0b0a`（A）→ `faf6b91`（B）→ `3cad0df`（C），沒有衝突。整合修正 `f0fdc6b`：設定頁「兌換代碼」副標套 `bindQuoted`（字串 key 不變）、`Controls.swift` 的 private `faceEdge` 換成 Theme 的 `Palette.controlEdge`（同色碼）、刪掉合併後沒人用的 `DoorGap`；A 的 `KeyPressStyle`（方鈕的底座畫在 style 裡，按下鈕面沉、底座不動）和 B 的 `KnobPressStyle`（只動整顆鈕）結構不同，兩個都留。之後同一個 commit 裡：SE 截圖看到「兌換代碼」副標把「恢復購買」單獨擠到第二行，改成兩行時在「；」後換行。CI：`f0fdc6b` 和這個 commit 都在 `fix/ui-polish` 跑 ios.yml（結果以 Actions 為準）。截圖：小 iPhone run 52980976641（`f0fdc6b`，首頁空／滿、便利貼、作品頁、編輯、付費頁、設定，中文淺色），整套（iPhone 18 Pro 淺／深、iPhone SE、iPad 直／橫）和原本 vs 現在的對照圖放雲端工作環境 `/mnt/user-data/outputs/ui-polish/final-3/`（不進 repo）。**小 iPhone 截圖**：Actions「iOS Screenshots」→ Run workflow → Branch 選這個分支 → device 填 `iphone-small`（only 填要的畫面，例如 `home-full,detail,paywall`；langs `zh`；looks `light`），拍 iPhone SE 第 3 代（375 pt），沒有就挑最窄的 iPhone。上線前照流程：UI/UX 審查（iPad 項目在規格第 5 節已事前審查）＋程式審查 GO → 對照圖給擁有者 → 他說「可以」才合併。 |
| 1.6.0 上架文字（`fix/v16-metadata`，1/1） | 從 `fix/ui-polish` `86aeb42` 開，只改 `appstore/metadata.md`、`appstore/listing.json` 和這份。What's New（中英日各 7 點）照 1.6.0 的程式寫：冰箱質感（光影、立體把手、像真的紙、檯面木邊和快門）、美術館展覽感（牆面打光、展覽式標題、說明牌像展覽標籤）、按鈕手感＋部分震動、有超廣角相機的 iPhone 相機開在「1」＋太近提醒／部分機型自動切「.5」、用「1」拍時 30 cm 紙箱和茶几（咖啡桌；兒童桌和 1.5 相同）、冰冰小動作和 10／50／100 件慶祝、設定頁與付費頁＋評分。限定條件都照程式（`lensChoice`、`ultraWideFocusesCloser`、深度才有的判斷），把手、檯面木邊、說明牌 1.5 就有，不寫成新增。審查備註改寫成 1.6.0（相機、判斷、評分只用 `AppStore.requestReview(in:)`／5.6.1、設定頁評分連結、冰冰動畫、測試工具的評分紀錄與重設只清 App 自己的紀錄），3996/4000。第 6 節標題是（1.6.0），`listing.json` 的 `whatsNewVersion` 1.6.0，和 `ios-metadata.yml` 預設版本一樣，上架資料流程用 1.6.0 跑才會送 What's New。`--check`、`test_ci_metadata.py` 通過。文案要另一位沒參與的代理審過；上架資料流程由擁有者在 1.6.0 合併 main、送審前跑。 |
| 1.6.0 iPad Sheet 底部＋橫向門縫（`fix/ipad-sheet`，1/1） | 從 main `9b608ea` 開，只修兩個 iPad 小問題，版本不變（1.6.0 換建置）。(1) 設定 Sheet 底部那行頁尾字（「完整版可以把作品同步…」）半截在 Sheet 圓角邊上，看起來像露出 Sheet。**不是裁切錯**：像素比對 Sheet 的位置、大小、圓角和 `3552f00` 完全一樣，字也沒畫到 Sheet 外；是設定列表比 iPad 的 form sheet 長，第三輪區段間距和標題變大後，第一屏剛好切在那行字中間（`presentationCornerRadius(32)` 不是原因，有沒有它 iOS 26 iPad 的圓角都一樣）。改法：`padSheetBottomFade()`（`SettingsView.swift`，只在 iPad）讓列表在 Sheet 最下面 40 pt 淡出、最後 12 pt 不畫，並在列表尾端多留 40 pt，捲到底最後的頁尾仍完整；設定和學期制度（最後一列也切在邊上）用。iPhone 不變。(2) iPad 橫向雙門門縫最下面露出一小塊牆色楔形：門的側板往下多 4 pt，機身只到門面上方 1.5 pt；`padDoubleFridge` 的 `FridgeCabinet` 底部延伸到側板底（`.padding(.bottom, -5.5)`），門縫直接接到檯面。commit `b00fefa`、`8b2c3c4`（淡出改成最後 12 pt 不畫，第一版還看得到淡淡的半行字），ios.yml 綠：run 53011297558、53020211267。截圖：iPad 13 吋中文淺／深 settings、school-calendar（run 53023160584）、trash、duplicates、paywall（run 53011370460，這幾個沒改）、橫向 home-full（run 53020002147，和改之前比只有門縫那塊不同；膠帶、磁鐵每次隨機）、iPhone 18 Pro 中文淺 settings（run 53029077860，和 main 逐像素相同），放雲端工作環境 `/mnt/user-data/outputs/ui-polish/sheetfix/`（不進 repo）。 |
| repo | main 以 `git log origin/main` 為準。新工作一律 `git fetch` 後從 `origin/main` 開 `fix/<名稱>` 分支；本機只留 main 一個分支，舊分支 11/27 已清掉（都已合併，GitHub 上還在）。11/3 有其他對話直接推過 main，合併前先看 origin/main 有沒有新的 commit。 |
| 審查紀錄 | 1.1.0：10/29 連同內購送審，11/4 通過。1.2.x 只上 TestFlight。1.3.0：11/5 送審，11/6 前上架。1.4.0：11/11 送審，有兩個建置，送的是較新的那個（main `07bbe46` 上傳），11/28 前上架。到目前沒有被退件過。 |
| 商店識別碼 | App Store App ID `6827847598`（版本頁 https://appstoreconnect.apple.com/apps/6827847598/distribution/ios/version/inflight ）；內購「完整版」Apple ID `6827913603`。 |
| CloudKit | 正式環境已部署到 1.4.0 的資料結構（`deletedAt`、`autoTags`）。 |
| 上架資料 | main 上是 1.5.0 的內容（中英日）；1.6.0 的 What's New 和審查備註在 `fix/v16-metadata`（上面那列）；截圖還是 1.4.0 的 iPhone 6.9 吋 9 張和 iPad 13 吋 7 張，日文截圖還沒拍。 |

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
| Kind Eval（畫作／勞作「沒有深度」判斷的離線評估，公開照片，只印數字；開發用，平常不用按，推送不會觸發；`fix/kind-labels` 併進 main 才會出現） | https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/kind-eval.yml | Claude 可跑 |

- Secrets（Albert 設的）：
  - `ASC_KEY_ID`、`ASC_ISSUER_ID`、`ASC_KEY_P8`：App Store Connect API 金鑰（Admin 權限）。上傳、上架資料、內購、準備識別碼都用這組。
  - `APPLE_TEAM_ID`：上傳和 CloudKit 用。
  - `CLOUDKIT_MANAGEMENT_TOKEN`：CloudKit 流程用，約一年到期，到期要請 Albert 在 CloudKit Console 重發。
  - `GITHUB_TOKEN` 是 GitHub 自動給的。變數 `APP_BUNDLE_ID` 可以不設。
- `tools/gh_ci.py`：看執行結果（runs）、等跑完（wait）、讀錯誤（notes）、重跑（rerun）、觸發截圖（dispatch ios-shots.yml）、取截圖（shots）。token 用 GH_TOKEN 或 `git credential fill`。
- 其他流程：「CloudKit 資料結構（開發環境）」`cloudkit-schema.yml`（Albert 按，之後到 CloudKit Console 部署到正式環境）。
- 「App 內購買項目」（`ci/ci_iap.py`）**遇到已送審或已核准的商品（`LOCKED_STATES`：APPROVED、READY_FOR_SALE…）什麼都不改就結束**（log 會寫「完整版目前狀態 APPROVED，已送審或上架，不再修改設定」）。「完整版」11/4 就核准了，所以之後改的名稱、說明、地區都要到 App Store Connect 手動改；12/12 那次執行（run 48915383300，18 秒）就是這樣結束的，`TERRITORIES` 的 14 個地區不是這支腳本加上去的，要在 ASC「完整版」的「供應狀況」確認。1.6 在 `LOCALIZATIONS` 加了日文（名稱「フル版」，和 App 付費頁、日文上架文字一樣；說明「平面の絵も立体の工作も無制限。買い切りで、ファミリー共有に対応。」32 字），同樣要手動加：
  1. 打開 https://appstoreconnect.apple.com/apps/6827847598/distribution/iaps/6827913603 （打不開的話：App Store Connect →「冰箱美術館」→ 左邊「App 內購買項目」→「完整版」）。
  2. 「App Store 本地化版本」那一區按「＋」（或「新增本地化版本」），語言選「日文」。
  3. 顯示名稱填 `フル版`，描述填 `平面の絵も立体の工作も無制限。買い切りで、ファミリー共有に対応。` → 儲存。成功時列表會多一列「日文」。
  4. 已核准商品改了本地化，Apple 可能要跟下一個 App 版本一起審（狀態會顯示等待審查）；照 App 送審的流程走就好。
- 沒有 Mac：CI 是唯一的編譯器。在 Albert 的 Windows 電腦上可以用 API 讀 log、annotations 和 artifact（`tools/gh_ci.py`）。以前的雲端環境 proxy 會擋 log，那時才只看 annotations（`ci/annotate_log.py`）。看畫面用 `git fetch origin ci-shots`。
- 這台電腦沒有設 git 身分：commit 要用 `git -c user.name=Claude -c user.email=noreply@anthropic.com commit …`。
- Git Bash 裡用 `git show <ref>:<路徑>` 時，前面要加 `MSYS_NO_PATHCONV=1`。
- 改 App 文字：直接改 `.xcstrings`，key 就是中文原文，所以 Swift 裡的 `Text("…")` 和 key 要一起改。
  - **不要再跑 `tools/make_strings.py`**：它停在 1.3，會蓋掉 iPad 的裝置變化，也會把 InfoPlist 的「這台裝置」改回「手機」。
  - 新增含「手機／phone」的字串後，對 Localizable 和 `StoreKit/Paywall.xcstrings` 跑 `tools/ipad_strings.py`。
- push 到 main 會自動跑模擬器編譯＋單元測試（2026-12-08 `fix/v1.5`：`FridgeMuseumTests` 裡有 429 個 `@Test`（`fix/camera-1x` 434 個，`fix/kind-realdata` 454 個，12/9 第二輪 461 個，第三輪 468 個，加上 `fix/tap-focus` 的 `TapFocusTests` 4 個和審查修正 1 個，共 473 個，第四輪 478 個，第四輪審查修正 481 個，12/10 第五輪 486 個，第五輪審查修正 487 個，12/10 第六輪 495 個，12/11 第七輪 498 個，第七輪審查修正 499 個，1.6 `fix/v16-camera` 510 個，審查修正 519 個；1.6 `fix/v16-rating` 加 `ReviewPromptTests`；`fix/v16-bibi` 多了 `BibiMotionTests` 24 個；`fix/v16-kind` 辨識優化 507 個（`KindV16Tests`）；**1.6.0 整合 `fix/v16-release` 共 599 個**（四個分支 592 個＋整合時加的 7 個：`ReviewPromptTests` 6 個、`BibiMotionTests` 1 個）），帶 `arguments:` 的會再展開成多個）。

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
  - `fix/camera-1x`（12/8）曾把相機預設改成 1 倍。`fix/kind-realdata`（12/9）改回 0.5 倍：擁有者實測 1 倍近拍對不到焦（深度開著時 iOS 不切微距，主鏡頭最近對焦距離不夠近）。**1.6 `fix/v16-camera`（12/30）再改回 1 倍，太近時自動切 .5**，見下一條。快門上方「連拍」左邊的「.5｜1」小切換保留（`CameraScreen.lensToggle`）：1 倍是 `videoZoomFactor` = `virtualDeviceSwitchOverVideoZoomFactors` 第一個（目前 iPhone 是 2.0），會開深度；.5 是 zoom 1.0（近拍 iOS 自己切微距，通常沒深度）。每次打開相機都回到預設（不記住）。
  - **1.6 相機（`fix/v16-camera`）**：雙廣角／三鏡頭、1 倍給得到深度的 iPhone，打開相機是 **1 倍**（`DepthCapturePolicy.startLens`；深度在 session 開始前就設好，開相機不用重設）。1 倍時相機看鏡頭的對焦位置（`CloseFocusDetector`：lensPosition ≤ 0.03 停 0.8 秒，或一直在對焦 2.5 秒）→ `CameraModel` 依 `CloseUpLensSwitch` 的規則**自己切到 .5**：
    - 一次「太近了」只切一次：訊號在 1 倍時出現才「上膛」，開始切就用掉。萬一相機不肯切（變焦被拒），不會一直重試，改顯示舊提示「太近了，退後一點或點 .5」；要等訊號消失再出現才會再試。
    - **只有鏡頭真的很近才自動切**（獨立審查後加，`CloseFocusDetector.switchesLens`）：鏡頭停在最近位置 0.8 秒，或一直在對焦 2.5 秒而且這段時間 lensPosition 平均 ≤ 0.2（`huntNearLimit`）。一直在對焦、但鏡頭平均在 0.2 以外（白紙白桌、暗光、正常距離比較像這種），只顯示舊提示、留在 1 倍保住深度；之後鏡頭真的停到最近位置就會切。訊號變成「可以切」之後到「太近了」消失前不會變回來（不會一直上膛又取消）。
    - **超廣角要比主鏡頭能更近對焦才自動切**（審查後加，`CloseUpLensSwitch.ultraWideFocusesCloser`）：開相機時比兩顆鏡頭的 `minimumFocusDistance`，超廣角要能自動對焦、而且距離比主鏡頭小。iPhone 11–15 非 Pro 的定焦超廣角、或讀不到距離（-1）時都不自動切，只顯示舊提示。測試工具狀態列寫 `minFocus .5 Xmm / 1× Ymm`，不切的機型多一個 `auto .5 off`。
    - 拍照中、切鏡頭中、相機被系統暫停時不切，結束後如果還太近馬上切；中間訊號消失（家長退後了）就不切。
    - **1 秒保護**（審查後改）：偵測器每次重新開始（開相機、切鏡頭、點「1」、暫停回來）後的 1 秒內完全不累計（`CloseFocusDetector.warmUp`，和 `CloseUpLensSwitch.settle` 同一秒），這段時間的讀數真的不算；`settle` 留著當第二道保險。所以剛開相機就太近時，最快約 1.8 秒（1 秒＋停 0.8 秒）才切；用到一半才靠太近的話，約 0.8 秒就切。
    - **暫停回來不會誤切**（獨立審查必修）：背景、來電、鎖屏回來時，偵測器以前沿用暫停前開始計的時間，回來第一格還在對焦就直接超過 2.5 秒、誤切。現在兩格分析間隔超過 0.5 秒（`maxGap`；平常約 0.12 秒一格）就整個重來（含 1 秒保護）；相機的 interruption 結束時，1 倍的 `settle` 也重新起算（`restartSettle`）。
    - 切過去後這次相機畫面一直維持 .5，不會自己跳回 1 倍（.5 時不看對焦）。家長點「1」就回 1 倍、對焦監看從頭來；之後又太近就再自動切。家長自己點 .5 不算自動。
    - 切換和手動切走同一條路（`CameraController.switchLens`）：先關深度（一次 session 重設，預覽可能頓一下）再變焦；切完把「太近了」偵測、外框平滑、點畫面對焦都歸零（舊的「太近了」不會讓剛回 1 倍的相機馬上又切走）。冰冰說「太近了，已切到 .5」3 秒（`noticeSeconds`；中英日，連拍中也蓋過連拍那句），「.5｜1」的黃點滑到 .5。VoiceOver 等真的切到 .5（`finished` 回傳 true、`closeUp.count` 加 1）才念，切失敗不念。
    - 手電筒（審查後加）：切換前手電筒開著，切換時（深度重設）如果被關掉，`CameraController.switchLens` 切完會再打開（系統不給開，例如過熱，就維持關）；切換中相機回報的「手電筒熄了」不算系統關掉（`TorchState` 不看），切完用切換的結果 `applied`，TorchState 的 1 秒緩衝蓋過硬體延遲。手動切也一樣。
    - 測試工具狀態列：家長點「1」被相機拒絕時也會清掉自動 .5 的標記，不會誤顯示 `(auto)`。
    - 快門：切換中快門照舊變灰；剛好在自動切開始的那一下按到快門，`capture()` 會等切完、在 .5 拍（以前會回「拍照失敗，再試一次」）。照片和點畫面對焦都排在相機的 session queue，切換做完才輪到。拍照中不切（等 `capture()` 結束）。等的時候相機被關掉（或拍到一半關掉），回到廚房不會跳「拍照失敗」（`CameraModel.isActive`）。
    - 測試工具：相機紀錄（`CaptureRecord.autoUltraWide`，舊紀錄沒有這欄照樣讀得到）在自動切到 .5 後拍的照片寫 `auto .5 (too close at 1×)`；相機上方狀態列 `= 0.5× (auto)`、`lens change N ms`（切換在相機 queue 上花的時間，約等於預覽頓住的時間）。「相機改用 0.5 倍（測試用）」（`diagnostics.cameraStartsUltraWide`）：從 .5 開，和 1.5.0 一樣，對照用；舊的「相機改用 1 倍（測試用）」設定值會被清掉。
    - 「畫太大放不進來？點「.5」」只在 1 倍時出現（本來就是）；現在預設 1 倍，大張的畫找不到紙 5 秒後會比較常看到。
    - 1 倍和 .5 按鈕的 VoiceOver 說明換回 `fix/camera-1x` 時審過的「平常用這個，比較能分辨畫作和勞作」「大張的畫拍不進去時用」。
    - **要實機驗證**：太近時多久切（用到一半約 0.8 秒、剛開相機約 1.8 秒）、切的時候預覽頓多久（看 `lens change N ms`）、有沒有閃黑；一般距離（A4 約 25–30 cm）會不會被誤切，白紙白桌、暗光時是不是只出提示不切（`huntNearLimit` 0.2 只是推估，看相機紀錄的 `lensPos` 再調）；剛打開相機、手機還沒對準時會不會被誤切；背景、鎖屏、來電回來會不會誤切；狀態列的 `minFocus` 在各機型的數字（13 Pro 以後、16 非 Pro 應該會切，11–15 非 Pro 應該 `auto .5 off`）；切到 .5 後近拍是不是清楚（iOS 有沒有切微距）；點「1」後退到正常距離能不能維持 1 倍、再靠近會不會再切；連拍中、點畫面對焦後太近、剛好在切換時按快門都不出錯；手電筒開著時切換：會不會閃一下、切完是不是還亮著、按鈕狀態對不對。
  - 點畫面對焦（`fix/tap-focus`）：`PreviewUIView` 收點擊 → `CameraModel.focus(at:)` → `CameraController.focus(at:)`：`focusPointOfInterest` 設在點的位置、`focusMode = .autoFocus`（對一次就停住）、開 subject area 監看；`subjectAreaDidChangeNotification`、切鏡頭、`stop()` 都會 `resetTapFocus()` 回到畫面中間的連續對焦。曝光不動。手機太近時點了也對不到（鏡頭有最近距離）。點完焦點會鎖住，所以 1 倍太近時「太近了」提示要等場景一變、回到自動對焦才收回（1.6 起 1 倍太近會自動切 .5，切的時候點的焦點也歸零；實機要測：1 倍太近 → 點紙 → 有沒有自動切到 .5）。相機沒在跑、被系統暫停、拍照中、切鏡頭中，或現在用的鏡頭不能對焦（iPhone 11–15 非 Pro 的超廣角是定焦），點了沒反應、也不畫方框。上方、下方、iPad 右側的控制列自己吃點擊，差一點沒按到快門不會對到桌緣。相機被系統暫停時也會回到自動對焦。
  - iPad、單鏡頭 iPhone（SE、16e、Air）、1 倍沒有深度的裝置：和 1.4／1.5.0 完全一樣（zoom 1.0、沒有切換鈕）。判斷在 `DepthCapturePolicy.lensChoice`。
  - 切到 0.5 倍時**一定先關深度再變焦**：深度開著時，虛擬裝置只允許深度的倍率，範圍是 2…2 這種單點時設別的倍率會丟例外（閃退）。回 1 倍時先變焦再開深度（運作中的相機重設一次，預覽可能頓一下）。關相機時也把深度關掉，下次開相機才能自由變焦。變焦一律先查 `min/maxAvailableVideoZoomFactor`（開深度時會縮小），不在範圍內就不動。
  - 近拍（macro）：仍用虛擬裝置。0.5 倍時太近 iOS 會自己切微距（通常沒有深度，判斷退回照片線索，只問不切）。1 倍開著深度時，12/9 實測 iOS 不切微距、主鏡頭對不到焦，所以 12/9 改回 0.5 倍預設；1.6 起預設 1 倍、太近由 App 自己切到 .5（上面「1.6 相機」）。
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
  - **1.6（`fix/v16-kind`，12/30）：「家具大小」改看外框的實際大小**（第六輪的取捨）：
    - 問題：第六輪「浮起 ≥ 15 cm，而且佔照片 ≥ 40% 或碰邊」就當桌面。16–20 cm 高、頂面很大、從正上方拍的大紙箱勞作（約 30 cm），頂面佔滿畫面 → 被當成桌面、只看平平的頂面、畫面中間又不同意（`outlineDisagrees`）→ 不切也不問。
    - 修正（`KindClassifier.outlineSize`、`tableTopSpan`、`tableTopBigSpan`）：外框浮起 ≥ 15 cm 時，把外框四角放到「外框裡讀數擬合的平面」上，用鏡頭視角換算成公尺（焦距依序用照片 EXIF 的等效焦距 `PhotoInfo.focalOverLongSide`、深度圖的校正資料 `map.focalOverLongSide`、都沒有就當 1 倍主鏡頭 24 mm `assumedFocal`）。規則：碰到照片邊（`highAtEdge` ≥ 50%）→ 桌面（只看得到一部分，量到的是下限，和 1.5 一樣）；沒碰邊、較長邊 < 40 cm（`tableTopSpan`，複審後從 50 改成 40）→ 不是桌面；≥ 40 cm 而且佔照片 ≥ 40% → 桌面（第六輪）；佔照片 < 40% → ≥ 65 cm 才是桌面（`KindScores.tableTopBySize`）；算不出大小 → 第六輪的 40% 面積規則。分數卡多印大小：`outline floats ~27.7cm, ~95×74cm, furniture-sized → a table top…`（靠大小時加 `(by size)`），不是桌面時 `outline ~28×28cm under 40cm → no table`（或 `under 65cm`）（`KindScores.outlineLong`／`outlineShort`）。
    - 畫面中間否決（`outlineDisagrees`）：所有桌面都照舊做（協調者 12/30 決定靠大小新判成的桌面也保留：不做的話，整張咖啡桌上放 2–5 cm 黏土或旁邊立著勞作、拍成畫作時，會很有把握地留在畫作而且不問，比 1.5 退步；保留後只會退回照片線索，最多問一句）。桌面上的「平的」判斷只問、不自動切（`KindSuggestion.action`：kind 是 flat、`tableTopHeight` 有值時最多 `.suggest`；信心不降，免得照片線索對桌上的畫多問）。
    - **獨立審查（第一版 NO-GO）**：第一版把所有桌面的畫面中間否決都拿掉，桌面上的 flat 0.80–0.90 會把拍成勞作的照片自動切成畫作：整張咖啡桌旁地上立著勞作（站著、蹲著）、桌上 2–3 cm 黏土和 5 cm 圓頂、55×40×20／60×45×25 cm 紙箱（佔照片 25%，1.5 是 craft 0.92）、桌子被照片邊切到而勞作在桌前地上（1.5 不判斷）。改成上面的規則後，這些拍成勞作時都不會被切成畫作；55–60 cm 紙箱拍成畫作時和 1.5 一模一樣（craft tall 0.92 自動切）。和審查建議不同的一處：審查建議「小於門檻一律不是桌面」，碰邊的外框我照舊算桌面（量到的只是下限，半張咖啡桌 1.5 是判對的）。
    - 結果（合成場景，`KindV16Tests.swift`、`check.py` 的「1.6」）：30×30／30×40 cm 紙箱、16／18／20 cm 高、從正上方拍（頂面佔照片 41–43%）：1.5 是不判斷 → 現在量到 28×28／38×28 cm（外框比紙箱內縮 1 cm），craft 0.92 自動切，畫作預覽不拉正頂面。70×45 cm 咖啡桌整張在照片裡、都量到約 68×43 cm、都是桌面：站著拍（1.3 m、往下 53°，佔 13%，靠大小）1.5 會被自動切成勞作 → 現在深度不判斷（`outlineDisagrees`，畫面中間看到的是桌子本身），交給照片線索；蹲著拍（佔 47%）和 1.5 一樣不判斷（`outlineDisagrees`）；桌上 12 cm 的勞作照樣自動切；蹲著拍時 A4 畫自己的外框平躺在桌上（`sheetOnTable` 會拉正那張）。第六輪卡 (2) 的咖啡桌量到約 95×74 cm，照舊是桌面、不問、拉正桌上的畫。**之前各輪的卡片與審查反例全部不變**：`check.py` 原本的 215 項輸出和 main 逐字相同、全過；1.6 新加 52 項（大小規則 14、深度比例誤差 5、審查反例 26、第一批實拍的照片線索 7），加 `run_real.py` 自我測試 1 項，共 268 項、0 失敗；Swift 舊測試沒改，新測試在 `KindV16Tests.swift`（8 個）。
    - 取捨：被照片邊切到的紙箱照舊當桌面（`boxRunningOffThePhotoIsStillATableTop`）；佔照片 ≥ 40% 的 40 cm 以上、頂面平的大勞作照舊當桌面（和 1.5 一樣）；小茶几（< 40 cm）近拍、整張在照片裡、佔 ≥ 40% 時，桌上的畫會被當成「東西的頂面」→ 自動切成勞作（以前算桌面）——要很近（離桌面 ≥ 桌腳高度才看得到地板當外框那圈），應該很少。整張咖啡桌（站著拍），旁邊地上立著勞作、或桌上放 2–5 cm 的矮東西時，1.5 把整張桌子當勞作而碰巧切對，現在深度不判斷、交給照片線索；桌上的畫也交給照片線索（Vision 沒找到紙時可能被問「勞作嗎」）。外框四角的距離來自 App 的深度（雙鏡頭「相對」精度），比例誤差 ±20% 時 30×30、35×35 cm 紙箱 ≤ 40 cm（照樣自動切；30×40 紙箱量大 10% 以上會到 40 cm 以上，回到 1.5 的不判斷）、55–63 cm 兒童桌量小 20% 時 42–49 cm（照樣是桌面，不會被切成勞作）、60 cm 紙箱可能量到 70 cm（≥ 65，會被當成桌面）、70 cm 桌可能只量到 56 cm（< 65，回到 1.5 的判法）。
    - 只能實機驗證：真的紙箱和咖啡桌量出來的大小（看分數卡的 `~…×…cm`），尤其深度比例準不準。
  - **1.6 第一批實拍（12/30，擁有者用 1.5.0 匯出 16 張：畫作 8、勞作 8；照片只在本機，不進 repo）**：
    - 用 `run_real.py --answer-by-folder` 跑：16 張的判斷（kind、理由、信心、動作）全部和 App 的 JSON 一致；有深度的 5 張（iPhone 16 Pro 1 倍）深度尺寸、距離都對得上。
    - 照每張實際拍的類型（JSON 的 kindNow，`run_real.py` 不加 `--current` 時的算法）：14 張對、1 張問對（桌上的積木）、1 張錯（散成幾片的那張，iPad mini、拍成畫作）。下面「漏掉的 4 張」是用 `--current flat`（假設都拍成畫作）來看的。
    - 有深度的 5 張全對：兩張畫作 flat（level 0.90、lowRelief 0.80）；一個 4 cm 高的小東西 craft tall 0.92 自動切；兩個矮黏土（最高約 1.5 cm）craft tall 0.70 只問（iOS 給的深度圖品質是 low，`uncertainCap`；卡上的 `lowQ`）。
    - 沒深度的畫作 6 張（5 張 0.5 倍 iPhone、1 張匯入的 JPEG）：紙都是 Vision 找到的 → 照片線索不量前景、不問，正確。
    - 沒深度的勞作 5 張只問到 1 張（iPad mini 拍桌上的積木：`objectOnTable` 0.60）。漏掉的 4 張，用「如果拍成畫作」來看：
      - 兩個放在桌子中間的勞作（iPhone 0.5 倍）：亮度偵測器把桌面當成紙（39.7%、37.1%），前景是中間的一個東西（9.4%、8.3%，IoU 0.24、0.22），「在外框正中間」0.98、0.90 → `tableObjectMaxCentral` 0.9 擋掉。這組數字和保護畫作的「亮度偵測器找到的紙中間畫了一個人」（`drawingsAreNotAskedAboutWithoutDepth` 的 drawnFigure：外框 36%、前景 8%、fill 0.45、IoU 0.22、正中間 1.0）幾乎一樣，紙張分數（0.82、0.73）也和真畫作（0.82–0.99）重疊；能分開它們的只有「Vision 整張照片都沒看到文件」，但白大理石上的畫就是這種情況，所以**不改**。其中一張的 0.900 剛好在線上，把門檻移到 0.92 就能救它（`inTheMiddle` 0.95 和 drawnFigure 照樣不問），但只憑一張、0.90–0.95 之間沒有任何畫作的資料，算硬調，沒做。
      - 散成幾片的勞作（iPad mini，沒找到紙）：前景 25.8%、fill 0.35、碰一邊，但 Vision 分成 4 塊，`objectNoSheet` 要 ≤ 3 塊。同樣的數字改成 3 塊就會問；上限 3 是為了「紙沒找到、紙上畫了好幾個東西」的畫作不被問，這種畫作的資料也沒有，**不改**。
      - 背景很亂的勞作（0.5 倍）：拍成勞作、又沒找到紙，App 不量前景（只有會影響答案時才量），JSON 裡是空的，拍成畫作時會怎樣看不出來（不是 Vision 沒找到東西）。另外這兩張和背景很亂的那張是拍成勞作（kindNow 勞作），App 當時留在勞作，對使用者來說結果是對的。
    - 結論：漏判的 3 張 iPhone 照片都是 0.5 倍（沒深度）；相機改成 1 倍開（`fix/v16-camera`，另一個代理在做）就會有深度、走深度判斷（同一批 1 倍的勞作都判對）。iPad mini 沒有深度，散成幾片的那種還是會漏。要放寬沒深度的規則，先要有「Vision 沒找到紙的畫作」（白桌子、0.5 倍）的實拍，看它們的前景數字。
    - `check.py` 的「1.6 batch」把這幾張的照片線索數字（只有數字）寫進去（名稱用中性編號）：桌上的積木會問、其他三張照舊不問，並和 drawnFigure 保護條件並列。
  - **整張兒童桌（`fix/kind-tables`，1/1，從 main `9f7ea7a` 開；沒改資料模型、版本號、上架文字、相機、UI）**：
    - 問題：整張 55–63 cm 的兒童桌在照片裡、站著拍、桌上一張畫 → 深度看到「高出地板 45 cm 的一大塊」→ craft 0.92 自動切成勞作。1.5 和 1.6.0 都會；相機 1.6 起預設 1 倍（有深度），會更常遇到。查過後發現**外框是什麼都會錯**：偵測器框到桌面、框到畫（A4 站著拍 < 5% 不採用 → 看照片中間；八開那圈多半是地板）、Vision 找到畫、沒找到紙；70×45 茶几也只有「外框＝桌面」時才是對的。
    - 修正（`KindClassifier.levelSurface`／`findTable`／`isTable`／`middle`）：外框底下（沒外框、外框 < 5%、外框被退回時是照片中間那個高東西）自己的平面，往外長滿 → 真實大小＋**離地垂直高度**。高 ≥ 32 cm、長 ≥ 38 cm、而且長至少是高的 2/3（`tallTableHeight`、`tallTableSpan`、`tallTableShape`；最後一條擋掉桌上的紙箱城堡、地上的紙箱機器人）→ 桌子：桌面當平面，只看桌面正上方的東西。有高東西 → 勞作（信心不超過原本）；沒有 → 不判斷（`onTable`，或外框的 `outlineDisagrees`），照片線索決定。**只在原本會說勞作時才套用**，所以只會變保守。
    - 分不出桌子還是勞作時**問**（`boxOrTable`，0.6）：側面實心到地板（大紙箱；`solidShare` ≥ 0.85）、底下是空的但太矮或太窄、不像桌子（矮折疊桌、高腳凳，或正面開口的箱子）、緊鄰桌子的大東西（壓在桌角的大勞作，或孩子）。Vision 找到紙時不問。
    - `tableTopBigSpan` 65 → 75 cm（60×45×25 紙箱量長 20% 要照樣自動切）；65–75 cm 看得出底下是空的才算桌面。
    - 分數卡多一行：`table ~45cm high, ~60×41cm, sides 16% solid, under the outline → judged on it`（或 `in the middle of the photo`；旁邊有東西時多 `beside it N%`）。JSON 多 `tableHeight`／`tableLong`／`tableShort`／`tableSolid`／`tableInMiddle`／`besideTable`；`run_real.py` 的分數欄也有。
    - 桌上沒有高的東西時（`KindScores.emptyTable`），照片的「形狀」也不再問，只有標籤說像勞作才問（`fix/round4-kind`，見下面「沒有深度時看 Vision 標籤」）。
    - 測試：`FridgeMuseumTests/KindV17Tests.swift`（9 個 `@Test`，`Room`：真的有桌腳、側面的房間）；`tools/kind_port/synth.py` 的 `Room`、`check.py` 新章節（舊的 268 項輸出逐字不變，共 361 項、0 失敗，印出 1.5／1.6.0／現在三種結果）。16 張實拍（`run_real.py`）逐格不變。
    - 已知還會錯或沒反應的：見 DECISIONS「整張兒童桌」最後的取捨。**只能實機驗證**：真的兒童桌量出來的高度和大小、桌子底下的深度是不是真的看得到地板（看 `sides …% solid`）、大紙箱會不會問。
  - 回歸測試在 `KindRealDataTests.swift` 的 `KindCardTests`（用卡片的幾何做的合成場景；原圖是孩子的照片，不放 repo）；`tools/kind_port/check.py` 會印出舊規則和新規則的結果。門檻還是只用這幾張卡片和合成資料定的，下一輪請擁有者用「匯出原始照片（含深度）」傳原圖再調。
  - 有把握（≥ 0.75，只有深度能到）才自動切換；0.55–0.75 只問；沒有深度只問，不會自己切。
  - 貼紙、棉花算畫作；黏土算勞作；捲起或折起的紙、整張放在書上的畫只問不切；從畫面邊緣伸進來的手不算；Vision 找到紙時，本子的厚度、透明套的邊、一層層翹起來的拼貼算畫作（12/9 第三輪 `liftedPaper`）。
  - 沒有深度時還會看 Vision 的圖片標籤（`fix/kind-labels`，見下面「沒有深度時看 Vision 標籤」）。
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
  - 「相機改用 1 倍（測試用）」取代「相機改用 0.5 倍（測試用）」：有切換鈕的 iPhone 打開相機時從 1 倍開始（有深度），測深度用。**1.6（`fix/v16-camera`）反過來**：預設已是 1 倍，這個開關換成「相機改用 0.5 倍（測試用）」（從 .5 開，對照用）。
  - 「顯示畫作／勞作判斷的分數」：編輯器提示列上方的黑底小字，相機上方幾行深度狀態：ON 或為什麼沒開、`zoom 2.0 = 1×`、`switch auto/restricted/locked`（虛擬裝置的鏡頭切換設定）、`now WideAngleCamera／UltraWideCamera`（iOS 現在用哪顆，近拍時會變）、`last photo WITH/NO depth`（剛拍的那張有沒有深度）。編輯器的分數卡多了 `paper detector area 47.5% det 0.62`（area 是外框面積，不是信心；det 是亮度偵測器自己的分數）和 `fg … mid … doc …`（下面「判斷」）。
  - `fix/kind-labels`：分數卡多一行 Vision 標籤，例如 `labels craft 0.88 flat 0.03 · 21 ms · toy 0.88, blocks 0.86, …`（像勞作、像畫的分數，Vision 花的時間，前 6 個標籤）；匯出的 JSON 在 `scores.labels`（前 15 個，加上判斷用到的）和 `labelMilliseconds`。測試工具開著時，前景和標籤就算沒用到也會量，所以匯出的照片可以在電腦上兩個方向（拍成畫作、拍成勞作）都重算。
  - （`fix/camera-1x` 的「相機改用 0.5 倍（測試用）」已經拿掉，換成上面的「相機改用 1 倍（測試用）」；舊開關的設定值打開或關掉測試工具時會清掉。）
  - App Store 版連點沒有反應；從 TestFlight 換成 App Store 版時，開 App 會自動清掉（只在 StoreKit 確定是 App Store 版時才清；沒網路、查不到就保留）。
- 沒有 Swift 編譯器時：`python3 tools/kind_port/check.py`（numpy、scipy；裝了 pillow、pillow-heif 才會跑 `run_real.py` 的自我測試）用判斷程式的 Python 逐行移植跑同樣的深度場景和預期，改門檻前先在這裡試；真照片用 `run_real.py`（見下面「1.6 實拍照片離線測試」）；改了 Swift 的 `KindClassifier` 要同步改 `tools/kind_port/classify.py`（12/9 第二輪起照片線索也移植了；只有視角檢查沒移植）。標籤那部分的案例在 `python3 tools/kind_port/check_labels.py`（和 `KindLabelTests.swift` 同一組）。
- 單元測試：`FridgeMuseumTests/KindRealDataTests.swift`（12/9：紙杯場景的回歸測試——外框在杯子上、後面有牆，舊程式找到牆、放棄；新程式量得到 relief、判成勞作；外框退回畫面中間、外框說平但中間有高東西、沒量到不印 0、整張同值、視角不同、maker note 0x0C 只是診斷（12/9 第二輪改：以前測「對焦距離不合只問」）、兩個杯子的真實數字會問、畫作不問、用遮罩量的杯子、深度沒答案時照片線索照樣問、「太近了」偵測、相機紀錄、EXIF 鏡頭、匯出檔案；12/9 第二輪的 `KindCardTests`：卡片 A 小包會切、B 杯子插進假外框會切、C 杯子前有電扇筆電會問、D 會問、E 不問、「在外框旁邊」不問貼紙書／整張紙／斜放的紙／從旁邊伸進來的手臂、從照片邊伸進假外框的高東西會問、深度跳一段就分開；12/9 第三輪的 `KindRound3Tests`，見上面）。`FridgeMuseumTests/DepthKindTests.swift`（合成深度圖：平面、傾斜、凸起、雜訊加破洞、貼紙和棉花、黏土、捲紙、書上的畫、手、地板、去背補洞、相機開深度的規則；`fix/camera-1x` 加了 0.5／1 倍的規則、白桌上的盒子會問、畫作不會問（合成數值和合成遮罩各一組））。
- **只能實機驗證**（12/9 起多了）：第七輪：Vision 前景遮罩在真的摺頁上是不是乾淨的一塊（銀白斜帶、白字有沒有被挖掉；fit 門檻 0.88）、從正上方拍的方盒子勞作沒深度時會不會被當成紙；第六輪：偵測器在真的大理石桌面上找不找得到那張畫（`detectInside`，只用合成圖測過）、家具大小的門檻（15 cm、40%、碰邊 50%）、資料夾那張的高點到底是什麼（0.1% 門檻）、行動杯那條（10%、5 cm）會不會讓「碰邊的東西前面的小擺設」被切；第五輪的「中間夠乾淨」門檻（桌面 70%、照片邊 < 1%、最大的東西 5%、3.5 cm）會不會讓「外框被退回、旁邊有杯子的畫」被自動切；「浮起來的面是彎的」（3%）會不會把手拿著、彎得厲害的畫判成要問；2–3.5 cm 那段會不會常問到放在書上的畫；第四輪的去背修剪（`trimBackground`）在真的照片上會不會把勞作本身切掉一塊（例如勞作前面放著別的東西、勞作很大又超出照片邊）；愛心那條（高 ≥ 3.5 cm、≥ 80% 高出）會不會把放在 3.5 cm 以上的盒子上、被亮度偵測器框到的畫判成勞作；去背時去背範圍底下高出桌面的讀數不到 16 個就不用深度補（`DepthCutout.union` 的 `minSubjectReadings`）——例如 Vision 只抓到平平的底座、白勞作在去背範圍的洞裡，以前會補，現在不補，要看實機會不會常遇到；第三輪的 `liftedPaper` 門檻（只用三張卡和合成資料定）在別的本子、作業簿、厚卡紙、立體卡片上會不會漏問或多問；去背分塊（深度跳 5%、遠 8%、25% 在去背範圍上）在真的深度圖上會不會把勞作本身切掉一塊（例如很長、往後延伸的勞作）；「太近了」提示的門檻（lensPosition 0.03／0.8 秒、一直對焦 2.5 秒）在真機上會不會太敏感或太遲鈍；12/9 第二輪的新門檻（深度跳 8% 就分開、下半部桌面、`tallAtEdge`、「在外框旁邊」）在真的深度圖上準不準，尤其是背景很亂、沒找到紙時會不會多問；深度相機焦距（calibration）和照片焦距的比例實際是多少。以下是原本的：哪些手機真的拿得到深度；開深度後的快門延遲、發熱、近拍鏡頭切換（近拍時那張有沒有深度、會不會糊）；0.5／1 切換時預覽頓多久、手電筒會不會被關掉、連拍中切換；真實深度的雜訊和門檻；照片變多大；人像照片匯入；「白桌上的盒子會問」的門檻（只用合成數值測過）。
- iPad：編輯器提示列的位置多了一張卡片（和「這張好像收過了」同一個位置），UI/UX 專家代理審過（GO）。卡片上的按鈕點擊範圍 44 pt。
- 截圖：「iOS Screenshots」的 `only` 填 `kind-switched`（自動切成勞作）、`kind-ask`（問句）、`school-calendar`（學期制度設定頁）才拍，預設清單沒有。
- 上架文字（12/8 審查後改，`appstore/metadata.md`、`docs/support.html`、`docs/privacy.html`，中英日）：只說「帶有深度資訊的照片（例如人像模式拍的）」有把握時才自動切換，不說「拍得到深度的 iPhone」；What's New 拿掉「勞作去背更準」，描述只留一句「和桌面顏色很像的部分比較不會被去掉」。實機測過、相機真的拿得到深度後，再決定要不要寫回相機（`fix/camera-1x` 先不改上架文字，等擁有者用新版實測）。審查備註加了一句：連點「版本」7 下會出現給 TestFlight 測試者的測試工具，App Store 版不會出現（2.3.1）。

### 1.6 評分提示（`fix/v16-rating`，2026-12-30）
- 擁有者同意加 App 評分。程式：`App/ReviewPrompt.swift`（`ReviewPromptPolicy` 純規則＋`ReviewPrompt` 協調），測試 `FridgeMuseumTests/ReviewPromptTests.swift`。
- **只用 Apple 的評分視窗**：`AppStore.requestReview(in:)`。不做自己的「給五星」畫面、不先問「喜歡嗎」、不用任何獎勵換評分（審查指南 5.6.1）。Apple 自己決定要不要真的顯示（每人一年最多幾次）；StoreKit 不會告訴 App 有沒有顯示，所以真的送出請求（找得到前景的視窗）就記下來，找不到視窗就不記。
- **時機**（`ReviewPromptPolicy.skipReason`）：
  - 「收進這次」「存到手機」「全部收進」「全部存到照片」（全部成功才算）成功，而且美術館累計 ≥ 5 件。收進或存的是範例就不算（`keptTrigger`）。累計（`AppModel.reviewKeptTotal`）= 美術館現在的件數（收進、不是範例、不在最近刪除）和這台裝置收過的件數（UserDefaults `reviewPrompt.keptCount`）取大的，1.5 升上來的人已經有的作品照算。
  - 分享卡片：分享表單向 App 要卡片圖時（家長已經選了要分享到哪裡，`ShareCardItem.jpeg()`）。範例作品的卡片不算（`shareTrigger`）。分享照片（不是卡片）不算。
- **不請求**：截圖模式（DemoMode）和單元測試主程式；安裝未滿 2 天（從第一次開 App 算，`reviewPrompt.firstSeenAt`；新手教學已經做完的裝置是 1.5 以前就在用的，記成很久以前，不受影響；1.6.0 整合時加：這次開 App 才寫下「第一次開啟＝現在」、但新手教學的啟動檢查（`OnboardingCoordinator.evaluateAtLaunch`）發現已經有作品或小朋友時，改回很久以前（`ReviewPrompt.noteExistingWork`）——1.1 直接升到 1.6（還沒有新手教學旗標）、或 iOS 預先啟動時讀不到旗標的老用戶，不會被當成新用戶；之前某次開 App 寫下的日期不改，新用戶之後加了小朋友照樣等 2 天）；10 分鐘內出過錯（`.problem` 提示、照片權限被拒、全部存到照片沒有全部成功）；這次開 App 跳過付費頁（記錄點在 `AppModel.paywall` 的 setter，所有開付費頁的路都經過這裡）、或按過「兌換代碼」；同一個版本（`CFBundleShortVersionString`）已經請求過，或家長自己在設定按過「給冰箱美術館評分」；距上次請求不到 120 天（時鐘被調回去也算不到）。
- **等畫面空下來**：相機、連拍、逐張看、編輯器開著、匯入中、全部存到照片進行中、畫面上有提示（「已掛上冰箱！」那種，`AppModel.holdsReviewPrompt`），或有任何彈出畫面（sheet、全螢幕、提示框、分享表單，用 UIKit 的 `presentedViewController` 判斷）、App 不在前景時先等。成功後至少 1.5 秒、而且畫面空了 1.2 秒才請求（收進後：編輯器關掉、「已掛上冰箱！」3.2 秒消失後約 1 秒多）。收進的時刻最多等 15 秒，分享卡片最多等 5 分鐘（等分享表單和分享過去的 App 關掉）。**畫面空過一次之後又被占用**（開編輯器、相機、彈出畫面、新的提示），這次就放棄，不會幾分鐘後才跳。「空過」要連續空約 0.5 秒（`Timing.freeSpan`，1.6.0 整合時加）：分享表單切到「訊息／郵件」的編輯畫面時中間會空一下，不算被打斷。等不到或放棄，下一次成功再試（沒請求就不記）。等的時候出錯或跳付費頁，就不請求。
- 記錄都在 UserDefaults（每台裝置各自）：`reviewPrompt.lastRequestedAt`、`reviewPrompt.lastRequestedVersion`、`reviewPrompt.lastTrigger`（`kept:<件數>`、`sharedCard`、`manual`）、`reviewPrompt.firstSeenAt`、`reviewPrompt.keptCount`；測試工具開著時才寫 `reviewPrompt.lastSkip`／`lastSkipAt`（關掉測試工具會清掉）。**沒有改資料模型，不用部署 CloudKit。**
- 設定 › 關於：「支援與意見回饋」下面多一列「給冰箱美術館評分」（en「Rate My Fridge Museum」、ja「冷蔵庫美術館を評価する」），星星圖示、右邊小箭頭，和上面兩列同樣式；點了開 `https://apps.apple.com/app/id6827847598?action=write-review`，**同時記成這個版本請求過**（主動去評的人這版不會再被系統視窗問，`ReviewPrompt.noteManualReview`）。這列是按鈕（才能先記錄再開連結），VoiceOver 仍然唸成「連結」＋提示「會打開 App Store」；三列連結右邊的小箭頭 VoiceOver 不唸。iPad 的設定頁是同一個 List。
- **測試工具**（設定 › 關於連點「版本」7 下，只有 TestFlight／Debug；截圖模式不顯示）：多了「上次請求評分」（時間）、「觸發原因」、「最近一次跳過」（原因和時間，例如「安裝未滿 2 天」「美術館不到 5 件」「畫面空了又被占用」）、「重設評分紀錄（測試用）」（清掉請求紀錄和這次開 App 的出錯／付費頁／兌換代碼，安裝日和件數不動，可以在同一台機器重測時機）。真的送出請求時冰冰說「（測試）這裡會請求評分」（TestFlight 看不到系統視窗，用這個確認時機）。
- 截圖：「iOS Screenshots」的 `only` 填 `settings-about`（設定頁捲到「關於」），`device` 填 iphone 或 ipad；預設清單沒有。12/30 拍過 iPad 中英日（run 52706748461），樣式正常。
- **12/30 審查後的修正**（程式審查、UI/UX 審查都 GO，協調者採用的建議）：提示還在時先等；設定那列按了算請求過；新用戶門檻改成安裝滿 2 天；收進範例不算；全部存到照片沒全部成功算出錯；付費頁記錄點改到 `AppModel.paywall`（拿掉 RootView 的）；請求真的送出才記；畫面空過又被占用就放棄；測試工具的評分紀錄與冰冰提示。1.6.0 整合（`fix/v16-release`）時再加兩項審查建議：已有作品的老用戶不當新用戶（`noteExistingWork`）、「空過」要連續約 0.5 秒（`freeSpan`）；測試 `savedWorkAtLaunchMeansLongInstalled`、`savedWorkLeavesAnEarlierFirstSeenAlone`、`anEmptyFirstLaunchStaysNew`、`aShortGapIsNotAnInterruption`、`theScreenCountsAsFreeAfterAboutHalfASecond`、`freeForTheFreeSpanThenTakenEndsTheMoment`。
- **只能實機驗證**：TestFlight 裡評分視窗**不會**出現（Apple 的規定），用測試工具的冰冰提示和「上次請求評分」看時機；要看實際視窗只能用 Debug 版（Xcode 裝的，會顯示、但送不出去）或上架後。要看的時機：收進第 5 件、回到冰箱、「已掛上冰箱！」消失後約 1 秒；分享卡片到 LINE 回來後約 1 秒；分享卡片選「訊息」或「郵件」、寫完送出回來後也會請求（中間切畫面不算打斷）；分享表單關掉後馬上開編輯器就不跳（「最近一次跳過」顯示「畫面空了又被占用」）。設定那列在 iPhone、iPad 都能打開 App Store 的撰寫評論頁（App 已經上架，連結現在就能開），按完回來測試工具的「觸發原因」是「設定頁的「給冰箱美術館評分」」。要確認分享表單是選了目的地才向 App 要卡片圖（如果一打開就要，取消分享後也會請求）。測試版請求過一次後，同一台裝置換成 App Store 版的同一個版本不會再請求（資料沿用），這只影響測試的人；測試時可以用「重設評分紀錄」。

### 1.6 冰冰動畫（`fix/v16-bibi`）
- 擁有者同意的原則：「不影響使用」。規則和理由見 DECISIONS 四之七。
- 程式：
  - `UI/BibiMotion.swift`：純邏輯（可以動嗎、播哪一種、每段多長、提示列怎麼接尾巴、可以呼吸嗎、縮圖大小、橫幅寬度和進場方式、彩帶位置、里程碑），測試在 `FridgeMuseumTests/BibiMotionTests.swift`（24 個，含 2 個收進的整合測試）。
  - `UI/BibiAnimations.swift`：畫面元件。`BibiHintFigure`（提示列的冰冰）、`ThinkingKindIcon`（自動判斷卡片的圖示）、`CelebrationBibi`（橫幅的冰冰＋飛進去的作品＋彩帶）、`ConfettiBurst`。
  - 接線：`UI/Components.swift` 的 `BibiHint`（多了 `motionKey`、`waiting`、`hop`、`breathes`）、`UI/EditView.swift`（提示列拆成 `hintMessage`＋`hintExtras`；`hintHop`、`hopWhenReady()`；卡片的 `playsIntro`；收進／存到手機時把 150 px 縮圖交給橫幅）、`UI/KindAdviceBanner.swift`、`App/RootView.swift`（`ToastBanner` 的里程碑那行、陰影只在卡片底、iPad 寬度、減少動態效果時淡入）、`App/AppModel.swift`（`ToastMessage.flyImage`／`milestone`、`markKept` 回傳里程碑、`museumCount`、`init(milestoneDefaults:)` 可注入）。
- 開關：`BibiMotion.isAllowed(reduceMotion:demo:)`。減少動態效果開著或 DemoMode（截圖測試的 `-FMDemo`）時，冰冰不動，畫面和 1.5 一樣，ReadyMarker 不會等到在動的畫面。例外：里程碑那次，橫幅的冰冰是靜止的 bibi-wave，還有「美術館第 10 件作品！」那行字（減少動態效果時也要看得到）。
- 提示列：只有主訊息（`hintMessage`）改變才彈；尾巴的「· 已自動清掉 N 個小黑點」（拖「調整」時一直變）和「兩指可以放大、移動」不算；「冰冰正在整理這張作品…」不彈（不然 0.5 秒內會動兩次）。拍完的那一跳和換成「看起來可以了」在同一次畫面更新裡算成一次跳（`hintHop`），不會先彈再跳。呼吸：主訊息出現後最多 3 次（每 4.5 秒一次，縱向放大 3%、上下各 0.5 秒），開著裁切／筆刷／調整、比較、選部分，或還在整理時不呼吸。
- 時間（`BibiMotion.Timing`，測試確認每段 ≤ 1 秒）：提示列彈一下／跳一下 0.55 秒；呼吸上下各 0.5 秒；卡片 bibi-think 0.95 秒；橫幅：作品等 0.2 秒（橫幅先滑下來）再飛 0.35 秒，接著冰冰抖 0.4 秒（里程碑揮手 0.45 秒），彩帶從 0.2 秒開始跑 0.8 秒——橫幅出現後 1 秒內全部結束（橫幅本身照舊停 3.2 秒）。
- 橫幅：陰影只畫在卡片底（RoundedRectangle）上，彩帶和飛行縮圖不帶陰影（縮圖改用一圈細框）。彩帶畫在冰冰後面、文字下面，**不會蓋到字**，只有飛出橫幅外的那幾片會短暫畫在橫幅外的畫面上。iPad（regular 寬度）橫幅最寬 560 pt、置中；iPhone 和窄的分割畫面照舊全寬。開減少動態效果時，橫幅改成淡入（0.25 秒），不從上方滑下。
- 里程碑：UserDefaults `bibiMilestonesPlayed`（播過或已經超過的里程碑）、`bibiMilestonesSeeded`。只在家長自己收進／存到手機讓美術館變多時判斷（iCloud、家庭美術館同步進來的不會觸發）；1.6 第一次收作品時已經超過的里程碑算播過（舊使用者不會補放）。全部收進一次跨過兩個，只播最大的那個，兩個都記成播過。每台裝置各自記；個人和家庭美術館共用同一份紀錄。截圖模式不記錄。橫幅多一行「美術館第 %lld 件作品！」：英文 “Your museum’s %lldth artwork!”（10th／50th／100th 都是 th），日文「美術館に%lld点目の作品が仲間入り！」，**文案要截圖給擁有者確認**：「iOS Screenshots」`only` 填 `milestone`、`langs` 填 `zh,en,ja`（新的 DemoMode 場景，靜止的 bibi-wave＋那行字，不在預設清單）。
- 1.6.0 整合（`fix/v16-release`）時加：測試 `everyMilestoneEndsInZero`（英文那行是「Your museum’s %lldth artwork!」，th 只對 10、50、100 這種結尾是 0 的數字對；之後加不是 0 結尾的里程碑要改成會變化的字串）；日文那行改短成「美術館の作品が%lld点に！」（原本「美術館に%lld点目の作品が仲間入り！」在 375 pt 寬的 iPhone 會換行）。
- 自動判斷卡片：切換和問句兩種都播 bibi-think，同一個答案只播第一次（協調者 12/30 決定維持）。
- 12/30 審查後的修改（程式審查 GO；UI/UX NO-GO 一項必修＋建議項目，協調者決定全做）：提示列只看主訊息、等待文字不彈（必修）；呼吸改成最多 3 次、工具開著暫停、縱向 3%；橫幅時間（等 0.2、飛 0.35、揮手 0.45）；里程碑那行字；陰影移到卡片底；縮圖縮到 150 px 才交給橫幅；iPad 橫幅 560 pt 置中、減少動態效果時淡入；里程碑的 UserDefaults 可注入，加了兩個整合測試（收到第 10 件 → 第 10 件的橫幅；全部收進從 8 到 12 件 → 只出 10）；測試用完的 UserDefaults suite 會清掉。
- 改到的畫面（iPhone、iPad 都是同一批元件，UI/UX 專家複審這些）：
  1. 編輯頁提示列（直向在作品下方；iPad 橫向在右側 340 pt 那一欄）：小冰冰彈、跳、呼吸。
  2. 編輯頁自動判斷卡片（KindAdviceBanner，和提示列同一個位置）：圖示 42 pt 框不變，bibi-think 畫成 50 pt、稍微超出圓框。
  3.「已掛上冰箱！／已存到手機！」橫幅（RootView 最上層，任何畫面都可能出現）：iPad 最寬 560 pt、置中；作品縮圖從橫幅下方飛進冰冰、冰冰抖動；里程碑時 bibi-wave＋彩帶＋「美術館第 N 件作品！」；減少動態效果時淡入。
- **只能實機驗證**：彈跳和呼吸在 120 Hz／60 Hz 手機上順不順、會不會讓人分心；拖「調整」滑桿時冰冰不動；收進後作品飛進冰冰時，編輯頁關閉的動畫和橫幅滑下來疊在一起好不好看；彩帶在深色模式、iPad 560 pt 橫幅上的樣子；減少動態效果開關（設定 › 輔助使用 › 動作 › 減少動態效果）開著時冰冰不動、橫幅淡入、里程碑那行字還在；連拍後「繼續」逐張收進時每張都飛一次會不會太多；第 10 件的彩帶和那行字（可以用新安裝的 TestFlight 收 10 張試）；VoiceOver 唸橫幅時有唸到「美術館第 10 件作品！」。

### 1.6 實拍照片離線測試（`tools/kind_port/run_real.py`）
- 用途：擁有者用測試工具「匯出原始照片（含深度）」傳出的原圖，在**他自己的電腦**上跑 Python 移植版的判斷，一次看一整批的結果，對照正確答案算正確率。改門檻前先在這裡試。**照片是孩子的作品，永遠不要放進 repo**（資料夾放在 repo 外面，例如 `C:\Users\Albert\kind-photos`）。
- 檔案：每次匯出有兩個檔 `FridgeMuseum-<日期>-<時間>-<id>-original.heic`（相機原樣的 HEIC，深度圖在 HEIC 的輔助影像裡）和 `…-capture.json`（鏡頭、紙張外框、App 當時的判斷）。兩個都放同一個資料夾。JSON 可以沒有，但沒有時只看畫面中間（紙張外框是 Vision／亮度偵測器找的，Python 跑不了，要靠 JSON 帶過來）。
- 安裝一次：`pip install numpy scipy pillow pillow-heif`（pillow-heif 1.x 讀得到 HEIC 的深度輔助影像；Windows 也有現成的套件）。
- 執行：`python tools/kind_port/run_real.py <資料夾>`（Windows 用 `python`，Mac／Linux 用 `python3`）。結果寫到 `<資料夾>/kind_results.csv`（Excel 直接開，UTF-8）和 `kind_results.md`，表格也印在畫面上。
  - `--labels <資料夾>/labels.csv`：兩欄「檔名, 正確答案」，答案寫「畫作」或「勞作」（也收 flat／craft），檔名可以只寫到 `<id>`（不用 `-original.heic`），第一列可以是標題；Excel 存成「CSV UTF-8」或一般 CSV（Big5）都讀得到。會多兩欄「正確答案」「對錯」和最下面的摘要：正確率（自動切對或維持對）、對或問對、問對／多問／錯的數目、判錯的清單。
  - `--current flat|craft`：整批當成都拍成畫作／勞作來算「自動切／問」；不給就照每張 JSON 的 kindNow。
  - `--preview`：每張另存一張 PNG（左邊照片、右邊深度圖，近紅遠藍，黃框是紙張外框），用來確認深度方向對不對。只存在那個資料夾。
  - `--dump-xmp`：印出深度圖的 XMP。讀不到深度範圍時用（見下面）。
  - `--selftest`：用程式產生的合成 HEIC 自我測試（不需要任何照片），`check.py` 最後也會跑一次（沒裝 pillow-heif 就跳過）。
- 每列的欄位：結果（畫作／勞作＝自動切／問勞作／問畫作）、信心、理由（level、tall、liftedPaper…，和分數卡一樣）、依據（depth／imageCues）、深度尺寸、外框（JSON 的方法和面積）、主要分數（距離、桌面 inliers、p50／p98、raised、high、edge、obj、peak、高度 cm、外框浮起、外框實際大小、桌面）、App（JSON 裡 App 當時的動作和理由）、一致（這裡用 JSON 的 kindNow 算出的動作和 App 的一樣不一樣）、自檢、方向。
- 「標籤」欄（`fix/kind-labels`）：JSON 有 `scores.labels` 時印像勞作／像畫的分數和前幾個標籤，判斷也會用到；舊版 App 匯出的沒有這欄，就照沒有標籤的規則算（和當時的 App 一樣）。
- **自檢**：和 JSON 裡 App 自己量的比——深度圖轉正後的尺寸（`depthSize` 括號裡那個）和整張圖的中位距離（`mapDistance`）。顯示「尺寸一致；距離一致 0.41m」才表示這支工具讀深度的方式和 App 一樣；「尺寸不同（方向？）」或「距離不同」代表讀法有問題，那張的結果不能信，先修讀法再看門檻。
- 隱私保護：`.gitignore` 擋 `*.heic`、`*-capture.json`、`kind_results*`、`labels.csv`；照片資料夾或輸出資料夾在 repo 裡面時，工具直接拒絕執行（`--preview` 會寫照片做的圖）。
- 每張各自處理：JSON 壞掉、HEIC 讀不到、檔案是空的，都寫在那張的「自檢」欄，繼續下一張。
- 「拍成」欄：每張用它 JSON 的 kindNow 當成拍的時候選的類型（沒有 JSON 當畫作）；`--current flat` 或 `craft` 可以整批改成同一種，例如想看「如果都拍成畫作會不會問」。
- 子資料夾也會讀（例如 `draw/`、`craft/`）；加 `--answer-by-folder` 時子資料夾名稱就是答案（draw／畫作 → 畫作，craft／勞作 → 勞作），不用寫 `labels.csv`。JPEG（匯入的照片）有 JSON 才算，不讀它的深度。沒有深度的照片照樣判斷：用 JSON 的紙張外框和前景遮罩數字跑照片線索（和 App 一樣）。「App」欄寫 App 當時的類型（kindNow）、動作和理由；「一致」是用同一個 kindNow 重算，比 kind、理由、信心、動作四樣。注意：App 只在「會影響答案」時才量前景遮罩（`ImageProcessor.foregroundCues`），所以拍成勞作、又沒找到紙的照片，JSON 裡沒有前景數字，這裡也沒辦法替它算「如果拍成畫作會不會問」。（`fix/kind-labels` 起，測試工具開著時一律會量，新匯出的照片沒有這個問題。）
- 它怎麼讀深度（`tools/kind_port/heic_depth.py`）：App 的相機用 `embedsDepthDataInPhoto` 讓 iOS 把深度寫進 HEIC（`CameraController`），App 用 ImageIO＋AVDepthData 讀回來（`DepthReader`，再依照片方向轉正）。這裡自己解析 HEIF 的盒子：找主圖的輔助影像（`auxl`）裡類型是深度的那個（MPEG 的 `urn:mpeg:hevc:2015:auxid:2`，或類型名稱有 depth／disparity），用 pillow-heif 解出整數像素，再用那個影像自己的 XMP 裡的 `FloatMinValue`／`FloatMaxValue`（和 `IntMinValue`／`IntMaxValue`、`NativeFormat`）換回 disparity（1/公尺；存成深度的就取倒數）；方向：深度影像自己有 irot／imir 就照 pillow-heif 的，否則套主圖的 irot／imir，再不然套 EXIF 的 Orientation（和 App 一樣）。鏡頭視角用 EXIF 的等效焦距（和 App 一樣）。**12/30 用擁有者的真檔（iPhone 16 Pro、1 倍）驗證過**：主圖是 grid、帶 irot 3；深度是 `urn:mpeg:hevc:2015:auxid:2`、768×576、8 位元，自己也帶 irot 3；XMP 有 `NativeFormat`（hdis）、`FloatMinValue`／`FloatMaxValue`、`IntMinValue`／`IntMaxValue`、`IntrinsicMatrix`；5 張的尺寸、中位距離、視角比（×1.07）和判斷都和 App 一模一樣。另外也用合成 HEIC 測過 EXIF 6、8、irot 3 三種方向。以後的機型如果 XMP 名稱不一樣，會顯示「讀不到深度：…沒有 FloatMinValue…」，用 `--dump-xmp` 看實際的名稱再改 `heic_depth.py`。
- 判斷：`judge()` 照 App 的 `suggestKind` 跑：深度判斷（JSON 的紙張外框；`method == vision` 才算可信），鏡頭視角不合（深度焦距／照片焦距差 1.25 倍以上）時不看外框、最多只問；深度需要時再用 JSON 的前景遮罩數字跑照片線索。和 App 不同的地方：Vision、亮度偵測器、前景遮罩都沒重跑（用 JSON 記下的結果），所以改了找紙的程式，這裡看不出來。

### 1.6 手拿著拍的紙角（`fix/paper-hand`，2027-01-01）
- 問題：一手拿畫、一手拍時，Vision 的外框常常三個角對、一個角滑到手腕上（那一邊離開紙），或有一邊切進畫裡。信心也不低（雲端 Mac 上錯 5 % 以上的外框，有 75 % 信心 ≥ 0.8），所以信心門檻擋不住。
- 做法：找紙的最後一步 `PaperDecision.checkSides` → `ProcessingKit/PaperSides.swift`，在 360 px 的圖上一邊一邊檢查。八成以上長度踩著紙邊、或可信度 ≥ 0.6 的邊**一律不動**（好的外框逐位元不變）；明顯不在紙邊上的那一邊才重找直線，被手擋住的一段不算，用看得到的部分延伸過去；新的線明顯更好才換。紙比照片大時停在照片邊。
- **只重找 Vision 的外框**。亮度偵測器和前景遮罩的外框常是勞作的頂面，深度判斷要用，所以四角不動，只標「不太確定」。
- 「不太確定」：有一邊還是不在紙邊上 → `PaperDetection.isUnsure`；編輯頁看 `PreviewResult.cornersUnsure`（自動的四角還在用時才會是 true，家長拖過四角就變 false）。編輯頁的提示由整合的人接，接法寫在 API.md。
- 診斷：capture.json 的 `paper` 多了 `refittedSides`（0 上、1 右、2 下、3 左）、`beforeRefit`（重找前的外框）、`isUnsure`。
- 成績（合成照片，沒有用來調參數的 700 張）：614 個原本就對的外框 0 個變差；890 個故意弄錯的外框，最差那個角的誤差中位數 9.0 % → 0.8 %（佔照片長邊），2.5 % 以內的 7 % → 69 %。真的 Vision 看合成照片：手拿的 340 張，四角都在 2.5 % 以內的 44 % → 67 %，誤差中位數 4.6 % → 0.7 %；桌上的 350 張 84 % → 87 %；原本就對的 444 張只有 1 張變差（2.4 % → 4.4 %）。擁有者的 8 張實拍：2 張手拿的修好（誤差 11.7 % → 0.9 %、10.6 % → 1.5 %），其他 6 張完全沒動；16 張實拍的畫作／勞作判斷結果都一樣。
- 速度：不用改的照片約 1 ms；要重找的中位數約 11 ms、九成在 35 ms 以內（整個找紙約 180 ms）。
- 還會錯的：孩子自己畫的黑框離紙邊很近、很硬的直線陰影邊、兩個以上的角都差很遠、滿版塗色又和背景同色。嚴重錯（≥ 5 %）的有六成會標「不太確定」。
- 改演算法：`tools/paper_port/sides.py`（參考實作）和 `PaperSides.swift` 要一起改，兩邊數字必須一樣。`check.py` 自我檢查（6 秒）→ `cases.py --swift` 重印單元測試 `PaperSidesTests` 的預期數字 → `evaluate.py` 看前後表。「Paper Eval」流程（https://github.com/albertliuspielbery-cloud/fridge-museum/actions/workflows/paper-eval.yml ，只有手動才會跑）在雲端 Mac 讓真的 Vision 看合成照片，只印數字。**實拍照片不要放進 repo 或流程。**
- 相機取景時的即時外框沒有接這個檢查（理由見 DECISIONS「手拿著拍的紙角」）；拍完的外框才有。

### 沒有深度時看 Vision 標籤（`fix/kind-labels`，2027-01-01，從 main `9f7ea7a` 開）
- **問題**：沒有深度的照片（iPad mini、.5 倍、單鏡頭 iPhone、匯入的照片）只看幾何，「桌子中間放一個勞作」和「紙中間畫了一個人」數字一模一樣，12/30 那批沒深度的勞作 5 張只問到 1 張。
- **做法**：多看一個線索——iOS 內建的圖片分類（`VNClassifyImageRequest`，1,303 種標籤，固定用第 2 版），在裝置上跑，不附模型、不連網、不存任何東西。**永遠只問、不自動切**（信心 0.6）；有深度而且有把握時照舊以深度為準。沒改資料模型、版本號、UI、文案。
  - 程式：`ProcessingKit/KindLabels.swift`（標籤 → 像勞作／像畫的分數，純邏輯）、`VisionPaths.imageLabels`（呼叫 Vision）、`KindClassifier.imageCues(labels:)`（規則）、`ImageProcessor.imageLabels`（640 px 影像，每張算一次、快取）。細節在 `ProcessingKit/API.md`。
  - 像勞作 = toy、origami、statue、jack_o_lantern、pumpkin、easter_egg、christmas_decoration、gingerbread、snowman 裡最高的。像畫 = illustrations、painting、graffiti、document 裡最高的。標籤是樹狀的，上層分數 ≥ 下層：toy 已經包含積木、布偶、公仔、娃娃，document 包含手寫字、印刷頁、書、便利貼。art 兩邊都有，布、木頭、家具是墊在下面的東西，都不算。
  - **拍成畫作、Vision 沒找到紙時**：(1) 像勞作 ≥ 0.2、又比像畫高 → 問（`objectLabels`）；(2) 完全不像畫（< 0.05）、前景是單純的一個東西（2–70% 畫面、最多碰兩邊、≤ 4 塊、不是方方的一張）→ 問（`noPictureLabels`）；(3) 幾何規則本來要問，但像畫 ≥ 0.1、比像勞作高、而且像勞作 < 0.2 → 不問（`pictureLabels`；玩具車放在地圖上兩邊都高，照樣問）。
  - **Vision 找到紙就照舊不問，標籤連算都不算**：印著玩具照片的型錄、積木說明書、貼紙書會被標成 toy，公開資料裡沒有這種，不冒險。
  - **拍成勞作**：像畫 ≥ 0.5、又是像勞作的兩倍以上 → 問「平面畫作嗎？」，不用找到紙；像勞作時，原本的 `sheetOnly` 也不問。
  - **空桌子上，形狀不問**（`fix/round4-kind`；`KindScores.emptyTable`、理由 `emptyTable`）：有深度、整張桌子都在照片裡、深度說桌上沒有高的東西時，Vision 抓出來的「東西」多半就是桌子本身，所以幾何規則和 (2) 都不問，只有 (1)「像勞作」還能問。桌上 5 公分以上的東西深度自己就認得出來；矮黏土（2–3 公分）站著拍整張桌子時，只剩標籤認得出來才會問。分數卡會寫 `nothing tall on it`。
  - **標籤不影響預覽用哪個外框**（`fix/round4-kind`；`KindClassifier.flatRenderSkipsOutline(depth:thing:answer:)`）：深度退回外框、又不下結論時，只要幾何（不看標籤、也不管桌子）覺得有東西，或最後的答案是問勞作，預覽就用整張照片，不會因為標籤說「像畫」又拉回那條歪的外框。
  - 拿不到標籤（Vision 失敗；以後的 iOS 拿掉第 2 版；模擬器會回假標籤，所以程式在模擬器不用）就和 1.6 完全一樣。
  - 模擬器拿不到標籤，所以 CI 的單元測試只測得到規則本身；`suggestKind` 有沒有真的接上標籤，只有手動跑 Kind Eval（下面）才測得到。改了 `ImageProcessor.suggestKind`／`imageLabels` 或 `VisionPaths.imageLabels` 就要跑一次，看 `report.py` 的「Swift = port」。
- **成績**（公開照片 1,628 張；規則只看調參半定，定案 commit `7cd40f3` 之後才看驗證半）：

| 被問的比例 | 調參半 1.6 → 現在 | 驗證半 1.6 → 現在 |
|---|---|---|
| 畫作拍成畫作（多問，越低越好） | 68 → 4／342（19.9% → 1.2%） | 66 → 5／341（19.4% → **1.5%**，95% 區間 0.6–3.4%） |
| 勞作拍成畫作（抓到，越高越好） | 144 → 409／470（30.6% → 87.0%） | 147 → 430／475（30.9% → **90.5%**） |
| 畫作拍成勞作（抓到） | 89 → 281／342（26.0% → 82.2%） | 81 → 277／341（23.8% → 81.2%） |
| 勞作拍成勞作（多問） | 4 → 2／470 | 8 → 4／475（1.7% → 0.8%） |

  - 審查後改了兩件事，上面的表沒有跟著改：(a) 有一張畫的兩張照片分在兩半（manifest 的 `wc/52626130`、`wc/68537968`），之後都放調參半；重算驗證半是 5／340（1.5%）、81.2%，結論不變。(b)「像勞作 < 0.2 才不問」是**看過驗證半之後才加的**，所以不算進成績；同一批照片試算：畫作多問兩半都不變，勞作多問到 2 張（驗證半 432／475）。
  - 驗證半各類抓到：積木 58／65、大型積木或組裝 47／53、黏土 28／35、紙勞作 22／26、摺紙 29／30、布偶 64／69、手偶 33／37、公仔娃娃 48／51、南瓜燈 26／27、薑餅屋和節慶裝飾 52／57、其他立體 23／25。兩半合計最差的一類是大型積木或組裝（Kapla 木片、磁力片、大堆積木）：80／106＝75%（調參半只有 33／53）。
  - 另外把 174 張公開的畫合成到真的桌面照片上（斜放、陰影、暗光、白桌子一半）：看標籤前後都是 0 張多問。但其中 155 張 Vision 找得到紙、標籤不參與，標籤真正參與的只有 19 張，所以這項只能說明「沒有變差」。
  - 變差的（兩半合計）：945 張勞作有 8 張以前會問、現在不問（浮雕字畫、捲紙畫、紙的喜帖這類又像紙的東西；審查後的 (b) 救回 2 張，剩 6 張）；683 張畫有 2 張以前不問、現在會問。積木類 1.6 會問的 87 張，現在全部照樣會問。
  - 還抓不到的：Vision 在上面找到「紙」的勞作（約 5%，積木底板、方方的蓋子）、原木積木條和大堆積木（被當成木頭、布）、有些黏土盤子和布偶（被當成植物、布、真的動物）。
- **耗時**：GitHub 的 Mac（沒有神經引擎）每張多約 60 毫秒，旁邊本來就要跑的前景遮罩約 215–235 毫秒；手機估 10–40 毫秒，打開 App 第一次會多一點（載入模型）。在背景、第一張預覽出來後才跑，不擋編輯頁（例外：有深度、外框被退回、深度又不下結論的照片，預覽本來就要等照片線索，會一起等）。實際數字看分數卡。
- **單元測試**：`FridgeMuseumTests/KindLabelTests.swift`（11 個 `@Test`，合成的標籤分數＋12/30 那批的幾何數字，也固定兩份標籤名單）和 `KindCuesReviewTests.swift`（`fix/round4-kind`，6 個：預覽的外框、地圖上的玩具、空桌子，用 `KindV17Tests` 的房間）；Python 版都在 `tools/kind_port/check_labels.py`（也會核對兩份標籤名單和門檻跟 `KindLabels.swift` 一樣）。`check.py` 原本的項目輸出逐字不變。
- **評估工具（`tools/kind_eval/`）怎麼用**：改標籤或照片線索的規則前後，用公開照片看有沒有變好。
  - `manifest.tsv`：1,628 張照片的編號、答案（flat／craft）、組別、哪一半、授權、標題（Open Images 1,003 張 CC BY 2.0、Wikimedia Commons 625 張）。**只有編號，repo 裡沒有任何圖片**；想看照片用 `contact.html`（直接從來源網站載入，說明在檔頭）。答案是看圖定的，在看結果之前就定好；很像的照片放在同一半。
  - **改規則只要電腦**：`python3 tools/kind_eval/report.py <log 檔…> --half tune --wrong` 讀以前跑過的數字，用移植版 `classify.py` 重算成績（各組、兩個拍攝方向、合成照片、多問的清單）。調規則只看 `tune`，定案後才看 `check`，看過就不要再回頭調。log 這樣拿：`gh api repos/albertliuspielbery-cloud/fridge-museum/actions/jobs/<id>/logs > eval.log`（`<id>` 在 `…/actions/runs/<run>/jobs` 裡）；這次的全部 1,628 張是 run 53083259468（三個 job），1,003 張＋合成是 run 53100701868（GitHub 的 log 留 90 天，過期就重跑一次）。
  - **改了 Swift、或換新的 macOS／Xcode 才要重跑**：上面表格的「Kind Eval」→ Run workflow。`build.sh` 把 App 真正的 `ProcessingKit` 編成 macOS 命令列工具（`KindEval.swift`），`fetch.py` 下載公開照片到暫存資料夾，`compose.py` 合成「畫作放在桌上」，跑完就刪；log 只有編號和數字。預設只跑 Open Images（約 20 分鐘，占一台 Mac）；全部要一個半小時以上，Commons 對雲端電腦限流。`report.py` 會列出 Swift 和移植版答案不一樣的照片（應該是 0；定案的程式在 run 53103594936 是 348／348 一樣）。
  - **擁有者的照片絕對不能放進來**（公開 repo 的 log 任何人都看得到）；擁有者的照片用上面「1.6 實拍照片離線測試」的 `run_real.py`，在他自己的電腦上跑。
  - 找照片的程式（`discover.py`）用完就刪了，要再加照片時從 commit `b6c058e` 找回來。
- **只能實機驗證**：真的 iPhone／iPad 上標籤的分數和 Mac 一不一樣、花多久；12/30 漏掉的那三張（沒有深度的桌上勞作、散成幾片的）現在問不問；孩子畫的玩具、貼滿立體貼紙的畫會不會多問；印著照片的型錄、說明書（Vision 沒找到紙時）會不會問；磁力片、大型積木（最弱的一類）；立在桌上的卡片；勞作放在報紙或畫紙上；畫旁邊放著玩具；站著拍整張兒童桌上的畫（iPhone 1 倍應該不問；iPad 和 .5 倍沒有深度，擋不住，看會不會多問）。

### UI 質感提升（`fix/ui-polish`，12/31）
- 原則和理由見 DECISIONS 四之八：不換風格、不加美術、不改功能／文案意思／資料模型、分享卡片不動、沒有新動畫（截圖模式照常）。
- **Token（`UI/Theme.swift`）**：顏色 `onAccent`、`accent*`、`surfaceBase`、`tealDeep`、`highlighter`、`noteAction`；`Radius`、`Border`、`Space`；字級 `fmTitle…fmCaption2`；`CJKType.bindNumbers`。第二階段的材質色在同一檔的 `DoorFinish`（依冰箱 5 色的 tones 算）、`PaperFinish`、`CounterFinish`、`WallLight`；按鈕專用的光澤色在 `Controls.swift` 的 `private extension Palette`。
- **陰影只在 `Elevation`**：第一階段 6 級（raised／card／floating／print／printSmall／overImage），合併時加材質用的 `control`（按鈕底座投影）、`emboss(Color)`（字壓印）、`paperLift`／`paperCorner`（掛在冰箱上的相紙）、`tape`、`magnet`、`handle(Color)`、`seam(Color)`，凹槽的內陰影用 `Elevation.groove(_:radius:y:)`。`DesignTokenTests.swift` 的 `ShadowRuleTests` 讀 `FridgeMuseum/` 的原始碼（模擬器讀得到 Mac 上的檔），Theme.swift 的 Elevation 區段以外出現 `.shadow(` 就失敗（`ShareCard*` 除外）。新陰影請加等級，不要直接寫。
- **第二階段畫法**（全部程式畫）：冰箱門 `DoorSurface`（側板漸層、門面 4 停點、琺瑯反光、上緣 1.5 pt 高光、內緣線、高光條、`FridgeHandle`、`DoorGap` 門縫；`FridgeDoorShape`、`StageDoor` 都用它，initializer 沒變）；相紙 `HungPrint`＋`PaperLift`（紙後面左右下角兩塊不透明矩形，只露出陰影）；檯面 `WoodEdge`（`Canvas` 三條固定木紋）、快門凹槽和放射漸層、方鈕底座、`ContactShadow`；牆 `Wallpaper` 一個 `Canvas`（圖樣每列透明度＋`WallLight.verticalStops()`＋窗光）；蓋在牆上的條用 `WallBand`（同一套 `verticalStops`，依自己在螢幕上的高度取色，假設條碰到螢幕底）；按鈕 `ControlBase`（底座＋底部陰影＋邊；奶油色底座 `cream: true` 白天陰影較淡）＋`TopGloss`；說明牌雙線框；`CrayonHeader` 細線（AX3 以上字級拿掉）。深色一律只壓暗、高光弱一半以上。
- **實機要看**：① 效能：美術館標準模式捲 100 件（每張相紙多兩個帶陰影的小矩形＋膠帶遮罩漸層），舊機（4 GB RAM）會不會掉格；掉格就把角落影改成 `Canvas` 畫好的一張，或只在大圖、作品頁開。② 返回鍵：iOS 26+ 用 `inkBackButton()`（UIKit 的 `backBarButtonItem`；標題本來是空字串，第四輪改成上一頁的標題）把箭頭染成 ink；VoiceOver 唸起來是不是還是「返回」或上一頁的名稱、iPad 長按返回鍵的選單正常。③ iOS 18 導覽列（沒有玻璃）：principal 標題、返回鍵顏色、美術館 `toolbarBackground(Palette.wall)` 捲動時是平色，和打光後的牆頂端（較亮）會不會一條色差。④ 深色模式在暗處看：門的上緣高光、按鈕上緣光、膠帶光澤會不會太亮。⑤ 冰箱 5 種顏色（設定裡換）門的光影和門上字的對比。⑥ 首頁「這次收的作品」說明牌被檯面切到的位置（緊湊說明牌高了約 5.5 pt，iPhone 18 Pro 上剛好切在第三行字中間；可捲動，不是跑版）。
- 截圖：「iOS Screenshots」照舊；iPad 橫向填 `orientation: landscape`。初稿截圖與對照圖在雲端工作環境 `/mnt/user-data/outputs/ui-polish/`（`before/`、`after-1/`、`after-a/`、`after-b/`、`final/`），不放 repo。
- **第三輪（12/31）新元件**：`Theme.swift`——`Palette.controlEdge`（奶油色鈕面的 1 pt 邊：方鈕、未選圓鈕、次按鈕共用；深色 #14182E 比鈕面暗）、`DoorFinish.marker`（門上標題的馬克筆，依冰箱 5 色算）、`CounterFinish.shutterSpecular／shutterBounce／shutterRimLight`、`PaperFinish` 改純白＋紙邊 `curl`、`CJKType.bindQuoted`／`bindNumbers(_:leading:cjk:)`（`DesignTokenTests` 有測）；`Kitchen.swift`——`FridgeCabinet`（門後的機身，取代 `DoorGap`，已刪）、`DoorSurface(…, bottomLeading:, bottomTrailing:)`、`WallTopBand`（捲動內容蓋到導覽列底下的畫面，用同一張打光的牆遮成一條，美術館用）；`HomeView.swift`——`ClauseText`（一行放不下就在第一個子句後換行，再放不下照常換行）、`SamplePhoto`（範例照片解碼一次、480 px）、`KeyPressStyle`（方鈕）、手機首頁第一列相紙高度依檯面位置算（`phonePrintHeight`，156→最小 128 pt）；`MuseumView.swift`——`wallInset`（iPad 寬版頭像列、篩選列、「共 N 件」和作品同一條左緣）、`FadingHScroll`（橫向列兩端淡出）；`Controls.swift`——`KnobPressStyle`、主按鈕 `sheenPrimary` 柔光帶＋邊線；`PlacardView.swift`——說明牌「·」拆行（拆開時 VoiceOver 照唸整行）；`EditView.swift`——`stageInsets(cropping:samplePill:canPickParts:)`（上 54／下 36 或 54／裁切 44／44）；`SettingsView.swift`——`kitchenListRows`／`kitchenListHeader`／`kitchenListFooter`／`KitchenListLabelStyle`／`kitchenSheet`／`SheetBarButton`（設定和各 Sheet 共用）；`PaywallView.swift`——`PerkBadge`、`BalancedLines`（把一段字排成大約等長的行）；`RootView.swift`——`ToastScrim`（提示橫幅後方淡出）。新陰影照舊只在 `Elevation`。
- **第三輪實機要看**：① 美術館捲動：導覽列底下的 `WallTopBand` 捲動時和後面的牆要對齊、不閃、不留一條色差（iOS 18 沒有玻璃導覽列也看）；標準模式捲 100 件順不順（相紙沒加圖層，標題少了一個顆粒遮罩）。② 首頁：第一列相紙高度跟著螢幕高度變（大螢幕 156 pt、小螢幕最小 128 pt），換冰箱顏色、有沒有便利貼、有沒有冰冰提示時不跳動；SE 上第一列被檯面切到、可捲。③ 按壓手感與觸感：方鈕、圓鈕、作品頁「編輯」、分享鈕按下會沉；畫作／勞作開關、篩選籤、頭像、編輯工具開關只在手指點時震一下，程式自動切換不震；會不會震太多。④ iOS 18（非玻璃）：付費頁關閉鈕保留圓底、設定列的奶油色、作品頁 principal 標題淡入。⑤ VoiceOver：說明牌拆行時唸整行；作品頁標題沒出現時不會被唸到；範例照片、徽章圖示、淡出層都不唸；引號裡的零寬字元唸起來和原字一樣。⑥ 減少動態效果：按壓只變暗、不縮放不位移；作品頁標題直接出現；美術館選取列、編輯工具面板改淡入。⑦ AX 大字：說明牌、付費頁權益、設定頁頁尾、iPad 冷凍庫泡泡會換行長高、不截字。⑧ 深色在暗處看快門柔光、主按鈕柔光帶會不會太亮。⑨ 冰箱 5 色（至少奶油黃、蜜桃粉）門上馬克筆、機身門縫的顏色。
- **第四輪第一包：標點全形＋審查員小修（`fix/ui4-type`，2027-01-01，從 `9f7ea7a` 開）**：
  - **標點**：`Resources/Fonts` 三個 TTF 的「，。、；：」改回一個字寬、置中，再替「，。、；：！？」各補一個半形版（OpenType `hwid`）。原因：帶語言標記的文字（`Text("…")`）iOS 會先換成字型的半形字、再左右各補四分之一字；字型缺半形字就多出半個字，所以同一畫面兩種寬度（蘋方有，內附字型缺）。補齊之後兩種寫法一樣寬，畫面程式不用改。做在 `tools/subset_fonts.py`（`full_width_punctuation`、`half_width_forms`；`--punctuation <資料夾>` 可以對內附字型重做，重做不會再變）。檔名、字型名稱、`Info.plist`、授權、其他字形都沒動；英文用不到這些字，日文用系統的 Hiragino，所以都不變。`PunctuationWidthTests` 守著。為什麼不能再收窄見 DECISIONS 四之八。
  - **斷行（只有中文；日文、英文走的路和之前完全一樣）**：`Theme.swift` 的 `CJKType.clauseBreaks`（列出在「，。；：！？」後換行的所有排法：行數最少 → 各行最平均 → 句尾優先）、`wrapping`（非換行不可時：數字、引號裡的名稱、英文名、`words` 裡的常用詞不拆，最後一行至少 4 個字或整個子句）、`keepTail`、`bindPhrases`。`ClauseText` 用它：`ClauseText(key:)` 給字串目錄的句子（日英仍是原本的 `Text("…")`），`ClauseText(字串, japanese:)` 給組出來的句子（`japanese` 填那句原本的日文走法）。用在：空冰箱說明、範例卡、便利貼、提示橫幅、付費頁權益／副標／訊息、大圖的「孩子說」、找重複作品、相機提示、自動判斷卡、新手教學、拍照小技巧、設定頁頁尾、iCloud／家庭說明。冰冰泡泡用 `StoreBridge.bubbleLine`（在詞組之間換行）。新畫面有中文長句就用 `ClauseText`；看到詞被拆開，把那個詞加進 `CJKType.words`。各種排法用 `Text.choices`（`UI/TextChoices.swift`）寫進 `ViewThatFits`，**不要在 `ViewThatFits` 裡放 `ForEach`**：動畫進行中 SwiftUI 會在背景執行緒建立後面的候選，`ForEach` 的閉包只能在主執行緒跑，App 會直接中止。
  - **小修**：返回鍵帶上一頁的標題（長按選單有頁名、VoiceOver 唸得出來，畫面上只有箭頭：標題放 `backButtonTitle`＋`.minimal`，不要放在 `backBarButtonItem` 上，iPad 會畫出來）；`FadingHScroll` 只在淡出開／關時更新（`HScrollEnds`）；iPad 寬版作品頁不量說明牌；`ToastScrim.extent` 不會是負數；舞台籤看起來 36 pt、點擊 44 pt（`hintCardTapArea`）；找重複作品的 VoiceOver 唸原字；範例照片背景解碼（`SamplePhotos`，先顯示底色，截圖等圖出來）；授權條款全文和清單在 iPad 底部淡出。
  - 測試：`PunctuationWidthTests`、`ClauseBreakTests`、`UIRound4Tests`。截圖新場景（`only` 有寫才拍）：`back-menu`（長按返回鍵；VoiceOver 會唸的名稱寫在同名 `.txt`）、`license`（授權條款全文）。
  - 驗收：CI 綠——`fede467` run 53095940233、`a1a323e`（拿掉 `ViewThatFits` 裡的 `ForEach`）run 53101592303。截圖是 `fede467` 的（run 53095946073，iOS 27：iPhone 中文 15 張、日文 5 張、iPad 2 張），`a1a323e` 沒有重拍，整合後會整輪重拍。日文空冰箱、付費頁、自動判斷卡和 main 逐像素相同；返回鍵、舞台籤的位置和之前逐像素相同。小 iPhone、iPad 其他畫面、英文是用 iOS 26.5 看斷行，拍的是補半形字之前的版本（`7d40108`；當時帶語言標記的句子比現在寬一點），補完之後沒有重拍。付費頁副標在 iPhone 18 Pro 從兩行變三行（標點變寬，第一、二句放不下同一行），斷在句子之間。
  - **實機要看**：① 長按返回鍵的選單、VoiceOver 唸返回鍵（應該唸上一頁的名稱）；iPad 的長按選單沒拍到（自動測試的長按在 iPad 被當成點一下，直接回上一頁）；iOS 18 沒有改。② 編輯頁舞台上的籤，點邊緣也有反應、不會誤碰到作品。③ iOS 18 的「，。」和其他字的間距（模擬器只驗過 26.5 和 27.2）。④ 空冰箱第一次打開，範例照片慢半拍出現時版面不跳。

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
- [ ] 上架文字：相機改回 0.5 倍預設，**12/8 計畫的「App 相機開在 1 倍」審查備註和 What's New 那句不要寫**；目前的保守說法（帶有深度資訊的照片才自動切換）照舊是對的。（1.6 `fix/v16-camera` 相機又預設 1 倍、太近自動切 .5；這次照指示沒改審查備註和上架文字，1.6 整合、實機測過後再決定要不要寫。）
- [x] 1.6 `fix/v16-camera`（相機預設 1 倍＋太近自動切 .5）：CI 綠、獨立審查 GO，已併進 `fix/v16-release`（12/30）。實機測照第 1 節「1.6.0 整合」那列。
- [ ] 1.6.0（`fix/v16-release`，四個 1.6 分支整合，CI 綠）：獨立審查 → 截圖給 Albert 看、他說「可以」→ 他從 `fix/v16-release` 上傳 TestFlight → 實機測（第 1 節「1.6.0 整合」那列）→ What's New／審查備註寫 1.6.0（已在 `fix/v16-metadata` 寫好，`whatsNewVersion` 1.6.0；待文案審查）→ 合併 main → 送審前先問。
- [ ] 1.6 辨識優化（`fix/v16-kind`）：CI 綠 → 獨立審查（第一次 NO-GO，必修項已修）→ 複審 → 擁有者把「匯出原始照片（含深度）」的原圖放在自己電腦的一個資料夾、寫 `labels.csv`（或分成 draw／craft 子資料夾、加 `--answer-by-folder`），跑 `run_real.py`（先看「自檢」欄都一致）→ 用結果調門檻（12/30 第一批 16 張已跑，見第 4 節「1.6 第一批實拍」；下一批最需要的是「Vision 沒找到紙的畫作」和 1 倍拍的勞作）。實機要看：大紙箱從正上方拍會自動切、咖啡桌上的畫深度不判斷、看照片線索（分數卡的 `~…×…cm`）。「完整版」的日文名稱和說明要在 App Store Connect 手動加（第 4 節 GitHub Actions 下面的步驟）。
- 未決：無。
