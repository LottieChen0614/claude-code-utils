#!/usr/bin/env bash
# Claude Code status line: model | ctx% | tokens | cwd

# ANSI Colors
GREEN=$'\033[0;32m'
YELLOW=$'\033[0;33m'
RED=$'\033[0;31m'
BLUE=$'\033[0;34m'
DIM=$'\033[2m'
NC=$'\033[0m'

# Single jq call — all fields in one shot
input=$(cat)
jq_out=$(echo "$input" | jq -r '
  .model.display_name // "Unknown Model",
  (.context_window.used_percentage // ""),
  ((.context_window.current_usage.input_tokens // 0)
   + (.context_window.current_usage.cache_creation_input_tokens // 0)
   + (.context_window.current_usage.cache_read_input_tokens // 0)),
  (.context_window.context_window_size // ""),
  (.cwd // "")
')

# Split output into variables (while-read, no mapfile/process substitution)
i=0
while IFS= read -r _line; do _f[i++]="$_line"; done <<< "$jq_out"
model="${_f[0]%$'\r'}"
used_pct="${_f[1]%$'\r'}"
input_tokens="${_f[2]%$'\r'}"
window_size="${_f[3]%$'\r'}"
work_dir="${_f[4]%$'\r'}"
[ -z "$work_dir" ] && work_dir="$PWD"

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

printf "${BLUE}%s${NC} | %s | %s | ${DIM}%s${NC}\n" \
  "$model" "$ctx_colored" "$tok_segment" "$work_dir"
