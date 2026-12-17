#!/bin/bash
#
# Tests that run anywhere (no Hyprland needed): the pure helpers, and an
# install / reinstall / uninstall round trip in a throwaway home directory.

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pass=0 fail=0

check() {
  local desc=$1; shift
  if "$@"; then
    pass=$((pass + 1)); printf '  \033[32mok\033[0m   %s\n' "$desc"
  else
    fail=$((fail + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$desc"
  fi
}
not() { ! "$@"; }
matches() { [[ $1 =~ $2 ]]; }
eq() { [[ $1 == "$2" ]] || { printf '       expected: %s\n       got:      %s\n' "$2" "$1"; return 1; }; }

SANDBOX=$(mktemp -d)
# Keep every command away from the real config: tests that pass HOME alone
# would otherwise still follow XDG_CONFIG_HOME and friends to the real files.
export XDG_CONFIG_HOME=$SANDBOX/xdg/config XDG_STATE_HOME=$SANDBOX/xdg/state XDG_DATA_HOME=$SANDBOX/xdg/data XDG_DATA_DIRS=$SANDBOX/xdg/none
trap 'rm -rf "$SANDBOX"' EXIT

echo "helpers"
(
  export HOME=$SANDBOX/unit XDG_CONFIG_HOME=$SANDBOX/unit/.config XDG_STATE_HOME=$SANDBOX/unit/.local/state
  # shellcheck source=../bin/omarchy-session-restore
  source "$REPO/bin/omarchy-session-restore"

  check "web app class decodes to its URL" eq "$(webapp_url 'x.com__')" "https://x.com/"
  check "web app path segments decode" eq "$(webapp_url 'app.slack.com__client')" "https://app.slack.com/client"
  check "installed PWA ids are not URLs" not webapp_url abcdefghijklmnopabcdefghijklmnop
  [[ 'brave-icloud.com__-Default' =~ $WEBAPP_CLASS ]]
  check "web app class pattern captures the host" eq "${BASH_REMATCH[2]}" "icloud.com__"
  check "terminal classes are recognised" matches Alacritty "$TERMINAL_CLASSES"
  check "browser classes are recognised" matches brave-browser "$BROWSER_CLASSES"

  mkdir -p "$XDG_CONFIG_HOME/omarchy-session-restore"
  printf '%s\n' '# comment' '^steam$   # trailing comment' '' 'workspace:^7$' >"$XDG_CONFIG_HOME/omarchy-session-restore/skip"
  load_skips
  check "built-in skip: shell surfaces" should_skip org.quickshell 1
  check "built-in skip: drop-down console" should_skip foot special:qconsole
  check "user skip by class" should_skip steam 1
  check "user skip by workspace" should_skip foot 7
  check "ordinary windows are kept" not should_skip slack 2

  # Programs running in a terminal: stand-in processes with the right names.
  spawn() { bash -c "$1" >/dev/null 2>&1 & sleep 0.2; echo $!; }
  join() { tr '\0\n' '  ' | sed 's/ *$//'; }
  tool=$SANDBOX/unit/mytool; printf '#!/bin/sh\n' >"$tool"; chmod +x "$tool"
  p=$(spawn 'exec -a htop sleep 30');                 check "a TUI runs again" eq "$(terminal_command "$p" | join)" "htop 30"; kill "$p" 2>/dev/null
  p=$(spawn 'exec -a claude sleep 30');               check "Claude Code continues its conversation" eq "$(terminal_command "$p" | join)" "claude --continue"; kill "$p" 2>/dev/null
  p=$(spawn 'exec -a sudo sleep 30');                 check "sudo never runs again" eq "$(terminal_command "$p")" ""; kill "$p" 2>/dev/null
  p=$(spawn 'exec -a git sleep 30');                  check "git never runs again" eq "$(terminal_command "$p")" ""; kill "$p" 2>/dev/null
  p=$(spawn "exec -a python3 tail $tool -f");         check "an interpreter runs the script itself" eq "$(terminal_command "$p" | join)" "$tool -f"; kill "$p" 2>/dev/null
  p=$(spawn 'exec -a bash sleep 30');                 check "a nested shell is just a prompt" eq "$(terminal_command "$p" | head -c 4)" "bash"; kill "$p" 2>/dev/null
  p=$(spawn 'sleep 30 | (exec -a "/opt/App --flag --other" cat)'); c=$(pgrep -P "$p" -x cat)
  check "a one-string command line is split" eq "$(proc_argv "$c" | tr '\0' '\n' | tail -n 2 | join)" "--flag --other"; pkill -P "$p"; kill "$p" 2>/dev/null
  nul() { tr '\0' ' ' | sed 's/ $//'; }
  # A launcher (like hermes) that execs "python3 -I -c '<multi-line code>' args":
  # bash recorded the typed command in "_", so that is what comes back.
  code=$'import time\ntime.sleep(30)'
  p=$(spawn "exec env _=$tool python3 -I -c '$code' --profile work")
  check "a launcher running inline code comes back as the typed command" eq "$(terminal_command "$p" | nul)" "$tool --profile work"; kill "$p" 2>/dev/null
  p=$(spawn "exec env _=/nonexistent python3 -I -c '$code'")
  check "inline code with no typed command is not run again" eq "$(terminal_command "$p")" ""; kill "$p" 2>/dev/null
  p=$(spawn "exec -a vim python3 -c 'import time; time.sleep(30)' $'two\nlines'")
  check "(a live process with a multi-line argument)" kill -0 "$p"
  check "multi-line arguments are never run again" eq "$(terminal_command "$p")" ""; kill "$p" 2>/dev/null
  printf '%s\n' 'command:^btop$' >>"$XDG_CONFIG_HOME/omarchy-session-restore/skip"; load_skips
  p=$(spawn 'exec -a btop sleep 30');                 check "user skip by command" eq "$(terminal_command "$p")" ""; kill "$p" 2>/dev/null

  # Launchers.
  export XDG_DATA_HOME=$SANDBOX/unit/.local/share XDG_DATA_DIRS=$SANDBOX/unit/none
  mkdir -p "$XDG_DATA_HOME/applications"
  printf '[Desktop Entry]\nName=iCloud\nExec=omarchy-launch-webapp "https://icloud.com"\n' >"$XDG_DATA_HOME/applications/iCloud.desktop"
  printf '[Desktop Entry]\nName=Hermes\nExec=hermes-desktop %%U\nStartupWMClass=Hermes\n' >"$XDG_DATA_HOME/applications/hermes-desktop.desktop"
  check "web app URL comes from its launcher" eq "$(webapp_url 'icloud.com__')" "https://icloud.com"
  check "reverse-DNS class finds its launcher" eq "$(desktop_entry_for_class com.nousresearch.hermes)" "hermes-desktop.desktop"
  check "unknown apps have no launcher" not desktop_entry_for_class com.example.nothing
  exit $((fail > 0))
) || fail=$((fail + 1))

echo "plugin"
(
  m=$REPO/manifest.json
  check "manifest is valid JSON" jq -e . "$m"
  check "manifest schemaVersion is 1" eq "$(jq -r .schemaVersion "$m")" "1"
  check "manifest id is not in the omarchy namespace" not matches "$(jq -r .id "$m")" '^omarchy\.'
  check "manifest has what the marketplace requires" jq -e '.name and .version and .author and .description and (.kinds | index("service"))' "$m"
  check "service entry point exists" test -f "$REPO/$(jq -r .entryPoints.service "$m")"
  check "plugin and script versions match" eq "$(jq -r .version "$m")" "$(sed -n 's/^VERSION="\(.*\)"/\1/p' "$REPO/bin/omarchy-session-restore")"
  check "README and LICENSE at the root" test -f "$REPO/README.md" -a -f "$REPO/LICENSE"
  check "no symlinks in the plugin" eq "$(find "$REPO" -path "$REPO/.git" -prune -o -type l -print | head -n1)" ""
  check "bundled script is executable" test -x "$REPO/bin/omarchy-session-restore"

  export HOME=$SANDBOX/plug XDG_STATE_HOME=$SANDBOX/plug/.local/state
  # shellcheck source=../bin/omarchy-session-restore
  source "$REPO/bin/omarchy-session-restore"
  RUNTIME_DIR=$SANDBOX/plug/run; mkdir -p "$RUNTIME_DIR"
  sleep 30 & w=$!; echo "$w" >"$RUNTIME_DIR/watch.pid"
  check "status sees the watcher" eq "$(watcher_pid)" "$w"
  cmd_stop; sleep 0.2
  check "stop ends the watcher" not kill -0 "$w" 2>/dev/null
  check "stop with nothing running is fine" cmd_stop
  exit $((fail > 0))
) || fail=$((fail + 1))

echo "install / uninstall"
(
  H=$SANDBOX/home
  mkdir -p "$H/.config/hypr" "$H/.config/omarchy/extensions" "$SANDBOX/stubs"
  printf -- '-- Extra autostart processes.\n' >"$H/.config/hypr/autostart.lua"
  printf '{\n  // comments\n}\n' >"$H/.config/omarchy/extensions/omarchy-menu.jsonc"
  for stub in hyprctl socat uwsm-app; do printf '#!/bin/sh\nexit 0\n' >"$SANDBOX/stubs/$stub"; done
  cat >"$SANDBOX/stubs/omarchy-toggle" <<'EOF'
#!/bin/sh
f="$HOME/.local/state/omarchy/toggles/$1"; mkdir -p "$(dirname "$f")"
case ${2:-toggle} in
  on) touch "$f" ;;
  off) rm -f "$f" ;;
  toggle) if [ -f "$f" ]; then rm -f "$f"; else touch "$f"; fi ;;
