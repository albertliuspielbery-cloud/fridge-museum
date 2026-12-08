# App Store 上架資料 — 冰箱美術館 / My Fridge Museum

2026-12-08　星光工作室 Starlight Studio　版本 1.5.0（1.1.0 是第一個公開版本，2026-10-29 送審；1.4.0 起支援 iPad；1.5.0 起有日文）

每個欄位的內容放在程式碼區塊裡，可以直接整段複製貼到 App Store Connect。區塊後面的數字是字元數（Apple 算的是字元，換行也算一個），已經對照 Apple 的上限。

在地化對應：繁體中文（zh-Hant）用在 TW、HK；英文（en-US）用在 US、CA、GB、AU、SG。如果要另外加「英文（英國）／（澳洲）」，直接複製 en-US 的內容即可。

日文（ja，1.5 新增）：日本的 App Store 用。**日本（JP）目前不在銷售地區**，要在日本上架，得在 App Store Connect「價格與供應狀況」加上日本，內購「完整版」也要加日本並定日圓價格（擁有者決定）。日文截圖還沒拍時，App Store 會沿用主要語言（繁中）的截圖（`ci/ci_metadata.py` 的 `SHOTS_OPTIONAL`）。

---

## 1. App 名稱（上限 30）

zh-Hant
```
冰箱美術館
```
字元數：5

en-US
```
My Fridge Museum
```
字元數：16

ja
```
冷蔵庫美術館
```
字元數：6

## 2. 副標題（上限 30）

zh-Hant（已定案）
```
寶貝的畫，一張都不用丟
```
字元數：11

en-US
```
Keep every drawing they make
```
字元數：28

ja
```
子どもの絵や工作を、ぜんぶ残そう
```
字元數：16

## 3. 宣傳文字 Promotional Text（上限 170，隨時可改，不用送審）

zh-Hant
```
拍完會幫你看是平面畫作還是立體勞作，不確定就先問你。學期也能照不同地區的學制分：台灣、香港、日本、美國、英國、澳洲等都能選。這些新功能免費版也能用。
```
字元數：74

en-US
```
New: it checks whether each photo is a drawing or a craft, and asks when unsure. Pick your school calendar too: Taiwan, Hong Kong, Japan, US, UK, Australia, and more.
```
字元數：166

ja
```
日本語に対応しました。子どもの絵や工作を撮るだけで、紙はまっすぐ白く、工作は背景をきれいに切り抜き。子どもごとの美術館に、日本の1〜3学期の区切りで整理して残せます。
```
字元數：83

## 4. 描述 Description（上限 4000）

<!-- 刻意沒寫價格數字：上架第一個月是早鳥價 NT$150，之後才是 NT$190；英文地區顯示的是當地幣別。App Store 頁面的「App 內購買項目」會自動顯示正確價格。早鳥結束後如果想寫，可以在「完整版」那段加一句「完整版 NT$190，一次買斷。」（只加在中文版）。 -->

