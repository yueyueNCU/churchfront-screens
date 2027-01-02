# Churchfront Screens

## Clean-room rule (read before any work)

Churchfront builds its own church production software. Build only from our own ideas and public information, so nothing in this app can be claimed as copied.

Never:
- Open, unpack, decompile, disassemble, class-dump or read files inside another company's app bundle (strings and localization files, nibs, assets, frameworks, plists), even when the app is installed on this Mac.
- Download, install, update or run a competitor's app to study it, or drive its window with UI scripting.
- Copy code, interface text, icons, images, layouts, sample content or documentation from a competitor, or from leaked or private sources.
- Get around a license check, encryption or DRM, or use content from a service (tracks, lyrics, charts, media) in a way its terms do not allow.
- Use a competitor's private or undocumented APIs.

Allowed:
- Public documentation, published API specs, help articles, product pages and public videos, to learn what a feature does. Describe the behavior in your own words, then design our own version.
- Official, documented integrations and APIs, used as their terms allow.
- Reading files the user created and owns (an exported presentation, a stem folder) to import them. Ask the maintainers before starting new work that figures out an undocumented file format.
- Public-domain or properly licensed starter and test content. Never real song lyrics in tests.

If a task seems to need anything on the Never list, stop and ask the maintainers. Note where outside knowledge came from (a doc URL, a user file) in a code comment or the commit message.

## Build and test

- `swift build` (SwiftPM, Swift 5 mode, macOS 14+). `Tools/make_app.sh [debug|release]` makes `Release/Churchfront Screens.app`, ad hoc signed.
- Always test against a throwaway library: `CUESCREENS_LIBRARY=<folder>`. Set every screen's output to none in a test library, so no display gets taken over.
- `CUESCREENS_TOOLTEST=<calls.json>` runs `[[tool, input], ...]` through the assistant's tools without the API, writes `<calls.json>.out`, and quits.
- Self-tests live in `Sources/CueScreens/SelfTests` and compile into debug builds only. `Tools/dev/run_selftests.sh` runs the main suite on a throwaway library; add a check for every fix or feature.
- Comments say what the code does and why. No names, dates or ticket numbers. Record decisions in commit messages and `CHANGELOG.md`.

## Scope

Another company's app is supported only through what it publishes for that purpose:
- Importing a church's own files (`Sources/CueScreens/Import`).
- ProPresenter's published network API (renewedvision.com/propresenter/api, openapi.propresenter.com): following its live slide with GETs (`Sync/ProPresenterFollow.swift`, `Sync/ProPresenterMirror.swift`), and answering the same documented requests on a port of our own so apps built for that API can drive this app (`Control/PresentationAPI.swift`). Build only from the published documentation.
- The MIDI note map's default numbers follow the layout ProPresenter documents in its MIDI settings (`Control/MIDIMapRunner.swift`).

Never read another app's private data or databases (inside its app bundle or sandbox container), and never use undocumented protocols. Any new integration of this kind is off in a new library, reachable from another computer only through NetAccess, and never switched on by Claude (`ObjectTools.operatorOnlyControlKeys`). Ask the maintainers before adding one.

## 教會客製版（這個 fork）

以上是官方的規則，照樣適用。這一節是我們自己加的，放在檔案最後，合併官方更新時才不容易衝突。

### 目的

- 這是從 `Churchfront/churchfront-screens` fork 出來的版本，為我們教會客製。
- 保留 Churchfront 當基礎，因為他們有教會現場製作的領域知識。
- 官方出新版時，可以全部合併，也可以只挑一部分。所以客製的改動要容易跟官方更新並存。

### 分支與 PR

- PR 開到自己的 fork（`origin`）的 `main`，不送官方，除非特別要求。
- 一項功能一個分支，一個 PR 只做一件事。開始寫之前先確認目前在哪個分支。
- 某項功能依賴另一項還沒合併的功能時，讓它的 PR 以那個分支為 base，頁面就只顯示自己的改動。先合併底層的 PR。
- commit、push、開 PR 都要使用者說了才做。

### 客製時的原則

- 盡量少改官方也常改的檔案。能放在新檔案的，就放新檔案。
- 只改被要求的部分。例如「預設改成英文」只改預設值，不要順便拿掉其他選項。
- 完成後把 App 打開給使用者看，不要只回報測試結果。

### 目前的客製功能

