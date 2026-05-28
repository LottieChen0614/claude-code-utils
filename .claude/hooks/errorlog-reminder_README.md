# Hooks 說明

## errorlog-reminder.py

工具呼叫失敗時自動記錄原始錯誤資訊，並提醒 Claude 將分析結果附加至同一份 log 檔，最終只產生一個檔案。

---

### 功能一覽

| 功能 | 說明 |
|------|------|
| **自動寫原始 log** | 工具失敗後立即在 `errorlog/` 建立 `YYYY-MM-DD_HH-MM-SS_工具名.log`，不需 Claude 介入 |
| **transcript 顯示提醒** | `systemMessage` 讓畫面出現 `[ERRORLOG REMINDER]` 橫幅，確保提醒可見 |
| **指示 Claude 附加分析** | `additionalContext` 告知 Claude 原始 log 路徑，要求將根本原因與解決方式附加至**同一份檔案** |

| 限制 | 說明 |
|------|------|
| **分析內容仍需 Claude 撰寫** | 錯誤原因與解決方式需 Claude 判斷，hook 只做原始資料記錄 |
| **無法區分主動取消** | 「使用者主動取消」vs「真正失敗」由 Claude 依 errorlog-on-error 規則自行判斷 |

---

### 觸發設定

對應 `settings.json` 中的 `PostToolUseFailure` hook（無 matcher，匹配所有工具）：

```json
{
  "hooks": {
    "PostToolUseFailure": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "python",
            "args": ["${CLAUDE_PROJECT_DIR}/.claude/hooks/errorlog-reminder.py"]
          }
        ]
      }
    ]
  }
}
```

**觸發時機**：Bash、PowerShell 等任何工具呼叫失敗後自動執行。

---

### 完整邏輯流程

```
工具呼叫失敗
    │
    ▼
從 stdin 讀取 JSON（tool_name, tool_input, tool_response）
    │
    ├─► 建立 errorlog/<timestamp>_<tool>.log
    │       └─ 寫入時間、工具名、input（前300字）、response（前500字）
    │
    └─► 輸出 JSON 至 stdout
            ├─ systemMessage：錯誤提醒 + 要求建立 Markdown 記錄（顯示於 transcript）
            └─ hookSpecificOutput.additionalContext：同上（注入 Claude context）
```

---

### 產出位置

每次工具失敗只產生**一個檔案**：

| 段落 | 內容 | 寫入者 |
|------|------|--------|
| 上半段 | 時間、工具名、input、response（原始 JSON） | Hook 自動寫入 |
| 下半段 | 根本原因、解決方式（人可讀格式） | Claude 附加 |

檔案路徑：`<專案根目錄>/errorlog/YYYY-MM-DD_HH-MM-SS_<工具名>.log`
