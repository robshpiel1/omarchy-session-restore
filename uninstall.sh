#!/bin/bash
#
# Remove the install-script version of omarchy-session-restore: the command,
# the login hook and the menu row. Saved sessions, your skip list and the on/off
# setting are kept (so switching to the plugin carries on where this left off)
# unless you pass --purge.

set -euo pipefail

NAME="omarchy-session-restore"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/$NAME"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}/$NAME"
AUTOSTART="$CONFIG_DIR/hypr/autostart.lua"
MENU="$CONFIG_DIR/omarchy/extensions/omarchy-menu.jsonc"

purge=0
[[ ${1:-} == --purge ]] && purge=1

step() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }

strip_block() {
  local file=$1 begin=$2 end=$3
  [[ -f $file ]] && grep -qF -- "$begin" "$file" || return 0
  cp "$file" "$file.bak.$NAME.$(date +%s)"
  awk -v b="$begin" -v e="$end" '
    index($0, b) == 1 { skip = 1 }
    !skip { print }
    index($0, e) == 1 { skip = 0 }
  ' "$file" >"$file.tmp" && mv "$file.tmp" "$file"
}

if [[ -f $RUNTIME_DIR/watch.pid ]]; then
  step "Stopping the watcher"
  kill "$(cat "$RUNTIME_DIR/watch.pid")" 2>/dev/null || true
fi
rm -rf "$RUNTIME_DIR"

step "Removing the login hook and menu row"
strip_block "$AUTOSTART" "-- >>> $NAME" "-- <<< $NAME"
strip_block "$MENU" "// >>> $NAME" "// <<< $NAME"

step "Removing the command"
rm -f "$HOME/.local/bin/$NAME"

if (( purge )); then
  step "Deleting saved sessions, settings and the on/off setting"
  rm -rf "${STATE_DIR:?}" "${CONFIG_DIR:?}/$NAME"
  rm -f "$HOME/.local/state/omarchy/toggles/session-restore"
else
  echo "Kept your saved sessions ($STATE_DIR), skip list ($CONFIG_DIR/$NAME) and on/off setting,"
  echo "so switching to the plugin picks up where this left off. Use --purge to delete them."
fi
echo "Uninstalled."