zh-Hant
```
冰箱上的畫越貼越多，抽屜裡的勞作越堆越高。冰箱美術館讓你用 iPhone 或 iPad 拍一張，就把孩子的作品整理好、收起來。原稿收不下也沒關係，作品會好好留在美術館裡。

【拍照：一張，或一整疊】
・先按「拍給」選好孩子，接下來拍的作品都會收進他的美術館
・整理抽屜那天開「連拍」，一張拍完換下一張，回到廚房再一張張整理，或「全部收進」
・也可以從「照片」挑選已經拍好的作品
・拍到收過的作品，會提醒「這張好像收過了」；兩張都想留也可以
・拍好的作品會自動轉正；暗暗的餐桌、白色桌面也比較找得到紙邊，需要時可以開手電筒
・拍完會判斷是平面畫作還是立體勞作，不確定時先問你。在拍得到深度資訊的 iPhone 上，有把握時才會自動切換，畫面上一定看得到，按一下就能改回

【畫作：紙拉正，底色變白】
・自動找出紙張四角，把斜拍的紙拉正
・修平光線，泛黃、灰暗的紙底變成乾淨的白色
・淡黃蠟筆、水彩、鉛筆不會被洗掉
・自動清掉紙上的小黑點；從紙邊伸進來的影子也會盡量修掉
・不是白紙？會保留紙本來的顏色
・四角沒對準可以拖曳調整，也能旋轉、拉直；左右拖曳就能比較前後

【勞作：從桌面上去背】
・用裝置端 AI 把作品從桌面上分出來（在手機上完成，不上傳），換上純白、暖白、淺灰或柔光漸層背景，還能加上自然陰影
・在拍得到深度資訊的 iPhone 上，去背也會參考深度，白色勞作放在白色桌面上比較分得開
・旁邊有其他東西？點一下選要留下的部分
・被誤刪的地方，用「補回作品」筆刷塗回來

【每個孩子都有自己的美術館】
・可以新增好幾個孩子，填名字（或暱稱）和生日，頭像可以用照片或他自己的一件作品
・畫作、勞作分開看，也能依學期、年齡或年份分組。學期制度可以在設定裡選（台灣、香港、日本、美國、英國、澳洲等 6 種），年級也會跟著顯示
・每件作品都有一張說明牌：作品名稱、日期、當時幾歲、用什麼做的、標籤和備註
・錄下孩子介紹作品的聲音，支援的機型會直接在手機上轉成文字
・喜歡的加到最愛，用學期、年齡、標籤篩選，很快就找到
・按「選取」一次選好幾件，一起設定孩子、加標籤、改日期、加到最愛、存到手機或刪除
・依作品的主要顏色自動加上標籤（例如 #紅色），篩選時也找得到；不需要的話可以在設定裡關掉
・「找重複作品」把很像的兩件並排給你看，選好要留哪一件；留下的那件會合併兩件的標籤，沒填的標題、備註、錄音也會從另一件補上
・美術館裡刪掉的作品會先放在「最近刪除」30 天，隨時可以復原

【iPad】
・大大的冰箱門，橫拿是雙門冰箱：左邊是這次拍的作品，右邊是孩子的美術館
・作品頁、編輯和美術館都依大螢幕重新排過，直向、橫向都好用

【存到手機】
・按「存到手機」存進「照片」App，畫作最長邊可達 4096 像素，細節清楚
・允許完整照片權限時，每個孩子會有一本「冰箱美術館 – 名字」相簿；只允許「加入照片」也能存，會放在「最近項目」
・可以在圖片下方加上名字、年齡和日期，也能用 iPhone 的分享選單傳給家人
・做成「分享卡片」：作品放在冰箱門上的相紙裡，有直式和方形，傳 LINE 剛剛好
・沒開 iCloud 同步時，作品只存在這支手機裡。還沒存到照片的作品多了，會提醒你備份；設定裡看得到「已存到照片」幾件，也能一次全部存好

【iCloud 同步與家庭美術館（完整版）】
・用同一個 Apple 帳號的 iPhone、iPad 都看得到作品，換手機也不怕
・開一間「家庭美術館」，邀請另一半、爺爺奶奶加入，大家拍的作品都收進同一間美術館，用不同的 Apple 帳號也可以
・加入的家人在家庭美術館裡，不用另外購買也能使用完整版的功能
・作品存在你自己的 iCloud，開發者看不到；隨時可以在設定關掉，關掉不會刪掉手機上的作品

【主畫面小工具】
・把冰箱美術館的小工具放到主畫面，有小、中、大三種尺寸，每隔幾個小時換一件作品
・點一下就打開那件作品

【隱私】
・所有處理都在你的 iPhone、iPad 上完成，照片不會傳給開發者；開啟 iCloud 同步時只存到你自己的 iCloud
・不需要註冊帳號，沒有廣告、沒有追蹤，不蒐集任何資料
・不用生成式 AI 改動孩子的作品：只整理紙張和背景，不會重畫或添加任何內容
・拍照、整理、存到手機都不用連網

【免費版與完整版】
・免費版：平面畫作每天可以收 3 張（當地午夜重置），立體勞作可以試用 3 件
・作品收進美術館或存到手機才算，同一件作品只算一次；看範例不算
・完整版：一次買斷，不是訂閱，不會每月扣款。平面畫作不限張數、立體勞作不限件數；iCloud 同步和家庭美術館；全家共享，一次買，家人的 iPhone、iPad 也能用；之後的更新都免費

冰箱美術館是給家長用的整理工具。

有問題或建議，歡迎來信：starlight.kids.app@gmail.com
```
字元數：2024

