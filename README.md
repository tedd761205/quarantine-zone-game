# 封鎖區：零號病房（Quarantine Zone: Zero Ward）

原創 3D 第三人稱生存恐怖遊戲原型，Android 優先、單人劇情方向。

## 第一版原始專案

目前 Godot 專案以 ZIP 保存於：

- [quarantine-zone-first-playable.zip](./quarantine-zone-first-playable.zip)

下載後解壓縮，使用 Godot 4.3 Standard 開啟解壓縮目錄中的 `quarantine_zone/project.godot`。

也可使用 [Godot Web Editor](https://editor.godotengine.org/) 匯入 ZIP，在瀏覽器中編輯。Web Editor 的專案資料存在瀏覽器本機儲存空間，請定期把更新後的 ZIP 備份並更新回本倉庫。

## Android APK 雲端建置

GitHub Actions 工作流程位於：

- `.github/workflows/android-apk.yml`

可在 GitHub 專案的 **Actions → Build Android APK → Run workflow** 手動啟動。更新專案 ZIP 或工作流程後也會自動觸發。

建置成功後，進入該次 workflow run 的 **Artifacts** 區塊，下載 `quarantine-zone-android-debug`，解壓縮即可取得 APK。

這是 **Debug 測試版**，適合自行安裝測試，不是 Google Play 發行版。公開倉庫不保存正式簽章金鑰。

## 開發設定

- Godot 4.3 Standard / GDScript
- 3D 第三人稱
- Android 優先、橫向操作
- 單人模式
- 無需資料庫或後端服務；第一版遊戲存檔使用裝置本機儲存（後續實作）

## 授權與素材

本專案以原創角色、故事、組織與遊戲素材為目標。不得將 Capcom 的《Resident Evil／生化危機》角色、商標、音樂、美術或其他受保護素材當作本專案素材，除非已取得適當授權。
