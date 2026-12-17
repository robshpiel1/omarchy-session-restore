# Changelog

## 0.3.3

- Fixed: `menu add` (and the install script) could leave the Omarchy menu
  file unreadable. When the last entry in the file had no comma after it, the
  new row went in after it without one, and Omarchy then ignored every entry
  in the file, including the new row. The comma is now added. The file is
  checked the way Omarchy reads it after every change, and left as it was if
  it doesn't read.
- The menu row is now just **Reopen Windows**. The longer label was cut off,
  hiding its ✓.
- On its first run, the plugin sends a notification with an **Add switch to
  menu** button.
- README: how to add and use the menu switch, with a screenshot.
- Tests: the tests no longer follow `XDG_CONFIG_HOME` and friends to the real
  config of whoever runs them.

## 0.3.2

- Fixed: a terminal running `hermes` reopened at a prompt. Its launcher runs
  `python3 -I -c '<multi-line code>'`, and the code's line breaks split the
  saved command apart. Commands whose launcher runs inline code now come back
  as the command that was typed (bash records it for every program it starts).
  Command lines are now passed around NUL-separated, so arguments with line
  breaks stay whole, and a command line that holds code or other multi-line
  text is never run again.

## 0.3.1

- `omarchy-session-restore menu add|remove` adds or removes the
  "Reopen Windows at Login" row in the Omarchy menu, so plugin users get the
  same on/off row as the install script. The row now calls Omarchy's own
  toggle commands, so it works however the tool was installed.
- Fixed: the menu row's quotes were stripped as it was written to the menu file
- `uninstall.sh` keeps the on/off setting (like saved sessions) unless
  `--purge`, so switching to the plugin leaves reopening on
- README: switching from the install script to the plugin
- `start` only restores within the first 5 minutes of a session, so adding or
  enabling the plugin while your apps are open just starts saving instead of
  opening everything a second time

## 0.3.0

- Now an Omarchy plugin: `omarchy plugin add <repo> --enable` installs it as a
  background service in the Omarchy shell, with no config files changed. The
  install script still works, for anyone who prefers it.
- `start` restores only once per login, so a shell restart doesn't reopen
  everything, and two starts at once (plugin plus install script) wait for
  each other instead of racing
- New `stop` command (used when the plugin is disabled or removed)
- Reopening at login is turned on the first time it runs, whichever way it was
  installed
- README: install as a plugin, and what the tool runs and writes

## 0.2.0

- Windows open directly on their own workspace instead of appearing on the
  current one and moving, and on each workspace they open in their saved order,
  so the tiling layout comes back the way it was (the pointer is placed over
  each window's old spot as it opens, since Hyprland splits the window under it)
- Programs running in terminals come back (btop, htop, Claude Code with
  `--continue`, ...), with a built-in list of commands that never run again by
  themselves, and `command:` lines in the skip list for your own
- Apps whose window class differs from their launcher's (Hermes) are found
  through their launcher, so they open instead of failing
- An app that doesn't open is reported once in the notification instead of
  being launched again and again
- Web apps reopen with the exact URL from their launcher, and wait for the
  network so they don't open blank
- Terminal programs started or quit after a window opened are saved too
- Title-only changes no longer push older sessions out of the history
- README: how to get browser tabs back (the browser's "Continue where you left
  off" setting)

## 0.1.0

- First version: saves open windows and their workspaces, and reopens them at login
- On/off switch: `omarchy toggle session-restore` and the Omarchy menu (Trigger › Toggle)
- Terminals reopen in their folder; Chromium web apps reopen as web apps
- Skip list in `~/.config/omarchy-session-restore/skip`