en-US
```
The fridge is covered and the craft drawer won't close. With My Fridge Museum on iPhone or iPad, one photo is all it takes to tidy up and keep each piece.

ONE PHOTO, OR A WHOLE STACK
• Tap "Artist" to choose a child, and new photos go straight to their museum
• Clearing out a drawer? Turn on Burst, snap one after another, then sort them later or tap "Hang Them All Up"
• Or choose photos you've already taken
• Photos are turned upright, paper edges are easier to find on dim or white tables, and there's a flashlight
• It checks if each photo is a drawing or a craft and asks when unsure. On iPhones that capture depth, it can switch by itself when sure, always with one-tap undo

DRAWINGS: STRAIGHT AND WHITE
• Finds the paper's corners and straightens a photo taken at an angle
• Evens out the light, so yellowed or dim paper turns clean white
• Keeps pale crayon, watercolor, and pencil from washing out
• Removes specks and edge shadows; colored paper keeps its color
• Fine-tune the corners, rotate or straighten, and drag to compare before and after

CRAFTS: LIFTED OFF THE TABLE
• On-device AI lifts the craft onto a clean background, with an optional soft shadow
• With depth (on supported iPhones), even a white craft on a white table comes out better
• Something else in the shot? Tap the parts to keep
• Cut away by mistake? Paint it back with the Restore Artwork brush

A MUSEUM FOR EACH CHILD
• Add several children, each with a name, birthday, and an avatar from a photo or one of their artworks
• See drawings and crafts separately, grouped by term, age, or year. Pick your school calendar in Settings (Taiwan, Japan, the US, the UK, Australia, and more); grades follow it
• Every artwork gets a museum label: title, date, age, medium, tags, and a note
• Record your child talking about their work, transcribed on the device (supported models)
• Select several to set the artist, add tags, change the date, favorite, save, or delete them at once
• Main colors are tagged automatically (like #Red) for filtering. Turn it off in Settings
• Find Duplicates shows look-alikes side by side so you can keep one
• Deleted artworks wait in Recently Deleted for 30 days

IPAD
• A big fridge door, French doors in landscape, and every screen laid out for the big display

SAVE TO PHOTOS
• Save at high resolution, up to 4096 pixels on the long side for drawings
• With full Photos access, each child gets their own album
• Add the name, age, and date below the image, or share it with family
• Make a share card: the artwork on a photo print on the fridge door, in portrait or square
• Without iCloud Sync, artworks live only on this device; a gentle reminder helps you back them up to Photos

ICLOUD SYNC AND FAMILY MUSEUM (FULL VERSION)
• See your artworks on every iPhone and iPad signed in to the same Apple Account
• Open a Family Museum and invite your partner or the grandparents to collect together, even with different Apple Accounts
• Family members get it free while in the Family Museum
• Artworks are kept in your own iCloud; the developer can't see them. Turn sync off anytime; nothing on the device is deleted

HOME SCREEN WIDGET
• Small, medium, or large, with a different artwork every few hours. Tap to open it

PRIVACY
• Everything is processed on your iPhone or iPad. Your photos are never sent to us; with iCloud Sync on, they're kept only in your own iCloud
• No account, no ads, no tracking, and no data collected
• No generative AI changes your child's work. The app tidies the paper and background; it never redraws or adds anything

FREE AND FULL VERSION
• Free: keep up to 3 drawings a day (resets at midnight) and try 3 crafts
• Full Version: a one-time purchase, not a subscription. Unlimited drawings and crafts, iCloud Sync and the Family Museum, Family Sharing so one purchase covers the whole family, and free future updates

My Fridge Museum is an organizing tool for parents.

Questions or ideas? Write to starlight.kids.app@gmail.com
```
字元數：3978

