#!/bin/zsh
# Ghostty `initial-command` — runs only on the first surface of a Ghostty
# launch (i.e. the login-item start), never on manual new windows/tabs.
# Reopens the herdr sessions that were open last time, one Ghostty tab each.
# A background watcher saves that list every 15s, so it survives a hard reset.
#   --save   save the list once
#   --watch  save it every 15s while Ghostty runs
#
# ABSOLUTE PATH IS REQUIRED. A login-item app inherits launchd's PATH
# (/usr/bin:/bin:/usr/sbin:/sbin) — no /opt/homebrew — and this script is
# non-interactive + non-login, so neither .zprofile (brew shellenv) nor .zshrc
# is sourced. Bare `herdr` resolves to "command not found" at boot.
HERDR=${HERDR:-/opt/homebrew/bin/herdr}
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/ghostty/open-sessions

# One session name per herdr client attached to a terminal, in tab (tty) order.
list_open() {
  ps -axww -o tty=,command= | sort -s -k1,1 | awk '
    $1 == "??" || $2 !~ /(^|\/)herdr$/ { next }
    NF == 2                                { name = "default" }
    NF == 4 && $3 == "--session"           { name = $4 }
    NF == 5 && $3 == "session" && $4 == "attach" { name = $5 }
    name != "" && !seen[name]++            { print name }
    { name = "" }
  '
}

# Never saves an empty list: during shutdown the tabs die before we do.
save_open() {
  local now="$(list_open)"
  [ -n "$now" ] || return 0
  mkdir -p "${STATE:h}" && print -r -- "$now" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
}

# pgrep -a: Ghostty is our ancestor, and macOS pgrep hides ancestors without it.
watch_open() {
  trap '' HUP
  while pgrep -axq ghostty; do save_open; sleep 15; done
}

case "$1" in
  --save)  save_open; exit ;;
  --watch) watch_open; exit ;;
esac

# Fail-safe. wait-after-command defaults to false, so if this script dies the
# surface closes and Ghostty can quit leaving no window — and initial-command
# runs on EVERY Ghostty start, so that would repeat on each relaunch. Always
# land in a usable shell instead.
fallback() { exec /bin/zsh -l }
[ -x "$HERDR" ] || fallback

# Opens one Ghostty tab attached to a named herdr session. Uses Ghostty's
# AppleScript "new tab" command. Runs in the background after a short wait
# so Ghostty finishes starting first. A failed herdr drops to a login shell.
open_session() {
  local name="$1" args=""
  [ "$name" = default ] || args=" --session $name"
  osascript >/dev/null 2>&1 <<OSA
tell application "Ghostty"
  set cfg to new surface configuration
  set command of cfg to "/bin/zsh -c '$HERDR$args || exec /bin/zsh -l'"
  new tab in front window with configuration cfg
end tell
OSA
}

# Read the saved list BEFORE the watcher can overwrite it. Names are checked
# because they end up inside a shell command.
setopt extended_glob
sessions=(${(M)${(f)"$(cat "$STATE" 2>/dev/null)"}:#[A-Za-z0-9_.-]##})
(( ${#sessions} )) || sessions=(default)

# This surface takes the first session; the rest get their own tab. The watcher
# starts late so it does not save a half-restored list.
(
  trap '' HUP
  sleep 3
  for name in ${sessions[2,-1]}; do open_session "$name"; sleep 1; done
  sleep 15
  watch_open
) >/dev/null 2>&1 &
disown

if [ "${sessions[1]}" = default ]; then
  "$HERDR" || fallback
else
  "$HERDR" --session "${sessions[1]}" || fallback
fi
