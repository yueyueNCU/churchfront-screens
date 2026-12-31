---
name: translate-ui
description: 新增、修改或檢查 Churchfront Screens 的介面文字與繁體中文（台灣）翻譯。用於新增任何使用者看得到的文字、中文畫面出現英文或譯錯、合併官方更新後補翻譯，以及要打開測試版看中文畫面時。Use when adding or changing UI text, or fixing or previewing the zh-Hant translation.
---

# 介面文字與翻譯

寫法規則在 `CONTRIBUTING.md` 的「Text and translations」。這裡記的是規則之外、實際踩過的坑。

## 流程

1. 依規則寫文字，把譯文加到 `Resources/zh-Hant.lproj/Localizable.strings`。
2. 執行 `python3 Tools/dev/check_translations.py`，要沒有 missing，也沒有 unused。
3. 執行 `swift build` 和 `Tools/dev/run_selftests.sh`。
4. 看實際中文畫面（見下方）。檢查工具通過不代表畫面正確。

## 檢查工具抓不到的問題

- **忘了包 `tr()` 的 String。** 例如 `case .none: "off"`、`showing.append("slides")`。工具只看得到已標記的文字。改完用 grep 找 `return "`、`? "`、`case ...: "`、`append("` 後面的英文。
- **同一個英文字有兩個意思。** Message 可以是訊息或講道，用 `tr("Message", meaning: "sermon")`。
- **產品名稱被翻譯。** 左上角的 SCREENS 是產品名，用 `Text(verbatim:)`。
- **系統圖示自己變中文。** `textformat` 在中文系統會變成「格式」二字，看起來像標錯的文字。清單裡的圖示加 `.latinSymbol()`。

## 不可以翻譯的字串

會被儲存、比對或給機器讀的字串維持英文，否則功能會壞：新物件的預設名稱、段落名稱、指令、記錄、Claude 工具說明。
服務狀態（`"Off"`、`"Listening on ..."`）程式會比對開頭，所以存英文，只在顯示時用 `trStatus()`。

## 用詞

| 英文 | 中文 | 英文 | 中文 |
|---|---|---|---|
| service | 聚會 | look | 外觀 |
| slide | 投影片 | presentation | 簡報 |
| lower third | 下方字幕 | overlay | 疊加 |
| stage | 舞台 | macro | 巨集 |
| cue | 提示 | transition | 轉場 |
| theme | 主題 | canvas | 畫布 |
| key（影像） | 去背 | key（音樂） | 調 |
| Message（講道） | 講道 | Show / Edit / Setup | 現場 / 編輯 / 設備 |

## 看中文畫面

`swift build` 的執行檔沒有語言檔，永遠是英文。要用 `make_app.sh` 打包，並使用獨立的 bundle ID 和測試資料庫，才不會動到正式的設定和資料。

```sh
T=$(mktemp -d); ID=com.churchfront.cuescreens.preview
mkdir "$T/lib"; echo '[]' > "$T/calls.json"
APP="$T/Preview.app" Tools/make_app.sh debug
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $ID" "$T/Preview.app/Contents/Info.plist"
codesign --force --deep --sign - "$T/Preview.app"
```

測試資料庫裡每個螢幕的輸出都要設為 none，否則會佔用顯示器。

**自動截圖**（畫面存成 PNG 後自動結束，再逐張看）：

```sh
CUESCREENS_LIBRARY="$T/lib" CUESCREENS_ENGINE_DIR=/tmp/screens-preview \
CUESCREENS_TOOLTEST="$T/calls.json" CUESCREENS_SNAPSHOT="$T/shots" \
"$T/Preview.app/Contents/MacOS/CueScreens" -AppleLanguages '(zh-Hant-TW)' -uiMode Show
```

`-uiMode` 可用 Show、Edit、Setup、Stream。`CUESCREENS_ENGINE_DIR` 要用短路徑，因為 socket 路徑必須少於 104 個字元。

**打開給使用者操作：**

```sh
defaults write $ID libraryPath "$T/lib"
defaults write $ID migratedToCueScreens -bool true
open --env CUESCREENS_LIBRARY="$T/lib" --env CUESCREENS_GUITEST=1 \
     --env CUESCREENS_ENGINE_DIR=/tmp/screens-preview "$T/Preview.app"
```

前兩行不能省：使用者自己重開 App 時環境變數會消失，沒有 `libraryPath` 就會打開正式資料庫。

## 語言設定的行為

- 沒選過語言時是英文，不管 Mac 的語言。`AppLanguage.startInEnglish()` 必須在任何文字顯示之前執行。
- 選擇存在這台 Mac 的 `AppleLanguages`，不在資料庫裡。「與這台 Mac 相同」另外記在 `languageFollowsMac`，用來跟「沒選過」區分。
- 改過預設值的行為後，要在系統語言是中文的 Mac 上測，英文系統看不出錯。
