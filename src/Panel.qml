import QtQuick
import Quickshell
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Registry.js" as Registry
import "Status.js" as Status

// The bar icon and the night light dropdown. Service.qml does the work. With
// showIcon off, Indicator.qml is the icon instead, and this takes up one pixel
// on the bar (zero and the bar skips it for Tab), so the dropdown holds still
// while that icon moves between stacks.
Panel {
  id: root
  moduleName: "io.github.cwilliams5.locus"
  ipcTarget: "io.github.cwilliams5.locus"

  readonly property int stepTemp: 100
  readonly property int snapTemp: 50
  readonly property int stepMinutes: 15
  readonly property int fadeStepMinutes: 5

  // Services can finish loading after the bar, and looking one up isn't a
  // binding, so keep asking until it answers.
  property var service: null
  readonly property bool serviceReady: service !== null && service !== undefined

  readonly property int minTemp: serviceReady ? service.minTemp : 500
  readonly property int maxTemp: serviceReady ? service.maxTemp : 5500
  readonly property bool nightOn: serviceReady && service.nightOn
  // Locus on or off: the switch in the header, and right-click on the icon.
  // Not named "enabled", which would hide Item.enabled (Omarchy's bar reads it).
  readonly property bool locusOn: serviceReady && service.locusOn
  readonly property bool previewing: serviceReady && service.previewing
  readonly property string mode: serviceReady ? service.mode : "sun"
  // The temperature showing now: the bedtime one once bedtime has come.
  readonly property int temperature: serviceReady ? service.activeTemperature : 3000
  readonly property bool bedtimeNow: serviceReady && service.bedtimeNow
  readonly property int shownTemp: serviceReady && service.actualTemp !== null ? service.actualTemp : temperature

  property bool editingLocation: false
  // What the location field starts with when it opens: typed coordinates, or empty.
  property string locationPrefill: ""
  // The field says why Enter did nothing (not a place, or not found).
  property bool locationInvalid: false
  property real wheelAccumulator: 0

  // The keyboard cursor, as Omarchy's own panels have one. Hidden until the
  // first Up or Down, which shows it on the temperature slider; then Up and
  // Down move between the controls shown, Left and Right change or choose
  // within the one it's on, and Enter or Space press it. Hidden, Left and
  // Right change the temperature and Enter turns Locus on or off, as before.
  // Moving the mouse over the panel hides it, so only one highlight shows.
  property bool cursorActive: false
  // The row it's on (its control's objectName), and in a row of buttons or a
  // button group, which one (cursorCol); cursorTarget is what's highlighted.
  property string cursorRow: "temperatureSlider"
  property int cursorCol: 0
  property string cursorTarget: "temperatureSlider"
  // When Enter or Space last acted (see onActivateRequested).
  property real lastActivate: 0

  function cursorAt(name) { return cursorActive && cursorTarget === name }

  // A control in the panel by its objectName (the content is the
  // KeyboardPanel's, out of reach of ids here).
  function findControl(name) { return findIn(panel.loadedContent, name) }
  function findIn(item, name) {
    if (!item) return null
    if (item.objectName === name) return item
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) {
      var found = findIn(kids[i], name)
      if (found) return found
    }
    return null
  }
  function shownControl(name) {
    var control = findControl(name)
    return !!control && control.visible
  }

  // The rows the cursor visits, top to bottom, as shown now.
  readonly property var cursorRowNames: ["row.onTime", "row.offTime", "row.offset", "row.ramp", "row.twilight",
    "row.fadeIn", "row.fadeOut", "location", "row.bedtime", "row.bedtimeAt", "row.bedtimeTemperature", "row.weekend",
    "row.dim", "row.dimFrom", "row.dimPercent", "row.pauseFullscreen", "pause.front"]
  function cursorRows() {
    var rows = [{ name: "header", kind: "header" }]
    var holds = ["hold.off", "hold.on", "hold.movie", "hold.morning", "resumeButton"].filter(shownControl)
    if (holds.length > 0) rows.push({ name: "holds", kind: "buttons", items: holds })
    rows.push({ name: "temperatureSlider", kind: "slider" })
    rows.push({ name: "presets", kind: "group", values: (serviceReady ? service.presets : []).map(function(preset) { return preset.name }) })
    rows.push({ name: "modes", kind: "group", values: ["sun", "custom", "always"] })
    for (var i = 0; i < cursorRowNames.length; i++) {
      var name = cursorRowNames[i]
      if (name === "location") {
        if (shownControl("location.edit")) rows.push({ name: name, kind: "buttons", items: ["location.detect", "location.edit"] })
        continue
      }
      var control = findControl(name)
      if (control && control.visible) rows.push({ name: name, kind: control.cursorKind || "button" })
    }
    var apps = serviceReady ? service.pauseApps : []
    for (var a = 0; a < apps.length; a++) rows.push({ name: "app." + a, kind: "app", app: apps[a] })
    return rows
  }

  function cursorRowIndex(rows, name) {
    for (var i = 0; i < rows.length; i++) if (rows[i].name === name) return i
    return -1
  }

  function showCursor() {
    cursorActive = true
    placeCursor(cursorRows(), "temperatureSlider")
  }

  // On a row: its first button, or a group's chosen option.
  function placeCursor(rows, name) {
    var row = rows[Math.max(0, cursorRowIndex(rows, name))]
    cursorRow = row.name
    cursorCol = 0
    if (row.kind === "group")
      cursorCol = Math.max(0, row.values.indexOf(row.name === "presets" ? (serviceReady ? service.preset : "") : mode))
    cursorTarget = row.kind === "buttons" ? row.items[0] : row.name
    revealCursor()
  }

  function moveCursor(dy) {
    var rows = cursorRows()
    var at = cursorRowIndex(rows, cursorRow)
    var next = at < 0 ? cursorRowIndex(rows, "temperatureSlider") : Math.max(0, Math.min(rows.length - 1, at + dy))
    placeCursor(rows, rows[next].name)
  }

  // A highlighted control that has gone (Back to schedule hides itself once
  // pressed; Locus switched off elsewhere hides Off 1 h): the cursor moves to
  // its row's first control shown, or to the slider if the row has gone too.
  function repairCursor() {
    // (Not while the place field is open: its row hides until it closes.)
    if (!cursorActive || editingLocation || shownControl(cursorTarget === "header" ? "hero" : cursorTarget)) return
    var rows = cursorRows()
    placeCursor(rows, cursorRowIndex(rows, cursorRow) >= 0 ? cursorRow : "temperatureSlider")
  }
  // A moment later, once the controls have shown or hidden (a timer of the
  // panel's own: one left pending must not outlive it).
  Timer {
    id: cursorRepair
    interval: 0
    onTriggered: root.repairCursor()
  }
  Connections {
    target: root.serviceReady ? root.service : null
    ignoreUnknownSignals: true
    function onLocusOnChanged() { cursorRepair.restart() }
    function onHoldingChanged() { cursorRepair.restart() }
    function onElsewhereChanged() { cursorRepair.restart() }
    function onPauseAppsChanged() { cursorRepair.restart() }
    function onModeChanged() { cursorRepair.restart() }
  }

  // The row the cursor is on; one that has gone (a mode change, a switch
  // turned off) puts it back on the slider.
  function currentCursorRow() {
    var rows = cursorRows()
    var at = cursorRowIndex(rows, cursorRow)
    if (at >= 0) return rows[at]
    placeCursor(rows, "temperatureSlider")
    return null
  }

  function cursorSideways(dx) {
    var row = currentCursorRow()
    if (!row) return
    if (row.kind === "slider") {
      adjust(dx)
    } else if (row.kind === "buttons") {
      var at = Math.max(0, row.items.indexOf(cursorTarget))
      cursorCol = Math.max(0, Math.min(row.items.length - 1, at + dx))
      cursorTarget = row.items[cursorCol]
    } else if (row.kind === "group") {
      cursorCol = Math.max(0, Math.min(row.values.length - 1, cursorCol + dx))
    } else if (row.kind === "step") {
      var step = findControl(row.name)
      if (step.adjustable) step.stepped(dx)
    } else if (row.kind === "time") {
      if (serviceReady) service.stepTime(findControl(row.name).timeKey, dx * stepMinutes)
    }
  }

  function cursorPress() {
    var row = currentCursorRow()
    if (!row) return
    if (row.kind === "header") {
      flipSwitch()
    } else if (row.kind === "buttons" || row.kind === "button") {
      var button = findControl(row.kind === "buttons" ? cursorTarget : row.name)
      if (button && button.visible && button.enabled) button.clicked()
      repairCursor()
    } else if (row.kind === "group") {
      var value = row.values[cursorCol]
      if (!serviceReady || value === undefined) return
      if (row.name === "presets") service.setPreset(value)
      else service.setMode(value)
    } else if (row.kind === "switch") {
      findControl(row.name).toggled()
    } else if (row.kind === "app" && serviceReady) {
      service.setPausedApp(row.app, false)
      placeCursor(cursorRows(), "pause.front")
    }
  }

  // Keeps the cursor's control in view on a screen too short for the panel.
  function revealCursor() {
    var item = findControl(cursorTarget === "header" ? "hero" : cursorTarget)
    var flick = panelFlickable
    if (!item || !flick || flick.contentHeight <= flick.height) return
    var top = item.mapToItem(flick.contentItem, 0, 0).y
    var margin = Style.space(6)
    if (top < flick.contentY + margin) flick.contentY = Math.max(0, top - margin)
    else if (top + item.height > flick.contentY + flick.height - margin)
      flick.contentY = Math.min(flick.contentHeight - flick.height, top + item.height + margin - flick.height)
  }

  readonly property bool showIcon: setting("showIcon", true) !== false

  // Not zero without the icon, on either axis: Omarchy's bar leaves a slot
  // with a zero side out when Tab moves between panels (Bar.qml's
  // panelNavigationSlots; 1x0 on a top bar did).
  implicitWidth: showIcon ? button.implicitWidth : 1
  implicitHeight: showIcon ? button.implicitHeight : 1

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Timer {
    // Quickly at first (services can finish loading after the bar), then every
    // 10 s: with no service at all (Locus disabled under the indicators
    // route) it asked four times a second forever.
    property int tries: 0
    interval: tries < 40 ? 250 : 10000
    running: !root.serviceReady
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      tries++
      root.service = (root.bar && root.bar.shell && root.bar.shell.serviceFor("io.github.cwilliams5.locus")) || Registry.service
    }
  }

  // Each monitor's bar has its own panel: the service counts the open ones,
  // and ends a preview only when the last one closes.
  property bool countedOpen: false
  onOpenedChanged: {
    editingLocation = false
    cursorActive = false
    // A slider change still waiting to be saved is saved now, before the
    // close ends previews (it used to land after, with no panel open).
    if (!opened && sliderSave.running) saveSlider()
    if (!opened && serviceReady && service.nudgedTemperature) service.saveNudge()
    if (!opened && serviceReady && service.deferredPatch) service.saveDeferred()
    if (!serviceReady || opened === countedOpen) return
    countedOpen = opened
    service.panelOpened(opened)
  }

  Component.onDestruction: if (serviceReady && countedOpen) service.panelOpened(false)

  // Rows take the mouse wheel only while the panel itself doesn't scroll, or
  // scrolling down a short screen changed every row it passed over.
  property bool panelScrolls: false

  // The slider's value, saved once the wheel or drag stops: Omarchy's slider
  // reports a release for every wheel event, and each save rewrites locus.json.
  property int pendingTemp: 0
  // What the slider and its label show: a change not saved yet, else the
  // saved temperature. (Showing only the saved one made the thumb jump back
  // for the 400 ms after a drag, as PanelSlider resets to its value then.)
  readonly property int sliderTemp: pendingTemp || (serviceReady ? service.nudgedTemperature : 0) || temperature
  Timer {
    id: sliderSave
    interval: 400
    onTriggered: root.saveSlider()
  }

  function saveSlider() {
    sliderSave.stop()
    if (serviceReady && pendingTemp) service.setTemperature(pendingTemp)
    pendingTemp = 0
  }

  // The slider's wheel: whole notches, warmer up, saved once it stops; while
  // the panel scrolls, the wheel scrolls it instead (as it does over the rows).
  property real sliderWheelAccumulator: 0
  function sliderWheel(deltaY) {
    if (deltaY === 0) return
    if (panelScrolls) {
      scrollPanel(-deltaY)
      return
    }
    var steps = Util.wheelSteps(sliderWheelAccumulator, deltaY)
    sliderWheelAccumulator = steps.remainder
    if (steps.steps === 0 || !serviceReady) return
    // The same steps as the icon's wheel and the arrow keys (one waiting
    // value, not two that each saved their own).
    service.nudgeTemperature(-steps.steps * stepTemp)
  }

  // The panel's Flickable, for the wheel over the slider and for Up and Down.
  property Item panelFlickable: null
  function scrollPanel(dy) {
    var flick = panelFlickable
    if (!flick || flick.contentHeight <= flick.height) return
    flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + dy))
  }

  function clockText(milliseconds) {
    if (!milliseconds) return ""
    // Qt puts a narrow no-break space before AM/PM. The bar font lacks it, and the
    // fallback font's taller line would make any row showing a time taller.
    return new Date(milliseconds)
      .toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
      .replace(/[   ]/g, " ")
  }

  function timeText(text) {
    var parts = String(text).split(":")
    var date = new Date()
    date.setHours(Number(parts[0]), Number(parts[1]), 0, 0)
    return clockText(date.getTime())
  }

  // The slider runs from cooler on the left to warmer on the right, so more
  // fill means a stronger effect.
  function sliderValueFor(kelvin) { return minTemp + maxTemp - kelvin }

  function kelvinFor(sliderValue) {
    var kelvin = minTemp + maxTemp - sliderValue
    return Math.max(minTemp, Math.min(maxTemp, Math.round(kelvin / snapTemp) * snapTemp))
  }

  // The icon's wheel and the arrow keys: shown at once, saved once they stop
  // (Service.nudgeTemperature).
  function adjust(warmerSteps) {
    if (serviceReady) service.nudgeTemperature(-warmerSteps * stepTemp)
  }

  function flipSwitch() {
    if (!serviceReady) return
    // A slider change still waiting is saved first, without its preview,
    // which would otherwise show after the switch.
    if (sliderSave.running && pendingTemp) {
      sliderSave.stop()
      service.saveTemperature(pendingTemp)
      pendingTemp = 0
    }
    service.setEnabled(!locusOn)
  }

  // Just the place. Where it came from shows in the buttons beside it.
  function locationText() {
    var place = serviceReady ? service.location : null
    if (!place) return strings.t("location.none")
    if (place.source === "custom" && place.label === "")
      return Commons.I18n.formatNumber(place.latitude, 2) + ", " + Commons.I18n.formatNumber(place.longitude, 2)
    if (place.source === "timezone") {
      var parts = String(place.label).split("/")
      return parts[parts.length - 1].replace(/_/g, " ")
    }
    return place.label || Commons.I18n.formatNumber(place.latitude, 2) + ", " + Commons.I18n.formatNumber(place.longitude, 2)
  }


  function cycleMode() {
    if (!serviceReady) return
    var modes = ["sun", "custom", "always"]
    service.setMode(modes[(modes.indexOf(mode) + 1) % modes.length])
  }

  // Minutes as the steppers show them, like "45 min" or "At once".
  function minutesText(minutes) {
    return minutes > 0 ? strings.t("fade.minutes").arg(Commons.I18n.formatNumber(minutes, 0)) : strings.t("fade.instant")
  }

  function weekendText(minutes) {
    return minutes > 0 ? strings.t("bedtime.later").arg(Commons.I18n.formatNumber(minutes, 0)) : strings.t("bedtime.same")
  }

  function offsetText(minutes) {
    if (minutes > 0) return strings.t("start.before").arg(Commons.I18n.formatNumber(minutes, 0))
    if (minutes < 0) return strings.t("start.after").arg(Commons.I18n.formatNumber(-minutes, 0))
    return strings.t("start.at")
  }

  function statusText() {
    return Status.line(serviceReady ? service : null, function(key) { return strings.t(key) }, clockText)
  }

  // The header's own line: short for the statuses whose whole line can be
  // too long for it (it's one elided line: a time added, an app's name),
  // which then shows under the header ("Set elsewhere to 4000K unt..." lost
  // when Locus takes over).
  function headlineText() {
    var short = Status.headline(serviceReady ? service : null, function(key) { return strings.t(key) })
    // Not when it says all there is ("Turned off elsewhere" in Always mode,
    // with no time to add): it showed twice.
    return short !== null && short !== statusText() ? short : null
  }

  Item {
    id: anchorPoint
    anchors.fill: parent
  }

  BarIconButton {
    id: button
    objectName: "barIcon"
    anchors.fill: parent
    visible: root.showIcon
    bar: root.bar
    // Without its point while Locus is off, so off looks different from daytime.
    iconComponent: Component {
      ArcIcon {
        stroke: 8
        color: button.foreground
        pointColor: !root.locusOn ? "transparent" : root.nightOn ? Commons.Color.accent : button.foreground
      }
    }
    dimmed: !root.nightOn
    tooltipText: Status.tooltip(root.serviceReady ? root.service : null, function(key) { return strings.t(key) }, root.clockText, root.shownTemp)
    onPressed: function(pressedButton) {
      if (pressedButton === Qt.RightButton) root.flipSwitch()
      else root.toggle()
    }
    onWheelMoved: function(delta) {
      var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps !== 0) root.adjust(wheel.steps)
    }
  }

  // Each monitor has its own bar, so only answer the icon on this one.
  Connections {
    target: root.service
    ignoreUnknownSignals: true
    function onPanelToggleRequested(window) {
      if (anchorPoint.QsWindow.window === window) root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: anchorPoint
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(680))

    content: PanelKeyCatcher {
      id: keys
      objectName: "keyCatcher"
      // The location field takes every key while it's open.
      blocked: root.editingLocation
      implicitHeight: panelColumn.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) {
          // Hidden: Left and Right change the temperature; Up or Down shows it.
          if (dx !== 0) root.adjust(dx)
          else root.showCursor()
          return
        }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) root.cursorSideways(dx)
      }
      onActivateRequested: {
        // Held down, Enter and Space repeat (Omarchy's 250 ms, then 40 a
        // second): one press, one action, or Locus flipped on and off,
        // saving each time.
        var now = Date.now()
        if (now - root.lastActivate < 400) return
        root.lastActivate = now
        if (root.cursorActive) root.cursorPress()
        else root.flipSwitch()
      }

      // The mouse moving over the panel hides the keyboard cursor (a pointer
      // standing still while the panel scrolls under it doesn't).
      HoverHandler {
        property point last: Qt.point(-1, -1)
        onPointChanged: {
          var at = point.position
          if (last.x >= 0 && Math.abs(at.x - last.x) + Math.abs(at.y - last.y) > 2) root.cursorActive = false
          last = at
        }
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) { if (text === "m") root.cycleMode() }

      // Scrolls only when the screen is too short for everything.
      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: panelColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        onInteractiveChanged: root.panelScrolls = interactive
        Component.onCompleted: {
          root.panelScrolls = interactive
          root.panelFlickable = panelFlick
        }

      Column {
        id: panelColumn
        width: panelFlick.width
        spacing: Style.space(14)

        PanelHero {
          objectName: "hero"
          width: parent.width
          title: strings.t("title")
          meta: root.headlineText() || root.statusText()
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          iconOpacity: root.nightOn ? 1.0 : 0.5
          iconComponent: Component {
            ArcIcon {
              size: Style.font.display
              stroke: 7
              color: root.bar.foreground
              pointColor: !root.locusOn ? "transparent" : root.nightOn ? Commons.Color.accent : root.bar.foreground
            }
          }
          trailingControl: Component {
            ToggleSwitch {
              objectName: "header.switch"
              hasCursor: root.cursorAt("header")
              checked: root.locusOn
              foreground: root.bar.foreground
              onToggled: root.flipSwitch()
            }
          }
        }

        // The whole status line, when the header shows a short one.
        Text {
          objectName: "statusDetail"
          width: parent.width
          visible: root.headlineText() !== null
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: visible ? root.statusText() : ""
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
        }

        // An update installed but not running yet (the shell keeps the old
        // code until it restarts).
        Text {
          objectName: "restartNeeded"
          width: parent.width
          visible: root.serviceReady && root.service.restartNeeded
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: visible ? strings.t("update.restart").arg(root.service.installedVersion) : ""
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
        }

        // A settings file Locus can't read or save. Nothing is saved over it
        // until it's fixed; the service also sends one notification.
        Text {
          objectName: "settingsProblem"
          width: parent.width
          visible: text !== ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: root.serviceReady ? root.service.settingsProblem : ""
          color: Commons.Color.urgent
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
        }

        // Holds: a set time, or the rest of the night, then back to the schedule.
        Flow {
          width: parent.width
          spacing: Style.space(8)

          Button {
            objectName: "hold.off"
            hasCursor: root.cursorAt(objectName)
            visible: root.locusOn
            text: strings.t("hold.off")
            tooltipText: strings.t("hold.offTip")
            bordered: true
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            onClicked: if (root.serviceReady) root.service.hold("off", 60)
          }

          Button {
            objectName: "hold.on"
            hasCursor: root.cursorAt(objectName)
            text: strings.t("hold.on")
            tooltipText: strings.t("hold.onTip")
            bordered: true
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            onClicked: if (root.serviceReady) root.service.hold("on", 60)
          }

          Button {
            objectName: "hold.movie"
            hasCursor: root.cursorAt(objectName)
            text: strings.t("hold.movie")
            tooltipText: strings.t("hold.movieTip").arg(root.serviceReady ? root.service.movieTemp : 5000)
            bordered: true
            selected: root.serviceReady && root.service.movie
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            onClicked: if (root.serviceReady) root.service.hold("movie", 0)
          }

          Button {
            objectName: "hold.morning"
            hasCursor: root.cursorAt(objectName)
            visible: root.serviceReady && root.service.canHoldUntilMorning
            text: strings.t("hold.morning")
            tooltipText: strings.t("hold.morningTip")
            bordered: true
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            onClicked: if (root.serviceReady) root.service.hold("morning", 0)
          }

          // Ends a hold, or hands the screen back after something else set it.
          Button {
            objectName: "resumeButton"
            hasCursor: root.cursorAt(objectName)
            visible: root.serviceReady && (root.service.holding || root.service.elsewhere)
            text: root.locusOn ? strings.t("hold.resume") : strings.t("hold.end")
            tooltipText: root.locusOn ? strings.t("hold.resumeTip") : strings.t("hold.endTip")
            bordered: true
            selected: true
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            onClicked: if (root.serviceReady) root.service.hold("clear", 0)
          }
        }

        // The day at a glance, noon to noon: the warm hours and their fades,
        // bedtime and dimming, and a mark for now. Worked out when the panel
        // opens or a setting changes; only the mark moves after that.
        Item {
          id: dayView
          width: parent.width
          visible: root.serviceReady && root.service.scheduled
          implicitHeight: strip.height + Style.space(4) + dayLabels.height

          readonly property int samples: 288
          readonly property real stepMs: 300000
          readonly property real spanMs: samples * stepMs
          property var view: null
          property real nowMs: Date.now()

          function refresh() {
            if (!root.serviceReady || !root.opened || !visible) return
            nowMs = Date.now()
            view = root.service.dayView(nowMs, stepMs, samples)
            strip.requestPaint()
          }

          function xFor(ms) {
            return view ? Math.max(0, Math.min(width, (ms - view.from) / spanMs * width)) : 0
          }

          onVisibleChanged: refresh()
          onWidthChanged: strip.requestPaint()
          Component.onCompleted: refresh()

          // Settings can change several times a second (the wheel on a stepper).
          Timer {
            id: dayRefresh
            interval: 150
            onTriggered: dayView.refresh()
          }

          Connections {
            target: root.serviceReady ? root.service : null
            ignoreUnknownSignals: true
            function onSettingsChanged() { dayRefresh.restart() }
            function onLocationChanged() { dayRefresh.restart() }
          }

          Connections {
            target: root
            function onOpenedChanged() { if (root.opened) dayView.refresh() }
          }

          // Once a minute while the panel is open: move the mark, and start a
          // new day at noon.
          Timer {
            interval: 60000
            repeat: true
            running: root.opened && dayView.visible
            onTriggered: {
              if (dayView.view && Date.now() - dayView.view.from >= dayView.spanMs) dayView.refresh()
              else dayView.nowMs = Date.now()
            }
          }

          Canvas {
            id: strip
            width: parent.width
            height: Style.space(14)
            renderStrategy: Canvas.Cooperative

            onPaint: {
              var ctx = getContext("2d")
              ctx.reset()
              var view = dayView.view
              if (!view || width <= 0) return
              var radius = height / 2
              ctx.save()
              ctx.beginPath()
              ctx.roundedRect(0, 0, width, height, radius, radius)
              ctx.clip()
              ctx.fillStyle = Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
              ctx.fillRect(0, 0, width, height)
              var slice = width / view.samples.length
              for (var i = 0; i < view.samples.length; i++) {
                var paint = root.service.viewPaint(view.samples[i])
                if (paint.a <= 0) continue
                ctx.fillStyle = Qt.rgba(paint.r, paint.g, paint.b, paint.a)
                ctx.fillRect(Math.floor(i * slice), 0, Math.ceil(slice) + 1, height)
              }
              ctx.restore()
            }
          }

          Rectangle {
            id: nowMark
            width: Math.max(2, Style.space(2))
            height: strip.height + Style.space(4)
            y: -Style.space(2)
            radius: width / 2
            x: Math.max(0, Math.min(dayView.width - width, dayView.xFor(dayView.nowMs) - width / 2))
            color: root.bar.foreground
          }

          // 6 PM, midnight and 6 AM, in the panel's clock format.
          Item {
            id: dayLabels
            width: parent.width
            y: strip.height + Style.space(4)
            height: captionMetrics.height

            FontMetrics {
              id: captionMetrics
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
            }

            Repeater {
              model: [18, 24, 30]

              delegate: Text {
                required property int modelData
                // The clock time itself, so a day the clocks change on still lines up.
                readonly property real at: {
                  if (!dayView.view) return 0
                  var start = new Date(dayView.view.from)
                  return new Date(start.getFullYear(), start.getMonth(), start.getDate() + Math.floor(modelData / 24), modelData % 24).getTime()
                }
                textFormat: Text.PlainText
                text: root.clockText(at)
                color: Qt.darker(root.bar.foreground, 1.4)
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                x: Math.max(0, Math.min(dayLabels.width - implicitWidth, dayView.xFor(at) - implicitWidth / 2))
              }
            }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: Math.max(temperatureHeader.implicitHeight, temperatureValue.implicitHeight)

            PanelSectionHeader {
              id: temperatureHeader
              text: root.serviceReady && root.service.movie ? strings.t("movie.temperature")
                : root.bedtimeNow ? strings.t("bedtime.temperatureNow") : strings.t("temperature")
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              id: temperatureValue
              textFormat: Text.PlainText
              text: strings.t("kelvin").arg(slider.dragging ? root.kelvinFor(slider.liveValue) : root.sliderTemp)
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Item {
            width: parent.width
            implicitHeight: slider.implicitHeight

            CursorSurface {
              objectName: "temperatureSlider.cursor"
              anchors.fill: parent
              anchors.margins: -Style.space(4)
              hasCursor: root.cursorAt("temperatureSlider")
              foreground: root.bar.foreground
            }

            PanelSlider {
              id: slider
              objectName: "temperatureSlider"
              bar: root.bar
              width: parent.width
              minimum: root.minTemp
              maximum: root.maxTemp
              step: root.stepTemp
              integer: true
              value: root.sliderValueFor(root.sliderTemp)
              onMoved: function(sliderValue) { if (root.serviceReady) root.service.preview(root.kelvinFor(sliderValue)) }
              onReleased: function(sliderValue) {
                root.pendingTemp = root.kelvinFor(sliderValue)
                sliderSave.restart()
              }
            }

            // The wheel over the slider, taken before Omarchy's PanelSlider
            // (which steps 100K per event, a touchpad's tiny ones and
            // sideways swipes included, and swallows the panel's scrolling).
            // Clicks and drags pass through to the slider.
            MouseArea {
              anchors.fill: slider
              acceptedButtons: Qt.NoButton
              onWheel: function(wheel) {
                root.sliderWheel(wheel.angleDelta.y)
                wheel.accepted = true
              }
            }
          }

          // One click to a common temperature, mildest first like the slider.
          ButtonGroup {
            objectName: "presets"
            cursorIndex: root.cursorAt("presets") ? root.cursorCol : -1
            value: root.serviceReady ? root.service.preset : ""
            focusable: false
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            options: (root.serviceReady ? root.service.presets : []).map(function(preset) {
              return { value: preset.name, label: strings.t("preset." + preset.name), tooltip: strings.t("kelvin").arg(preset.kelvin) }
            })
            onChanged: function(value) { if (root.serviceReady) root.service.setPreset(value) }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: strings.t("schedule")
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          ButtonGroup {
            objectName: "modes"
            cursorIndex: root.cursorAt("modes") ? root.cursorCol : -1
            value: root.mode
            focusable: false
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            options: [
              { value: "sun", label: strings.t("mode.sun") },
              { value: "custom", label: strings.t("mode.custom") },
              { value: "always", label: strings.t("mode.always") }
            ]
            onChanged: function(value) { if (root.serviceReady) root.service.setMode(value) }
          }

          TimeRow {
            objectName: "row.onTime"
            visible: root.mode === "custom"
            label: strings.t("time.on")
            timeKey: "onTime"
            timeValue: root.serviceReady ? root.service.onTime : ""
          }

          TimeRow {
            objectName: "row.offTime"
            visible: root.mode === "custom"
            label: strings.t("time.off")
            timeKey: "offTime"
            timeValue: root.serviceReady ? root.service.offTime : ""
          }

          // The sun's times, shown rather than explained.
          Item {
            width: parent.width
            visible: root.mode === "sun" && root.serviceReady && root.service.location !== null
            implicitHeight: sunsetText.implicitHeight

            Text {
              id: sunsetText
              textFormat: Text.PlainText
              anchors.left: parent.left
              text: "󰖛  " + root.clockText(root.serviceReady ? root.service.sunset : 0)
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
            }

            Text {
              textFormat: Text.PlainText
              anchors.right: parent.right
              text: "󰖜  " + root.clockText(root.serviceReady ? root.service.sunrise : 0)
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
            }
          }

          StepRow {
            objectName: "row.offset"
            visible: root.mode === "sun"
            label: strings.t("start")
            valueText: root.offsetText(root.serviceReady ? root.service.sunsetOffset : 0)
            onStepped: function(direction) { if (root.serviceReady) root.service.stepSunsetOffset(direction * root.stepMinutes) }
          }

          SwitchRow {
            objectName: "row.ramp"
            visible: root.mode !== "always"
            label: strings.t("ramp")
            checked: root.serviceReady && root.service.ramp
            onToggled: if (root.serviceReady) root.service.setRamp(!root.service.ramp)
          }

          SwitchRow {
            objectName: "row.twilight"
            visible: root.mode === "sun" && root.serviceReady && root.service.ramp
            label: strings.t("twilight")
            checked: root.serviceReady && root.service.twilight
            onToggled: if (root.serviceReady) root.service.setTwilight(!root.service.twilight)
          }

          // With twilight, the lengths follow the sun and only show tonight's.
          StepRow {
            objectName: "row.fadeIn"
            visible: root.mode !== "always" && root.serviceReady && root.service.ramp
            readonly property bool dusk: root.serviceReady && root.service.followsTwilight
            adjustable: !dusk
            label: dusk ? strings.t("fade.inDusk") : strings.t("fade.in")
            valueText: root.minutesText(root.serviceReady ? (dusk ? root.service.fadeInNow : root.service.fadeIn) : 0)
            onStepped: function(direction) { if (root.serviceReady) root.service.stepFade("fadeIn", direction * root.fadeStepMinutes) }
          }

          StepRow {
            objectName: "row.fadeOut"
            visible: root.mode !== "always" && root.serviceReady && root.service.ramp
            readonly property bool dawn: root.serviceReady && root.service.followsTwilight
            adjustable: !dawn
            label: dawn ? strings.t("fade.outDawn") : strings.t("fade.out")
            valueText: root.minutesText(root.serviceReady ? (dawn ? root.service.fadeOutNow : root.service.fadeOut) : 0)
            onStepped: function(direction) { if (root.serviceReady) root.service.stepFade("fadeOut", direction * root.fadeStepMinutes) }
          }

          Item {
            width: parent.width
            visible: root.mode === "sun" && !root.editingLocation
            implicitHeight: Math.max(placeText.implicitHeight, editButton.implicitHeight)

            Text {
              id: placeText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: locationButtons.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: "󰍎  " + root.locationText()
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
            }

            Row {
              id: locationButtons
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              Button {
                objectName: "location.detect"
                hasCursor: root.cursorAt(objectName)
                iconText: "󰆤"
                tooltipText: strings.t("location.detect")
                bordered: true
                selected: root.serviceReady && root.service.autoLocation
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                onClicked: if (root.serviceReady) root.service.setAutoLocation(!root.service.autoLocation)
              }

              Button {
                id: editButton
                objectName: "location.edit"
                hasCursor: root.cursorAt(objectName)
                iconText: "󰏫"
                tooltipText: strings.t("location.edit")
                bordered: true
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                // Here rather than on root: the field lives inside the panel's
                // content, which root can't see into.
                onClicked: {
                  var place = root.serviceReady ? root.service.location : null
                  root.locationPrefill = place && place.source === "custom" ? place.latitude + ", " + place.longitude : ""
                  root.locationInvalid = false
                  root.editingLocation = true
                }
              }
            }
          }

          // The location field (LocationField.qml, not a native text input),
          // made fresh each time editing starts.
          Loader {
            id: locationEditor
            width: parent.width
            active: root.mode === "sun" && root.editingLocation
            visible: active
            sourceComponent: Component {
              LocationField {
                objectName: "locationField"
                placeholderText: strings.t("location.placeholder")
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                Component.onCompleted: {
                  text = root.locationPrefill
                  forceActiveFocus()
                }
                onEdited: root.locationInvalid = false
                onAccepted: {
                  // Empty goes back to finding it automatically. A city stays
                  // open until it's found. Anything unreadable stays selected,
                  // ready to be typed over.
                  var result = root.serviceReady ? root.service.setLocation(text) : "invalid"
                  root.locationInvalid = result === "invalid"
                  if (result === "ok") {
                    root.editingLocation = false
                    keys.forceActiveFocus()
                  } else if (result === "invalid") {
                    selectAll()
                  }
                }
                onEscaped: {
                  root.editingLocation = false
                  keys.forceActiveFocus()
                }
              }
            }
          }

          // How a city lookup is going.
          Text {
            objectName: "locationStatus"
            width: parent.width
            visible: locationEditor.active && root.serviceReady && (root.locationInvalid || root.service.lookupState !== "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: !root.serviceReady ? "" : root.locationInvalid ? strings.t("location.invalid")
              : root.service.lookupState === "searching" ? strings.t("location.searching")
              : root.service.lookupState === "notfound" ? strings.t("location.notFound").arg(root.service.lookupQuery)
              : root.service.lookupState === "refused" ? strings.t("location.refused")
              : strings.t("location.failed")
            color: Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
          }

          Connections {
            target: root.serviceReady ? root.service : null
            ignoreUnknownSignals: true
            function onLookupFinished(found) {
              if (!root.editingLocation) return
              if (found) {
                root.editingLocation = false
                keys.forceActiveFocus()
              } else if (locationEditor.item) {
                locationEditor.item.selectAll()
              }
            }
          }
        }

        PanelSeparator {
          visible: root.mode !== "always"
          foreground: root.bar.foreground
        }

        // Later in the night: a second, warmer level, and dimming.
        Column {
          width: parent.width
          spacing: Style.space(10)
          visible: root.mode !== "always"

          SwitchRow {
            objectName: "row.bedtime"
            label: strings.t("bedtime.level")
            checked: root.serviceReady && root.service.bedtime
            onToggled: if (root.serviceReady) root.service.setBedtime(!root.service.bedtime)
          }

          TimeRow {
            objectName: "row.bedtimeAt"
            visible: root.serviceReady && root.service.bedtime
            label: strings.t("bedtime.at")
            timeKey: "bedtimeAt"
            timeValue: root.serviceReady ? root.service.bedtimeAt : ""
          }

          StepRow {
            objectName: "row.bedtimeTemperature"
            visible: root.serviceReady && root.service.bedtime
            label: strings.t("bedtime.temperature")
            valueText: strings.t("kelvin").arg(root.serviceReady ? root.service.bedtimeTemperature : 2200)
            onStepped: function(direction) { if (root.serviceReady) root.service.stepBedtimeTemperature(direction * root.stepTemp) }
          }

          StepRow {
            objectName: "row.weekend"
            visible: root.serviceReady && root.service.bedtime
            label: strings.t("bedtime.weekend")
            valueText: root.weekendText(root.serviceReady ? root.service.weekendDelay : 0)
            onStepped: function(direction) { if (root.serviceReady) root.service.stepWeekendDelay(direction * root.stepMinutes) }
          }

          SwitchRow {
            objectName: "row.dim"
            label: strings.t("dim.level")
            checked: root.serviceReady && root.service.dim
            onToggled: if (root.serviceReady) root.service.setDim(!root.service.dim)
          }

          TimeRow {
            objectName: "row.dimFrom"
            visible: root.serviceReady && root.service.dim
            label: strings.t("dim.from")
            timeKey: "dimFrom"
            timeValue: root.serviceReady ? root.service.dimFrom : ""
          }

          StepRow {
            objectName: "row.dimPercent"
            visible: root.serviceReady && root.service.dim
            label: strings.t("dim.percent")
            valueText: strings.t("percent").arg(root.serviceReady ? root.service.dimPercent : 80)
            onStepped: function(direction) { if (root.serviceReady) root.service.stepDimPercent(direction * 5) }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        // Apps that need true colour: the screen stays neutral while one is in front.
        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: strings.t("pause")
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          SwitchRow {
            objectName: "row.pauseFullscreen"
            label: strings.t("pause.fullscreen")
            checked: root.serviceReady && root.service.pauseFullscreen
            onToggled: if (root.serviceReady) root.service.setPauseFullscreen(!root.service.pauseFullscreen)
          }

          // The app in front, with a button to add it to the list or take it off.
          Item {
            width: parent.width
            implicitHeight: Math.max(frontText.implicitHeight, frontButton.implicitHeight)

            Text {
              id: frontText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: frontButton.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: "󰖯  " + (root.serviceReady && root.service.frontLabel !== "" ? root.service.frontLabel : strings.t("pause.none"))
              color: root.bar.foreground
              opacity: root.serviceReady && root.service.frontAppPausable ? 1 : 0.6
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
            }

            Button {
              id: frontButton
              objectName: "pause.front"
              hasCursor: root.cursorAt(objectName)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              iconText: "󰏤"
              tooltipText: root.serviceReady && root.service.frontAppListed ? strings.t("pause.frontStop") : strings.t("pause.front")
              bordered: true
              selected: root.serviceReady && root.service.frontAppListed
              enabled: root.serviceReady && root.service.frontAppPausable
              opacity: enabled ? 1 : 0.5
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              onClicked: if (root.serviceReady) root.service.toggleFrontApp()
            }
          }

          Repeater {
            model: root.serviceReady ? root.service.pauseApps : []

            delegate: Item {
              id: appRow
              required property string modelData
              required property int index
              objectName: "app." + index
              width: parent.width
              implicitHeight: Math.max(appText.implicitHeight, removeButton.implicitHeight)

              Text {
                id: appText
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.right: removeButton.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: appRow.modelData
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }

              Button {
                id: removeButton
                objectName: "pause.remove"
                hasCursor: root.cursorAt(appRow.objectName)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconText: "󰅖"
                tooltipText: strings.t("pause.remove")
                bordered: true
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                onClicked: if (root.serviceReady) root.service.setPausedApp(appRow.modelData, false)
              }
            }
          }
        }
      }
      }
    }
  }

  // The keyboard cursor's highlight behind a row, a little larger than it.
  component RowCursor: CursorSurface {
    anchors.fill: parent
    anchors.margins: -Style.space(4)
    z: -1
    foreground: root.bar.foreground
  }

  // A label with − and + buttons either side of its value; scrolling steps too.
  component StepRow: Item {
    id: stepRow

    readonly property string cursorKind: "step"
    property string label: ""
    property string valueText: ""
    // False shows the value alone, without the buttons.
    property bool adjustable: true
    signal stepped(int direction)

    width: parent.width
    // The buttons' height even when hidden, so the rows stay evenly spaced.
    implicitHeight: Math.max(stepLabel.implicitHeight, stepDown.implicitHeight)

    RowCursor { hasCursor: root.cursorAt(stepRow.objectName) }

    Text {
      id: stepLabel
      textFormat: Text.PlainText
      text: stepRow.label
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      anchors.left: parent.left
      anchors.right: stepButtons.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
    }

    Row {
      id: stepButtons
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(8)

      Button {
        id: stepDown
        objectName: "down"
        visible: stepRow.adjustable
        text: "−"
        bordered: true
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onClicked: stepRow.stepped(-1)
      }

      Text {
        textFormat: Text.PlainText
        text: stepRow.valueText
        width: Style.space(132)
        horizontalAlignment: Text.AlignHCenter
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        // A value too long for the box shrinks a little rather than losing
        // its end ("15 min before sunset" was cut off).
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: Style.font.caption
        elide: Text.ElideRight
        anchors.verticalCenter: parent.verticalCenter
      }

      Button {
        objectName: "up"
        visible: stepRow.adjustable
        text: "+"
        bordered: true
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onClicked: stepRow.stepped(1)
      }
    }

    // Whole notches only (a touchpad sends many small events), up and down
    // only (a sideways swipe used to count as down).
    property real wheelAccumulator: 0
    function wheel(deltaY) {
      if (!stepRow.adjustable || root.panelScrolls || deltaY === 0) return
      var steps = Util.wheelSteps(stepRow.wheelAccumulator, deltaY)
      stepRow.wheelAccumulator = steps.remainder
      if (steps.steps !== 0) stepRow.stepped(steps.steps > 0 ? 1 : -1)
    }
    WheelHandler {
      enabled: stepRow.adjustable && !root.panelScrolls
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(event) { stepRow.wheel(event.angleDelta.y) }
    }
  }

  component SwitchRow: Item {
    id: switchRow

    readonly property string cursorKind: "switch"
    property string label: ""
    property bool checked: false
    signal toggled()

    width: parent.width
    implicitHeight: Math.max(switchLabel.implicitHeight, rowSwitch.implicitHeight)

    RowCursor { hasCursor: root.cursorAt(switchRow.objectName) }

    Text {
      id: switchLabel
      textFormat: Text.PlainText
      text: switchRow.label
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    ToggleSwitch {
      id: rowSwitch
      objectName: "switch"
      checked: switchRow.checked
      foreground: root.bar.foreground
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      onToggled: switchRow.toggled()
    }
  }

  component TimeRow: Item {
    id: timeRow

    readonly property string cursorKind: "time"
    property string label: ""
    property string timeKey: ""
    property string timeValue: ""

    width: parent.width
    implicitHeight: Math.max(timeLabel.implicitHeight, earlier.implicitHeight)

    RowCursor { hasCursor: root.cursorAt(timeRow.objectName) }

    Text {
      id: timeLabel
      textFormat: Text.PlainText
      text: timeRow.label
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    Row {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(8)

      Button {
        id: earlier
        objectName: "down"
        text: "−"
        bordered: true
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onClicked: if (root.serviceReady) root.service.stepTime(timeRow.timeKey, -root.stepMinutes)
      }

      Text {
        textFormat: Text.PlainText
        text: root.timeText(timeRow.timeValue)
        width: Style.space(76)
        horizontalAlignment: Text.AlignHCenter
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        anchors.verticalCenter: parent.verticalCenter
      }

      Button {
        objectName: "up"
        text: "+"
        bordered: true
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onClicked: if (root.serviceReady) root.service.stepTime(timeRow.timeKey, root.stepMinutes)
      }
    }

    property real wheelAccumulator: 0
    function wheel(deltaY) {
      if (!root.serviceReady || root.panelScrolls || deltaY === 0) return
      var steps = Util.wheelSteps(timeRow.wheelAccumulator, deltaY)
      timeRow.wheelAccumulator = steps.remainder
      if (steps.steps !== 0) root.service.stepTime(timeRow.timeKey, steps.steps > 0 ? root.stepMinutes : -root.stepMinutes)
    }
    WheelHandler {
      enabled: !root.panelScrolls
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(event) { timeRow.wheel(event.angleDelta.y) }
    }
  }
}
