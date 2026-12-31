---
name: merge-upstream
description: 把 Churchfront 官方的更新合併到我們教會的 fork，可以全部合併或只挑部分功能，並處理翻譯和資料庫格式造成的衝突。Use when bringing in upstream Churchfront changes, cherry-picking part of a release, or moving a commit between branches.
---

# 合併官方更新

先向使用者說明官方改了什麼，由使用者決定要全部還是部分。不要直接合併到 `main`。

## 準備

1. `git status` 要乾淨，並確認目前的分支。
2. 還沒有 `upstream` 就加上：`git remote add upstream https://github.com/Churchfront/churchfront-screens.git`
3. `git fetch upstream`，用 `git log --oneline main..upstream/main` 和官方的 `CHANGELOG.md` 整理差異。

## 合併

從 `main` 開新分支再做：

- **全部：** `git merge upstream/main`
- **部分：** `git cherry-pick <commit>`。如果 commit 依賴前面的改動，會出現大量衝突，要一起挑或放棄。

不確定會不會衝突時，先用 `git worktree add --detach <暫存資料夾> <分支>` 在另一個資料夾試，不影響目前的工作。

## 解衝突

- **`tr(...)` 造成的衝突：** 採用官方的新內容，再把 `tr(...)` 包回去。官方改了英文，key 就變了，譯文也要跟著改。
- **一邊刪檔、一邊改檔：** 先確認那個檔案屬於哪項功能，再決定去留。
- **`CHANGELOG.md`、`CONTRIBUTING.md`：** 兩邊的內容通常都要保留。
- **資料庫格式（`schemaVersion`、`LibraryUpgrade.swift`）：** 停下來跟使用者確認。官方若有自己的版本編號，不能直接合併，弄錯可能讓舊資料庫打不開。

## 合併後

1. `python3 Tools/dev/check_translations.py`：missing 是官方新增的文字，補翻譯；unused 是已不存在的文字，刪掉。做法見 `translate-ui`。
2. `swift build`、`swift build -c release`、`Tools/dev/run_selftests.sh`。
3. 用測試資料庫打開 App 給使用者看。
4. 使用者同意後才 commit、push，PR 開到自己 fork 的 `main`。

## 推送與 PR

- 沒有安裝 `gh` 時，推送後給使用者 `https://github.com/<fork>/compare/<base>...<分支>?expand=1`。
- 在 GitHub 開 PR 時，base 可能預設成官方的 repository，要確認選的是自己的 fork。
- 推送前看一下 commit 的作者 email，因為 fork 是公開的。
