import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Driven by hypr/alt-tab.lua: Alt+Tab sends `next`, Alt+Shift+Tab
// `prev`, releasing Alt `commit`, Escape `cancel`.
Item {
  id: root

  property bool opened: false
  property bool shown: false
  property var windows: []
  property int selected: 0
  // Most recently focused first, as Hyprland addresses without the 0x.
  property var mru: []
  // A commit can overtake the `next` that opened the switcher, since each
  // comes from its own omarchy-shell process.
  property double earlyCommit: 0


  function touch(address) {
    if (!address) return
    var list = mru.filter(function(a) { return a !== address })
    list.unshift(address)
    mru = list.slice(0, 200)
  }

  Connections {
    target: Hyprland
    function onActiveToplevelChanged() {
      if (Hyprland.activeToplevel) root.touch(Hyprland.activeToplevel.address)
    }
  }

  Process {
    id: seed
    running: true
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var clients = JSON.parse(text)
          clients.sort(function(a, b) { return a.focusHistoryID - b.focusHistoryID })
          var seeded = clients.map(function(c) { return String(c.address).replace(/^0x/, "") })
          root.mru = root.mru.concat(seeded.filter(function(a) { return root.mru.indexOf(a) < 0 }))
        } catch (e) {
          console.warn("alt-tab: could not read hyprctl clients", e)
        }
      }
    }
  }

  function collect() {
    var all = Hyprland.toplevels.values.filter(function(t) {
      // Every normal workspace; special ones (qconsole, popped floats) have negative ids.
      return t.wayland && t.workspace && t.workspace.id > 0
    })
    all.sort(function(a, b) {
      var ia = root.mru.indexOf(a.address), ib = root.mru.indexOf(b.address)
      if (ia < 0) ia = 1e9
      if (ib < 0) ib = 1e9
      return ia - ib
    })
    return all
  }

  function open(step) {
    windows = collect()
    if (windows.length === 0) return
    var current = Hyprland.activeToplevel ? windows.indexOf(Hyprland.activeToplevel) : -1
    var start = current >= 0 ? current : (step > 0 ? -1 : 0)
    selected = ((start + step) % windows.length + windows.length) % windows.length
    opened = true
    showDelay.restart()
    if (Date.now() - earlyCommit < 400) commit()
  }

  function move(step) {
    if (!opened) { open(step); return }
    if (windows.length === 0) return
    selected = ((selected + step) % windows.length + windows.length) % windows.length
  }

  function close() {
    opened = false
    shown = false
    showDelay.stop()
    windows = []
  }

  function commit() {
    if (!opened) { earlyCommit = Date.now(); return }
    var win = windows[selected]
    close()
    if (!win || !/^[0-9a-f]+$/i.test(String(win.address))) return
    Hyprland.dispatch('hl.dsp.focus({window = hl.get_window("address:0x' + win.address + '")})')
    Hyprland.dispatch('hl.dsp.window.bring_to_top()')
  }

  function appName(appId) {
    var entry = appId ? DesktopEntries.heuristicLookup(appId) : null
    if (entry && entry.name) return entry.name
    var tail = String(appId || "").split(".").pop()
    return tail.charAt(0).toUpperCase() + tail.slice(1)
  }

  // Terminals prefix titles with status glyphs (✳, ◐); they're noise here.
  function cleanTitle(title) {
    return String(title || "").replace(/^[\s\u2000-\u2BFF\u2E00-\u2E7F\uFE0F]+/, "").trim()
  }

  function iconFor(appId) {
    var entry = appId ? DesktopEntries.heuristicLookup(appId) : null
    var names = [entry ? entry.icon : "", appId, String(appId || "").toLowerCase()]
    for (var i = 0; i < names.length; i++) {
      if (!names[i]) continue
      var path = Quickshell.iconPath(names[i], true)
      if (path.length > 0) return path
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  // A quick Alt+Tab tap switches without flashing the switcher.
  Timer {
    id: showDelay
    interval: 110
    onTriggered: root.shown = root.opened
  }

  IpcHandler {
    target: "veklund-alt-tab"
    function next(): string { root.move(1); return "ok" }
    function prev(): string { root.move(-1); return "ok" }
    function commit(): string { root.commit(); return "ok" }
    function cancel(): string { root.close(); return "ok" }
  }

  PanelWindow {
    id: win
    visible: root.shown
    screen: {
      var name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
      for (var i = 0; i < Quickshell.screens.length; i++)
        if (Quickshell.screens[i].name === name) return Quickshell.screens[i]
      return Quickshell.screens[0]
    }
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "veklund-alt-tab"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    mask: Region { item: card }

    BorderSurface {
      id: card
      readonly property int pad: Style.space(14)
      readonly property int tileW: Style.space(220)
      readonly property int thumbH: Math.round(tileW * 10 / 16)
      readonly property color fg: Commons.Color.popups.text
      width: card.borderLeft + pad + flow.width + pad + card.borderRight
      height: card.borderTop + pad + flow.height + pad + card.borderBottom
      anchors.centerIn: parent
      color: Commons.Color.popups.background
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, 1)
      radius: Style.cornerRadius

      Flow {
        id: flow
        readonly property int tileFull: card.tileW + Style.space(20)
        readonly property int perRow: Math.max(1, Math.floor((win.width * 0.85) / (tileFull + spacing)))
        x: card.borderLeft + card.pad
        y: card.borderTop + card.pad
        width: Math.min(root.windows.length, perRow) * (tileFull + spacing) - spacing
        spacing: Style.space(4)

        Repeater {
          model: root.windows
          delegate: Rectangle {
            id: tile
            required property var modelData
            required property int index
            readonly property bool picked: index === root.selected
            readonly property var client: modelData.wayland
            readonly property string appId: client ? client.appId : ""
            width: flow.tileFull
            height: col.implicitHeight + Style.space(20)
            radius: Style.cornerRadius
            color: picked ? Util.alpha(card.fg, 0.08) : "transparent"

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              onEntered: root.selected = tile.index
              onClicked: { root.selected = tile.index; root.commit() }
            }

            Column {
              id: col
              x: Style.space(10)
              y: Style.space(10)
              width: card.tileW
              spacing: Style.space(10)

              // A fixed 16:10 well, so mixed window shapes line up in one row.
              Rectangle {
                width: parent.width
                height: card.thumbH
                color: Util.alpha(card.fg, 0.04)

                ScreencopyView {
                  id: shot
                  readonly property real fit: sourceSize.width > 0 && sourceSize.height > 0
                    ? Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height) : 0
                  anchors.centerIn: parent
                  width: Math.round(sourceSize.width * fit)
                  height: Math.round(sourceSize.height * fit)
                  captureSource: root.shown ? tile.client : null
                  live: root.shown
                  paintCursor: false
                  opacity: tile.picked ? 1 : 0.8
                }

                Image {
                  anchors.centerIn: parent
                  visible: !shot.hasContent
                  width: Style.space(56)
                  height: width
                  sourceSize: Qt.size(width, height)
                  source: root.iconFor(tile.appId)
                  asynchronous: true
                }

                Rectangle {
                  anchors.fill: parent
                  color: "transparent"
                  radius: Style.cornerRadius
                  border.width: tile.picked ? Math.max(2, Style.space(2)) : 1
                  border.color: tile.picked ? Commons.Color.accent : Util.alpha(card.fg, 0.1)
                }
              }

              Row {
                width: parent.width
                spacing: Style.space(8)

                Image {
                  id: icon
                  width: Style.space(28)
                  height: width
                  anchors.verticalCenter: parent.verticalCenter
                  sourceSize: Qt.size(width, height)
                  source: root.iconFor(tile.appId)
                  asynchronous: true
                }

                Column {
                  width: parent.width - icon.width - parent.spacing
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(1)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: root.appName(tile.appId)
                    color: card.fg
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: root.cleanTitle(tile.modelData.title)
                    visible: text.length > 0 && text !== root.appName(tile.appId)
                    color: Util.alpha(card.fg, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