ja
```
冷蔵庫に貼った絵はどんどん増えて、工作の引き出しもいっぱい。冷蔵庫美術館なら、iPhoneやiPadで1枚撮るだけで、子どもの作品をきれいに整えて保存できます。原本を取っておけなくても大丈夫。作品は美術館にちゃんと残ります。

【撮影：1枚でも、たくさんでも】
・「作者」で子どもを選んでおけば、撮った作品はその子の美術館に入ります
・引き出しを片づける日は「連写」をオンに。続けて撮って、あとで1枚ずつ整理するか、「すべて飾る」でまとめて
・撮影済みの写真から選ぶこともできます
・前に飾った作品を撮ると「この作品はもう飾ってあるようです」とお知らせ。両方残すこともできます
・撮った作品は自動で向きを補正。薄暗い食卓や白い机でも紙の端を見つけやすく、必要ならフラッシュライトも使えます
・平面の絵か立体の工作かを自動で判定し、迷ったときはおたずねします。奥行きの情報がとれるiPhoneでは、確かなときだけ自動で切り替えて画面でお知らせ。ワンタップで戻せます

【絵：紙をまっすぐ、白く】
・紙の四隅を自動で見つけて、斜めから撮った紙もまっすぐに
・光のムラを整えて、黄ばんだ紙やくすんだ紙を白くきれいに
・薄い黄色のクレヨンや水彩、鉛筆も消えません
・紙の小さな黒い点を自動で消し、紙の端から入った影もできるだけ取り除きます
・白い紙でなければ、紙の色はそのまま
・四隅のずれはドラッグで調整。回転や傾き補正もでき、左右にドラッグすると補正前と比べられます

【工作：机から切り抜き】
・デバイス上のAIで作品を机から切り抜きます（処理はデバイスの中だけで、アップロードしません）。背景は白・暖かい白・薄いグレー・グラデーションから選べて、自然な影もつけられます
・奥行きの情報がとれるiPhoneでは切り抜きにもそれを使うので、白い机に置いた白い工作も分けやすくなります
・ほかの物が写っていても、タップで残す部分を選べます
・間違って消えた部分は「作品を戻す」ブラシでなぞれば元どおり

【子どもごとの美術館】
・子どもは何人でも登録できます。名前（ニックネームでも）と誕生日を入れて、アイコンは写真やその子の作品から
・絵と工作を分けて見られ、学期・年齢・年ごとにまとめて表示。学期の区切りは日本（1〜3学期）・台湾・アメリカ・イギリス・オーストラリアなど6種類から設定で選べて、学年も表示されます
・作品ごとにキャプション：タイトル、日付、当時の年齢、使った画材、タグ、メモ
・子どもが作品について話す声を録音。対応機種ではデバイス上で文字にできます
・お気に入りに追加したり、学期・年齢・タグで絞り込んだりして、すぐに見つかります
・「選択」で複数の作品をまとめて、作者の設定、タグの追加、日付の変更、お気に入り、写真に保存、削除
・作品のおもな色から自動でタグをつけます（例：#赤）。絞り込みにも使え、不要なら設定でオフにできます
・「重複した作品を探す」で、よく似た2点を並べて表示。残す方を選ぶと、タグはまとめられ、空いているタイトル・メモ・録音ももう一方から引き継がれます
・美術館から削除した作品は「最近削除した項目」に30日間保管され、いつでも復元できます

【iPad】
・大きな冷蔵庫のドア。横向きなら観音開きの冷蔵庫になり、左に今回の作品、右に子どもの美術館
・作品ページ、編集、美術館も大きな画面に合わせたレイアウト。縦でも横でも使いやすく

【写真に保存】
・「写真に保存」で「写真」Appに保存。絵は長辺最大4096ピクセルで、細部までくっきり
・写真へのフルアクセスを許可すると、子どもごとに「冷蔵庫美術館 – 名前」アルバムを作成。「追加のみ」でも保存でき、その場合は「最近の項目」に入ります
・画像の下に名前・年齢・日付を入れたり、共有メニューで家族に送ったりできます
・「シェアカード」：冷蔵庫のドアに貼った写真のようなカード。縦長と正方形があり、家族へのシェアにぴったり
・iCloud同期をオンにしていないときは、作品はこのデバイスの中にだけあります。「写真」にまだ保存していない作品が増えるとバックアップをお知らせ。設定で保存済みの数を確認でき、まとめて保存もできます

【iCloud同期と家族の美術館（フル版）】
・同じApple AccountのiPhoneやiPadで作品を見られます。機種変更しても安心
・「家族の美術館」を作って、パートナーやおじいちゃん・おばあちゃんを招待。別のApple Accountでも、みんなの作品を同じ美術館に集められます
・参加した家族は、家族の美術館の中ではフル版の機能を購入なしで使えます
・作品はご自身のiCloudに保存され、開発者が見ることはできません。設定でいつでもオフにでき、オフにしてもデバイスの作品は削除されません

【ホーム画面ウィジェット】
・小・中・大の3サイズ。数時間ごとに作品が入れ替わります
・タップするとその作品が開きます

【プライバシー】
・処理はすべてお使いのiPhoneやiPadの中で行われ、写真が開発者に送られることはありません。iCloud同期をオンにしたときも、保存先はご自身のiCloudだけです
・アカウント登録なし、広告なし、トラッキングなし。データは一切収集しません
・生成AIで子どもの作品を変えることはありません。整えるのは紙と背景だけで、描き直したり何かを付け加えたりはしません
・撮影・整理・写真への保存はオフラインでも使えます

【無料版とフル版】
・無料版：平面の絵は1日3枚まで（毎日午前0時にリセット）、立体の工作は3点までお試しできます
・美術館に飾るか写真に保存したときにカウントされ、同じ作品は1回だけ。サンプルはカウントされません
・フル版：買い切りで、サブスクリプションではないので毎月の請求はありません。平面の絵も立体の工作も無制限。iCloud同期と家族の美術館。ファミリー共有に対応し、1回の購入で家族のiPhoneやiPadでも使えます。今後のアップデートも無料

冷蔵庫美術館は、保護者のための整理ツールです。

ご質問やご要望は、こちらまでお寄せください：starlight.kids.app@gmail.com
```
字元數：2601

## 5. 關鍵字 Keywords（上限 100 字元，逗號分隔、逗號後不空格）

不重複名稱和副標已經有的字（冰箱、美術館、寶貝、畫、一張、丟／My、Fridge、Museum、Keep、every、drawing、they、make／冷蔵庫、美術館、子ども、絵、工作、残す）。「畫作」是獨立的詞，保留，因為是最主要的搜尋字；日文的「お絵かき」「子供」「こども」同理（和副標的「絵」「子ども」是不同的搜尋字）。

zh-Hant
```
畫作,勞作,作品集,孩子,小孩,兒童,幼兒園,塗鴉,美勞,掃描,收藏,保存,整理,去背,紀錄,成長,回憶,相簿,蠟筆,親子,學校,家長,斷捨離,收納,幼稚園,數位化,備份
```
字元數：85（UTF-8 203 bytes）

en-US
```
kids,children,art,organizer,craft,scan,portfolio,preschool,kindergarten,school,keepsake,memories
```
字元數：96（UTF-8 96 bytes）

ja
```
子供,こども,作品,保存,整理,お絵かき,図工,幼稚園,保育園,小学生,スキャン,アルバム,作品集,記録,成長,思い出,クレヨン,断捨離,収納,デジタル化,バックアップ,家族,子育て,育児,アート
```
字元數：98（UTF-8 246 bytes）

