#!/bin/bash
#
# Remove omarchy-session-restore: the command, the login hook, the menu row and
# the on/off flag. Saved sessions and your skip list are kept unless you pass
# --purge.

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

step "Removing the command and the on/off flag"
rm -f "$HOME/.local/bin/$NAME"
rm -f "$HOME/.local/state/omarchy/toggles/session-restore"

if (( purge )); then
  step "Deleting saved sessions and settings"
  rm -rf "${STATE_DIR:?}" "${CONFIG_DIR:?}/$NAME"
else
  echo "Kept your saved sessions ($STATE_DIR) and skip list ($CONFIG_DIR/$NAME). Use --purge to delete them."
fi
echo "Uninstalled."
