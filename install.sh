#!/bin/bash
#
# Install omarchy-session-restore for the current user. Safe to run again to
# upgrade: it only replaces the files it owns and the blocks it marked.
#
#   ./install.sh          copy the command into ~/.local/bin
#   ./install.sh --link   symlink it to this checkout instead (for development)

set -euo pipefail

NAME="omarchy-session-restore"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/$NAME"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/$NAME"
AUTOSTART="$CONFIG_DIR/hypr/autostart.lua"
MENU="$CONFIG_DIR/omarchy/extensions/omarchy-menu.jsonc"
BEGIN="-- >>> $NAME"
END="-- <<< $NAME"
MENU_BEGIN="// >>> $NAME"
MENU_END="// <<< $NAME"

link=0
for arg in "$@"; do
  case $arg in
    --link) link=1 ;;
    -h | --help) sed -n '3,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

step() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }

# --- checks ---------------------------------------------------------------
missing=()
for cmd in hyprctl jq socat omarchy-toggle uwsm-app; do
  command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if (( ${#missing[@]} )); then
  echo "Missing: ${missing[*]}" >&2
  echo "This needs Omarchy (Hyprland, uwsm) plus jq and socat. Install jq/socat with: omarchy pkg add jq socat" >&2
  exit 1
fi
[[ -f $AUTOSTART ]] || { echo "Not found: $AUTOSTART (is this an Omarchy 4 system with the Lua Hyprland config?)" >&2; exit 1; }

backup() { [[ -f $1 ]] && cp "$1" "$1.bak.$NAME.$(date +%s)"; }

# Remove a marked block (inclusive) from a file.
strip_block() {
  local file=$1 begin=$2 end=$3
  [[ -f $file ]] || return 0
  awk -v b="$begin" -v e="$end" '
    index($0, b) == 1 { skip = 1 }
    !skip { print }
    index($0, e) == 1 { skip = 0 }
  ' "$file" >"$file.tmp" && mv "$file.tmp" "$file"
}

# --- command ---------------------------------------------------------------
step "Installing $BIN"
mkdir -p "$BIN_DIR"
rm -f "$BIN"
if (( link )); then
  ln -s "$REPO_DIR/bin/$NAME" "$BIN"
else
  install -m 0755 "$REPO_DIR/bin/$NAME" "$BIN"
fi

# --- config ----------------------------------------------------------------
if [[ ! -f $CONFIG_DIR/$NAME/skip ]]; then
  step "Writing $CONFIG_DIR/$NAME/skip (apps never to reopen)"
  install -Dm 0644 "$REPO_DIR/share/skip" "$CONFIG_DIR/$NAME/skip"
fi

# --- login hook --------------------------------------------------------------
step "Adding the login hook to $AUTOSTART"
backup "$AUTOSTART"
strip_block "$AUTOSTART" "$BEGIN" "$END"
cat >>"$AUTOSTART" <<EOF
$BEGIN (added by install.sh; remove with uninstall.sh)
-- Reopens the apps from your last session, then keeps that session saved.
-- Turn it off with: omarchy toggle session-restore off
o.exec_on_start("$BIN start")
$END
EOF

# --- menu row ----------------------------------------------------------------
step "Adding \"Reopen Windows at Login\" to the Omarchy menu (Trigger > Toggle)"
mkdir -p "$(dirname "$MENU")"
[[ -f $MENU ]] || printf '{\n}\n' >"$MENU"
backup "$MENU"
strip_block "$MENU" "$MENU_BEGIN" "$MENU_END"
row=$(jq -cn --arg bin "$BIN" '{
  icon: "󰑓",
  label: "Reopen Windows at Login",
  description: "Reopen your apps on their workspaces after a restart",
  checked: "omarchy-toggle-enabled session-restore",
  action: ($bin + " toggle")
}')
# Insert before the object's closing brace (the last line that is just "}").
awk -v b="$MENU_BEGIN" -v e="$MENU_END" -v row="  \"trigger.toggle.session-restore\": $row," '
  { lines[NR] = $0 }
  END {
    for (i = NR; i > 0; i--) if (lines[i] ~ /^[[:space:]]*}[[:space:]]*$/) { last = i; break }
    for (i = 1; i <= NR; i++) {
      if (i == last) { print b; print row; print e }
      print lines[i]
    }
  }' "$MENU" >"$MENU.tmp" && mv "$MENU.tmp" "$MENU"

# --- default: on -------------------------------------------------------------
if [[ ! -d $STATE_DIR ]]; then
  step "Turning on reopening at login (first install)"
  omarchy-toggle session-restore on
  mkdir -p "$STATE_DIR"
fi

# --- start saving now, without waiting for the next login ---------------------
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  runtime="${XDG_RUNTIME_DIR:-/tmp}/$NAME"
  if [[ -f $runtime/watch.pid ]] && kill -0 "$(cat "$runtime/watch.pid")" 2>/dev/null; then
    kill "$(cat "$runtime/watch.pid")" 2>/dev/null || true
    sleep 0.5
  fi
  mkdir -p "$runtime"
  touch "$runtime/ready"
  "$BIN" save >/dev/null
  setsid -f "$BIN" watch >/dev/null 2>&1 </dev/null
  step "Watching your windows now"
else
  warn "not inside Hyprland; saving starts at your next login"
fi

hyprctl configerrors 2>/dev/null | grep -v '^$' | grep -iv 'no errors' && warn "Hyprland reports config errors; see above" || true

echo
"$BIN" status
echo
echo "Done. Restart whenever you like: your windows come back after you log in."
echo "Turn it off or on with: omarchy toggle session-restore   (or Omarchy menu > Trigger > Toggle)"