## 6. 此版本新增內容 What's New（1.5.0）

zh-Hant
```
・日文介面：iPhone、iPad 的語言設成日文時，App 會顯示日文
・學期制度：到「設定 › 學期制度」選台灣、香港／澳門、日本、美國／加拿大、英國或澳洲等，美術館會照這個學制分學期、顯示年級。已經有作品的美術館維持原本的分法（上學期 8–1 月、下學期 2–7 月），想換再到設定裡選
・自動判斷畫作或勞作：拍完會看看是平面畫作還是立體勞作，不確定時先問你。在拍得到深度資訊的 iPhone 上，有把握時才會自動切換，畫面上一定看得到，按一下就能改回
・勞作去背更準：在拍得到深度資訊的 iPhone 上，白色勞作放在白色桌面也比較分得開
・以上新功能免費版也能用
```

en-US
```
• Japanese: the app appears in Japanese when your iPhone or iPad is set to Japanese
• School calendars: in Settings › School Terms, pick Taiwan, Hong Kong & Macau, Japan, US & Canada, UK, or Australia and more. The museum groups art into that calendar's terms and shows grades. Museums with artworks keep their current terms until you pick one
• Drawing or craft: after each photo, the app checks whether it's a flat drawing or a 3D craft and asks when unsure. On iPhones that capture depth, it switches by itself only when confident, always shows you, and one tap undoes it
• Cleaner craft cutouts on iPhones that capture depth, even a white craft on a white table
• The museum now says "Term" instead of "Semester"
• All of these are free
```

ja
```
・日本語に対応しました
・学期の区切り：「設定 › 学期の区切り」で、日本（1〜3学期）・台湾・香港・アメリカ・イギリス・オーストラリアなどから選べます。美術館は選んだ区切りで学期ごとに分かれ、学年も表示されます
・絵か工作かを自動で判定：撮影後に平面の絵か立体の工作かを確認し、迷ったときはおたずねします。奥行きの情報がとれるiPhoneでは、確かなときだけ自動で切り替えて画面でお知らせ。ワンタップで戻せます
・工作の切り抜きを改善：奥行きの情報がとれるiPhoneでは、白い机に置いた白い工作も分けやすくなりました
・これらの新機能は無料版でも使えます
```

## 7. 截圖文字（依截圖順序）

標題：中文 ≤ 12 字、英文 ≤ 30 字元。副標可選。iPhone 商店截圖共 9 張，6.9 吋（1320×2868）；iPad 7 張，13 吋（2064×2752，放在 `appstore/screenshots/<語言>/ipad/`）。來源 `ci-shots-store` 分支，檔名 `<lang>-<look>-<scenario>.png`。用 `tools/compose_store_shots.py` 合成。

| # | 畫面（scenario） | zh 標題 | zh 副標 | en 標題 | en 副標 |
|---|---|---|---|---|---|
| 1 | home-full 冰箱首頁 | 把孩子的作品掛上冰箱（10） | 選好拍給誰，拍完就收好 | Hang their art on the fridge (28) | Pick the artist, snap, and it's kept |
| 2 | edit-flat 畫作前後對照 | 紙拉正，底色變白（8） | 淡黃蠟筆、水彩、鉛筆不會被洗掉 | Straight, white, and clean (26) | Pale crayon and watercolor stay bright |
| 3 | edit-craft 勞作去背 | 勞作自動去背（6） | 去掉桌面，換上乾淨背景和陰影 | Crafts lifted off the table (27) | A clean background and soft shadow |
| 4 | museum 每個孩子的美術館 | 每個孩子的美術館（8） | 每個孩子都有頭像，依學期、年齡、標籤找作品 | A museum for each child (23) | Each with an avatar; filter by term, age, or tag |
| 5 | detail 作品說明牌 | 每件作品的說明牌（8） | 當時幾歲、哪個學期，錄下孩子說的話 | A label for every piece (23) | Age, term, and their own words |
| 6 | success 已掛上冰箱 | 收進這次，馬上拍下一張（11） | 一整疊要拍，就開連拍 | Hang it up, snap the next (25) | A whole stack? Turn on Burst |
| 7 | home-color 蜜桃粉冰箱（1.3.0） | 冰箱換上喜歡的顏色（9） | 5 種顏色，在設定裡點一下就換 | Pick your fridge color (22) | Five colors, one tap in Settings |
| 8 | duplicates 找重複作品（1.4.0） | 重複的作品幫你找出來（10） | 選一件留下，另一件 30 天內還能復原 | Spot the look-alikes (20) | Keep one; the other can come back for 30 days |
| 9 | trash 最近刪除（1.4.0） | 刪錯了也救得回來（8） | 「最近刪除」幫你留 30 天 | Restore what you deleted (24) | Recently Deleted keeps art for 30 days |

iPad（13 吋，直向）：

