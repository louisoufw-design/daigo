# 代購清單（daigo）

家人用的代購清單手機網頁：上傳商品照片、寫哪裡有賣，代購的人即時看到。介面、註解、commit 訊息都用繁體中文。使用者包含長輩，字要大、按鈕至少 44px。

## 指令

- 本機執行：`python -m http.server 8000`，打開 `http://localhost:8000/#k=<家庭鑰匙>`
- 語法檢查：`awk '/<script>/{f=1;next}/<\/script>/{f=0}f' index.html > /tmp/app.mjs && node --check /tmp/app.mjs`
- 發佈：`./bump-version.sh` → commit → push `main`（GitHub Pages）。push 前先問使用者。

## 架構

- 前端只有 `index.html`，沒有建置步驟。後端是 Supabase 專案 `vuufcvirtchxizknnjhe`，與露營分工等專案**共用**，只能動 `daigo_*` 的表和 `daigo-photos` 空間。線上就是正式資料。
- **登入**：網址 `#k=<家庭鑰匙>` → 匿名登入 → `daigo_join(key)` 變成成員 → `daigo_pick_person()` 選名字。後台的 Anonymous sign-ins 要開著。
- **`storageKey: 'daigo-auth'` 不能拿掉**：露營分工在同一個 github.io 網域、同一個 Supabase 專案，用預設值登入狀態會互相蓋掉。
- 分享連結帶 `openExternalBrowser=1`，讓 LINE 用手機瀏覽器打開。
- 改資料庫時，SQL 要同時補進 `supabase-setup.sql`，加成新的 `vN` 段落。

## 安全

- 家庭鑰匙只存在 `daigo_secret`，**不可以寫進任何檔案或 commit**（repo 是公開的）。
- 鑰匙外流：更新 `daigo_secret.key`，再清空 `daigo_members`，家人用新連結重進。
- 新表一定開 RLS，policy 只給 `authenticated` 且 `daigo_is_member()`。
- 使用者輸入進 `innerHTML` 前要過 `esc()`；地圖網址要過 `cleanMapUrl()`。
