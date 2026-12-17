# Changelog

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
