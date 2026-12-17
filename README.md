# omarchy-session-restore

Reopen your apps, on the workspaces you left them on, when you log back in to
[Omarchy](https://omarchy.org). It works like the Mac's **"Reopen windows when
logging back in"**: restart, log in, and your desktop is back the way it was.

<img src="docs/menu-toggle.png" alt="The Omarchy menu's Trigger › Toggle list, with a Reopen Windows row checked" width="302" align="right">

- Remembers every window and its workspace while you work, quietly in the background
- Reopens each window straight onto its own workspace, in its old place in the layout, with nothing moving around on screen, then returns you to the workspace you were on
- Brings back what was running in your terminals (btop, htop, Claude Code, ...) in the folder it was running in
- Reopens web apps (X, iCloud, ...) as web apps, and the browser with its tabs (see [Browser tabs](#browser-tabs))
- Has an on/off switch, both in the Omarchy menu and on the command line
- Doesn't change anything Omarchy owns: it installs into your home folder and uninstalls cleanly

## Requirements

- Omarchy 4 (Hyprland with the Lua config in `~/.config/hypr/*.lua`)
- `jq` and `socat` (both ship with Omarchy; otherwise `omarchy pkg add jq socat`)

## Install

Pick **one** of the two ways. Don't use both. To switch from the install
script to the plugin, see [Switching to the plugin](#switching-from-the-install-script-to-the-plugin).

### As an Omarchy plugin (recommended)

```bash
omarchy plugin add https://github.com/robshpiel1/omarchy-session-restore.git --enable
```

That's all. The plugin runs as a background service inside the Omarchy shell,
and it starts saving your windows right away. The first time it runs, it turns
reopening at login **on**.

#### Add the on/off switch to the Omarchy menu

Right after installing, a notification offers to add a **Reopen Windows**
switch to the Omarchy menu: click **Add switch to menu**. If you missed it,
run:

```bash
~/.config/omarchy/plugins/io.github.robshpiel1.session-restore/bin/omarchy-session-restore menu add
```

Then open the Omarchy menu (<kbd>Super</kbd> + <kbd>Space</kbd>)
and go to **Trigger › Toggle**. **Reopen Windows** shows a ✓ while it's on;
pick it to switch. Or go straight there with `omarchy menu summon trigger.toggle`.

This is the only config file the plugin ever changes. It adds one marked entry
to `~/.config/omarchy/extensions/omarchy-menu.jsonc` and backs the file up first.
`menu remove` takes it out again. Plugins can't add rows to the menu themselves,
which is why this is a separate step.

Omarchy warns that plugins run unsandboxed. This one runs only its bundled
script, `bin/omarchy-session-restore`, which you can read in full. See
[What it runs and writes](#what-it-runs-and-writes).

### With the install script

For anyone who'd rather not use the plugin system:

```bash
git clone https://github.com/robshpiel1/omarchy-session-restore.git
cd omarchy-session-restore
./install.sh
```

The installer:

1. copies `omarchy-session-restore` into `~/.local/bin`
2. adds one marked block to `~/.config/hypr/autostart.lua`, which runs it at login
3. adds a **Reopen Windows** switch to the Omarchy menu (**Trigger › Toggle**)
4. turns the feature **on** the first time it's installed
5. starts saving your windows right away, so you don't need to log out first

Every file it changes is backed up next to the original (`*.bak.omarchy-session-restore.<time>`).
Running `./install.sh` again upgrades the installed copy and leaves your on/off choice alone.

## Turning it on and off

| Where | How |
|---|---|
| Omarchy menu | **Trigger › Toggle › Reopen Windows** (✓ when on). Added by the install script, or for the plugin by `menu add` ([above](#add-the-onoff-switch-to-the-omarchy-menu)) |
| Omarchy CLI | `omarchy toggle session-restore` (or `... on` / `... off`) |
| This tool | `omarchy-session-restore on`, `off` or `toggle` (as a plugin: `~/.config/omarchy/plugins/io.github.robshpiel1.session-restore/bin/omarchy-session-restore`) |

When it's off, your windows are still saved, so turning it back on takes
effect at the very next login.

## Commands

Installed as a plugin, the command lives in the plugin's folder, not on your
`PATH`. To type it by name, link it into `~/.local/bin` once. The link keeps
pointing at the current version when the plugin updates:

```bash
ln -s ~/.config/omarchy/plugins/io.github.robshpiel1.session-restore/bin/omarchy-session-restore ~/.local/bin/
```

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
command:^ssh$                     # reopen the terminal, but don't reconnect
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
| Terminal (foot, Alacritty, kitty, Ghostty, WezTerm) | the same terminal, in the same folder, running the program that was running in it (see below) |
| Chromium-family web app (`brave-x.com__-Default`) | `omarchy-launch-webapp https://x.com/` |
| Browser window | `omarchy-launch-browser` |
| App with a launcher (desktop entry) | `uwsm-app -- <entry>.desktop` |
| Anything else | its original command line, through `uwsm-app` |

When a session ends, every app closes before the machine goes down. The watcher
doesn't record that: it stops saving once a logout, reboot or shutdown has
started (from Omarchy's own `omarchy-system` or from systemd). It also doesn't
save while the login restore is still running. The previous 20 saved sessions
are kept in `history/` in case you need one back.

**Restoring.** At login (if it's on), it waits for the desktop and Omarchy's
background browser to start, then opens every window **directly on its saved
workspace**, in the background: nothing opens on the screen you're looking at
and then moves. Apps it starts itself carry a Hyprland launch rule naming their
workspace. Apps that hand the launch to a process that's already running (the
browser, Slack, VS Code) get a temporary window rule for their class instead,
removed as soon as their window appears.

On each workspace, windows open one at a time in the order they were saved
(left to right, top to bottom), so the tiling layout puts each one back where
it was: left half, top right, bottom right. Hyprland's tiling splits the window
under the mouse pointer to make room, so just before each window opens the
pointer is placed over where that window used to be; it goes back to where
you left it when the restore is done. Different workspaces fill in at the
same time. An app that doesn't show a window within 30 seconds is reported in
the "Session restored" notification and isn't tried again. Web apps and the
browser wait for the network first, so they don't open to a blank page.
Finally, you're returned to the workspace you were on.

### Programs running in terminals

When it saves a terminal, it also records the program the terminal's shell was
running and that program's folder. At login it reopens the terminal running
that program inside your normal interactive shell, and when you quit the
program you're back at a prompt, as before.

- `claude` comes back as `claude --continue`, which picks up the conversation
  you had in that folder.
- A script started through an interpreter (`python3 /path/to/tool`) comes back
  as the script itself.
- A command whose launcher hands over to an interpreter running inline code
  (`hermes` runs `python3 -I -c '<code>'`) comes back as the command you
  typed, with its arguments. Bash records that for every program it starts.
  If it can't be found, the terminal reopens at a prompt instead.
- Commands that change the system or your files, or ask for a password, are
  never run again by themselves: `sudo`, `su`, `rm`, `mv`, `cp`, `dd`,
  `rsync`, package managers (`pacman`, `yay`, `npm`, `pip`, `cargo`, ...),
  build tools (`make`, ...), `git`, `docker`, `systemctl`, power commands,
  and `omarchy` commands. Their terminal still reopens in the same folder.
  Add your own with a `command:` line in the skip list (below).

## Limits

This brings back *apps and where they were*. What's inside them is up to each
app, just as on the Mac:

- **Browser tabs:** see [Browser tabs](#browser-tabs) below. Web apps come back
  as they were.
- **VS Code, Slack and most Electron apps** reopen their own folders, channels
  and documents.
- **Terminal programs** start again, but fresh: an editor reopens without its
  unsaved changes, and `htop` starts from its first screen.
- Tiled windows come back in their saved order, which rebuilds the usual
  layouts. Split sizes you dragged by hand, and the size and position of
  floating windows, aren't restored yet.

### Browser tabs

Omarchy keeps your browser running hidden in the background so it opens
instantly. Brave, Chrome and Chromium bring your tabs back when that hidden
browser opens its first window, **but only if the browser's own setting asks
for it**. Turn it on once:

- **Brave:** Settings › Get started › *On startup* › **Continue where you left off**
- **Chrome / Chromium:** Settings › On startup › **Continue where you left off**

With it on, the restored browser window comes back with the tabs you had open.

## Files

| Path | What |
|---|---|
| `~/.local/bin/omarchy-session-restore` | the command (install-script version) |
| `~/.config/omarchy/plugins/io.github.robshpiel1.session-restore/` | the plugin (plugin version) |
| `~/.local/state/omarchy-session-restore/session.json` | the last saved session |
| `~/.local/state/omarchy-session-restore/history/` | older sessions |
| `~/.local/state/omarchy-session-restore/log` | what it did at each login |
| `~/.config/omarchy-session-restore/skip` | apps never to reopen |
| `~/.local/state/omarchy/toggles/session-restore` | present when it's on |

## Uninstall

**Plugin:**

```bash
omarchy plugin remove io.github.robshpiel1.session-restore
```

Removing or disabling the plugin stops the background saver. To also forget
the on/off setting and saved sessions:

```bash
rm -f ~/.local/state/omarchy/toggles/session-restore
rm -rf ~/.local/state/omarchy-session-restore ~/.config/omarchy-session-restore
```

If you added the menu row, remove it first:
`~/.config/omarchy/plugins/io.github.robshpiel1.session-restore/bin/omarchy-session-restore menu remove`.

**Install script:**

```bash
./uninstall.sh            # keeps saved sessions, your skip list and the on/off setting
./uninstall.sh --purge    # removes those too
```

### Switching from the install script to the plugin

Your saved sessions, skip list and on/off setting carry over:

```bash
cd omarchy-session-restore && ./uninstall.sh
omarchy plugin add https://github.com/robshpiel1/omarchy-session-restore.git --enable
~/.config/omarchy/plugins/io.github.robshpiel1.session-restore/bin/omarchy-session-restore menu add
```

The last line puts the menu row back. The install script's row is removed by
`uninstall.sh`, because it called the command that `uninstall.sh` deletes.

## What it runs and writes

So you know exactly what you're installing:

- **At login:** if reopening is on, it launches the apps from your last
  session with `uwsm-app`, `omarchy-launch-browser` and
  `omarchy-launch-webapp`, and the programs that were running in your
  terminals (with the exceptions listed under
  [Programs running in terminals](#programs-running-in-terminals)). It adds
  temporary Hyprland window rules, and briefly moves the mouse pointer, to
  place windows. Both are undone when the restore finishes.
- **While you work:** a small watcher (`bash` plus `socat`) listens to
  Hyprland's window events and saves the session. It doesn't use the network.
- **Never:** `sudo` or any other privileges, network requests (the only network
  check is a local `ip route` lookup before opening web apps), or changes to
  files outside the paths listed under [Files](#files).
- **Needs:** Omarchy 4, `jq` and `socat` (both ship with Omarchy).

## Development

```bash
./install.sh --link   # symlink ~/.local/bin to this checkout, so edits apply at once
tests/run.sh          # unit tests plus an install/uninstall round trip in a scratch home
omarchy plugin validate .                                  # the plugin manifest and layout
/usr/lib/qt6/bin/qmllint -I "$OMARCHY_PATH/shell" Service.qml
```

The plugin is `manifest.json` plus `Service.qml`, a thin service that runs
`bin/omarchy-session-restore start` when the shell starts and `stop` when the
plugin is disabled. The script restores only once per login, so restarting
the shell doesn't reopen anything.

The tests don't need Hyprland, and CI runs them together with ShellCheck.
For a live check, `restore --dry-run` shows what would be launched, and
`restore <file>` replays a hand-written session without touching windows
that are already open.

## License

[MIT](LICENSE)