| # | 畫面 | zh 標題 | zh 副標 | en 標題 | en 副標 |
|---|---|---|---|---|---|
| 1 | home-full 大冰箱 | iPad 上的大冰箱（9） | 這次拍的作品，一整面冰箱門都看得到 | A big fridge on iPad (20) | This session's art, all on one big door |
| 2–5 | edit-flat、edit-craft、museum、detail | 同 iPhone 2–5 | | | |
| 6–7 | duplicates、trash | 同 iPhone 8–9 | | | |

日文（ja，1.5 新增；`tools/compose_store_shots.py` 的 `JA`）：標題在 iPhone 上要一行放得下（≤ 10 個全形字），副標最多兩行。原始截圖用「iOS Screenshots」流程 `langs` 填 `ja`（或 `zh,en,ja`）拍，檔名 `ja-light-<scenario>.png`，合成後放在 `appstore/screenshots/ja/`。

| # | 畫面（scenario） | ja 標題 | ja 副標 |
|---|---|---|---|
| 1 | home-full | 作品を冷蔵庫に飾ろう（10） | 作者を選んで撮るだけで、そのまま整理 |
| 2 | edit-flat | 紙をまっすぐ白く（8） | 薄い色のクレヨンや水彩も消えません |
| 3 | edit-craft | 工作は自動で切り抜き（10） | 机を消して、きれいな背景と影に |
| 4 | museum | 子どもごとの美術館（9） | アイコン付きで、学期・年齢・タグから探せます |
| 5 | detail | 作品にキャプションを（10） | 当時の年齢や学期、子どものことばも |
| 6 | success | 飾ったら、すぐ次へ（9） | たくさんあるときは連写で |
| 7 | home-color | 冷蔵庫を好きな色に（9） | 5色から、設定でワンタップ |
| 8 | duplicates | よく似た作品を発見（9） | 1つ残して、もう1つも30日以内なら戻せます |
| 9 | trash | 削除しても戻せます（9） | 「最近削除した項目」に30日間保管 |
| iPad 1 | home-full | iPadなら大きな冷蔵庫 | 今回の作品が、大きなドアいっぱいに |

說明：
- 第 1 張首頁有「拍給」小標籤，副標對應它；第 4 張書架上有每個孩子的頭像（示範資料是顏色頭像，不是照片），副標只說「有頭像」。
- 第 6 張畫面是「已掛上冰箱！」的提示；副標介紹連拍，不是畫面上的字。
- 第 5 張 `detail` 的示範資料沒有填備註，所以畫面上只會有「錄下孩子的介紹」按鈕，不會有「孩子說」的文字框；副標寫「錄下孩子說的話」是對的，但如果想讓截圖更好看，可以在 DemoMode 的 `featured` 作品加一句備註。

## 8. 類別

- 主要類別：**攝影與錄影 Photo & Video** — App 的核心是拍照和影像處理；`project.yml` 的 `LSApplicationCategoryType` 也是 `public.app-category.photography`，一致。
- 次要類別：**生活風格 Lifestyle** — 家長整理家庭回憶、育兒相關的 App 多放這裡。
- 不放「兒童」：這是給家長用的工具，不是給孩子用的 App（HANDOFF 規則）。放「兒童」類別會帶來 Kids Category 的額外審查要求（例如家長閘門），也不符合實際使用者。

## 9. 年齡分級問卷

全部填「無／否」，結果應為 **4+**：

| 問題 | 回答 |
|---|---|
| 卡通或幻想暴力、寫實暴力、長時間寫實暴力 | 無 |
| 色情或裸露、性暗示 | 無 |
| 粗俗或低俗幽默、髒話 | 無 |
| 恐怖或驚悚主題 | 無 |
| 酒精、菸草或藥物的使用或相關內容 | 無 |
| 成熟或暗示性主題 | 無 |
| 醫療或治療資訊、健康或身心健康主題 | 無 |
| 模擬賭博、賭博、競賽 | 無／否 |
| 不受限制的網頁存取 | 否（設定裡只有兩個連結，開到 Safari 的隱私權政策和支援頁，App 內沒有瀏覽器） |
| 使用者生成內容（與他人分享） | 否（1.3.0 起有「家庭美術館」，但只在館長邀請、而且接受邀請的家人之間私下共享，透過 Apple 的 iCloud 分享；沒有公開內容、沒有陌生人互動或留言。其他分享是 iPhone 系統分享選單） |
| 傳訊與聊天 | 否 |
| 廣告 | 否 |
| 家長監護功能、年齡驗證 | 否 |
| 為兒童設計（Made for Kids） | 否 |

需要擁有者確認：Apple 2025 年改版的年齡分級問卷題目名稱可能和上表略有出入，照內容對應即可；如果問「App 內購買」，答「是」（完整版）。

## 10. App 隱私權（App Privacy）

答案：**不收集資料（Data Not Collected）**，追蹤：否。