| 功能 | 分支 | 重點 |
|---|---|---|
| 資料庫格式版本與升級備份 | `library-upgrades` | `show.json` 多了 `schemaVersion`。官方若做了類似設計，編號可能對不上，合併前要比對。 |
| 繁體中文（台灣）介面 | `traditional-chinese`（疊在 `library-upgrades` 上） | 預設英文，在「設定 > 一般」切換。約 100 個檔案的顯示文字包了 `tr(...)`，合併官方更新時最容易在這裡衝突。 |
| 匯入其他聖經譯本、中文章節查詢 | `taiwanese-bibles` | 在聖經視窗匯入 TSV 或 JSON，存在資料庫的 `Bibles` 資料夾。經文有著作權，而這個 fork 是公開的，不可 commit 經文檔。 |
| 中文歌詞匯入 | `chinese-lyrics` | 認得中文段落名稱、【】、全形冒號和「1.」節數，並能讀 Big5 檔。規則集中在 `Import/ChineseLyrics.swift`。數字節數只用在匯入和貼上，不用在「以文字編輯」，否則講道的條列重點會被拆開。 |
| 主題多文字框 | `theme-text-boxes` | 文字依名稱放進同名的文字框，規則集中在 `Model/ThemeBoxes.swift`。語言互相替代（同名優先、空位遞補），其他文字併入主要文字。所有畫面都經過 `Slide.laidOut` 或 `Store.shown`，合併官方更新時，新的繪製路徑也要經過它。資料庫格式升為第 2 版，舊版 App 只能唯讀開啟。 |
| 下方字幕與舞台螢幕選語言 | `lower-third-stage-languages`（疊在 `theme-text-boxes` 上） | 各自選要顯示哪個文字框，規則集中在 `Model/WordsPick.swift`，選單在 `UI/WordsPickers.swift`。沒選時跟官方版一樣顯示全部文字。 |
| 雙語聖經 | `bilingual-bible`（疊在 `lower-third-stage-languages` 上） | 聖經視窗可選第二譯本。逐節對齊、文字框和主題的規則在 `Bible/BibleParallel.swift`，選單在 `UI/SecondTranslationRow.swift`。只選一種譯本時走原本的程式。改了 `bible` 工具的說明後，要用 `CUESCREENS_WRITE_CATALOG=1` 跑一次自動測試來更新 `Connector/catalog.json`。 |
| 只顯示同名文字 | `only-matching-text`（疊在 `bilingual-bible` 上） | `onlyNamed` 欄位，主題、下方字幕和舞台項目各有一個，預設關閉。開啟後不遞補語言也不併入其他文字，所以畫面可能空白，字幕條沒有文字時整條不出現。 |
| 主題多版面 | `theme-layouts`（疊在 `only-matching-text` 上） | 一個主題可以有多個版面，主題本身就是主要版面。簡報設預設版面，投影片可以另選。規則在 `Model/ThemeLayouts.swift`，介面用的修改在 `Model/ThemeLayoutEdits.swift`，畫面在 `UI/LayoutPicker.swift`、`UI/SlideLayoutsSheet.swift`、`UI/ThemeLayoutsView.swift`。畫投影片時要用 `Store.theme(for:slide:)`，合併官方更新時，新的繪製路徑也要改用它，否則會一律顯示主要版面。資料庫格式升為第 3 版，舊版 App 只能唯讀開啟。 |
| 匯入 ProPresenter 主題 | `theme-import`（疊在 `theme-layouts` 上） | 匯入視窗裡的「匯入 ProPresenter 主題」。一個主題的每個版面都會帶進來，圖片複製進資料庫。讀檔規則在 `Import/ProPresenterThemes.swift`，格式是從教會自己的檔案看出來的；找圖片用同一檔的 `WorkspaceMedia`。畫面在 `UI/ThemeImportSheet.swift`。列出檔案夾裡的所有主題，由使用者勾選，不判斷是誰做的。檔案沒寫的事不用名稱去猜：哪些文字框是另一種語言由使用者勾選，主要文字框先挑一個再讓使用者改（`theme-import-choices` 分支，疊在 `live-text-tokens` 上）。圖形、文字底色、攝影機和投影片編號帶不進來，會列在視窗裡。 |
| 自動填入的文字 | `live-text-tokens`（疊在 `theme-import` 上） | `{title}`、`{slide}`、`{slides}`、`{playlist}`、`{header}`、`{next:框名}` 在 `Live.playSlide` 讀出投影片時填入，規則在 `Model/SlideFacts.swift`；`{video}` 跟 `{time}` 一樣在畫的時候才填（`Render/TextTokens.swift`）。主題文字框的 `autoText` 在投影片沒有那項文字時顯示，由 `Slide.laidOut` 加上。合併官方更新時，新的讀取路徑要用 `Live.playSlide`，編輯畫面和縮圖要用 `Store.filled`，否則會直接顯示大括號。資料庫格式升為第 4 版，舊版 App 只能唯讀開啟。 |
| 匯入 ProPresenter 詩歌 | `song-import`（疊在 `theme-import-choices` 上） | 匯入視窗裡的「匯入 ProPresenter 資料庫」。保留每個文字框的名稱、位置、字型、大小、顏色，背景複製進資料庫；每個檔案夾是什麼類型由使用者選，不看名稱。讀檔在 `Import/ProPresenterSongs.swift`，畫面在 `UI/SongImportSheet.swift`。直接拖進視窗的 .pro 檔仍走官方原本的匯入，會跟著主題。`Slide.wordsIndex` 是歌詞所在的文字框，合併官方更新時，凡是取「第一個文字框」來改字的地方都要用它，否則會改到歌名。`Slide.withoutFillIns` 讓下方字幕和舞台不顯示歌名。Props 由 `prop-import` 帶進來，巨集只帶進其中對 props 的動作。 |
| 簡報保留自己的主題 | `theme-decoupling`（疊在 `song-import` 上） | 簡報指定主題時，把用到的版面複製到自己身上（`keptTheme`），之後改主題或刪主題都不影響它。規則在 `Model/KeptTheme.swift`，由 `Store.update` 一律補齊，所以其他地方只要設定 `themeID`。要改用主題現在的樣子，按「更新成主題現在的樣子」（`keepTheme(in:again:)`）。沒指定主題的簡報仍跟著類型的主題，外觀和直播字幕的主題也仍是即時的。合併官方更新時，要拿簡報的主題一律用 `Store.baseTheme(for:)`，不要用 `theme(p.themeID)`，否則會拿到主題現在的樣子。資料庫格式升為第 5 版，舊版 App 只能唯讀開啟。 |
| 匯入 ProPresenter 的 Props | `prop-import`（從 `main` 開始） | 跟著詩歌匯入一起帶進來，變成疊加。疊加不會自動收掉，要由下一個項目的動作清除，因為有些疊加要整場常駐。讀 Configuration 裡的 Props 和 Macros，規則在 `Import/ProPresenterProps.swift`：巨集只取清除和顯示 prop 的部分，而且一律先清除再顯示。疊加沿用檔案裡的編號，所以重複匯入不會多出一份。新增動作 `.showProp`（一律顯示），因為 `.toggleProp` 在同一張投影片按兩次會把歌名關掉。疊加裡的 `{title}` 由 `Live.shownProps`（`Engine/ShownProps.swift`）填入，也由它決定直播畫面不顯示歌名；合併官方更新時，新的繪製路徑要用它，不要直接讀 `show.props`。資料庫格式升為第 6 版，舊版 App 只能唯讀開啟。 |
| 跟官方版分開存放 | `own-storage`（從 `main` 開始） | 資料庫在「文件/knc_screens」，錄影在「影片/knc_screens」，偏好設定、金鑰、暫存、記錄和 Claude 連接器也各自獨立。App 檔名是 `KNC Screens.app`（`Tools/make_app.sh` 做在 `Release/`），識別碼是 `com.knc.screens`。名稱集中在 `Model/AppPlaces.swift`，`Resources/Info.plist` 和 `Sources/CueScreensMCP/main.swift` 另有一份，要一起改。合併官方更新時，新的存放位置要用 `AppPlaces`，不要寫死官方的名稱，`Info.plist` 的名稱和識別碼也要留我們的。App 裡面的文字仍叫 Churchfront Screens。 |
| 資料庫自訂檔案夾 | `library-folders`（從 `main` 開始） | 資料庫側邊欄可以自己建檔案夾，存在 `show.json` 的 `presentationFolders`（跟播放清單檔案夾一樣是 `ItemCollection`），所以簡報檔不用改。一份簡報最多在一個檔案夾，在檔案夾裡就不出現在類型的分區，但類型仍決定主題和播放方式。已刪除的簡報 id 會留著不清，從垃圾桶放回或復原時會回到原本的檔案夾。規則在 `Model/LibraryFolders.swift`，畫面在 `UI/LibraryFolderViews.swift`，`Sidebar.swift` 只加了幾行。Claude 用 `library_folder` 讀寫。合併官方更新時，如果官方也做了資料庫分類或檔案夾，要比對後再決定保留哪一套。資料庫格式升為第 7 版，舊版 App 只能唯讀開啟。 |
| 所有文字都能自動填入 | `text-links-everywhere`（從 `main` 開始） | 訊息、舞台訊息、投影片備註、疊加，以及舞台新增的「自訂文字」項目（`StageItemKind.text`）都能用 `{title}`、`{slide}` 這類連結。不在投影片上的文字用 `Live.filled` 填入，訊息要用 `Live.messageText`，合併官方更新時，新的繪製路徑也要用它們。所有「插入」選單共用 `UI/SlideTokensMenu.swift` 的 `TextLinksMenu`，新增連結時只改那裡。訊息裡跟連結同名的舊欄位記在 `typedFields`，仍由操作者填寫。主題的主要文字框、語言框和下方字幕刻意不開放。資料庫格式升為第 8 版，舊版 App 只能唯讀開啟。 |
| 匯入時保留 ProPresenter 資料夾 | `song-import-folders`（從 `main` 開始） | 匯入 ProPresenter 資料庫時，每個資料夾除了照舊選類型，還可以勾「放進同名檔案夾」，放進名稱相同的資料庫檔案夾（沒有就建立，名稱不分大小寫，所以重複匯入用同一個）。預設不勾，跟原本一樣。被略過的同名簡報不移動。規則在 `ProPresenterSongs.add` 的 `keeping` 和 `Store.libraryFolder(named:)`，勾選框在 `UI/SongImportSheet.swift`。 |
| 自己的 App 圖示 | `app-icon`（從 `main` 開始） | 橘色螢幕裡一個直筆做成十字的 K，換掉了 `Resources/AppIcon.icns` 和 `Design/Icon/app-icon-1024.png`。合併官方更新時這兩個檔案要留我們的，也不要跑官方的 `Tools/make_icons.swift`，它會寫回官方圖示。工具列的小標誌和 Claude 連接器的圖示還是官方的。 |
| 說明這是 fork | `fork-docs`（從 `main` 開始） | 中文說明在 `KNC.md`：為什麼 fork、跟官方版不一樣的地方、下載和跟上官方更新。`README.md` 開頭、下載、貢獻和授權幾段，`NOTICE` 最後一段，`SECURITY.md` 的回報方式，`CONTRIBUTING.md` 開頭，`Connector/manifest.json` 的作者和首頁，都改成指向這個 fork。合併官方更新時，這些地方要留我們的。新增客製功能時，`KNC.md` 的清單也要補。 |
| 舞台項目的完整文字設定 | `stage-text-styles`（從 `main` 開始） | 舞台項目用跟主題一樣的文字控制項（`ThemeTextInspector`、`TextEffectsInspector`）。`StageItem.textStyle` 把項目的欄位換成 `TextStyle`，規則在 `Model/StageItemStyle.swift`，只存改過的設定，畫面在 `UI/StageItemStyleInspector.swift`。沒有用到效果的項目仍走原本的畫法，所以舊版面外觀不變。有和弦的歌詞由 `ChordLines` 自己畫效果，不支援漸層、列表和捲動。刻意沒有動畫，因為台上的人要馬上看到字。沒有升資料庫格式，但較舊的第 8 版 App 存檔時會丟掉這些新設定。 |
| 穩定性修正 | `stability-fixes`（從 `main` 開始） | 直播程式中斷、螢幕同名、計時器極大值都不再讓 App 當掉。參考官方還沒合併的 PR #45、#7、#8 改寫，官方合併後，這幾處可以改用官方的寫法，但要留下官方沒修的部分：`/api/catalog` 的重複編號，以及 `Model/TimerLimits.swift` 的分鐘上限。測試在 `SelfTests/StabilitySelfTest.swift`，用假的 ffmpeg（`CUESCREENS_FFMPEG`，只在 debug 版有效），不會真的送出直播。 |
| 長播放清單跳轉 | `playlist-jump`（從 `main` 開始） | 播放清單的投影片位置先由 `UI/PlaylistPlan.swift` 算好再畫，跳轉直接到位。移植自官方還沒合併的 PR #44，`SlideGrid.swift` 裡保留了我們的 `filled`、`theme(for:slide:)` 和 `SlideLayoutMenu`。官方合併後可以改用他們的版本，但這幾項要留著。標題列、項目標題和縮圖標籤的高度是固定值，改這些畫面時要一起改 `PlaylistPlan` 和 `SlideFit` 裡的數字。單獨打開簡報仍用原本的格線。測試是 `Tools/dev/run_selftests.sh JUMP`，位置計算的部分也在主測試裡。 |
| 匯入 ProPresenter 播放清單 | `playlist-import`（從 `main` 開始） | 匯入視窗裡的「匯入 ProPresenter 播放清單」，勾選要哪些，直接讀檔案，不用打開 ProPresenter。規則在 `Import/ProPresenterPlaylistImport.swift`，畫面在 `UI/PlaylistImportSheet.swift`，讀檔仍用官方的 `Import/ProPresenterPlaylists.swift`。用範本做的播放清單，每個項目是「佔位項目裡包一份簡報」，格式是從教會自己的檔案看出來的；官方的讀法會把它們當成空的，合併官方更新時要留下我們的。還沒匯入的簡報用 `ProPresenterSongs.add` 帶進來，類型由使用者選。帶不進來的項目留成佔位項目，順序不變。官方原本的「帶入 ProPresenter 的播放清單、計時器和訊息」沒有改。 |
| 框裡的影片也會播放 | `video-in-boxes`（從 `main` 開始） | 直播、錄影、NDI 和 DeckLink 裡，縮小的螢幕框、「目前投影片」框、用影片填滿的物件，以及舞台的「螢幕輸出」和「目前投影片」項目都會播放影片。做法是把影片最新的一格當成圖片畫進框裡，每秒重畫 30 次，規則在 `Output/BoxVideo.swift`：`BoxVideo` 取畫面，`BoxContents` 決定要讓哪些影片繼續跑、需不需要一直重畫。合併官方更新時，新增的框或舞台項目如果會顯示影片，也要加進 `BoxContents`，否則輸出只會是靜態圖。「下一張投影片」刻意維持靜態圖，主題的影片背景在這些輸出裡仍是靜態圖。測試是 `Tools/dev/run_selftests.sh BOXVIDEO`，也在主測試裡。 |
| 「下一個」預覽顯示真實畫面 | `next-preview`（從 `main` 開始） | 預覽畫的是按下「下一個」之後主要螢幕的樣子。推算規則在 `Engine/UpNext.swift`，照 `Live.trigger` 和 `Live.perform` 的規則走但不改動直播狀態；畫面在 `UI/NextMonitor.swift`，圖層順序跟 `ScreenComposite` 一樣。合併官方更新時，如果這三處的規則或圖層有變，這裡也要跟著改。還沒播的影片和攝影機只畫靜態圖，等待之後的動作和跳到別張投影片的動作不算。投影片格線的縮圖仍是透明背景。 |
| 直播聲道選擇 | `stream-sound-channels`（從 `main` 開始） | 音控台的 USB 有很多聲道（Qu-6 是 32 個），直播和錄影只取其中兩個當左右聲道，不選時用第 1、2 聲道。規則在 `Output/StreamSound.swift`，選單在 `UI/StreamChannelsRow.swift`，選擇依輸入裝置記在這台 Mac 的 `recordAudioChannels`。直播由 ffmpeg 的 `pan` 取聲道（參數在 `Streamer.arguments`），錄影和音量表由 `AudioCapture` 先取好再送出。一或兩聲道的輸入照原本的方式送。輸入端不能再加 `thread_queue_size`，ffmpeg 9.1 會拒絕並讓直播立刻停止，合併官方更新時要留意。合併官方更新時，新的收音路徑也要經過 `StereoPick`。測試用模擬的 32 聲道，在主測試裡。 |

### 發布可下載的版本

- 推送版本標籤（例如 `v0.2.0-knc.2`）後，`.github/workflows/release.yml` 會建置 Apple 晶片專用的 App，放進草稿版本。下載檢查過再按發布。發布要使用者說了才做。
- 先等 `main` 的 Build 成功再加標籤。不要用自己電腦做的 App 發布，裡面會有個人路徑。
- 下載頁的安裝說明在 `.github/release-notes.md`。App 沒有 Apple 的開發者簽章，第一次要在系統設定裡允許。

### 已知限制

- 切換語言要重新啟動，因為 macOS 在 App 開啟時才決定語言。
- 歌曲名稱、段落名稱（Verse、Chorus）、活動記錄、Claude 工具說明和投影畫面上的內容不翻譯。

### 相關 skill

- `translate-ui`：新增或修改介面文字、檢查中文畫面。
- `merge-upstream`：合併官方更新，全部或部分。
