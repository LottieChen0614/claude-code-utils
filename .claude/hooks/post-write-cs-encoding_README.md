# Hooks 說明

## post-write-cs-encoding.ps1

Write 工具寫入 `.cs` 檔後，自動補上 UTF-8 with BOM（EF BB BF）。

---

### 功能一覽

| 功能 | 說明 |
|------|------|
| **自動補 BOM** | 偵測 `.cs` 檔是否缺少 UTF-8 BOM，缺少時自動補上，不需 Claude 介入 |
| **非 .cs 檔跳過** | 副檔名非 `.cs` 時直接放行，不做任何處理 |
| **中文路徑相容** | 強制將 Console 編碼設為 UTF-8，避免中文路徑亂碼 |
| **Debug 模式** | 設 `$bDebug = $true` 後，觸發紀錄會寫入 `post-write-cs-encoding.debug.log` |

| 限制 | 說明 |
|------|------|
| **僅處理 .cs 檔** | 其他副檔名（.py、.js 等）不會補 BOM |
| **Write 工具限定** | 僅在 Claude Code 的 Write 工具執行完畢後觸發，Edit 工具不觸發 |

---

### 觸發設定

對應 `settings.json` 中的 `PostToolUse` hook（matcher 為 `Write`）：

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Write",
        "hooks": [
          {
            "type": "command",
            "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"~/.claude/hooks/post-write-cs-encoding.ps1\""
          }
        ]
      }
    ]
  }
}
```

**觸發時機**：Claude Code 的 Write 工具執行完畢（成功或失敗皆觸發）後，且寫入的是 `.cs` 檔時執行。

> **注意**：上方路徑 `~/.claude/hooks/...` 對應全域目錄 `%USERPROFILE%\.claude\hooks\`，
> 若要改成專案目錄，請改用 `<專案根目錄>\.claude\hooks\...`，並確保 `settings.json` 中的路徑一致。

---

### 完整邏輯流程

```
Write 工具執行完畢
    │
    ▼
從 stdin 讀取 JSON（tool_name, tool_input.file_path, ...）
    │
    ├─► file_path 為空或解析失敗 → 輸出 {"continue":true}，exit 0
    │
    ├─► 副檔名非 .cs → 輸出 {"continue":true}，exit 0
    │
    ├─► 檔案不存在 → 輸出 {"continue":true}，exit 0
    │
    └─► 讀取檔案 bytes
            ├─ 已有 BOM（EF BB BF）→ 不做處理
            └─ 缺少 BOM → 補上 UTF-8 BOM 後重新寫入
    │
    ▼
輸出 {"continue":true}，exit 0
```

