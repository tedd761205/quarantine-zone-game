# 封鎖區：零號病房（Quarantine Zone: Zero Ward）

原創 3D 第三人稱生存恐怖遊戲原型，Android 優先、單人劇情方向。

## 開發方式

- Godot 4.3 Standard / GDScript
- Android 優先、橫向操作
- 第三人稱單人模式
- 四章單人戰役：零號病房、地下研究所、地下交通轉運站、地表隔離撤離區
- 每章包含獨立場景配置、任務物件、感染者編組與章節首領
- 虛擬搖桿、視角觸控、射擊／換彈、任務導航、戰鬥難度與 AUTO DEMO
- 章節逐關解鎖，通關進度儲存在玩家裝置本機
- 不需資料庫或後端；遊戲存檔採裝置本機儲存（後續功能）

## 線上編輯

使用 [Godot Web Editor](https://editor.godotengine.org/) 可在瀏覽器中編輯專案。專案來源由 `source_parts/` 中的校驗分段保存，GitHub Actions 會重組並輸出 Godot 專案 ZIP。

## Android APK 建置

工作流程：`.github/workflows/android-apk.yml`

可到 GitHub 專案的 **Actions → Build Android APK → Run workflow** 手動執行。更新 `source_parts/` 或工作流程時也會自動觸發。

成功後，在該次 workflow run 的 **Artifacts** 區塊下載：
- `quarantine-zone-android-debug`：Android Debug APK，可安裝到測試手機。
- `quarantine-zone-godot-project`：Godot 專案 ZIP，可匯入線上編輯器。

Artifacts 暫存 7 天，原始碼分段則永久保存在公開倉庫。這是 Debug 測試版，不是 Google Play 發行版。每次 CI 產生臨時 debug 簽章，正式簽章金鑰不會放入公開倉庫。

## 授權與素材

本專案以原創角色、故事、組織與遊戲素材為目標。不得將 Capcom 的《Resident Evil／生化危機》角色、商標、音樂、美術或其他受保護素材當作本專案素材，除非已取得適當授權。
