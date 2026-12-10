#!/bin/bash
input=$(cat)

# One jq call, one value per line. The rate limits are empty when not provided.
{
    read -r MODEL
    read -r DIR
    read -r COST
    read -r PCT
    read -r STYLE
    read -r LIMIT_5H
    read -r LIMIT_WEEK
} < <(jq -r '
    def pct: if . == null then "" else floor end;
    .model.display_name // "?",
    .workspace.current_dir // "?",
    .cost.total_cost_usd // 0,
    (.context_window.used_percentage // 0 | floor),
    (.output_style.name? // .output_style? // "" | tostring),
    (.rate_limits.five_hour.used_percentage | pct),
    (.rate_limits.seven_day.used_percentage | pct)
' <<< "$input")

# Git branch, plus *N when N files are not committed
BRANCH=$(git -C "$DIR" branch --show-current 2>/dev/null)
if [ -n "$BRANCH" ]; then
    CHANGED=$(git -C "$DIR" --no-optional-locks status --porcelain 2>/dev/null | wc -l | tr -d ' ')
    [ "$CHANGED" -gt 0 ] && BRANCH="${BRANCH}*${CHANGED}"
fi

# Worktree detection
WORKTREE=""
if [[ "$DIR" == *".claude/worktrees/"* ]]; then
    WORKTREE=$(echo "$DIR" | sed 's|.*\.claude/worktrees/||' | cut -d/ -f1)
fi

# Colors
G='\033[32m' Y='\033[33m' C='\033[36m' R='\033[31m' D='\033[2m' RST='\033[0m'

# Line 1: Model | Branch | Worktree
LINE1="${C}${MODEL}${RST}"
[ -n "$BRANCH" ] && LINE1="${LINE1}  ${G}${BRANCH}${RST}"
[ -n "$WORKTREE" ] && LINE1="${LINE1}  ${Y}wt:${WORKTREE}${RST}"
[ -n "$STYLE" ] && [ "$STYLE" != "null" ] && [ "$(echo "$STYLE" | tr A-Z a-z)" != "default" ] && LINE1="${LINE1}  ${D}style:${STYLE}${RST}"

# Line 2: Context bar (share of the auto-compact window) + rate limits + cost
FILLED=$((PCT / 5))
EMPTY=$((20 - FILLED))
BAR=""
[ "$FILLED" -gt 0 ] && printf -v FILL "%${FILLED}s" && BAR="${FILL// /=}"
[ "$EMPTY" -gt 0 ] && printf -v PAD "%${EMPTY}s" && BAR="${BAR}${PAD// /-}"

if [ "$PCT" -ge 90 ]; then BC="$R"
elif [ "$PCT" -ge 70 ]; then BC="$Y"
else BC="$G"; fi

COST_FMT=$(printf '$%.2f' "$COST")
DIR_DISPLAY="${DIR/#$HOME/~}"
LIMITS=""
[ -n "$LIMIT_5H" ] && LIMITS="${LIMITS} ${D}|${RST} 5h ${LIMIT_5H}%"
[ -n "$LIMIT_WEEK" ] && LIMITS="${LIMITS} ${D}|${RST} week ${LIMIT_WEEK}%"
LINE2="${BC}[${BAR}]${RST} ${PCT}%${LIMITS} ${D}|${RST} ${COST_FMT} ${D}|${RST} ${D}${DIR_DISPLAY}${RST}"

echo -e "$LINE1"
echo -e "$LINE2"