我在程式碼裡查過的（branch `store/shots`，commit 5337633）：
- 整個 `FridgeMuseum/` 沒有 `URLSession`、`URLRequest`、`Network`／`NWConnection`、`WKWebView`、`SFSafariViewController`。
- 沒有任何第三方 SDK：`project.yml` 沒有 Swift Package，只有 App／測試 target；也沒有 Firebase、Crashlytics、Sentry、分析或廣告相關程式碼，沒有 `AppTrackingTransparency`／廣告識別碼。
- 1.1.0：SwiftData 明確設定 `cloudKitDatabase: .none`（`ArchiveKit/ArchiveStore.swift`），沒有 entitlements 檔，所以沒有 iCloud／CloudKit。
- 1.2.0（`feat/icloud`）：完整版可開「iCloud 同步」，用 CloudKit **私人資料庫**（`cloudKitDatabase: .private("iCloud.tw.starlight.fridgemuseum")`）。資料存在使用者自己的 iCloud，開發者讀不到（CloudKit Console 也看不到使用者私人資料庫的內容），不符合 Apple 對「收集」的定義（傳出裝置**且開發者或合作夥伴可存取**）→ 隱私答案維持「不收集資料」。見下方「1.2.0 要改的上架資料」。
- `Resources/PrivacyInfo.xcprivacy`：`NSPrivacyTracking` false、`NSPrivacyCollectedDataTypes` 空的，只宣告 UserDefaults（CA92.1）。
- 語音轉文字設 `requiresOnDeviceRecognition = true`（`CaptureKit/VoiceNoteRecorder.swift`），不支援離線辨識的手機只保留錄音、不轉文字。
- 1.5.0：深度資料只放在原圖檔案裡（HEIC 的輔助影像），判斷畫作／勞作和去背都在裝置上做；學期制度存在這台裝置的 UserDefaults，預設值只在裝置上看地區決定。都沒有傳出裝置，答案不變。
- 對外的只有：`ShareLink`（使用者自己按分享）、設定裡的隱私權政策／支援頁 `Link`、打開系統「設定」的 `openURL`。購買由 StoreKit／Apple 處理，不算開發者收集。

## 11. App 審查備註（App Review Notes，英文）

```
Thank you for reviewing My Fridge Museum.

What it does: parents photograph their children's drawings and crafts. The app straightens and whitens drawings, cuts crafts out from the table, and organizes them by child, term, and age. It is a tool for parents, not an app for children. It runs on iPhone and iPad and follows the device language (Traditional Chinese, English, and, new in 1.5.0, Japanese).

Testing without children's art:
- A fresh install shows two sample tiles, "看範例畫作 / 看範例勞作" ("See Sample"), which open a bundled drawing or craft in the editor. Samples never count toward the free quota.
- To add items, use the camera (any drawing on paper works) or the "相簿 / Photos" button on the home screen.

New in 1.5.0 (all free):
- Japanese: set the device language, or Settings app > My Fridge Museum > Language, to Japanese.
- School calendar: Settings (gear at the top right of the home screen) > "學期制度 / School Terms / 学期の区切り" (six presets). Term sections, the term filter, and grade labels follow it; artworks and dates never change. New installs pick one by device region; libraries that already had artworks keep the Taiwan terms. Stored on the device only.
- Drawing or craft: a new photo (camera or import) is checked once when it first opens in the editor. It switches by itself only when confident, which needs depth (some iPhone models, or Portrait photos with depth); otherwise, e.g. on most iPads, it only asks "這張像是立體勞作嗎？ / Is this a 3D craft?" ("Switch to Craft" / "Keep as Drawing"). A switch is always shown, with "Back to Drawing" and, in the free version, the craft trials left. "Hang Them All Up" after Burst skips the check.
- Craft cutout: with depth, parts standing above the table are added to the Vision cutout (e.g. a white craft on a white table). Older artworks are not re-processed.
- To try: photograph a small box or toy on a table, then a flat drawing.

Since 1.4.0: iPad layouts, Recently Deleted (Settings), Find Duplicates (museum > "顯示方式 / View"), Auto Tags.

In-app purchase (non-consumable "Full Version", tw.starlight.fridgemuseum.full, already approved):
- Free use allows 3 drawings per day and 3 crafts in total. The paywall appears only on "收進這次 / Hang It Up" or "存到手機 / Save to Photos" after that, never during editing.
- Quickest way: gear at the top right of the home screen (Settings) > "解鎖完整版 / Unlock Full Version". "恢復購買 / Restore Purchases" is there and on the paywall. Settings > "兌換代碼 / Redeem Code" opens Apple's offer code sheet.
- Family Sharing is enabled; Ask to Buy shows "Waiting for approval". No sign-in; use a Sandbox Apple Account.

Full Version features:
- iCloud Sync (Settings > "iCloud 同步 / iCloud Sync"): the user's own private CloudKit database; starts the next time the app is opened.
- Family Museum (Settings > "家庭美術館 / Family Museum" > "建立家庭美術館 / Create a Family Museum", after purchase with iCloud signed in): a CloudKit zone share. Only people invited through Apple's sharing screen can join, and they get the Full Version features while in it. Joining needs a second device with another Apple Account: open the invitation, tap "加入 / Join", relaunch.
- Home Screen widget (small, medium, large): shows museum artworks; tapping opens one.

Permissions:
- Camera: to photograph artwork (with depth on supported iPhones); without it, importing from Photos still works.
- Photos: add-only access is enough to save; full access is optional and only creates one album per child.
- Microphone and speech recognition: only for an optional voice note, transcribed on the device.

Privacy: all image processing (including the Vision craft cutout and the depth-based check) runs on the device; depth stays inside the original photo. There is no account, analytics, ads, or server of our own. iCloud Sync and the Family Museum use the user's own iCloud, which the developer cannot access. No generative AI is used on the children's work.

Contact: starlight.kids.app@gmail.com
```
字元數：3951

