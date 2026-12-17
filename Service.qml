import QtQuick
import Quickshell

// Session Restore runs as a headless service inside the Omarchy shell. All of
// the work is done by bin/omarchy-session-restore, bundled with the plugin:
//
//   start  at login, reopens the saved session (once per login, and only when
//          `omarchy toggle session-restore` is on), then keeps it saved as
//          windows change. Safe to call again when the shell restarts.
//   stop   when the plugin is disabled or removed, stops saving. Saved
//          sessions stay in ~/.local/state/omarchy-session-restore.
//
// Both are started detached, so the watcher outlives a shell restart instead
// of being cut off mid-save; a lock in the script keeps it to one watcher.
Item {
  id: root

  // Injected by omarchy-shell: the plugin's manifest, with __sourceDir set to
  // the folder the plugin was installed into.
  property var manifest: null

  readonly property string script: manifest && manifest.__sourceDir
    ? String(manifest.__sourceDir).replace(/\/+$/, "") + "/bin/omarchy-session-restore"
    : ""

  property bool started: false

  function start() {
    if (root.started || root.script === "") return
    root.started = true
    Quickshell.execDetached(["bash", root.script, "start"])
  }

  onScriptChanged: start()
  Component.onCompleted: start()

  Component.onDestruction: {
    if (root.started && root.script !== "")
      Quickshell.execDetached(["bash", root.script, "stop"])
  }
}
