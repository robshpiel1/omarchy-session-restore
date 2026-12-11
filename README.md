# omarchy-session-restore

Reopen your apps, on the workspaces you left them on, when you log back in to
[Omarchy](https://omarchy.org). It works like the Mac's **"Reopen windows when
logging back in"**: restart, log in, and your desktop is back the way it was.

- Remembers every window and its workspace while you work, quietly in the background
- Reopens them at login without making your screen jump around, then returns you to the workspace you were on
- Reopens terminals in the folder they were in, and web apps (X, iCloud, ...) as web apps
- Has an on/off switch, both in the Omarchy menu and on the command line
- Doesn't change anything Omarchy owns: it installs into your home folder and uninstalls cleanly

## Requirements

- Omarchy 4 (Hyprland with the Lua config in `~/.config/hypr/*.lua`)
- `jq` and `socat` (both ship with Omarchy; otherwise `omarchy pkg add jq socat`)

## Install

```bash
git clone https://github.com/robshpiel1/omarchy-session-restore.git
cd omarchy-session-restore
./install.sh
```

The installer:

1. copies `omarchy-session-restore` into `~/.local/bin`
2. adds one marked block to `~/.config/hypr/autostart.lua`, which runs it at login
3. adds a **Reopen Windows at Login** row to the Omarchy menu (**Trigger › Toggle**)
4. turns the feature **on** the first time it's installed
5. starts saving your windows right away, so you don't need to log out first

Every file it changes is backed up next to the original (`*.bak.omarchy-session-restore.<time>`).
Running `./install.sh` again upgrades the installed copy and leaves your on/off choice alone.

## Turning it on and off

| Where | How |
|---|---|
| Omarchy menu | **Trigger › Toggle › Reopen Windows at Login** (✓ when on) |
| Omarchy CLI | `omarchy toggle session-restore` (or `... on` / `... off`) |
| This tool | `omarchy-session-restore on`, `off` or `toggle` |

When it's off, your windows are still saved, so turning it back on takes
effect at the very next login.

## Commands

```text
omarchy-session-restore status            is it on, is it saving, when it last saved
omarchy-session-restore list              the windows it will reopen
omarchy-session-restore restore --dry-run the commands it would run to reopen them
omarchy-session-restore restore           reopen the saved session now (windows already open stay put)
omarchy-session-restore save              save right now
omarchy-session-restore history           older saved sessions; restore one with: restore <file>
```

## Never reopening an app

Add the app's window class to `~/.config/omarchy-session-restore/skip`, one
pattern per line. Find a class with `hyprctl clients | grep class`.

```text
^steam$
^brave-x\.com__-Default$          # just the X web app
workspace:^special:scratchpad$    # everything on a workspace
```

Built in, and always skipped: Omarchy shell surfaces, file pickers and other
portal dialogs, password prompts, screen-share pickers, the webcam overlay, and
the drop-down console.

## How it works

**Saving.** At login, `omarchy-session-restore start` launches a small watcher
that listens to Hyprland's window events (open, close, move, float, fullscreen).
A few seconds after things settle, and once a minute regardless, it writes
`~/.local/state/omarchy-session-restore/session.json`. For each window this
holds the class, title, workspace, and the command that reopens it:

| Window | Reopened with |
|---|---|
| Terminal (foot, Alacritty, kitty, Ghostty, WezTerm) | the same terminal, in the folder its shell was in |
| Chromium-family web app (`brave-x.com__-Default`) | `omarchy-launch-webapp https://x.com/` |
| Browser window | `omarchy-launch-browser` |
| App with a desktop entry | `uwsm-app -- <entry>.desktop` |
| Anything else | its original command line, through `uwsm-app` |

When a session ends, every app closes before the machine goes down. The watcher
doesn't record that: it stops saving once a logout, reboot or shutdown has
started (from Omarchy's own `omarchy-system` or from systemd). It also doesn't
save while the login restore is still running. The previous 20 saved sessions
are kept in `history/` in case you need one back.

**Restoring.** At login (if it's on), it waits for the desktop and Omarchy's
background browser to start. It then launches each app once and matches the
windows that appear to the saved ones, working out each new window's launch
command the same way a save does. Each window is moved, without following it,
to its saved workspace. If an app still has saved windows left (two terminals
in the same folder, say), it's launched again. Apps that reopen several windows
on their own, like VS Code, get each window placed. Finally, you're returned to
the workspace you were on.

## Limits

This brings back *apps and where they were*. What's inside them is up to each
app, just as on the Mac:

- **Browser tabs:** Omarchy keeps the browser running in the background, so a
  restored browser window opens a new tab. Web apps come back as they were.
- **VS Code, Slack and most Electron apps** reopen their own folders, channels
  and documents.
- **Terminals** reopen in the right folder, but whatever was running inside them
  (an SSH session, an editor) doesn't restart.
- Windows return to the right workspace, but the order of tiled windows within
  a workspace may differ, and floating size and position aren't restored yet.

## Files

| Path | What |
|---|---|
| `~/.local/bin/omarchy-session-restore` | the command |
| `~/.local/state/omarchy-session-restore/session.json` | the last saved session |
| `~/.local/state/omarchy-session-restore/history/` | older sessions |
| `~/.local/state/omarchy-session-restore/log` | what it did at each login |
| `~/.config/omarchy-session-restore/skip` | apps never to reopen |
| `~/.local/state/omarchy/toggles/session-restore` | present when it's on |

## Uninstall

```bash
./uninstall.sh            # keeps saved sessions and your skip list
./uninstall.sh --purge    # removes those too
```

## Development

```bash
./install.sh --link   # symlink ~/.local/bin to this checkout, so edits apply at once
tests/run.sh          # unit tests plus an install/uninstall round trip in a scratch home
```

The tests don't need Hyprland, and CI runs them together with ShellCheck.
For a live check, `restore --dry-run` shows what would be launched, and
`restore <file>` replays a hand-written session without touching windows
that are already open.

## License

[MIT](LICENSE)
