import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The panel's one-line location field, without a native Qt text input. Qt
// 6.12's editable TextInput/TextField reads offered clipboard text by itself
// whenever the clipboard changes, with no size or time limit (the Omarchy
// plugin marketplace blocks them for that). This field never touches the
// clipboard on its own: its text is a QML string, drawn as plain Text. A
// paste (Ctrl+V, Shift+Insert, or a middle-click for the primary selection)
// runs wl-paste under a 2-second limit of its own, at most 256 bytes, and
// its whole process group is killed when it ends, times out or is cancelled.
// Typing, Backspace, losing focus or closing cancel a paste still under way,
// and a cancelled paste's output is dropped, whatever it had read by then.
//
// It looks like the shell's TextField: the same fill, border and padding.
FocusScope {
  id: root

  property string text: ""
  property string placeholderText: ""
  property int maxLength: 120
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  // The whole text is selected: the next key replaces it (an unreadable entry,
  // ready to be typed over).
  property bool selected: false

  signal accepted()   // Enter
  signal escaped()    // Esc
  signal edited()     // typed, deleted or pasted

  readonly property int pasteMaxBytes: 256
  readonly property bool _focused: activeFocus
  readonly property bool _hot: pointer.containsMouse
  readonly property var _borderSpec: Border.controlSpec(_focused ? "focus" : (_hot ? "hover-cursor" : "normal"), foreground, accent)
  readonly property real _padX: Style.spacing.controlPaddingX
  readonly property real _padY: Style.spacing.inputPaddingY

  activeFocusOnTab: true
  implicitWidth: Style.space(200)
  implicitHeight: shown.implicitHeight + _padY * 2 + Border.top(_borderSpec) + Border.bottom(_borderSpec)

  function selectAll() { selected = text !== "" }

  // Typed or pasted text, as the field takes it: printable characters only.
  function type(chars) {
    cancelPaste()
    var clean = String(chars).replace(/[\x00-\x1f\x7f]/g, "")
    if (clean === "") return
    var base = selected ? "" : text
    selected = false
    text = (base + clean).slice(0, maxLength)
    edited()
  }

  // Backspace: the last character, or with Ctrl the last word (and the
  // spaces or commas before it), as in a native field; all of a selection.
  function erase(word) {
    cancelPaste()
    if (selected) text = ""
    else if (word) text = text.replace(/[^\s,]*[\s,]*$/, "")
    else text = text.slice(0, -1)
    selected = false
    edited()
  }

  // The paste under way (a process made for it), or null. Each paste has its
  // own, so a cancelled one's output can't be taken for the next one's. (A
  // cancelled paste has none in practice: head -c holds a partial read until
  // it has all its bytes or the input ends, and it's killed first. What this
  // covers is a paste ending just as it's cancelled.)
  property var pasteRun: null

  function cancelPaste() {
    var run = pasteRun
    pasteRun = null
    if (run) run.running = false
  }

  function paste(primary) {
    cancelPaste()
    if (!enabled) return
    // The outer timeout makes its own process group (no --foreground): the
    // shell's kill of its own group at the end (kill 0: never by its parent's
    // pid, which is someone else's if the outer timeout died before the shell
    // started), and the timeout's own on its limit or when stopped (SIGTERM),
    // take the shell and head with them. wl-paste has a deadline
    // of its own: the inner timeout makes a group of its own too, and kills
    // it whole at 2 s, wl-paste and the `cat` it forks to do the reading.
    // That holds even if the outer timeout is killed outright (this field
    // destroyed mid-paste, when Quickshell kills the process it started):
    // once wl-paste's group is gone, head sees the end and the shell's
    // group kill follows. One byte over the limit tells a long clipboard
    // apart.
    var run = pasteProcess.createObject(root, { command: ["timeout", "-k", "1", "2", "sh", "-c",
      'timeout -s KILL 2 wl-paste --no-newline --type text/plain "$@" 2>/dev/null | head -c ' + (pasteMaxBytes + 1)
        + '; kill -KILL 0 2>/dev/null',
      "sh"].concat(primary ? ["--primary"] : []) })
    if (!run) return
    run.stdout.streamFinished.connect(function() {
      if (root.pasteRun === run) {
        root.pasteRun = null
        root.pasted(run.stdout.text)
      }
      run.destroy()
    })
    pasteRun = run
    run.running = true
  }

  // UTF-8 bytes, as wl-paste was capped: a character count let a long
  // clipboard of non-Latin text through, cut.
  function byteLength(text) {
    try {
      return encodeURIComponent(text).replace(/%[0-9A-F]{2}/g, "x").length
    } catch (error) {
      return pasteMaxBytes + 1  // a broken character (a lone surrogate): refused
    }
  }

  function pasted(value) {
    var whole = String(value)
    // Too long for a place (a whole document copied), or for what the field
    // holds: nothing is pasted, rather than a cut-off piece.
    if (whole === "" || byteLength(whole) > pasteMaxBytes) return
    var line = whole.replace(/[\r\n\t]+/g, " ").trim()
    if ((selected ? 0 : text.length) + line.length > maxLength) return
    type(line)
  }

  onActiveFocusChanged: if (!activeFocus) cancelPaste()
  onEnabledChanged: if (!enabled) cancelPaste()
  Component.onDestruction: cancelPaste()

  Component {
    id: pasteProcess
    Process {
      stdout: StdioCollector { waitForEnd: true }
    }
  }

  Keys.onPressed: function(event) {
    if (root.handleKey(event.key, event.modifiers, event.text, event.isAutoRepeat)) event.accepted = true
  }

  // A key press, as the field handles it; true when it's taken. A held Enter,
  // Ctrl+V or Shift+Insert acts once, not at every key repeat (a city lookup
  // or a paste each time); held keys that type or erase still repeat.
  function handleKey(key, modifiers, text, autoRepeat) {
    var ctrl = (modifiers & Qt.ControlModifier) !== 0
    if (key === Qt.Key_Return || key === Qt.Key_Enter) { if (!autoRepeat) root.accepted(); return true }
    if (key === Qt.Key_Escape) { cancelPaste(); root.escaped(); return true }
    if (key === Qt.Key_Backspace) { root.erase(ctrl); return true }
    if ((ctrl && key === Qt.Key_V) || ((modifiers & Qt.ShiftModifier) && key === Qt.Key_Insert)) {
      if (!autoRepeat) root.paste(false)
      return true
    }
    if (ctrl && key === Qt.Key_A) { root.selectAll(); return true }
    if (key === Qt.Key_Tab || key === Qt.Key_Backtab) return false  // focus moves on
    if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return false  // shortcuts aren't text
    if (text.length > 0 && !/[\x00-\x1f\x7f]/.test(text)) {
      root.type(text)
      return true
    }
    return false
  }

  BorderSurface {
    anchors.fill: parent
    color: Style.controlFill(root._focused, root._hot, root.foreground, root.accent)
    borderSpec: root._borderSpec
    radius: Style.cornerRadius
  }

  Item {
    id: viewport
    anchors.fill: parent
    anchors.leftMargin: root._padX + Border.left(root._borderSpec)
    anchors.rightMargin: root._padX + Border.right(root._borderSpec)
    clip: true

    Rectangle {
      // The selection, behind the text.
      visible: root.selected
      x: shown.x
      width: shown.implicitWidth
      height: shown.implicitHeight
      anchors.verticalCenter: parent.verticalCenter
      color: Style.selectionFillFor(root.foreground, root.accent)
    }

    Text {
      id: shown
      anchors.verticalCenter: parent.verticalCenter
      // The end of a long value stays in view, next to the cursor.
      x: Math.min(0, viewport.width - implicitWidth - caret.width - 1)
      textFormat: Text.PlainText
      text: root.text === "" ? root.placeholderText : root.text
      color: root.text === "" ? Qt.darker(root.foreground, 1.6) : root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    Rectangle {
      id: caret
      visible: root.activeFocus && !root.selected
      width: Math.max(1, Math.round(Style.font.body / 12))
      height: shown.font.pixelSize + 2
      anchors.verticalCenter: parent.verticalCenter
      x: root.text === "" ? 0 : shown.x + shown.implicitWidth + 1
      color: root.accent
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.IBeamCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onPressed: function(mouse) {
      root.forceActiveFocus()
      root.selected = false
      if (mouse.button === Qt.MiddleButton) root.paste(true)
    }
  }
}