esac
EOF
  printf '#!/bin/sh\n[ -f "$HOME/.local/state/omarchy/toggles/$1" ]\n' >"$SANDBOX/stubs/omarchy-toggle-enabled"
  printf '#!/bin/sh\nexit 0\n' >"$SANDBOX/stubs/omarchy-notification-send"
  chmod +x "$SANDBOX/stubs/"*
  run() { env -i HOME="$H" PATH="$SANDBOX/stubs:/usr/bin:/bin" "$@" >/dev/null 2>&1; }

  run "$REPO/install.sh"; check "install succeeds" test $? -eq 0
  check "command installed" test -x "$H/.local/bin/omarchy-session-restore"
  check "login hook added" grep -q 'omarchy-session-restore start' "$H/.config/hypr/autostart.lua"
  check "on by default" test -f "$H/.local/state/omarchy/toggles/session-restore"
  check "skip list written" test -f "$H/.config/omarchy-session-restore/skip"
  check "menu row added" grep -q '"trigger.toggle.session-restore"' "$H/.config/omarchy/extensions/omarchy-menu.jsonc"
  check "menu still ends with its closing brace" eq "$(tail -n1 "$H/.config/omarchy/extensions/omarchy-menu.jsonc")" "}"
  row=$(sed -n 's/^  "trigger.toggle.session-restore": \(.*\),$/\1/p' "$H/.config/omarchy/extensions/omarchy-menu.jsonc")
  check "menu row is valid JSON" jq -e . <<<"$row"
  check "menu row works without the installed command" not grep -q "/.local/bin/" <<<"$row"
  check "menu row uses Omarchy's toggle" eq "$(jq -r .checked <<<"$row")" "omarchy-toggle-enabled session-restore"
  # The action as the menu runs it, with the stubbed toggle: turns it off, then on.
  check "menu action toggles off" bash -c "PATH='$SANDBOX/stubs':\$PATH HOME='$H' bash -c \"\$(jq -r .action <<<'$row')\"; test ! -f '$H/.local/state/omarchy/toggles/session-restore'"
  check "menu action toggles on" bash -c "PATH='$SANDBOX/stubs':\$PATH HOME='$H' bash -c \"\$(jq -r .action <<<'$row')\"; test -f '$H/.local/state/omarchy/toggles/session-restore'"

  run "$H/.local/bin/omarchy-session-restore" off
  run "$REPO/install.sh"
  check "reinstall adds the hook only once" eq "$(grep -c 'omarchy-session-restore start' "$H/.config/hypr/autostart.lua")" 1
  check "reinstall adds the menu row only once" eq "$(grep -c 'trigger.toggle.session-restore' "$H/.config/omarchy/extensions/omarchy-menu.jsonc")" 1
  check "reinstall keeps it off when turned off" test ! -f "$H/.local/state/omarchy/toggles/session-restore"

  run "$H/.local/bin/omarchy-session-restore" on
  run "$REPO/uninstall.sh"; check "uninstall succeeds" test $? -eq 0
  check "uninstall keeps the on/off setting" test -f "$H/.local/state/omarchy/toggles/session-restore"
  check "login hook removed" not grep -q omarchy-session-restore "$H/.config/hypr/autostart.lua"
  check "autostart.lua otherwise untouched" eq "$(cat "$H/.config/hypr/autostart.lua")" "-- Extra autostart processes."
  check "menu row removed" not grep -q session-restore "$H/.config/omarchy/extensions/omarchy-menu.jsonc"
  check "command removed" test ! -e "$H/.local/bin/omarchy-session-restore"
  run "$REPO/uninstall.sh" --purge
  check "uninstall --purge removes the on/off setting" test ! -f "$H/.local/state/omarchy/toggles/session-restore"

  # The plugin way: the bundled command adds and removes the same menu row.
  run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu add
  run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu add
  check "menu add (plugin) adds the row once" eq "$(grep -c 'trigger.toggle.session-restore' "$H/.config/omarchy/extensions/omarchy-menu.jsonc")" 1
  run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu remove
  check "menu remove takes it out" not grep -q session-restore "$H/.config/omarchy/extensions/omarchy-menu.jsonc"

  # A menu whose last entry has no comma after it (valid JSON, and how most
  # people's files look). The row must not leave the file unreadable: one
  # missing comma and Omarchy ignores every entry in it.
  M="$H/.config/omarchy/extensions/omarchy-menu.jsonc"
  printf '{\n  "style.lockscreen": {"label":"Lock Screen","action":"true"}\n  // the end\n\n}\n' >"$M"
  run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu add
  # Read it the way Omarchy's menu does: drop comment-only lines and commas
  # before a closing brace, then parse.
  reads() { sed -E '/^[[:space:]]*\/\//d' "$M" | perl -0pe 's/,(\s*[}\]])/$1/g' | jq -e "$1" >/dev/null; }
  check "after menu add, the menu still reads as JSON" reads 'type == "object"'
  check "after menu add, the other entries are kept" reads '."style.lockscreen".label == "Lock Screen"'
  check "after menu add, the row is there" reads '."trigger.toggle.session-restore".label == "Reopen Windows"'
  run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu remove
  check "after menu remove, the menu still reads as JSON" reads '."style.lockscreen".label == "Lock Screen"'
  # The first-run tip offers the menu switch when it isn't there yet, and its
  # button runs "menu add".
  printf '{\n}\n' >"$M"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/tip"\n' "$SANDBOX" >"$SANDBOX/stubs/omarchy-notification-send"
  run env HOME="$H" bash -c "source '$REPO/bin/omarchy-session-restore'; first_run_tip"
  check "first run offers the menu switch" grep -qx "Add switch to menu" "$SANDBOX/tip"
  check "the offer's button runs menu add" eq "$(tail -n 2 "$SANDBOX/tip" | paste -sd' ')" "menu add"
  run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu add
  run env HOME="$H" bash -c "source '$REPO/bin/omarchy-session-restore'; first_run_tip"
  check "with the switch already there, it says where it is" grep -q "Trigger › Toggle › Reopen Windows" "$SANDBOX/tip"
  printf '#!/bin/sh\nexit 0\n' >"$SANDBOX/stubs/omarchy-notification-send"

  # A file that is already broken is left alone, not made worse.
  printf '{\n  "a": {"label":"A"}\n  "b": {"label":"B"}\n}\n' >"$M"; cp "$M" "$SANDBOX/broken"
  check "menu add refuses a menu file that is not JSON" not run env HOME="$H" "$REPO/bin/omarchy-session-restore" menu add
  check "and leaves it as it was" cmp -s "$M" "$SANDBOX/broken"
  exit $((fail > 0))
) || fail=$((fail + 1))

echo
if (( fail )); then echo "FAILED"; exit 1; fi
echo "all tests passed"
