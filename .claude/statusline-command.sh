#!/usr/bin/env bash
# Claude Code status line:
#   第一行：model | ctx% | tokens | cwd
#   第二行：花費 | API 運算時間 | rate limit 進度條（5h / 7d）

# ANSI Colors
GREEN=$'\033[0;32m'
YELLOW=$'\033[0;33m'
RED=$'\033[0;31m'
BLUE=$'\033[0;34m'
LIGHT_BLUE=$'\033[38;5;75m'   # 較淺的藍色（model）
SOFT_WHITE=$'\033[38;5;253m'  # 柔和的白色（時間）
DIM=$'\033[2m'
NC=$'\033[0m'

# Claude brand orange tones (256-color)
ORANGE_LOW=$'\033[38;5;180m'   # 偏淡橘（低使用率）
ORANGE_MID=$'\033[38;5;173m'   # 接近 #D97757 的中橘（中使用率）
ORANGE_HIGH=$'\033[38;5;166m'  # 深橘紅（高使用率）

# Single jq call — all fields in one shot
input=$(cat)
jq_out=$(echo "$input" | jq -r '
  .model.display_name // "Unknown Model",
  (.context_window.used_percentage // ""),
  ((.context_window.current_usage.input_tokens // 0)
   + (.context_window.current_usage.cache_creation_input_tokens // 0)
   + (.context_window.current_usage.cache_read_input_tokens // 0)),
  (.context_window.context_window_size // ""),
  (.cwd // ""),
  (.rate_limits.five_hour.used_percentage // ""),
  (.rate_limits.seven_day.used_percentage // ""),
  (.cost.total_cost_usd // 0),
  (.cost.total_api_duration_ms // 0),
  (.effort.level // ""),
  (.rate_limits.five_hour.resets_at // ""),
  (.rate_limits.seven_day.resets_at // "")
')

# Split output into variables (while-read, no mapfile/process substitution)
i=0
while IFS= read -r _line; do _f[i++]="$_line"; done <<< "$jq_out"
model="${_f[0]%$'\r'}"
used_pct="${_f[1]%$'\r'}"
input_tokens="${_f[2]%$'\r'}"
window_size="${_f[3]%$'\r'}"
work_dir="${_f[4]%$'\r'}"
five_hour_pct="${_f[5]%$'\r'}"
seven_day_pct="${_f[6]%$'\r'}"
total_cost="${_f[7]%$'\r'}"
total_api_duration_ms="${_f[8]%$'\r'}"
effort_level="${_f[9]%$'\r'}"
five_hour_reset="${_f[10]%$'\r'}"
seven_day_reset="${_f[11]%$'\r'}"
[ -z "$work_dir" ] && work_dir="$PWD"

# --- Model（含 effort.level） ---
if [ -n "$effort_level" ]; then
  model_label="${model} (${effort_level})"
else
  model_label="$model"
fi

# --- Context % with color (pure bash) ---
if [ -n "$used_pct" ]; then
  pct_int=${used_pct%.*}
  [ -z "$pct_int" ] && pct_int=0
  if [ "$pct_int" -lt 50 ]; then COLOR=$GREEN
  elif [ "$pct_int" -lt 75 ]; then COLOR=$YELLOW
  else COLOR=$RED
  fi
  ctx_colored="${COLOR}ctx: ${used_pct}%${NC}"
else
  ctx_colored="ctx: -"
fi

# --- Token segment (pure bash integer arithmetic) ---
if [ -n "$input_tokens" ] && [ "$input_tokens" -gt 0 ] 2>/dev/null; then
  tok_int=$(( input_tokens / 1000 ))
  tok_frac=$(( (input_tokens % 1000) / 100 ))
  win_int=$(( ${window_size%.*} / 1000 ))
  tok_segment="tokens: ${tok_int}.${tok_frac}k/${win_int}k"
else
  tok_segment="tokens: -/-"
fi

# --- Cost & duration（API 實際運算時間） ---
cost_fmt=$(printf '$%.2f' "$total_cost")
duration_sec=$(( ${total_api_duration_ms%.*} / 1000 ))
duration_mins=$(( duration_sec / 60 ))
duration_secs=$(( duration_sec % 60 ))

# --- 將路徑轉換為 file:// URI（處理 Git Bash 風格 /d/xxx -> file:///D:/xxx） ---
if [[ "$work_dir" =~ ^/([a-zA-Z])/(.*)$ ]]; then
  file_url="file:///${BASH_REMATCH[1]^^}:/${BASH_REMATCH[2]}"
else
  file_url="file://${work_dir}"
fi

# --- 第一行：model (effort) | ctx% | tokens | ▸ cwd（純文字符號，超連結，與路徑同色） ---
printf "${LIGHT_BLUE}%s${NC} | %s | %s | ${DIM}\xE2\x96\xB8 \033]8;;%s\a%s\033]8;;\a${NC}\n" \
  "$model_label" "$ctx_colored" "$tok_segment" "$file_url" "$work_dir"

# --- Helper: format remaining seconds as "Xd Yh" / "Xh Ym" / "Xm" ---
fn_format_remaining() {
  local remain="$1"
  [ "$remain" -lt 0 ] && remain=0
  local d=$(( remain / 86400 ))
  local h=$(( (remain % 86400) / 3600 ))
  local m=$(( (remain % 3600) / 60 ))
  if [ "$d" -gt 0 ]; then
    printf "%dd %dh" "$d" "$h"
  elif [ "$h" -gt 0 ]; then
    printf "%dh %dm" "$h" "$m"
  else
    printf "%dm" "$m"
  fi
}

# --- Helper: render a progress bar for a given percentage ---
# Usage: fn_render_bar <pct_float> <label> <resets_at_epoch>
fn_render_bar() {
  local pct="$1"
  local label="$2"
  local resets_at="$3"
  local pct_int=${pct%.*}
  [ -z "$pct_int" ] && pct_int=0
  [ "$pct_int" -gt 100 ] && pct_int=100

  # 依百分比選擇顏色：<50% 淺橘、50-75% 中橘、>=75% 紅色警示
  local color
  if [ "$pct_int" -lt 50 ]; then color=$ORANGE_LOW
  elif [ "$pct_int" -lt 75 ]; then color=$ORANGE_MID
  else color=$RED
  fi

  local bar_width=10
  local filled=$(( (pct_int * bar_width + 50) / 100 ))
  [ "$filled" -eq 0 ] && [ "$pct_int" -gt 0 ] && filled=1
  local empty=$(( bar_width - filled ))

  local filled_bar="" empty_bar=""
  local i
  for ((i = 0; i < filled; i++)); do filled_bar="${filled_bar}\xE2\x94\x81"; done  # ━ 已使用（細線）
  for ((i = 0; i < empty; i++)); do empty_bar="${empty_bar}\xE2\x94\x80"; done     # ─ 未使用（細線，灰色）

  local reset_str=""
  if [ -n "$resets_at" ]; then
    local remain=$(( ${resets_at%.*} - $(date +%s) ))
    reset_str=" (${DIM}$(fn_format_remaining "$remain")${NC}$color)"
  fi

  printf "%s%s %b%s%b%s %3.0f%%%s%b" "$color" "$label" "$filled_bar" "$DIM" "$empty_bar" "$NC$color" "$pct" "$reset_str" "$NC"
}

# --- Rate limits segment (Current session / Weekly) ---
rl_segment=""
if [ -n "$five_hour_pct" ] || [ -n "$seven_day_pct" ]; then
  if [ -n "$five_hour_pct" ]; then
    rl_segment="$(fn_render_bar "$five_hour_pct" "Current session" "$five_hour_reset")"
  fi
  if [ -n "$seven_day_pct" ]; then
    week_segment="$(fn_render_bar "$seven_day_pct" "Weekly" "$seven_day_reset")"
    if [ -n "$rl_segment" ]; then
      rl_segment="${rl_segment} | ${week_segment}"
    else
      rl_segment="$week_segment"
    fi
  fi
fi

# --- 第二行：花費 | API 運算時間 | rate limit 進度條（5h / 7d） ---
if [ -n "$rl_segment" ]; then
  printf "${YELLOW}\xF0\x9F\x92\xB0 %s${NC} | ${SOFT_WHITE}\xE2\x8F\xB1\xEF\xB8\x8F %dm %ds${NC} | %b\n" \
    "$cost_fmt" "$duration_mins" "$duration_secs" "$rl_segment"
else
  printf "${YELLOW}\xF0\x9F\x92\xB0 %s${NC} | ${SOFT_WHITE}\xE2\x8F\xB1\xEF\xB8\x8F %dm %ds${NC}\n" \
    "$cost_fmt" "$duration_mins" "$duration_secs"
fi
