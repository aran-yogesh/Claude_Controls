#!/usr/bin/env bash

input=$(cat)

# Colors
CY='\033[36m'
YL='\033[33m'
BL='\033[34m'
GR='\033[32m'
RD='\033[31m'
DM='\033[2m'
RS='\033[0m'
PIPE="${DM} | ${RS}"

# Parse fields
model_name=$(echo "$input" | jq -r '.model.display_name // empty' | sed -E 's/\s*[\(\[\(]?1M context[\)\]\)]?//gI')
model_id=$(echo "$input" | jq -r '.model.id // empty')
transcript_path=$(echo "$input" | jq -r '.transcript_path // empty')
current_dir=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
duration_ms=$(echo "$input" | jq -r '.cost.total_duration_ms // empty')

# Context window size
if echo "$model_id" | grep -qiE '\[?1m\]?'; then
  ctx_size=1000000
else
  ctx_size=200000
fi

# Parse transcript for context usage
used_tokens=0
if [ -n "$transcript_path" ] && [ -f "$transcript_path" ]; then
  usage_json=$(grep -o '"usage":{[^}]*}' "$transcript_path" | tail -1)
  if [ -n "$usage_json" ]; then
    it=$(echo "$usage_json"  | grep -o '"input_tokens":[0-9]*'               | grep -o '[0-9]*$' || echo 0)
    cr=$(echo "$usage_json"  | grep -o '"cache_read_input_tokens":[0-9]*'    | grep -o '[0-9]*$' || echo 0)
    cc=$(echo "$usage_json"  | grep -o '"cache_creation_input_tokens":[0-9]*'| grep -o '[0-9]*$' || echo 0)
    ot=$(echo "$usage_json"  | grep -o '"output_tokens":[0-9]*'              | grep -o '[0-9]*$' || echo 0)
    it=${it:-0}; cr=${cr:-0}; cc=${cc:-0}; ot=${ot:-0}
    used_tokens=$(( it + cr + cc + ot ))
  fi
fi

# Context percentage (integer)
ctx_pct=$(( used_tokens * 100 / ctx_size ))
[ "$ctx_pct" -gt 100 ] && ctx_pct=100

# Progress bar (10 blocks)
filled=$(( ctx_pct / 10 ))
empty=$(( 10 - filled ))
bar=""
for i in $(seq 1 $filled); do bar="${bar}█"; done
for i in $(seq 1 $empty);  do bar="${bar}░"; done

if   [ "$ctx_pct" -lt 50 ]; then bar_color="$GR"
elif [ "$ctx_pct" -lt 80 ]; then bar_color="$YL"
else                              bar_color="$RD"
fi

ctx_segment="${CY}${model_name}${RS} ${bar_color}${bar} ${ctx_pct}%${RS}"

# Rate limits via ccusage
five_seg="${YL}5h: n/a${RS}"
seven_seg="${YL}7d: n/a${RS}"
CCUSAGE=/opt/homebrew/bin/ccusage
if [ -x "$CCUSAGE" ]; then
  blocks_json=$("$CCUSAGE" blocks --json 2>/dev/null)
  if [ -n "$blocks_json" ]; then
    # 5h: remaining minutes from active block (block = 300 min)
    rem_min=$(echo "$blocks_json" | jq -r '[.blocks[] | select(.isActive == true)] | last | .projection.remainingMinutes // empty' 2>/dev/null)
    if [ -n "$rem_min" ]; then
      five_rem=$(awk "BEGIN {printf \"%.0f\", $rem_min/300*100}")
      five_seg="${YL}5h: ${five_rem}% rem${RS}"
    fi
    # 7d: sum all non-gap block tokens vs inferred limit (max seen block * 33.6 blocks/week)
    max_block=$(echo "$blocks_json" | jq '[.blocks[] | select(.isGap == false) | .totalTokens] | max // 0' 2>/dev/null)
    week_used=$(echo "$blocks_json" | jq '[.blocks[] | select(.isGap == false) | .totalTokens] | add // 0' 2>/dev/null)
    if [ -n "$max_block" ] && [ "$max_block" -gt 0 ] 2>/dev/null; then
      week_limit=$(awk "BEGIN {printf \"%.0f\", $max_block * 33.6}")
      seven_rem=$(awk "BEGIN {r=100-($week_used/$week_limit*100); if(r<0)r=0; printf \"%.0f\",r}")
      seven_seg="${YL}7d: ${seven_rem}% rem${RS}"
    fi
  fi
fi

# Session duration
dur_seg=""
if [ -n "$duration_ms" ] && [ "$duration_ms" != "null" ]; then
  total_s=$(( duration_ms / 1000 ))
  hrs=$(( total_s / 3600 ))
  mins=$(( (total_s % 3600) / 60 ))
  dur_seg="${DM}session${RS} ${hrs}h ${mins}m"
fi

# Project folder
folder_seg=""
if [ -n "$current_dir" ]; then
  folder=$(basename "$current_dir")
  folder_seg="${BL}${folder}${RS}"
fi

# Git branch
git_seg=""
if [ -n "$current_dir" ]; then
  branch=$(git -C "$current_dir" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ -n "$branch" ]; then
    git_seg="${CY}git:(${branch})${RS}"
  fi
fi

# Assemble
parts=("$ctx_segment" "$five_seg" "$seven_seg")
[ -n "$dur_seg"    ] && parts+=("$dur_seg")
[ -n "$folder_seg" ] && parts+=("$folder_seg")
[ -n "$git_seg"    ] && parts+=("$git_seg")

out=""
for part in "${parts[@]}"; do
  if [ -z "$out" ]; then
    out="$part"
  else
    out="${out}${PIPE}${part}"
  fi
done

printf "%b\n" "$out"
