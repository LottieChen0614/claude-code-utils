# claude-code-utils

Claude Code 可用的工具集合，可自由選擇放在**全域**或**專案層級**。

---

## 放置位置

| 層級 | 路徑 | 適用範圍 |
|------|------|----------|
| 全域 | `~/.claude/` | 所有專案 |
| 專案 | `<專案根目錄>/.claude/` | 該專案專用 |

兩個層級的目錄結構相同，將本專案的檔案複製過去即可。

---

## settings.json 修改方式

### Hook 腳本路徑

放置位置不同，路徑寫法也不同：

**專案層級**（`.claude/settings.json`）— 使用 `${CLAUDE_PROJECT_DIR}`：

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

**全域**（`~/.claude/settings.json`）— 使用 `~/` 展開：

```json
{
  "hooks": {
    "PostToolUseFailure": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "python",
            "args": ["~/.claude/hooks/errorlog-reminder.py"]
          }
        ]
      }
    ]
  }
}
```

### 可用路徑變數

| 變數 | 說明 | 適用層級 |
|------|------|----------|
| `${CLAUDE_PROJECT_DIR}` | 專案根目錄 | 專案層級 |
| `~/` | 使用者家目錄 | 全域 |
| 絕對路徑 | 完整路徑 | 兩者皆可 |

> `${CLAUDE_PROJECT_DIR}` 是 Claude Code 專屬變數，放在全域設定時無法正確展開，必須改用 `~/` 或絕對路徑。