## 12. 網址與版權

| 欄位 | 內容 |
|---|---|
| 支援網址 Support URL | https://albertliuspielbery-cloud.github.io/fridge-museum/support.html |
| 隱私權政策網址 Privacy Policy URL | https://albertliuspielbery-cloud.github.io/fridge-museum/privacy.html |
| 行銷網址 Marketing URL（選填） | 留空，或填 https://albertliuspielbery-cloud.github.io/fridge-museum/ （`docs/index.html` 目前只會轉到支援頁） |
| 版權 Copyright | 2026 星光工作室 Starlight Studio |

支援頁和隱私權頁都是中英日三語（同一頁，中文在前、再來英文、日文；1.5 加上日文），英文地區的審查員和使用者也看得懂。

---

## 1.2.0 要改的上架資料（iCloud 同步，`feat/icloud`）

`appstore/listing.json` **還沒改**（1.1.0 審查中）。送 1.2.0 前，照下面改 listing.json 再跑「App Store 上架資料」流程（不要用流程重產生）：

**宣傳文字 promotionalText（zh / en）**：「全部在手機上處理，App 不會上傳照片。」→「全部在手機上處理；完整版還能同步到你自己的 iCloud。」／ en 版同理（"Everything is processed on your iPhone; the Full Version can also sync to your own iCloud."）。字數仍在 170 內要再數。

**說明 description**
- 【存到手機】「作品只存在這支手機裡。還沒存到照片的作品多了…」→「沒開 iCloud 同步時，作品只存在這支手機裡。還沒存到照片的作品多了…」
  en: "Artworks live only on this phone." → "Without iCloud Sync, artworks live only on this phone."
- 新增一段【iCloud 同步（完整版）】：
  「・用同一個 Apple 帳號的 iPhone、iPad 都看得到作品，換手機也不怕／・作品存在你自己的 iCloud，開發者看不到／・隨時可以在設定關掉，關掉不會刪掉手機上的作品」
  en: "ICLOUD SYNC (FULL VERSION) • See your artworks on any iPhone or iPad signed in to the same Apple Account • Artworks are kept in your own iCloud; the developer can’t see them • Turn it off in Settings anytime; nothing on the phone is deleted"
- 【隱私】「所有處理都在這支 iPhone 上完成，App 不會上傳你的照片」→「所有處理都在這支 iPhone 上完成，照片不會傳給開發者；開啟 iCloud 同步時只存到你自己的 iCloud」
  en: "Everything is processed on your iPhone. Your photos are never sent to us; with iCloud Sync on, they’re kept only in your own iCloud"
- 「拍照、整理、存到手機都不用連網」可保留（同步需要連網，但其他功能不用）。
- 【免費版與完整版】完整版那一句加上「iCloud 同步」（en: "iCloud Sync,"）。

**審查備註 reviewNotes**：最後的 Privacy 段改成："Privacy: all image processing runs on the device. Photos are never sent to the developer: there is no account, no analytics, no ads, and no server of our own. With the Full Version, the optional iCloud Sync (Settings > iCloud Sync) stores artworks in the user's own private CloudKit database via SwiftData, which the developer cannot access. No generative AI is used on the children's work."
並在 IAP 段加一行："- The Full Version also includes iCloud Sync (same Apple Account across devices). After purchase, a one-time explanation appears; sync starts the next time the app is opened."

**App 隱私權**：維持「不收集資料（Data Not Collected）」，追蹤：否（理由見第 10 節）。

**截圖**：付費頁多了一行「iCloud 同步：換手機、用 iPad 都看得到」，`ci/iap_review.png` 和付費頁截圖要重拍；設定頁截圖會多「iCloud 同步」區塊（免費版顯示「iCloud 同步（完整版）」）。

**新版本說明（What's New）建議**：「新增 iCloud 同步（完整版）：用同一個 Apple 帳號的 iPhone、iPad 都看得到作品，換手機也不怕。」／ "New: iCloud Sync (Full Version). See your artworks on every iPhone and iPad signed in to your Apple Account."
