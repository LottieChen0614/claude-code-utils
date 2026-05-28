import sys
import json
import os
from datetime import datetime

data = json.loads(sys.stdin.buffer.read().decode('utf-8'))

tool = data.get('tool_name', 'unknown')
tool_input = data.get('tool_input', {})
tool_response = data.get('tool_response', {})

now = datetime.now()
timestamp = now.strftime('%Y-%m-%d %H:%M:%S')
file_ts = now.strftime('%Y-%m-%d_%H-%M-%S')

# 依工具類型提取「指令顯示文字」與「錯誤訊息」
import re

def extract_command(t_name, t_input):
    """回傳適合顯示在 log 的指令描述"""
    if t_name in ('Bash', 'PowerShell'):
        return t_input.get('command', '')
    if t_name in ('Write', 'Edit'):
        return t_input.get('file_path', '')
    if t_name in ('Read', 'Glob', 'Grep'):
        return t_input.get('file_path') or t_input.get('pattern') or t_input.get('path', '')
    # 其他工具：列出所有 key-value（排除 content 避免過長）
    return ' '.join(f'{k}={v}' for k, v in t_input.items() if k != 'content')[:200]

def extract_error(t_name, t_response):
    """回傳錯誤訊息"""
    return (str(t_response.get('stderr', ''))
            or str(t_response.get('error', ''))
            or str(t_response.get('message', ''))
            or str(t_response)[:300])

def cmd_label(t_name, cmd_str):
    """從指令或檔案路徑提取安全的檔名標籤，失敗則回傳工具名"""
    if not cmd_str or not cmd_str.strip():
        return t_name
    tokens = cmd_str.strip().split()
    exe = re.sub(r'[^a-zA-Z0-9_-]', '', os.path.splitext(os.path.basename(tokens[0]))[0])[:12]
    if not exe:
        return t_name
    if len(tokens) > 1 and not tokens[1].startswith('-'):
        arg = re.sub(r'[^a-zA-Z0-9_-]', '', os.path.splitext(os.path.basename(tokens[1]))[0])[:12]
        if arg:
            return f'{exe}-{arg}'
    return exe

command   = extract_command(tool, tool_input)
error_out = extract_error(tool, tool_response)
brief     = next((ln.strip() for ln in error_out.splitlines() if ln.strip()), '執行失敗')[:80]
label     = cmd_label(tool, command)

# 寫 Markdown 範本（與 errorlog-on-error.md 格式一致）
log_dir = os.path.join(os.environ.get('CLAUDE_PROJECT_DIR', '.'), 'errorlog')
os.makedirs(log_dir, exist_ok=True)

log_filename = f'{file_ts}_{label}.md'
log_file = os.path.join(log_dir, log_filename)

with open(log_file, 'w', encoding='utf-8') as f:
    f.write(f'# 錯誤紀錄：{timestamp} {tool} 執行失敗\n\n')
    f.write(f'## 錯誤 1：{brief}\n\n')
    f.write('### 發生指令\n')
    f.write('```bash\n')
    f.write(command + '\n')
    f.write('```\n\n')
    f.write('### 錯誤訊息\n')
    f.write('```\n')
    f.write((error_out[:800] + ('...' if len(error_out) > 800 else '')) + '\n')
    f.write('```\n\n')
    f.write('### 根本原因\n')
    f.write('（待 Claude 填寫）\n\n')
    f.write('### 解決方式（最終正確指令）\n')
    f.write('```bash\n')
    f.write('（待 Claude 填寫）\n')
    f.write('```\n')

# 通知使用者 + 要求 Claude 補寫分析
result = {
    "systemMessage": f"[ERRORLOG] 已建立範本：errorlog/{log_filename}（待填寫根本原因與解決方式）",
    "hookSpecificOutput": {
        "hookEventName": "PostToolUseFailure",
        "additionalContext": (
            f"工具 `{tool}` 執行失敗，errorlog 範本已建立：errorlog/{log_filename}\n"
            f"範本已包含「發生指令」與「錯誤訊息」。\n"
            "請在完成本輪任務後，將「根本原因」與「解決方式」填入該檔案，取代佔位文字。\n"
            "條件：失敗非使用者主動取消（permission denied）才需填寫。"
        )
    }
}
sys.stdout.buffer.write(json.dumps(result, ensure_ascii=False).encode('utf-8'))
