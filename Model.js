function parseStatus(raw) {
  var text = String(raw || "").trim()
  if (text === "") return defaultStatus()
  try {
    var parsed = JSON.parse(text)
    if (!parsed || typeof parsed !== "object") return defaultStatus()
    // ensure arrays
    if (!Array.isArray(parsed.sessions)) parsed.sessions = []
    if (!Array.isArray(parsed.history)) parsed.history = []
    if (!parsed.fstat || typeof parsed.fstat !== "object") parsed.fstat = { unsyncedCount: 0, unsyncedFiles: [], counts: {}, total: 0 }
    if (!Array.isArray(parsed.fstat.unsyncedFiles)) parsed.fstat.unsyncedFiles = []
    return parsed
  } catch (e) {
    var failed = defaultStatus()
    failed.ok = false
    failed.lastError = "Failed to parse Synology status"
    return failed
  }
}

function defaultStatus() {
  return {
    ok: false,
    installed: false,
    dataExists: false,
    daemonRunning: false,
    daemonPid: 0,
    uiRunning: false,
    linked: false,
    connectionStatus: -1,
    connectionError: 0,
    serverName: "",
    serverIp: "",
    username: "",
    hostName: "",
    statusText: "Checking…",
    sessions: [],
    fstat: { unsyncedCount: 0, unsyncedFiles: [], counts: {}, total: 0 },
    history: [],
    syncing: false,
    timestamp: 0
  }
}

function statusColor(status, daemonRunning, linked, unsyncedCount, syncing) {
  if (!daemonRunning) return "dim"
  if (!linked) return "urgent"
  if (syncing) return "accent"
  if (unsyncedCount > 0) return "urgent"
  return "normal"
}

function barIconName(statusText, daemonRunning, linked, syncing, unsyncedCount) {
  if (!daemonRunning) return "󰌊"
  if (!linked) return "󰌙"
  if (syncing) return "󰓅"
  if (unsyncedCount > 0) return "󰋗"
  return "󰆓"
}

function formatTime(ts) {
  var n = Number(ts || 0)
  if (!isFinite(n) || n <= 0) return "—"
  var d = new Date(n * 1000)
  return Qt.formatDateTime(d, "dd MMM HH:mm")
}

function relativeTime(ts, nowMs) {
  var t = Number(ts || 0)
  if (!isFinite(t) || t <= 0) return "Unknown"
  var now = nowMs === undefined ? Date.now() : Number(nowMs)
  var diff = Math.max(0, Math.floor((now - t * 1000) / 1000))
  if (diff < 60) return "Just now"
  var m = Math.floor(diff / 60)
  if (m < 60) return m + "m ago"
  var h = Math.floor(m / 60)
  if (h < 24) return h + "h ago"
  var d = Math.floor(h / 24)
  if (d < 7) return d + "d ago"
  return formatTime(t)
}

function syncFolderName(path) {
  var p = String(path || "")
  if (p === "") return "Unknown"
  // strip trailing slash and take basename
  if (p.charAt(p.length - 1) === "/") p = p.substring(0, p.length - 1)
  var idx = p.lastIndexOf("/")
  if (idx >= 0) return p.substring(idx + 1) || p
  return p
}

function syncFolderDisplay(syncFolder) {
  return String(syncFolder || "—")
}

function sessionStatusText(session) {
  if (!session) return "—"
  var s = Number(session.status)
  var e = Number(session.error)
  if (e !== 0) return "Error " + e
  if (s === 1) return "Up to date"
  if (s === 0) return "Initializing"
  return "Status " + s
}

function historyActionText(action) {
  var a = Number(action)
  // history_table action values observed: 24 = file modify etc
  // Synology docs: action mapping unknown, fallback to generic
  if (a === 24) return "Modified"
  if (a === 1) return "Created"
  if (a === 2) return "Deleted"
  if (a === 3) return "Renamed"
  return "Action " + a
}

function historyMeta(file, nowMs) {
  if (!file) return ""
  var parts = []
  parts.push(relativeTime(file.updateTime, nowMs))
  if (file.isNotSynced) parts.push("not synced")
  var folder = String(file.syncFolder || "")
  if (folder !== "") {
    var base = syncFolderName(folder)
    if (base !== "") parts.push(base)
  }
  return parts.join(" · ")
}

function unsyncedReason(syncStatus) {
  var s = Number(syncStatus)
  if (s === 2) return "Locked / permission"
  if (s === 1) return "Pending"
  return "Status " + s
}

function sessionKind(session) {
  if (!session) return "sync"
  // sessionType 2 = backup, 1 = sync (observed); syncDirection 0=bidir, 1=upload
  var t = Number(session.sessionType)
  if (t === 2) return "backup"
  if (t === 1) return "sync"
  // fallback on syncDirection
  var d = Number(session.syncDirection)
  if (d === 1) return "backup"
  return "sync"
}

function sessionKindLabel(kind) {
  return kind === "backup" ? "Backup" : "Sync"
}

function filterSessions(sessions, kind) {
  var arr = Array.isArray(sessions) ? sessions : []
  var out = []
  for (var i = 0; i < arr.length; i++) if (sessionKind(arr[i]) === kind) out.push(arr[i])
  return out
}

function sessionDirectionLabel(session) {
  var d = Number(session ? session.syncDirection : -1)
  if (d === 0) return "Bidirectional"
  if (d === 1) return "Upload"
  if (d === 2) return "Download"
  return "Dir " + d
}

if (typeof module !== "undefined") {
  module.exports = {
    parseStatus: parseStatus,
    defaultStatus: defaultStatus,
    formatTime: formatTime,
    relativeTime: relativeTime,
    syncFolderName: syncFolderName,
    sessionStatusText: sessionStatusText,
    historyActionText: historyActionText,
    historyMeta: historyMeta,
    unsyncedReason: unsyncedReason,
    sessionKind: sessionKind,
    sessionKindLabel: sessionKindLabel,
    filterSessions: filterSessions,
    sessionDirectionLabel: sessionDirectionLabel
  }
}
