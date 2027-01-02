# 關於 KNC Screens

KNC Screens 是從 [Churchfront Screens](https://github.com/Churchfront/churchfront-screens) fork 出來的版本，為我們教會主日的投影和現場製作客製。它不是 Churchfront LLC 做的，也沒有經過他們認可或支援。

## 為什麼要 fork

- Churchfront 很懂教會的現場製作，App 的基礎做得好，所以我們保留它當基礎，不從頭寫。
- 我們需要的東西有些是中文教會才用得到的，例如中文介面、中文聖經、中文歌詞、雙語投影；有些是我們自己的流程，例如把原本 ProPresenter 裡的詩歌和主題原樣搬過來。這些在自己的版本裡做，不用等官方。
- 官方出新版時，我們可以全部合併，也可以只挑需要的部分。

## 跟官方版不一樣的地方

**中文**
- 繁體中文（台灣）介面，在「設定 > 一般」切換，預設是英文。
- 匯入其他聖經譯本（TSV 或 JSON），可以用中文書卷名查章節。經文有著作權，所以這個公開的專案裡不放經文檔，要自己匯入。
- 貼上或匯入中文歌詞時，認得中文的段落名稱、【】、全形冒號和「1.」節數，也能讀 Big5 編碼的檔案。
- 雙語聖經：同一張投影片放兩種譯本，逐節對齊。

**主題和文字**
- 一個主題可以有多個文字框，文字依名稱放進同名的文字框，例如中文、英文各一個框。
- 下方字幕和舞台螢幕可以各自選要顯示哪種語言。
- 舞台版面的文字可以調整字型、對齊、字距、行距、外框、陰影等，跟主題一樣。
- 可以設定只顯示名稱相同的文字。
- 一個主題可以有多個版面，每張投影片可以另選版面。
- 自動填入的文字，例如 `{title}`、`{slide}`、`{next:框名}`。
- 「下一個」預覽會顯示切換後的真實畫面，包括延續的背景和疊加。
- 簡報會保留指定當時的主題樣子，之後改主題不會影響已經做好的簡報。

**直播和輸出**
- 直播、錄影和 NDI 裡，縮小的畫面框會播放影片，舞台螢幕經 NDI 送出時也會。
- 直播和錄影的聲音可以從音控台的多個聲道裡，選兩個當左右聲道。

**從 ProPresenter 搬過來**
- 匯入 ProPresenter 主題，每個版面和圖片都會帶進來。
- 匯入整個 ProPresenter 資料庫，保留每個文字框的位置、字型和顏色，也保留原本的資料夾。
- Props 一起帶進來，變成疊加。
- 勾選要的播放清單匯入，不用打開 ProPresenter，還沒匯入的簡報會一起帶進來。
- 資料庫側邊欄可以自己建檔案夾。

**跟官方版分開**
- App 叫 KNC Screens，有自己的圖示和識別碼（`com.knc.screens`）。
- 資料庫在「文件/knc_screens」，錄影在「影片/knc_screens」，設定、金鑰和 Claude 連接器也都是自己的一份。同一台 Mac 可以同時裝官方版和這個版本，不會互相覆蓋，但不要同時打開。
- App 裡面的文字仍叫 Churchfront Screens。

每一項的細節見 [CHANGELOG.md](CHANGELOG.md)。

## 下載

到這個專案的 [Releases](https://github.com/yueyueNCU/knc-screens/releases) 下載。只支援 Apple 晶片（M1 或更新）的 Mac，需要 macOS 14 以上。

這個 App 沒有 Apple 的開發者簽章，第一次打開時要到「系統設定 > 隱私權與安全性」允許，下載頁有步驟。

## 跟上官方更新

官方的更新從 `upstream`（Churchfront 的專案）合併進來，可以全部合併，也可以只挑部分。為了讓合併容易，客製的東西盡量放在新檔案，少改官方常改的檔案。合併時要注意的地方記在 [CLAUDE.md](CLAUDE.md) 最後的「教會客製版」一節。

## 開發

- 建置和測試的方法跟官方一樣，見 [README.md](README.md) 和 [CONTRIBUTING.md](CONTRIBUTING.md)。
- 這個 fork 自己的規則（分支、PR、客製的原則、每項客製功能的重點）在 [CLAUDE.md](CLAUDE.md) 的「教會客製版」一節。
- PR 開到這個專案的 `main`，不送到官方。如果發現的問題官方版也有，可以另外回報給 [Churchfront](https://github.com/Churchfront/churchfront-screens)。

## 授權和商標

跟官方一樣使用 Apache License 2.0，見 [LICENSE](LICENSE) 和 [NOTICE](NOTICE)。KNC Screens 是 Churchfront Screens 修改過的版本，改了什麼列在 [CHANGELOG.md](CHANGELOG.md)。

「Churchfront」是 Churchfront LLC 的註冊商標，這裡提到它只是為了說明這個版本的來源。ProPresenter 是 Renewed Vision, LLC 的註冊商標，這個版本跟 Renewed Vision 也沒有關係。
