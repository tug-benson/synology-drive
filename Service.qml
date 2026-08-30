import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "Model.js" as Model

Item {
  id: root
  property var settings: ({})
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")

  property bool installed: false
  property bool dataExists: false
  property bool daemonRunning: false
  property int daemonPid: 0
  property bool uiRunning: false
  property bool linked: false
  property int connectionStatus: -1
  property int connectionError: 0
  property string serverName: ""
  property string serverIp: ""
  property string username: ""
  property string hostName: ""
  property string statusText: "Checking…"
  property var sessions: []
  property var fstat: ({ unsyncedCount: 0, unsyncedFiles: [], counts: {}, total: 0 })
  property var history: []
  property bool syncing: false
  property int timestamp: 0
  property bool refreshing: false
  property string lastError: ""
  property string actionStatus: ""

  readonly property int unsyncedCount: fstat && typeof fstat.unsyncedCount === "number" ? fstat.unsyncedCount : 0
  readonly property bool active: daemonRunning && linked
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 30, 5, 3600)
  readonly property bool busy: statusProcess.running || controlProcess.running
  readonly property string helperPath: (omarchyPath || "") + "/../.."
  property string _statusOutput: ""

  function setting(name, fallback) {
    var v = settings ? settings[name] : undefined
    return v === undefined || v === null ? fallback : v
  }
  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    if (n < min) n = min
    if (n > max) n = max
    return n
  }

  function helperFile() {
    var candidates = [
      (Quickshell.env("HOME") || "") + "/.config/omarchy/plugins/io.github.tug-benson.synology-drive/status.py",
      helperPath + "/status.py"
    ]
    return candidates
  }

  function refresh() {
    if (statusProcess.running) return
    _statusOutput = ""
    refreshing = true
    var home = String(Quickshell.env("HOME") || "")
    var pluginHelper = home + "/.config/omarchy/plugins/io.github.tug-benson.synology-drive/status.py"
    // Resolve status.py next to the installed plugin (no hardcoded dev path).
    // Fallback to helperPath for edge cases where HOME is unset.
    if (pluginHelper === "/.config/omarchy/plugins/io.github.tug-benson.synology-drive/status.py")
      pluginHelper = helperPath + "/status.py"
    statusProcess.command = ["bash", "-c", "if [ -f '" + pluginHelper + "' ]; then python3 '" + pluginHelper + "' 25; else python3 '" + helperPath + "/status.py' 25; fi"]
    statusProcess.running = true
  }

  function applyStatus(raw) {
    var parsed = Model.parseStatus(raw)
    if (!parsed.ok && parsed.lastError) {
      lastError = parsed.lastError
      return
    }
    installed = parsed.installed === true
    dataExists = parsed.dataExists === true
    daemonRunning = parsed.daemonRunning === true
    daemonPid = Number(parsed.daemonPid || 0)
    uiRunning = parsed.uiRunning === true
    linked = parsed.linked === true
    connectionStatus = Number(parsed.connectionStatus || 0)
    connectionError = Number(parsed.connectionError || 0)
    serverName = String(parsed.serverName || "")
    serverIp = String(parsed.serverIp || "")
    username = String(parsed.username || "")
    hostName = String(parsed.hostName || "")
    statusText = String(parsed.statusText || "—")
    sessions = Array.isArray(parsed.sessions) ? parsed.sessions : []
    fstat = parsed.fstat || { unsyncedCount: 0, unsyncedFiles: [], counts: {}, total: 0 }
    history = Array.isArray(parsed.history) ? parsed.history : []
    syncing = parsed.syncing === true
    timestamp = Number(parsed.timestamp || 0)
    lastError = ""
  }

  function elide(text) {
    var v = String(text || "").replace(/\s+/g, " ").trim()
    return v.length > 180 ? v.substring(0, 177) + "…" : v
  }

  function openApp() {
    // Launch synology-drive via wrapper that sets LD_LIBRARY_PATH correctly
    Quickshell.execDetached(["bash", "-c", "synology-drive start >/dev/null 2>&1 &"])
    actionStatus = "Opening Synology Drive…"
    actionStatusTimer.restart()
    delayedRefresh.restart()
  }

  function restartDaemon() {
    if (controlProcess.running) return
    actionStatus = "Restarting…"
    controlProcess.command = ["bash", "-c", "synology-drive restart >/dev/null 2>&1; echo done"]
    controlProcess.running = true
  }

  function stopDaemon() {
    if (controlProcess.running) return
    actionStatus = "Stopping…"
    controlProcess.command = ["bash", "-c", "synology-drive stop >/dev/null 2>&1; echo done"]
    controlProcess.running = true
  }

  function openFolder(path) {
    var p = String(path || "")
    if (p === "") return
    Quickshell.execDetached(["uwsm-app", "--", "xdg-open", p])
  }

  function openFile(path) {
    var p = String(path || "")
    if (p === "") return
    Quickshell.execDetached(["uwsm-app", "--", "xdg-open", p])
  }

  function openLog() {
    var home = String(Quickshell.env("HOME") || "")
    var logDir = home + "/.SynologyDrive/log"
    var logFile = logDir + "/daemon.log"
    // Default handler for text/plain is nvim.desktop (no Terminal=true) -> xdg-open on file is invisible.
    // Open the log folder in the file manager (always visible), fallback to file.
    Quickshell.execDetached(["bash", "-c", "uwsm-app -- xdg-open '" + logDir + "' 2>/dev/null || xdg-open '" + logDir + "' 2>/dev/null || uwsm-app -- xdg-open '" + logFile + "' 2>/dev/null &"])
  }

  Timer {
    id: refreshTimer
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: delayedRefresh
    interval: 1200
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    id: actionStatusTimer
    interval: 2500
    repeat: false
    onTriggered: root.actionStatus = ""
  }

  Process {
    id: statusProcess
    running: false
    command: []
    stdout: StdioCollector { id: statusStdout; waitForEnd: true; onStreamFinished: root._statusOutput = text }
    stderr: StdioCollector { id: statusStderr; waitForEnd: true }
    onExited: function(code) {
      root.refreshing = false
      var out = String(statusStdout.text || root._statusOutput || "")
      var err = String(statusStderr.text || "")
      if (code === 0 && out.trim() !== "") {
        root.applyStatus(out)
      } else {
        root.lastError = root.elide(err || out || "Failed to read Synology status")
      }
    }
  }

  Process {
    id: controlProcess
    running: false
    command: []
    stdout: StdioCollector { id: ctrlOut; waitForEnd: true }
    stderr: StdioCollector { id: ctrlErr; waitForEnd: true }
    onExited: function(code) {
      var out = String(ctrlOut.text || "")
      var err = String(ctrlErr.text || "")
      if (code !== 0) {
        root.lastError = root.elide(err || out || "Command failed")
        root.actionStatus = root.lastError
      } else {
        root.lastError = ""
        root.actionStatus = ""
      }
      delayedRefresh.restart()
    }
  }
}
