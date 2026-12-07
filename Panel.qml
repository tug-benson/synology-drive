import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.tug-benson.synology-drive"
  ipcTarget: "io.github.tug-benson.synology-drive"
  manageIpc: false

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property string fixedEdge: "center"
  property bool underFullscreen: false
  readonly property bool acceptsUnderFullscreen: true
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal
  property string focusSection: "actions"
  property int sessionIndex: 0
  property int fileIndex: 0
  property bool cursorActive: false
  property int phraseIndex: 0

  readonly property var activePhrases: [
    "Syncing folders",
    "Watching files",
    "Talking to NAS",
    "Checking sync",
    "Packing packets",
    "Moving memories",
    "Wrangling revisions",
    "Keeping copies"
  ]
  readonly property string heroPhraseText: activePhrases[phraseIndex % activePhrases.length]
  readonly property color foreground: root.barForeground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color barIconColor: syno.daemonRunning && syno.linked ? (syno.syncing ? Commons.Color.accent : root.barForeground) : Qt.darker(root.barForeground, 1.6)
  readonly property color iconColor: syno.daemonRunning && syno.linked ? (syno.syncing ? foreground : foreground) : dim
  readonly property var backupSessions: Model.filterSessions(syno.sessions, "backup")
  readonly property var syncSessions: Model.filterSessions(syno.sessions, "sync")

  // collapsible sections (default expanded, user toggles via header)
  property bool backupExpanded: true
  property bool syncExpanded: true
  property bool unsyncedExpanded: true
  property bool historyExpanded: true

  function ensureCursor() {
    if (syno.sessions.length === 0 && syno.history.length === 0) {
      focusSection = "actions"
      sessionIndex = 0
      fileIndex = 0
      return
    }
    var hasBackup = backupSessions.length > 0 && root.backupExpanded
    var hasSync = syncSessions.length > 0 && root.syncExpanded
    var hasUnsynced = syno.fstat.unsyncedCount > 0 && root.unsyncedExpanded
    var hasHistory = syno.history.length > 0 && root.historyExpanded
    if ((focusSection === "backup" && !hasBackup) || (focusSection === "sync" && !hasSync) || (focusSection === "unsynced" && !hasUnsynced) || (focusSection === "history" && !hasHistory) || (focusSection === "sessions" && syno.sessions.length === 0))
      focusSection = "actions"
    if (focusSection === "history" && !hasHistory) focusSection = hasBackup ? "backup" : (hasSync ? "sync" : (hasUnsynced ? "unsynced" : "actions"))
    if (focusSection === "unsynced" && !hasUnsynced) focusSection = hasBackup ? "backup" : (hasSync ? "sync" : (hasHistory ? "history" : "actions"))
    // legacy "sessions" maps to first available list
    if (focusSection === "sessions") focusSection = hasBackup ? "backup" : (hasSync ? "sync" : "actions")
    var maxIdx = 0
    if (focusSection === "backup") maxIdx = backupSessions.length - 1
    else if (focusSection === "sync") maxIdx = syncSessions.length - 1
    if (sessionIndex > maxIdx) sessionIndex = Math.max(0, maxIdx)
    if (fileIndex >= syno.history.length) fileIndex = Math.max(0, syno.history.length - 1)
    if (sessionIndex < 0) sessionIndex = 0
    if (fileIndex < 0) fileIndex = 0
  }

  function moveCursor(dx, dy) {
    cursorActive = true
    ensureCursor()
    if (dy === 0) return
    var visible = ["actions"]
    if (backupSessions.length > 0 && root.backupExpanded) visible.push("backup")
    if (syncSessions.length > 0 && root.syncExpanded) visible.push("sync")
    if (syno.fstat.unsyncedCount > 0 && root.unsyncedExpanded) visible.push("unsynced")
    if (syno.history.length > 0 && root.historyExpanded) visible.push("history")
    var idx = visible.indexOf(focusSection)
    if (idx === -1) idx = 0
    if (dy > 0) {
      if (focusSection === "backup") {
        if (sessionIndex < backupSessions.length - 1) { sessionIndex++; scrollCursorIntoView(); return }
      } else if (focusSection === "sync") {
        if (sessionIndex < syncSessions.length - 1) { sessionIndex++; scrollCursorIntoView(); return }
      } else if (focusSection === "history") {
        if (fileIndex < syno.history.length - 1) { fileIndex++; scrollCursorIntoView(); return }
        return
      } else if (focusSection === "unsynced") {
        // no index
      }
      if (idx < visible.length - 1) {
        focusSection = visible[idx + 1]
        if (focusSection === "backup" || focusSection === "sync") sessionIndex = 0
        if (focusSection === "history") fileIndex = 0
        scrollCursorIntoView()
      }
    } else {
      if (focusSection === "backup" || focusSection === "sync") {
        if (sessionIndex > 0) { sessionIndex--; scrollCursorIntoView(); return }
      } else if (focusSection === "history") {
        if (fileIndex > 0) { fileIndex--; scrollCursorIntoView(); return }
      }
      if (idx > 0) {
        focusSection = visible[idx - 1]
        if (focusSection === "backup") sessionIndex = backupSessions.length - 1
        else if (focusSection === "sync") sessionIndex = syncSessions.length - 1
        else if (focusSection === "history") fileIndex = syno.history.length - 1
        scrollCursorIntoView()
      }
    }
  }

  function activateCursor() {
    ensureCursor()
    if (focusSection === "actions") {
      syno.openApp()
    } else if (focusSection === "backup") {
      var b = backupSessions[Math.max(0, Math.min(sessionIndex, backupSessions.length - 1))]
      if (b) syno.openFolder(b.syncFolder)
    } else if (focusSection === "sync") {
      var s = syncSessions[Math.max(0, Math.min(sessionIndex, syncSessions.length - 1))]
      if (s) syno.openFolder(s.syncFolder)
    } else if (focusSection === "sessions") {
      var s2 = syno.sessions[Math.max(0, Math.min(sessionIndex, syno.sessions.length - 1))]
      if (s2) syno.openFolder(s2.syncFolder)
    } else if (focusSection === "history") {
      var f = syno.history[Math.max(0, Math.min(fileIndex, syno.history.length - 1))]
      if (f) syno.openFile(f.path)
    } else if (focusSection === "unsynced") {
      if (syno.fstat.unsyncedFiles.length > 0) syno.openFile(syno.fstat.unsyncedFiles[0].path)
    }
  }

  function setSessionCursor(i) {
    cursorActive = true
    // legacy call maps to backup if available
    focusSection = backupSessions.length > 0 ? "backup" : "sync"
    sessionIndex = i
    scrollCursorIntoView()
  }
  function setBackupCursor(i) {
    cursorActive = true
    focusSection = "backup"
    sessionIndex = i
    scrollCursorIntoView()
  }
  function setSyncCursor(i) {
    cursorActive = true
    focusSection = "sync"
    sessionIndex = i
    scrollCursorIntoView()
  }

  function setFileCursor(i) {
    cursorActive = true
    focusSection = "history"
    fileIndex = i
    scrollCursorIntoView()
  }

  function scrollItemIntoView(item) {
    if (!panelFlick || !item) return
    Qt.callLater(function() {
      if (!item) return
      var margin = Style.space(6)
      var pt = item.mapToItem(panelFlick.contentItem, 0, 0)
      var top = pt.y
      var bottom = top + item.height
      var viewTop = panelFlick.contentY
      var viewBottom = viewTop + panelFlick.height
      var maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < viewTop + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > viewBottom - margin) panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  function scrollCursorIntoView() {
    if (focusSection === "backup" && backupColumn && sessionIndex >= 0 && sessionIndex < backupColumn.children.length) {
      scrollItemIntoView(backupColumn.children[sessionIndex])
    } else if (focusSection === "sync" && syncColumn && sessionIndex >= 0 && sessionIndex < syncColumn.children.length) {
      scrollItemIntoView(syncColumn.children[sessionIndex])
    } else if (focusSection === "sessions" && sessionColumn && sessionIndex >= 0 && sessionIndex < sessionColumn.children.length) {
      scrollItemIntoView(sessionColumn.children[sessionIndex])
    } else if (focusSection === "history" && historyColumn && fileIndex >= 0 && fileIndex < historyColumn.children.length) {
      scrollItemIntoView(historyColumn.children[fileIndex])
    }
  }

  implicitWidth: root.vertical ? Math.max(1, root.barSize) : button.implicitWidth
  implicitHeight: root.vertical ? button.implicitHeight : Math.max(1, root.barSize)

  onOpenedChanged: if (opened) {
    cursorActive = false
    if (panelFlick) panelFlick.contentY = 0
    syno.refresh()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  Service {
    id: syno
    settings: root.settings
    omarchyPath: root.omarchyPath
  }

  Connections {
    target: syno
    function onSessionsChanged() { root.ensureCursor() }
    function onHistoryChanged() { root.ensureCursor() }
  }

  IpcHandler {
    target: root.ipcTarget
    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function refresh() { syno.refresh(); return "ok" }
    function openApp() { syno.openApp(); return "ok" }
    function status() { return syno.statusText }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    iconComponent: Component {
      Item {
        // Glyph mirrors dropbox/tailscale: tint via color, dim when not active
        Text {
          anchors.centerIn: parent
          text: {
            if (!syno.daemonRunning) return "󰌊"
            if (!syno.linked) return "󰌙"
            if (syno.syncing) return "󰓅"
            if (syno.unsyncedCount > 0) return "󰋗"
            return "󰆓"
          }
          color: root.barIconColor
          opacity: syno.daemonRunning && syno.linked ? 1.0 : 0.6
          font.family: Style.font.family
          font.pixelSize: Style.space(12)
        }
      }
    }
    onPressed: function(code) {
      if (code === Qt.RightButton) syno.refresh()
      else if (code === Qt.MiddleButton) syno.openApp()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(620))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dx, dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(dir) { root.switchPanel(dir) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") syno.refresh()
        else if (t === "o" || t === "O") syno.openApp()
        else if (t === "l" || t === "L") syno.openLog()
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          // Header
          Item {
            width: parent.width
            implicitHeight: hero.implicitHeight
            PanelHero {
              id: hero
              width: parent.width
              title: "Synology Drive"
              meta: syno.syncing ? root.heroPhraseText : syno.statusText
              detail: syno.hostName !== "" ? syno.hostName : (syno.serverIp !== "" ? syno.serverIp : "")
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconOpacity: syno.daemonRunning ? 1.0 : 0.5
              iconComponent: Component {
                Text {
                  text: {
                    if (!syno.daemonRunning) return "󰌊"
                    if (!syno.linked) return "󰌙"
                    if (syno.syncing) return "󰓅"
                    if (syno.unsyncedCount > 0) return "󰋗"
                    return "󰆓"
                  }
                  color: root.iconColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                }
              }
            }
          }

          Text {
            visible: syno.actionStatus !== "" || syno.lastError !== ""
            width: parent.width
            text: syno.actionStatus !== "" ? syno.actionStatus : syno.lastError
            color: syno.lastError !== "" && syno.actionStatus === "" ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          // Not installed / not configured
          Column {
            visible: !syno.installed || !syno.dataExists
            width: parent.width
            spacing: Style.space(8)
            Text {
              width: parent.width
              text: !syno.installed ? "Synology Drive is not installed" : "Synology Drive is not configured"
              color: root.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              wrapMode: Text.WordWrap
            }
            Text {
              width: parent.width
              text: !syno.installed ? "Install via AUR: yay -S synology-drive" : "Run synology-drive to link your NAS."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
            PanelActionButton {
              visible: !syno.installed
              iconText: "󰄓"
              tooltipText: "Open AUR page"
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: Qt.openUrlExternally("https://aur.archlinux.org/packages/synology-drive")
            }
          }

          // Stats when configured
          Column {
            visible: syno.installed && syno.dataExists
            width: parent.width
            spacing: Style.spacing.labelGap
            InfoPair { label: "Server"; value: (function(){ var n=String(syno.serverName||""), ip=String(syno.serverIp||""); if(n!=="" && ip!=="" ) return n===ip ? n : n+" · "+ip; if(n!=="") return n; if(ip!=="") return ip; return "—"; })() }
            InfoPair { label: "User"; value: syno.username !== "" ? syno.username : "—" }
            InfoPair { label: "Daemon"; value: syno.daemonRunning ? "Running #" + syno.daemonPid : "Stopped" }
            InfoPair { label: "Folders"; value: syno.sessions.length + " total · " + backupSessions.length + " backup · " + syncSessions.length + " sync" }
            InfoPair { label: "Unsynced"; value: syno.unsyncedCount > 0 ? syno.unsyncedCount + " files" : "0 — up to date" }
          }

          // Actions
          Row {
            visible: syno.installed
            width: parent.width
            spacing: Style.space(10)
            Text { text: "Actions:"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; anchors.verticalCenter: parent.verticalCenter }
            PanelActionButton { iconText: "󰑓"; tooltipText: "Refresh"; foreground: root.foreground; fontFamily: root.fontFamily; onClicked: syno.refresh() }
            PanelActionButton { iconText: "󰈈"; tooltipText: "Open App"; foreground: root.foreground; fontFamily: root.fontFamily; onClicked: syno.openApp() }
            PanelActionButton { iconText: "󰃤"; tooltipText: "Logs"; foreground: root.foreground; fontFamily: root.fontFamily; onClicked: syno.openLog() }
          }

          PanelSeparator { visible: syno.installed && syno.dataExists; foreground: root.foreground }

          // Backup tasks (session_type == 2) — collapsible
          Column {
            visible: backupSessions.length > 0
            width: parent.width
            spacing: Style.space(10)
            Item {
              width: parent.width
              implicitHeight: backupHeaderRow.implicitHeight
              RowLayout {
                id: backupHeaderRow
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Style.space(6)
                Text { text: root.backupExpanded ? "󰅀" : "󰅂"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
                PanelSectionHeader { text: "BACKUP TASKS (" + backupSessions.length + ")"; foreground: root.foreground; fontFamily: root.fontFamily; Layout.fillWidth: true }
                Text { text: "󰁯"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
              }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.backupExpanded = !root.backupExpanded }
            }
            Column {
              id: backupColumn
              visible: root.backupExpanded
              width: parent.width
              spacing: Style.space(6)
              Repeater {
                model: backupSessions
                SessionRow {
                  required property var modelData
                  required property int index
                  width: backupColumn.width
                  session: modelData
                  rowIndex: index
                  isBackup: true
                }
              }
            }
          }

          PanelSeparator { visible: backupSessions.length > 0 && syncSessions.length > 0; foreground: root.foreground }

          // Sync tasks (session_type != 2) — collapsible
          Column {
            visible: syncSessions.length > 0
            width: parent.width
            spacing: Style.space(10)
            Item {
              width: parent.width
              implicitHeight: syncHeaderRow.implicitHeight
              RowLayout {
                id: syncHeaderRow
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Style.space(6)
                Text { text: root.syncExpanded ? "󰅀" : "󰅂"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
                PanelSectionHeader { text: "SYNC TASKS (" + syncSessions.length + ")"; foreground: root.foreground; fontFamily: root.fontFamily; Layout.fillWidth: true }
                Text { text: "󰓅"; color: Commons.Color.accent; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
              }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.syncExpanded = !root.syncExpanded }
            }
            Column {
              id: syncColumn
              visible: root.syncExpanded
              width: parent.width
              spacing: Style.space(6)
              Repeater {
                model: syncSessions
                SessionRow {
                  required property var modelData
                  required property int index
                  width: syncColumn.width
                  session: modelData
                  rowIndex: index
                  isBackup: false
                }
              }
            }
          }

          // Legacy single column kept for keyboard compat (hidden, not rendered when split)
          Column { id: sessionColumn; visible: false; width: parent.width }

          // Unsynced — collapsible, with separator
          PanelSeparator { visible: syno.fstat.unsyncedCount > 0; foreground: root.foreground }
          Column {
            visible: syno.fstat.unsyncedCount > 0
            width: parent.width
            spacing: Style.space(10)
            Item {
              width: parent.width
              implicitHeight: unsyncedHeaderRow.implicitHeight
              RowLayout {
                id: unsyncedHeaderRow
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Style.space(6)
                Text { text: root.unsyncedExpanded ? "󰅀" : "󰅂"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
                PanelSectionHeader { text: "UNSYNCED FILES (" + syno.fstat.unsyncedCount + ")"; foreground: root.foreground; fontFamily: root.fontFamily; Layout.fillWidth: true }
                Text { text: "󰋗"; color: root.urgent; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
              }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.unsyncedExpanded = !root.unsyncedExpanded }
            }
            Column {
              visible: root.unsyncedExpanded
              width: parent.width
              spacing: Style.space(10)
              Text {
                visible: syno.fstat.unsyncedFiles.length === 0
                width: parent.width
                text: syno.fstat.unsyncedCount + " file(s) need attention — see logs for details."
                color: root.urgent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
              Column {
                visible: syno.fstat.unsyncedFiles.length > 0
                width: parent.width
                spacing: Style.space(4)
                Repeater {
                  model: syno.fstat.unsyncedFiles
                  UnsyncedRow {
                    required property var modelData
                    required property int index
                    width: parent.width
                    file: modelData
                  }
                }
              }
              Text {
                visible: syno.fstat.unsyncedCount > syno.fstat.unsyncedFiles.length
                width: parent.width
                text: "… and " + (syno.fstat.unsyncedCount - syno.fstat.unsyncedFiles.length) + " more"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          // Recent — collapsible, with separator
          PanelSeparator { visible: syno.history.length > 0; foreground: root.foreground }
          Column {
            visible: syno.history.length > 0
            width: parent.width
            spacing: Style.space(10)
            Item {
              width: parent.width
              implicitHeight: historyHeaderRow.implicitHeight
              RowLayout {
                id: historyHeaderRow
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Style.space(6)
                Text { text: root.historyExpanded ? "󰅀" : "󰅂"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
                PanelSectionHeader { text: "RECENT ACTIVITY (" + syno.history.length + ")"; foreground: root.foreground; fontFamily: root.fontFamily; Layout.fillWidth: true }
                Text { text: "󰃭"; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; Layout.alignment: Qt.AlignVCenter }
              }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.historyExpanded = !root.historyExpanded }
            }
            Column {
              id: historyColumn
              visible: root.historyExpanded
              width: parent.width
              spacing: Style.space(6)
              Repeater {
                model: syno.history
                HistoryRow {
                  required property var modelData
                  required property int index
                  width: historyColumn.width
                  file: modelData
                  rowIndex: index
                }
              }
            }
          }

          Text {
            visible: syno.installed && syno.dataExists && syno.sessions.length === 0 && syno.history.length === 0 && syno.fstat.unsyncedCount === 0
            width: parent.width
            text: "No folders configured. Open the app to add a sync task."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
          }
        }
      }
    }
  }

  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && syno.syncing && !root.underFullscreen
    repeat: true
    onTriggered: phraseSwap.restart()
  }
  SequentialAnimation {
    id: phraseSwap
    PropertyAnimation { target: hero; property: "metaOpacity"; to: 0.0; duration: 180; easing.type: Easing.OutQuad }
    ScriptAction { script: root.phraseIndex = (root.phraseIndex + 1) % root.activePhrases.length }
    PropertyAnimation { target: hero; property: "metaOpacity"; to: 1.0; duration: 260; easing.type: Easing.InQuad }
  }

  component SessionRow: CursorSurface {
    id: sessRow
    property var session: null
    property int rowIndex: 0
    property bool isBackup: true
    readonly property bool isSync: !isBackup
    hasCursor: root.cursorActive && (
      (root.focusSection === "backup" && isBackup && root.sessionIndex === rowIndex) ||
      (root.focusSection === "sync" && isSync && root.sessionIndex === rowIndex) ||
      (root.focusSection === "sessions" && root.sessionIndex === rowIndex)
    )
    foreground: root.foreground
    implicitHeight: sessContent.implicitHeight + Style.spacing.rowPaddingX
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: isBackup ? root.setBackupCursor(sessRow.rowIndex) : root.setSyncCursor(sessRow.rowIndex)
      onClicked: syno.openFolder(sessRow.session.syncFolder)
    }
    RowLayout {
      id: sessContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)
      Text {
        text: sessRow.session && sessRow.session.status === 1 ? "󰄬" : "󰄪"
        color: sessRow.session && sessRow.session.status === 1 ? root.foreground : root.urgent
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)
        Text {
          Layout.fillWidth: true
          text: Model.syncFolderName(sessRow.session ? sessRow.session.syncFolder : "")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }
        Text {
          Layout.fillWidth: true
          text: sessRow.session ? sessRow.session.syncFolder : ""
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideMiddle
        }
      }
      Text {
        visible: true
        text: Model.sessionDirectionLabel(sessRow.session)
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        Layout.alignment: Qt.AlignVCenter
      }
      Text {
        visible: sessRow.session && sessRow.session.status === 1
        text: "●"
        color: Commons.Color.accent
        font.pixelSize: Style.font.caption
        Layout.alignment: Qt.AlignVCenter
      }
      PanelActionButton {
        iconText: "󰉋"
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: syno.openFolder(sessRow.session.syncFolder)
      }
    }
  }

  component UnsyncedRow: Rectangle {
    id: unsyncedRow
    property var file: null
    width: parent.width
    implicitHeight: unsyncedCol.implicitHeight + Style.space(8)
    color: "transparent"
    border.width: 1
    border.color: Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.25)
    radius: Style.cornerRadius
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: syno.openFile(unsyncedRow.file.path)
    }
    Column {
      id: unsyncedCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(1)
      Text {
        width: parent.width
        text: unsyncedRow.file ? String(unsyncedRow.file.path).split("/").pop() : "Untitled"
        color: root.urgent
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideMiddle
      }
      Text {
        width: parent.width
        text: (unsyncedRow.file ? unsyncedRow.file.path : "") + " · " + Model.unsyncedReason(unsyncedRow.file ? unsyncedRow.file.syncStatus : 0)
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideMiddle
      }
    }
  }

  component HistoryRow: CursorSurface {
    id: histRow
    property var file: null
    property int rowIndex: 0
    hasCursor: root.cursorActive && root.focusSection === "history" && root.fileIndex === rowIndex
    foreground: root.foreground
    implicitHeight: histContent.implicitHeight + Style.spacing.rowPaddingX
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.setFileCursor(histRow.rowIndex)
      onClicked: syno.openFile(histRow.file.path)
    }
    RowLayout {
      id: histContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)
      Text {
        text: histRow.file && histRow.file.isDir ? "󰉋" : "󰈔"
        color: histRow.file && histRow.file.isNotSynced ? root.urgent : root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)
        Text {
          Layout.fillWidth: true
          text: histRow.file ? String(histRow.file.name || "Untitled") : "Untitled"
          color: histRow.file && histRow.file.isNotSynced ? root.urgent : root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }
        Text {
          Layout.fillWidth: true
          text: histRow.file ? Model.historyMeta(histRow.file) : ""
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }
  }

  component InfoPair: Row {
    property string label: ""
    property string value: ""
    width: parent.width
    spacing: Style.space(8)
    InfoLabel { text: label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    InfoValue { text: value }
  }
  component InfoLabel: Text {
    color: root.foreground
    opacity: 0.6
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
  component InfoValue: Text {
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight
  }
}
