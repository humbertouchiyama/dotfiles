#!/bin/zsh
# Ghostty `initial-command` — runs only on the first surface of a Ghostty
# launch (i.e. the login-item start), never on manual new windows/tabs.
# Attaches this surface to the "default" herdr session, and opens one extra
# tab each (same window) for the "personal" and "idle" sessions (see open_session below).
#
# ABSOLUTE PATH IS REQUIRED. A login-item app inherits launchd's PATH
# (/usr/bin:/bin:/usr/sbin:/sbin) — no /opt/homebrew — and this script is
# non-interactive + non-login, so neither .zprofile (brew shellenv) nor .zshrc
# is sourced. Bare `herdr` resolves to "command not found" at boot.
HERDR=/opt/homebrew/bin/herdr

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
  local name="$1"
  osascript >/dev/null 2>&1 <<OSA
tell application "Ghostty"
  set cfg to new surface configuration
  set command of cfg to "/bin/zsh -c '$HERDR --session $name || exec /bin/zsh -l'"
  new tab in front window with configuration cfg
end tell
OSA
}
( sleep 3; open_session personal; sleep 1; open_session idle ) >/dev/null 2>&1 &
disown

"$HERDR" || fallback
