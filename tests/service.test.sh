#!/bin/bash
# The real Service.qml and Panel.qml in a throwaway Quickshell, driven through
# Locus's own IPC commands and a few test seams. Node tests cover Model.js;
# this covers what only shows when the QML runs: the engine against a
# hyprsunset (tests/fake-hyprsunset.py, over the same socket protocol), how the
# settings files are read, saved and protected, the panel's status line, and
# what Locus leaves behind when it's removed.
#
# Nothing can reach the desktop or the user's files:
# - Qt's offscreen platform, so no window appears; Omarchy's KeyboardPanel (a
#   full-screen layer-shell surface) is swapped for a stub that builds the
#   panel's content in place; every other Ui component is Omarchy's own.
# - HOME and every XDG folder, XDG_RUNTIME_DIR included, point into a
#   throwaway folder, and HYPRLAND_INSTANCE_SIGNATURE is a made-up name, so
#   hyprsunset's socket path is a scratch one served by the fake and no
#   Hyprland socket exists for Quickshell to reach.
# - Logging stand-ins for every command Locus can run come first on PATH;
#   the test fails if any ran but the expected ones.
# - With no bus address and its own XDG_RUNTIME_DIR, the test Quickshell finds
#   no session bus (libdbus's fallback is that folder's `bus`, and there is
#   none). The suite checks this itself: Quickshell isn't started while the
#   script still has a bus address, a display or a GTK theme, and right after
#   the first start the running process's own environment is read; either
#   failing stops the run at once.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
dir=$(mktemp -d -t locus-service.XXXXXX) || exit 1
qs_pid=""
# Kills only processes of this run: each PID given is checked against its own
# environment, which names this run's scratch folder (HOME, XDG_RUNTIME_DIR or
# PATH), so a recorded PID that has since been reused by another process is
# left alone.
kill_ours() {
  local p
  for p in "$@"; do
    [ -n "$p" ] && grep -qaF -- "$dir/" "/proc/$p/environ" 2>/dev/null && kill "$p" 2>/dev/null
  done
  return 0
}
cleanup() {
  kill_ours "$qs_pid"
  [ -f "$dir/state/server.pid" ] && kill_ours "$(cat "$dir/state/server.pid")"
  [ -f "$dir/state/hyprland.pid" ] && kill_ours "$(cat "$dir/state/hyprland.pid")"
  # shellcheck disable=SC2046
  kill_ours $(cat "$dir/state/fakes.pids" "$dir/state/hung.pids" 2>/dev/null)
  # A fallback for a fake whose PID was never recorded: the pattern is this
  # run's own scratch path, which nothing else uses.
  pkill -f "fake-hyprsunset.py $dir/" 2>/dev/null
  if [ -n "${KEEP:-}" ]; then echo "kept: $dir"; else chmod -R u+w "$dir" 2>/dev/null; rm -rf "$dir"; fi
}
trap cleanup EXIT

mkdir -p "$dir/repo"
(cd "$repo" && tar --exclude=.git --exclude=media --exclude=branding --exclude=preview.png -cf - .) | (cd "$dir/repo" && tar -xf -)

home="$dir/home"
state="$dir/state"
settings_dir="$home/.local/state/omarchy/settings"
signature=locustest
sock="$dir/run/hypr/$signature/.hyprsunset.sock"
# The note Locus keeps of the screen for the next instance (Model.noteText).
note="$dir/run/locus/note-$signature"
mkdir -p "$dir/cfg/Ui" "$home/.config/omarchy" "$home/.config/hypr" "$settings_dir" "$home/.cache" "$home/.local/share" "$dir/bin" "$dir/run/hypr/$signature" "$state"
chmod 700 "$dir/run"
ln -s /usr/share/omarchy/shell/Commons "$dir/cfg/Commons"
for f in /usr/share/omarchy/shell/Ui/*; do
  [ "$(basename "$f")" = KeyboardPanel.qml ] || ln -s "$f" "$dir/cfg/Ui/"
done
cat > "$dir/cfg/Ui/KeyboardPanel.qml" <<'EOF'
import QtQuick
// Test stand-in for Omarchy's KeyboardPanel: the properties Locus's panel
// uses, its content built at once, and never a window.
Item {
  id: root
  required property Item anchorItem
  property var owner: null
  property QtObject bar: null
  property bool open: false
  property Item focusTarget: null
  property int contentWidth: 340
  property int contentHeight: 700
  property Component content: null
  readonly property Item loadedContent: loader.item
  readonly property real loadedContentHeight: loader.item ? loader.item.implicitHeight : 0
  function fittedContentWidth(w) { return w }
  function fittedContentHeight(h, max) { return Math.min(h, max) }
  width: contentWidth
  height: 2000
  Loader { id: loader; sourceComponent: root.content; width: root.contentWidth; height: 2000 }
}
EOF

# Every command Locus runs, logged. hyprctl answers hyprsunset requests from
# the fake's files (Locus falls back to it when the socket fails) and keeps
# Hyprland's screen_shader in a file; uwsm-app "starts" hyprsunset: after a
# second the fake serves the socket, and like the real one it starts at 6000K.
for c in omarchy notify-send curl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.txt"\n' "$c" "$dir" > "$dir/bin/$c"
  chmod +x "$dir/bin/$c"
done
# wl-paste: prints what "$state/clip" holds; with "$state/clipslow", its first
# three characters at once (then "$state/clip.half") and the rest 1.5 s later; with
# "$state/cliphang", nothing, ever (a clipboard owner that never answers),
# from a child it forks, as the real one forks cat to read. Each run notes
# its pid (and that child's).
cat > "$dir/bin/wl-paste" <<EOF
#!/bin/bash
echo "wl-paste \$*" >> "$dir/calls.txt"
echo \$\$ >> "$state/clip.pids"
if [ -e "$state/cliphang" ]; then sleep 30 & echo \$! >> "$state/clip.pids"; wait; exit 0; fi
c=\$(cat "$state/clip" 2>/dev/null)
if [ -e "$state/clipslow" ]; then printf '%s' "\${c:0:3}"; : > "$state/clip.half"; sleep 1.5; printf '%s' "\${c:3}"; else printf '%s' "\$c"; fi
EOF
chmod +x "$dir/bin/wl-paste"
# The geocoder: the city's name comes on stdin (name@-), logged after "<<<";
# Paris is found; Slowtown takes two seconds (one process, so stopping it ends
# its output at once); Slowparis finds Paris after 1.5 s; any other name finds
# nothing (Open-Meteo's answer then has no results).
cat > "$dir/bin/curl" <<CURL_END
#!/bin/sh
q=""
case "\$*" in *"name@-"*) q=\$(cat) ;; esac
echo "curl \$*\${q:+ <<<\$q}" >> "$dir/calls.txt"
case "\$*" in
  *geocoding-api*)
    case "\$q" in
      Slowtown) exec python3 -I -c 'import sys, time; time.sleep(2); sys.stdout.write("{\\"results\\":[]}")' ;;
      Slowparis) exec python3 -I -c 'import sys, time; time.sleep(1.5); sys.stdout.write("{\\"results\\":[{\\"name\\":\\"Paris\\",\\"latitude\\":48.85,\\"longitude\\":2.35,\\"country\\":\\"France\\"}]}")' ;;
      Paris) printf '%s' '{"results":[{"name":"Paris","latitude":48.85,"longitude":2.35,"country":"France"}]}' ;;
      *) printf '%s' '{"generationtime_ms":0.1}' ;;
    esac ;;
  *geo.omarchy.org*) printf '%s' '{"latitude":48.86,"longitude":2.35,"name":"Paris"}' ;;
esac
exit 0
CURL_END
chmod +x "$dir/bin/curl"
# omarchy-shell also notes what hyprsunset reads at that moment (what
# Omarchy's Night Light indicator will see when told to look).
cat > "$dir/bin/omarchy-shell" <<EOF
#!/bin/sh
echo "omarchy-shell \$* @\$(cat "$state/sunset" 2>/dev/null)" >> "$dir/calls.txt"
EOF
chmod +x "$dir/bin/omarchy-shell"
cat > "$dir/bin/hyprctl" <<EOF
#!/bin/bash
echo "hyprctl \$*" >> "$dir/calls.txt"
alive() { [ -f "$state/server.pid" ] && kill -0 "\$(cat "$state/server.pid")" 2>/dev/null; }
if [ "\${1:-}" = hyprsunset ]; then
  [ -e "$state/hang" ] && { echo \$\$ >> "$state/hung.pids"; exec sleep 30; }
  [ -e "$state/slow" ] && sleep 0.6
  alive || { echo "Couldn't connect to hyprsunset"; exit 1; }
  case "\${2:-}" in
    temperature) if [ -n "\${3:-}" ]; then echo "\$3" > "$state/sunset"; echo 0 > "$state/identity"; echo ok; else cat "$state/sunset"; fi ;;
    identity) echo 1 > "$state/identity"; echo ok ;;
    gamma) if [ -n "\${3:-}" ]; then echo "\$3" > "$state/gamma"; echo ok; else cat "$state/gamma"; fi ;;
    *) echo ok ;;
  esac
  exit 0
fi
case "\$*" in
  "getoption decoration:screen_shader -j") [ -e "$state/failget" ] && exit 1; [ -e "$state/shader" ] || { echo '{"str":"[[EMPTY]]","set":false}'; exit 0; }; printf '{"str":"%s","set":true}\n' "\$(cat "$state/shader" 2>/dev/null)" ;;
  "eval hl.config({ decoration = { screen_shader = [["*) [ -e "$state/sloweval" ] && sleep 1; [ -e "$state/refuse" ] || { s=\${2#*\[\[}; printf '%s' "\${s%%\]\]*}" > "$state/shader"; }; [ -e "$state/reloadafter" ] && { rm -f "$state/reloadafter"; : > "$state/shader"; echo "configreloaded>>" >> "$state/events"; sleep 0.5; } ;;
esac
exit 0
EOF
# readlink is the time zone's (R7-FF4): logged, then the real one.
cat > "$dir/bin/readlink" <<EOF
#!/bin/sh
echo "readlink \$*" >> "$dir/calls.txt"
exec /usr/bin/readlink "\$@"
EOF
chmod +x "$dir/bin/readlink"
cat > "$dir/bin/uwsm-app" <<EOF
#!/bin/bash
echo "uwsm-app \$*" >> "$dir/calls.txt"
case "\$*" in
  *hyprsunset*)
    [ -e "$state/nostart" ] && exit 0
    cat "$state/boot" 2>/dev/null > "$state/sunset" || true; [ -s "$state/sunset" ] || echo 6000 > "$state/sunset"; echo 100 > "$state/gamma"
    (sleep 1; exec python3 -I "$dir/repo/tests/fake-hyprsunset.py" "$sock" "$state") >/dev/null 2>&1 &
    echo \$! >> "$state/fakes.pids"
    ;;
esac
exit 0
EOF
chmod +x "$dir/bin/hyprctl" "$dir/bin/uwsm-app"

cat > "$dir/cfg/shell.qml" <<EOF
import QtQuick
import Quickshell
import qs.Commons
import "file://$dir/repo/src" as L
import "file://$dir/repo" as Root
import "file://$dir/repo/src/Model.js" as M
ShellRoot {
  // In a Loader, so a test can remove the service and add it back (teardown).
  Loader { id: svcLoader; sourceComponent: Component { L.Service { pluginRegistry: fakeRegistry } } }
  // What Omarchy hands a plugin's service: its own view of the registry,
  // destroyed before the service when the plugin is disabled or removed.
  QtObject { id: fakeRegistry; property bool enabled: true }
  readonly property var svc: svcLoader.item
  // What Omarchy's bar hands a widget. shell is null, so the panel finds the
  // service through Registry.js.
  QtObject {
    id: fakeBar
    property color foreground: "white"
    property color barForeground: "white"
    property color background: "black"
    property color urgent: "red"
    property bool foregroundAnimationEnabled: false
    property string fontFamily: "sans"
    property bool vertical: false
    property string position: "top"
    property int barSize: 26
    property var shell: null
    function hideTooltip(item) {}
    function showTooltip(item, text) {}
  }
  Loader { id: panelLoader; sourceComponent: Component { L.Panel { bar: fakeBar } } }
  // A second monitor's panel.
  Loader { id: panel2; sourceComponent: Component { L.Panel { bar: fakeBar } } }
  // The icon among Omarchy's indicators (the README's optional route).
  Loader { id: indicatorLoader; sourceComponent: Component { Root.Indicator { bar: fakeBar } } }
  function find(item, name) {
    if (!item) return null
    if (item.objectName === name) return item
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) {
      var found = find(kids[i], name)
      if (found) return found
    }
    return null
  }
  // A control in the panel by path: "hold.off", or a row's own control,
  // "row.dim/switch", "row.dimPercent/up".
  function control(path) {
    var item = panelLoader.item
    var parts = path.split("/")
    for (var i = 0; i < parts.length && item; i++) item = find(item, parts[i])
    return item
  }
  ShellIpc {
    target: "locus.servicetest"
    function state(): string {
      var p = panelLoader.item
      var line = find(p, "settingsProblem")
      var resume = find(p, "resumeButton")
      if (!svc) return JSON.stringify({ service: false, indicatorTooltip: indicatorLoader.item ? indicatorLoader.item.activeTooltipText : "" })
      var detail = find(p, "statusDetail")
      return JSON.stringify({
        heroMeta: find(p, "hero") ? find(p, "hero").meta : "missing", detailShown: !!detail && detail.visible, detailText: detail ? detail.text : "",
        service: true, loaded: svc.settingsLoaded, problem: svc.settingsProblem, previewing: svc.previewing,
        temperature: svc.temperature, twilight: svc.twilight, holding: svc.holding, externalHold: svc.externalHold,
        actual: svc.actualTemp, paused: svc.pausedNow, frontFullscreen: svc.frontFullscreen, nightOn: svc.nightOn,
        frontAppListed: svc.frontAppListed, locusOn: svc.locusOn, ramp: svc.ramp,
        tooltip: find(p, "barIcon") ? find(p, "barIcon").tooltipText : "missing",
        indicatorReady: !!indicatorLoader.item && indicatorLoader.item.serviceReady, shaderStep: svc.shaderStep, dimmedByUs: svc.dimmedByUs,
        probeBusy: svc.probeBusy, nextCheckSeconds: Math.round((svc.nextCheckAt - Date.now()) / 1000),
        panelReady: !!p && p.serviceReady, lineShown: !!line && line.visible, lineText: line ? line.text : "missing",
        statusLine: p ? p.statusText() : "", resumeShown: !!resume && resume.visible,
        elsewhereUntil: svc.elsewhereUntil, sunsetRequests: svc.sunsetRequests, untilText: p && svc.elsewhereUntil ? p.clockText(svc.elsewhereUntil) : "",
        openPanels: svc.openPanels, sliderShows: p ? p.kelvinFor(find(p, "temperatureSlider").liveValue) : 0,
        indicatorActive: indicatorLoader.item ? indicatorLoader.item.active : null,
        indicatorTooltip: indicatorLoader.item ? indicatorLoader.item.activeTooltipText : "",
        dayViewKey: svc.dayViewCache ? svc.dayViewCache.key : "", graceLeft: svc.profileGraceUntil - Date.now(),
        editingLocation: p ? p.editingLocation : null,
        cursorActive: p ? p.cursorActive : null, cursorTarget: p ? p.cursorTarget : "", cursorCol: p ? p.cursorCol : -1,
        presetsCursor: find(p, "presets") ? find(p, "presets").cursorIndex : -2,
        restartShown: !!find(p, "restartNeeded") && find(p, "restartNeeded").visible,
        restartText: find(p, "restartNeeded") ? find(p, "restartNeeded").text : ""
      })
    }
    // A wheel event on a panel row, through the row's own wheel().
    function wheel(name: string, deltaY: int): string {
      var row = find(panelLoader.item, name)
      if (!row) return "missing"
      row.wheel(deltaY)
      return "ok"
    }
    function scrolls(on: bool): string { panelLoader.item.panelScrolls = on; return "ok" }
    // Slider releases, as Omarchy's PanelSlider emits one per wheel event.
    // Kelvin values separated by ":" (qs ipc splits arguments on spaces and commas).
    function slide(list: string): string {
      var p = panelLoader.item
      var slider = find(p, "temperatureSlider")
      var values = list.split(":").map(Number)
      // As PanelSlider does: the release, then the thumb back to its value.
      for (var i = 0; i < values.length; i++) {
        slider.released(p.sliderValueFor(values[i]))
        slider.liveValue = slider.value
      }
      return "ok"
    }
    // A look now, instead of waiting up to a minute for the next one.
    function look(): string { svc.tick(); return "ok" }
    // The window in front ("" for none) and its fullscreen bits.
    // The app in front by class ("-" for none); fullscreen comes from the stand-in Hyprland.
    function front(app: string): string {
      svc.frontForTests = app === "-" ? null : app
      return "ok"
    }
    // The real panel opened or closed (1 or 2: two monitors).
    function realpanel(which: int, open: bool): string {
      var p = which === 2 ? panel2.item : panelLoader.item
      if (open) p.open()
      else p.close()
      return "ok"
    }
    function sliderwheel(deltaY: int): string { panelLoader.item.sliderWheel(deltaY); return "ok" }
    // The panel's keys (Left/Right: dx; Up/Down: dy), as its key catcher reports them.
    function key(dx: int, dy: int): string { find(panelLoader.item, "keyCatcher").moveRequested(dx, dy); return "ok" }
    // A switch row in the panel, as a click on its switch (the real control,
    // so the row's wiring runs too).
    function toggle(name: string): string { find(find(panelLoader.item, name), "switch").toggled(); return "ok" }
    // The panel's own buttons and switches, as a click does (R7 fit T1: none
    // was ever pressed). "hidden" for one a click couldn't reach.
    function click(path: string): string {
      var c = control(path)
      if (!c) return "missing"
      if (!c.visible) return "hidden"
      if (c.clicked) c.clicked()
      else c.toggled()
      return "ok"
    }
    // A choice in one of the panel's button groups (presets, modes).
    function choose(name: string, value: string): string {
      var g = control(name)
      if (!g) return "missing"
      if (!g.visible) return "hidden"
      g.changed(value)
      return "ok"
    }
    // The panel's Enter and a typed letter, as its key catcher reports them.
    function keyEnter(): string { find(panelLoader.item, "keyCatcher").activateRequested(0); return "ok" }
    function keyText(text: string): string { find(panelLoader.item, "keyCatcher").textKey(text, 0); return "ok" }
    // Two saves in one go: the second reads the file while the first lands.
    function saveTwice(): string { svc.setTwilight(!svc.twilight); svc.setTwilight(!svc.twilight); return "ok" }
    // A left-click on the indicator's icon.
    function indicatorLeftClick(): string { indicatorLoader.item.pressed(Qt.LeftButton); return "ok" }
    // The IP lookup's answer, as curl would give it (qs ipc splits on commas,
    // so the coordinates come as two arguments).
    function detected(latitude: string, longitude: string): string { svc.handleDetected(JSON.stringify({ latitude: Number(latitude), longitude: Number(longitude) })); return "ok" }
    // The bar widget's own settings (Omarchy hands them over from shell.json).
    function widgetSettings(json: string): string { panelLoader.item.settings = JSON.parse(json); return "ok" }
    function barVertical(on: bool): string { fakeBar.vertical = on; return "ok" }
    function iconSize(): string { var p = panelLoader.item; return p.implicitWidth + "x" + p.implicitHeight + (find(p, "barIcon").visible ? " shown" : " hidden") }
    // A right-click on the indicator's icon.
    function indicatorRightClick(): string { indicatorLoader.item.pressed(Qt.RightButton); return "ok" }
    function event(name: string): string { svc.hyprlandEvent(name); return "ok" }
    // Sets a service property from JSON (seams: lastLookAt, applyAttempts...).
    function poke(name: string, json: string): string { svc[name] = JSON.parse(json); return "ok" }
    function probe(text: string): string { svc.handleProbe(text); return "ok" }
    // A service property as JSON (for a failing check's diagnosis).
    function val(name: string): string { return JSON.stringify(svc[name]) }
    // A look that timed out (hyprsunset hung): the empty answer it gives.
    function timedOutLook(): string { svc.handleProbe(""); return "ok" }
    function panel(open: bool): string { svc.panelOpened(open); return "ok" }
    // A hold that has run out (its end moved into the past).
    function expireHold(): string {
      var s = {}
      for (var key in svc.settings) s[key] = svc.settings[key]
      s.override = { on: s.override.on, until: Date.now() - 1000 }
      svc.settings = s
      return "ok"
    }
    // An Off hold of Locus's own ending ms from now (nothing on screen
    // changes in the day), then a look: how long after the hold's end Locus
    // will look next, in ms. Rule 2: once per due moment, just after it.
    function lookAfterDue(ms: int): string {
      var s = {}
      for (var key in svc.settings) s[key] = svc.settings[key]
      var until = Date.now() + ms
      s.override = { on: false, until: until }
      svc.settings = s
      svc.tick()
      return String(svc.nextCheckAt - until)
    }
    // The bar icon's own handlers: a press (1 left, 2 right) and the wheel.
    function iconPress(which: int): string { find(panelLoader.item, "barIcon").pressed(which === 2 ? Qt.RightButton : Qt.LeftButton); return "ok" }
    function iconWheel(delta: int): string { find(panelLoader.item, "barIcon").wheelMoved(delta); return "ok" }
    function indicatorWheel(delta: int): string { indicatorLoader.item.wheelMoved(delta); return "ok" }
    // The second monitor's panel taken away (a monitor unplugged, a bar rebuilt) and back.
    function dropPanel2(): string { panel2.active = false; return "ok" }
    function addPanel2(): string { panel2.active = true; return "ok" }
    // The location field: what kind of item it is, its text, and whether
    // it's all selected ("none" while it isn't there).
    function fieldState(): string {
      var f = find(panelLoader.item, "locationField")
      if (!f || !f.visible) return "none"
      return (String(f).indexOf("LocationField") === 0 ? "LocationField" : String(f)) + "|" + f.text + "|" + f.selected
    }
    // Text typed into it, and its keys as it handles them.
    function fieldType(text: string): string { find(panelLoader.item, "locationField").type(text); return "ok" }
    // What a paste brought back from the clipboard (wl-paste's output).
    function fieldPasted(text: string): string { find(panelLoader.item, "locationField").pasted(text); return "ok" }
    // A real paste (wl-paste, its stand-in here), and cancelling one.
    function fieldPaste(): string { find(panelLoader.item, "locationField").paste(false); return "ok" }
    function fieldCancelPaste(): string { find(panelLoader.item, "locationField").cancelPaste(); return "ok" }
    // A key press as the field gets it (Qt's key code, modifiers, text, and
    // whether it's a held key's repeat).
    function fieldKeyEvent(key: int, modifiers: int, text: string, autoRepeat: bool): string {
      return find(panelLoader.item, "locationField").handleKey(key, modifiers, text, autoRepeat) ? "taken" : "passed"
    }
    function fieldKey(which: string): string {
      var f = find(panelLoader.item, "locationField")
      if (which === "enter") f.accepted()
      else if (which === "escape") f.escaped()
      else if (which === "backspace") f.erase(false)
      else if (which === "wordback") f.erase(true)
      return "ok"
    }
    // What paints the keyboard cursor's highlight: each control whose
    // hasCursor is set (a row's highlight by its row's name), and each group
    // with a cursorIndex, as name:index.
    function highlights(): string {
      var found = []
      function walk(item) {
        if (!item) return
        if (item.visible !== false) {
          if (item.hasCursor === true) found.push(item.objectName || (item.parent ? item.parent.objectName : "?"))
          if (item.cursorIndex !== undefined && item.cursorIndex >= 0) found.push(item.objectName + ":" + item.cursorIndex)
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(panelLoader.item)
      return found.sort().join(" ")
    }
    // A text in the panel as shown ("hidden" when it isn't).
    function shownText(name: string): string { var t = find(panelLoader.item, name); return t && t.visible ? t.text : "hidden" }
    // A panel property set from JSON (editingLocation...).
    function pokePanel(name: string, json: string): string { panelLoader.item[name] = JSON.parse(json); return "ok" }
    // Daylight saving in the shell's own JavaScript engine (QV4 builds local
    // times differently from node at clock changes: R6-F4). New York's clock.
    function dstSpring(): string {
      var s = M.normalizeSettings({ mode: "custom", enabled: true, onTime: "02:30", offTime: "03:15", ramp: false })
      var warm = 0
      for (var t = new Date(2026, 2, 8, 0, 0).getTime(); t < new Date(2026, 2, 8, 23, 0).getTime(); t += 600000)
        if (M.scheduleAt(s, null, t).on) warm++
      return String(warm)
    }
    function dstAutumn(): string {
      var s = M.normalizeSettings({ mode: "custom", onTime: "21:00", offTime: "01:30", ramp: false })
      var flips = []
      var last = null
      for (var t = Date.UTC(2026, 10, 1, 2); t < Date.UTC(2026, 10, 1, 12); t += 60000) {
        var on = M.scheduleAt(s, null, t).on
        if (last !== null && on !== last) flips.push(new Date(t).toISOString().slice(11, 16) + (on ? " on" : " off"))
        last = on
      }
      return flips.join(",")
    }
    // Two checks at once: the second must not start a second look.
    function lookTwice(): string { svc.tick(); svc.tick(); return "ok" }
    // A look, then a preview's send before its answer: the answer (the old
    // value) must not be judged against the new target and taken for a hand.
    function lookThenPreview(kelvin: int): string { svc.startProbe(); svc.preview(kelvin); return "ok" }
    // The service unloaded as a plugin reload or update does (its teardown
    // runs; Omarchy's registry view stays): load() is the new instance.
    function unload(): string { svcLoader.active = false; return "ok" }
    // Locus disabled or removed: Omarchy destroys its registry view first,
    // then the service. load() is Locus turned back on.
    function remove(): string { svc.pluginRegistry = null; svcLoader.active = false; return "ok" }
    // Disabled and enabled again in one go: the view gone, the service
    // unloaded, then a new one made with a new view.
    function flap(): string {
      svc.pluginRegistry = null
      svcLoader.active = false
      fakeRegistry.enabled = true
      svcLoader.active = true
      if (panelLoader.item) panelLoader.item.service = svcLoader.item
      return "ok"
    }
    // Disabled while the view lingers (the order isn't promised): enabled false.
    function disable(): string { fakeRegistry.enabled = false; svcLoader.active = false; return "ok" }
    // (Omarchy rebuilds the widget too on a reload; here the panel stays, so
    // it's handed the new service.)
    function load(): string {
      fakeRegistry.enabled = true
      svcLoader.active = true
      if (panelLoader.item) panelLoader.item.service = svcLoader.item
      return "ok"
    }
  }
}
EOF

# A typo in a hand edit (the trailing comma), there from the start.
printf '{ "temperature": 2700, }\n' > "$settings_dir/locus.json"
printf '{ "enabled": false }\n' > "$settings_dir/locus-state.json"
chmod 600 "$settings_dir"/*.json

export PATH="$dir/bin:$PATH"
# Nothing here may reach the real desktop: no Wayland or X display, no session
# bus (Qt's portal registration reached the real one), no GTK theme (it needs a
# display). The IPC client finds the test shell by display, so this is for the
# whole script, not only the shell.
unset WAYLAND_DISPLAY DISPLAY DBUS_SESSION_BUS_ADDRESS QT_QPA_PLATFORMTHEME
# New York's clock for the whole run: the shell's own JavaScript engine is
# checked at its clock changes (R6-F4), and the script's times must agree.
export TZ=America/New_York
export HYPRLAND_INSTANCE_SIGNATURE=$signature
# A stand-in Hyprland on the scratch sockets, so Quickshell's own Hyprland
# integration (events, the active window, refreshToplevels) runs for real.
python3 -I "$repo/tests/fake-hyprland.py" "$dir/run/hypr/$signature" "$state" >/dev/null 2>&1 &
for _ in $(seq 1 20); do [ -S "$dir/run/hypr/$signature/.socket2.sock" ] && break; sleep 0.1; done
launch_qs() {
  if [ -n "${DBUS_SESSION_BUS_ADDRESS+x}${WAYLAND_DISPLAY+x}${DISPLAY+x}${QT_QPA_PLATFORMTHEME+x}" ] || [ -e "$dir/run/bus" ]; then
    echo "not ok - sealed: the script still has a session bus address, a display or a GTK theme, or its runtime folder a bus; Quickshell not started"
    exit 1
  fi
  HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_STATE_HOME="$home/.local/state" \
    XDG_CACHE_HOME="$home/.cache" XDG_DATA_HOME="$home/.local/share" XDG_RUNTIME_DIR="$dir/run" \
    QT_QPA_PLATFORM=offscreen qs -p "$dir/cfg" >> "$dir/log.txt" 2>&1 &
  qs_pid=$!
}
launch_qs

fail=0
st() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest state 2>/dev/null | jq -r "$1"; }
ctl() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call io.github.cwilliams5.locus.control "$@" 2>/dev/null; }
t() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest "$@" >/dev/null 2>&1; }
# The same, printing what the call returns.
tq() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest "$@" 2>/dev/null; }
clk() { tq click "$1"; }
qs_look() { t look; }
sfile() { jq -c "$1" "$settings_dir/locus.json" 2>/dev/null; }
statefile() { jq -c "$1" "$settings_dir/locus-state.json" 2>/dev/null; }
notes() { grep -c '^notify-send' "$dir/calls.txt" 2>/dev/null || true; }
sun() { cat "$state/sunset" 2>/dev/null; }
gam() { cat "$state/gamma" 2>/dev/null; }
requests() { cat "$state/requests.txt" 2>/dev/null | wc -l; }
since() { tail -n +"$(( $1 + 1 ))" "$state/requests.txt" 2>/dev/null; }
check() { if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "not ok - $1"; echo "    got:  $2"; echo "    want: $3"; fail=1; fi; }
# Polls a command until it prints the wanted value (or the time runs out), then prints what it last printed.
await() { local want=$2 deadline=$(( SECONDS + $3 )) got; while :; do got=$(eval "$1"); [ "$got" = "$want" ] && break; [ $SECONDS -ge $deadline ] && break; sleep 0.2; done; printf '%s' "$got"; }
# Like an editor that saves atomically (a temp file renamed over), as chezmoi does.
put() { printf '%s\n' "$1" > "$settings_dir/.put.tmp" && chmod 600 "$settings_dir/.put.tmp" && mv "$settings_dir/.put.tmp" "$settings_dir/locus.json"; }
# The stale socket a stopped one left goes first, as the real one replaces
# it: waiting for the file alone returned at once, before this fake listened,
# and the look after it found hyprsunset down (a flaky check, R7 fit T3).
start_sunset() { echo "${1:-6000}" > "$state/sunset"; echo 100 > "$state/gamma"; rm -f "$sock"; python3 -I "$repo/tests/fake-hyprsunset.py" "$sock" "$state" >/dev/null 2>&1 & echo $! > "$state/server.pid"; await '[ -S "$sock" ] && echo up' up 5 >/dev/null; sleep 0.1; }
# Stopped like a killed hyprsunset: the socket file stays behind, refusing.
stop_sunset() { [ -f "$state/server.pid" ] && kill_ours "$(cat "$state/server.pid")"; rm -f "$state/server.pid"; echo 0 > "$state/sunset"; sleep 0.3; }
hm() { date -d "$1" +%H:%M; }
# A crash and a fresh shell: Quickshell killed outright (no teardown), then started again.
# The shell quit gracefully, as `omarchy restart shell` does (quickshell
# kill): the teardown runs, unlike a crash.
restart_qs_graceful() { XDG_RUNTIME_DIR="$dir/run" qs kill -p "$dir/cfg" --any-display >/dev/null 2>&1; wait "$qs_pid" 2>/dev/null; sleep 0.5; launch_qs; for _ in $(seq 1 60); do [ "$(st .loaded 2>/dev/null)" = true ] && break; sleep 0.25; done; sleep 1; t poke previewMilliseconds 3000; }
restart_qs() { kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; sleep 0.5; launch_qs; for _ in $(seq 1 60); do [ "$(st .loaded 2>/dev/null)" = true ] && break; sleep 0.25; done; sleep 1; t poke previewMilliseconds 3000; }
# The window in front as Hyprland reports it: a class and its fullscreen bits.
hypr_front() {
  printf '[{"address":"0xabc","class":"%s","title":"t","fullscreen":%s,"fullscreenClient":%s,"workspace":{"id":1,"name":"1"},"monitor":0,"focusHistoryID":0,"mapped":true,"hidden":false,"floating":false,"pid":1}]' "$1" "$2" "$2" > "$state/clients.json"
  echo "activewindowv2>>abc" >> "$state/events"; echo "fullscreen>>$([ "$2" -ge 1 ] && echo 1 || echo 0)" >> "$state/events"
}
savedtemp() { ctl status | jq -r .savedTemperature; }
# Clears the command log for a check that counts commands, keeping a copy:
# "nothing else ran" at the end reads the whole run.
reset_calls() { cat "$dir/calls.txt" >> "$dir/all-calls.txt" 2>/dev/null; : > "$dir/calls.txt"; }
for _ in $(seq 1 60); do [ -n "$(st .loaded 2>/dev/null)" ] && break; sleep 0.25; done
sleep 1.5

# Sealed: read from the running test Quickshell's own environment, not from
# what the script meant to give it. Any failure stops the run here, rather
# than running 25 minutes on the real session.
qs_env() { tr '\0' '\n' < "/proc/$qs_pid/environ" 2>/dev/null | sed -n "s/^$1=//p"; }
qs_has() { tr '\0' '\n' < "/proc/$qs_pid/environ" 2>/dev/null | grep -c "^$1=" || true; }
check "sealed: the test Quickshell is running" "$([ -r "/proc/$qs_pid/environ" ] && tr '\0' '\n' < "/proc/$qs_pid/cmdline" | head -1)" "qs"
check "...no session bus address, display or GTK theme in its environment" "$(for v in DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY DISPLAY QT_QPA_PLATFORMTHEME; do [ "$(qs_has "$v")" = 0 ] || printf '%s ' "$v"; done)" ""
check "...its runtime folder is the scratch one, with no bus in it (libdbus's fallback)" "$(qs_env XDG_RUNTIME_DIR),$([ -e "$dir/run/bus" ] && echo bus || echo none)" "$dir/run,none"
check "...its HOME and XDG folders are scratch" "$(qs_env HOME) $(qs_env XDG_CONFIG_HOME) $(qs_env XDG_STATE_HOME) $(qs_env XDG_DATA_HOME) $(qs_env XDG_CACHE_HOME)" "$home $home/.config $home/.local/state $home/.local/share $home/.cache"
check "...and its Hyprland is the made-up one" "$(qs_env HYPRLAND_INSTANCE_SIGNATURE)" "$signature"
[ $fail = 0 ] || { echo "not sealed: stopping before anything else runs"; exit 1; }

# Broken at start-up: nothing good read, so Locus waits and saves nothing.
cp "$settings_dir/locus.json" "$dir/broken.json"
check "a settings file broken at start-up: not loaded, and said" "$(st .loaded),$(st '.problem | test("locus.json isn.t valid JSON. Locus waits")')" "false,true"
check "...the panel says it too" "$(st .lineShown),$(st '.lineText | test("isn.t valid JSON")')" "true,true"
replies="$(ctl set 2000),$(ctl twilight on),$(ctl hold off 30)"; sleep 0.5
check "...commands say their change was refused, not ok" "$replies" "refused,refused,refused"
check "...a change isn't saved over it" "$(cmp -s "$dir/broken.json" "$settings_dir/locus.json" && echo same)" "same"
check "...and nothing is sent to hyprsunset (no defaults run)" "$(requests),$(grep -c '^hyprctl hyprsunset' "$dir/calls.txt" 2>/dev/null || true)" "0,0"
check "...one notification says so" "$(notes)" "1"

put '{ "temperature": 2700, "_note": "mine" }'; sleep 0.8
check "fixed: loaded, the problem gone, the panel line hidden" "$(st .loaded),$(st .problem),$(st .lineShown)" "true,,false"
check "...its values are used" "$(st .temperature)" "2700"
ctl twilight on >/dev/null; sleep 0.4
check "a change saves, and keeps keys Locus doesn't know" "$(sfile .twilight),$(sfile ._note)" 'true,"mine"'
check "Locus's runtime folder is private (700), and holds this instance's claim" "$(stat -c %a "$dir/run/locus"),$(head -c 64 "$dir/run/locus/claim-$signature" | grep -c -E '^[0-9]+-[0-9]+$')" "700,1"
check "...and the start-up shader check makes no shader files in it when the shader isn't Locus's (R1-L9)" "$(ls -A "$dir/run/locus" | grep -v -e '^note-' -e '^claim-' | wc -l)" "0"

# hyprsunset isn't running (the usual day): Locus finds it down once, then
# only watches its socket file. No looks, no processes, even with the panel
# open (a check every 5 s).
qs_look; sleep 0.5; asked=$(st .sunsetRequests)
t realpanel 1 true; sleep 11; t realpanel 1 false
check "hyprsunset down and not needed: no requests, no hyprctl processes" "$(requests),$(grep -c '^hyprctl hyprsunset' "$dir/calls.txt" 2>/dev/null || true)" "0,0"
check "...and no more connection attempts, though the panel looks every 5 s (the socket watch)" "$(st .sunsetRequests)" "$asked"
t poke previewMilliseconds 3000

# A preview while hyprsunset is down: the preview starts hyprsunset, which
# comes up at 6000K. The preview must stay (2.0.0 put the schedule back there).
reset_calls
ctl preview 2500 >/dev/null
check "a preview starts hyprsunset" "$(await 'grep -c "^uwsm-app -- hyprsunset" "$dir/calls.txt"' 1 3)" "1"
check "...and still shows once hyprsunset is up, through its socket" "$(await sun 2500 4),$(st .previewing),$(st .statusLine)" "2500,true,Preview"
check "...without a clear in between" "$(grep -c '^identity' "$state/requests.txt")" "0"
check "...then ends after its time (Locus is off)" "$(await sun 6500 5),$(st .previewing),$(st .statusLine)" "6500,false,Off"
check "no hyprctl process for any of it (the socket, rule 2's platform fact)" "$(grep -c '^hyprctl hyprsunset' "$dir/calls.txt")" "0"
check "the panel shows no Back to schedule button" "$(st .resumeShown)" "false"

# Something else sets the temperature (Omarchy's Night Light toggle): the
# panel says so instead of "Off", and the button hands the screen back.
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
check "set elsewhere while Locus is off: said, with the button" "$(st .statusLine),$(st .resumeShown)" "Set elsewhere to 4000K,true"
check "...and the icon's tooltip says it once, no second temperature" "$(st '.tooltip | test("4000K, ")')" "false"
check "...and left alone" "$(sun)" "4000"
before=$(requests); ctl preview 2500 >/dev/null; sleep 0.4
check "a preview over it shows" "$(sun)" "2500"
check "...and ends back at the outside 4000K, still left alone (R1-L3)" "$(await sun 4000 5),$(st .externalHold)" "4000,true"
ctl resume >/dev/null
check "...the button clears it (Locus is off)" "$(await sun 6500 4),$(st .statusLine),$(st .resumeShown)" "6500,Off,false"

# A shell start or plugin reload finds Omarchy's 4000K with Locus off: it's
# left alone (2.0.0 sent 6500K and identity over it).
echo 4000 > "$state/sunset"; t unload; sleep 0.5; before=$(requests)
mkdir -p -m 700 "$dir/run/locus"; : > "$dir/run/locus/base"; printf '%s' "$dir/run/locus/warm-5-1.frag" > "$state/shader"
t load
check "after a reload, an outside tint is left alone (R1-M2)" "$(await "st .statusLine" "Set elsewhere to 4000K" 6),$(sun)" "Set elsewhere to 4000K,4000"
check "...nothing sent over it" "$(since "$before" | grep -c -E '^temperature [0-9]|^identity')" "0"
check "...and a deep red left by a killed shell is cleared at start (rule 6, R1-L9)" "$(await 'cat "$state/shader"' '' 5)" ""
ctl resume >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5
t unload; sleep 0.5; before=$(requests); t load; sleep 3; t poke previewMilliseconds 3000
check "Locus off, a neutral screen, a reload: nothing sent, plain Off (R2-H2)" "$(since "$before" | grep -c -E '^temperature [0-9]|^identity|^gamma [0-9]'),$(st .statusLine)" "0,Off"

# Locus on, warm: custom hours around now (the saved 2700K, at rest).
refreshes() { grep -c '^omarchy-shell -q nightlight refresh' "$dir/calls.txt" 2>/dev/null || true; }
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; ctl schedule custom >/dev/null; sleep 3; before=$(refreshes); sent=$(requests); ctl on >/dev/null
check "Locus on at night: warm at the saved temperature" "$(await sun 2700 5)" "2700"
sleep 2.5; t poke previewMilliseconds 3000
echo 2710 > "$state/sunset"; qs_look; sleep 0.5; sent=$(requests); ctl resume >/dev/null; sleep 2.6
check "a two-second fade between close values sends each value once, not every 100 ms" "$(( $(since "$sent" | grep -c -E '^temperature 27[01]0$') <= 2 ))" "1"
sleep 3
check "Omarchy's Night Light indicator is told to look again, once (R1-L14)" "$(( $(refreshes) - before ))" "1"
check "the next look is never more than a minute away (rule 2)" "$(st '.nextCheckSeconds <= 60')" "true"
before=$(requests); qs_look; qs_look; qs_look; sleep 0.5
check "at rest, looks only (rule 1: nothing sent without a change)" "$(since "$before" | grep -c -v '^temperature$')" "0"

# Turned off elsewhere, then a paused app comes and goes: still left alone (R1-M3).
ctl pauseapp gimp on >/dev/null
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
check "turned off elsewhere while warm: said, with when Locus takes over" "$(st '.statusLine | test("^Turned off elsewhere until ")'),$(st .resumeShown)" "true,true"
check "...the header says it short, and the whole line shows under it (it's one elided line)" "$(st .heroMeta),$(st .detailShown),$(st '.detailText | test("^Turned off elsewhere until ")')" "Turned off elsewhere,true,true"
ctl schedule always >/dev/null; sleep 0.5
check "...in Always mode (no time to add): said once, no line under it (round 11 fit)" "$(st .heroMeta),$(st .detailShown)" "Turned off elsewhere,false"
ctl schedule custom >/dev/null; sleep 0.5
t front gimp; sleep 0.6; qs_look; t front foot; sleep 0.6; qs_look; sleep 2.5
check "...a paused app coming and going doesn't end it (R1-M3)" "$(sun),$(st .externalHold)" "6500,true"
ctl resume >/dev/null
check "...Back to schedule warms it again" "$(await sun 2700 4),$(st '.statusLine | test("elsewhere")')" "2700,false"
echo 6500 > "$state/sunset"; qs_look; await 'st .externalHold' true 4 >/dev/null; sleep 0.3; t unload; sleep 0.5; before=$(requests); t load
check "turned off elsewhere, then a reload: still left alone (R1-M2)" "$(await "st '.statusLine | test(\"^Turned off elsewhere\")'" true 6),$(sun),$(since "$before" | grep -c '^temperature [0-9]')" "true,6500,0"
t poke previewMilliseconds 3000; ctl resume >/dev/null; await sun 2700 4 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.5; t remove; sleep 1
check "removing Locus leaves a tint set elsewhere alone" "$(sun)" "4000"
t load; t poke previewMilliseconds 3000
check "...added back: a hand-set 4000K at night is still someone else's, left alone (R2-H2)" "$(await 'st .externalHold' true 6),$(sun)" "true,4000"
ctl resume >/dev/null
check "...Back to schedule" "$(await sun 2700 4)" "2700"
# A quick reload at night: the screen is never cleared, so there's no
# cleanup for the new instance to wait for or to tell from a hand turning the
# tint off (R1-L19, R5-F3).
before=$(requests); t unload; t load; sleep 2; qs_look; sleep 0.5
check "a quick reload at night: the screen never cleared, the night stays (R1-L19, R5-F3)" "$(sun),$(st .externalHold),$(cat "$state/identity"),$(since "$before" | grep -c -E '^temperature 6500|^identity')" "2700,false,0,0"
t poke previewMilliseconds 3000; sleep 2.5
# Locus disabled (Omarchy's registry view still there, saying disabled): as
# removal. Turned back on at night, the night comes back: the teardown's note
# says the neutral screen it left is Locus's.
t disable; sleep 1.5
check "disabled at night: the tint comes off, and the note says that neutral screen is Locus's" "$(sun),$(cat "$state/identity"),$(cat "$note")" "6500,1,6500 m 0"
t load; t poke previewMilliseconds 3000
check "...turned back on: the night comes back, not turned off elsewhere" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# A claim older than this instance (a runtime check of an instance destroyed
# mid-check, written late) doesn't stand its clearing teardown down.
printf '1-1\n' > "$dir/run/locus/claim-$signature"; t remove
check "removed at night with an older claim in the file: still cleared" "$(await sun 6500 5),$(cat "$state/identity")" "6500,1"
t load; t poke previewMilliseconds 3000; await sun 2700 6 >/dev/null; sleep 2.5
# Removed, Omarchy's toggle at 4000K while Locus is gone, added back: left alone.
t remove; sleep 1.5; echo 4000 > "$state/sunset"
t load; t poke previewMilliseconds 3000
check "removed, 4000K set elsewhere meanwhile, added back: left alone" "$(await 'st .externalHold' true 6),$(sun)" "true,4000"
ctl resume >/dev/null; await sun 2700 4 >/dev/null; sleep 2.5
# Without Omarchy's registry view a teardown can't tell removal from a
# reload, and leaves the screen as it is.
t poke registryGiven false; t remove; sleep 1.5
check "no registry view from Omarchy: the teardown leaves the screen as it is" "$(sun),$(cat "$state/identity")" "2700,0"
t load; t poke previewMilliseconds 3000; sleep 2

# Pausing for an app, and for real fullscreen only (rule 4: bit 2), the
# fullscreen read from Hyprland through its own events.
t front gimp
check "a paused app in front: neutral" "$(await sun 6500 4),$(st .paused)" "6500,true"
check "...and the icon doesn't show warm while it's paused" "$(st .nightOn)" "false"
t front foot
check "...and warm again when it leaves" "$(await sun 2700 4)" "2700"
echo "openwindow>>abc,1,mpv,t" >> "$state/events"
ctl pausefullscreen on >/dev/null; hypr_front mpv 1; sleep 0.6; qs_look; sleep 2.5
check "a maximized window (fullscreen 1) doesn't pause (rule 4)" "$(sun),$(st .paused)" "2700,false"
hypr_front mpv 2
check "...real fullscreen (bit 2) does, seen through Hyprland's own events" "$(await sun 6500 4),$(st .frontFullscreen)" "6500,true"
hypr_front foot 0; ctl pausefullscreen off >/dev/null; t front -
check "...and warm again after" "$(await sun 2700 4)" "2700"
ctl pauseapp 'steam_app_*' on >/dev/null; t front steam_app_42; sleep 0.5
check "a game paused by steam_app_*: the panel knows it's already listed" "$(st .frontAppListed),$(st .paused)" "true,true"
check "...pause-for-front on it: still pausing (the pattern covers it), and says so" "$(ctl pausefront)" "pausing for steam_app_42"
# The pause list answers what happened: an app called constructor is listed
# (no prototype key), and a 33rd app is refused as full, not "ok".
check "an app called constructor can be paused for" "$(ctl pauseapp constructor on),$(await "sfile '.pauseApps | index(\"constructor\") != null'" true 3)" "ok,true"
ctl pauseapp constructor off >/dev/null; before_apps=$(sfile .pauseApps)
for i in $(seq 1 40); do ctl pauseapp "fill$i" on >/dev/null; done; sleep 0.5
check "...and a full list (32 apps) says so for one more, nothing saved" "$(ctl pauseapp onemore on),$(sfile '.pauseApps | length'),$(sfile '.pauseApps | index("onemore")')" "full (32 apps),32,null"
for i in $(seq 1 40); do ctl pauseapp "fill$i" off >/dev/null; done; sleep 0.5
check "...emptied again" "$(sfile .pauseApps)" "$before_apps"
t front -; ctl pauseapp 'steam_app_*' off >/dev/null; await sun 2700 4 >/dev/null

# A preview at night at rest ends too (it once stayed until morning, R1-M5).
ctl preview 2000 >/dev/null; sleep 0.4
check "a preview at night shows" "$(sun),$(st .previewing)" "2000,true"
check "...and ends after its time" "$(await sun 2700 5),$(st .previewing)" "2700,false"
ctl preview 2000 >/dev/null; sleep 0.4; t front gimp; sleep 1
check "a paused app coming during a preview doesn't cut it short" "$(sun),$(st .previewing)" "2000,true"
t front -; await 'st .previewing' false 5 >/dev/null; await sun 2700 5 >/dev/null
ctl preview 2000 >/dev/null; sleep 0.3; ctl hold off 60 >/dev/null; sleep 0.5
check "a hold during a preview ends the preview" "$(st .previewing),$(st .statusLine | grep -c Preview)" "false,0"
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
t realpanel 1 true; ctl preview 2000 >/dev/null; sleep 0.3; t realpanel 1 false
check "closing the panel ends a preview at once" "$(await sun 2700 3),$(st .previewing)" "2700,false"
t realpanel 1 true; t realpanel 2 true; ctl preview 2000 >/dev/null; sleep 0.3; t realpanel 1 false; sleep 0.3
check "two panels open (two monitors): closing one keeps the preview (R1-L18)" "$(st .previewing),$(sun)" "true,2000"
t realpanel 2 false
check "...closing the last ends it" "$(await sun 2700 3),$(st .previewing)" "2700,false"

# A change made elsewhere during a preview: kept when the preview ends (R2-L2).
ctl preview 2000 >/dev/null; sleep 0.5; echo 4000 > "$state/sunset"; qs_look; sleep 0.5
check "something else sets 4000K during a preview" "$(st .externalHold)" "true"
check "...the preview's end leaves it (R2-L2)" "$(await 'st .previewing' false 5),$(sun),$(st .externalHold)" "false,4000,true"
# A preview over it, then Locus removed: the preview's value doesn't stay (R2-L3).
ctl preview 2000 >/dev/null; sleep 0.5; t remove; sleep 1.5
check "removed during a preview over a tint set elsewhere: that tint comes back (R2-L3)" "$(sun)" "4000"
t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
check "...and the reloaded Locus leaves it, not taking the preview's value for its own (R3-M1)" "$(sun),$(st .externalHold)" "4000,true"
ctl resume >/dev/null
check "...Back to schedule" "$(await sun 2700 5)" "2700"
# A send that fails (hyprsunset hung): the old value read after it is no hand (R2-L1).
touch "$state/hang"; ctl set 2500 >/dev/null; sleep 8; rm -f "$state/hang"; sleep 8
check "a failed send isn't a hand: the change lands once hyprsunset answers (R2-L1)" "$(sun),$(st .externalHold)" "2500,false"
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null
# The slider's wheel: whole notches, warmer up, saved once; while the panel
# scrolls, it scrolls the panel instead (R2-M4).
t sliderwheel 30; t sliderwheel 30; t sliderwheel 30; sleep 0.8
check "small wheel events over the slider: no step until a whole notch (R2-M4)" "$(savedtemp)" "2700"
t sliderwheel 30; sleep 0.8
check "...then one 100K step, warmer, saved" "$(savedtemp)" "2600"
t sliderwheel 0; t sliderwheel 0; sleep 0.8
check "...a sideways swipe changes nothing" "$(savedtemp)" "2600"
t scrolls true; t sliderwheel 120; t sliderwheel 120; sleep 0.8; t scrolls false
check "...and while the panel scrolls, the wheel leaves the temperature alone" "$(savedtemp)" "2600"
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null
# The panel's keys: Right is warmer, saved.
t key 1 0; sleep 0.6
check "Right in the panel: one step warmer, saved" "$(savedtemp)" "2600"
t key -1 0; sleep 0.6
check "...Left: one step back" "$(savedtemp)" "2700"
await sun 2700 5 >/dev/null
# A panel switch saves its own setting (twilight), nothing else.
ramp=$(st .ramp); was=$(sfile .twilight); t toggle row.twilight; sleep 0.4
check "the twilight switch saves twilight, not the fade switch" "$(sfile .twilight),$(st .ramp)" "$([ "$was" = true ] && echo false || echo true),$ramp"
t toggle row.twilight; sleep 0.4
# The indicator (the README's optional route) finds the service; right-click turns Locus off and on.
check "the indicator finds the service" "$(st .indicatorReady)" "true"
t indicatorRightClick; sleep 0.4
check "...right-click on it turns Locus off" "$(st .locusOn)" "false"
t indicatorRightClick; sleep 0.4
check "...and on again" "$(st .locusOn),$(await sun 2700 5)" "true,2700"

# The panel's rows take the wheel in whole notches, up and down only, and not
# while the panel itself scrolls; the slider saves once it stops (R1-M6).
ctl dimlevel 80 >/dev/null; t scrolls false
dimp() { ctl status | jq -r .dimPercent; }
t wheel row.dimPercent 30; t wheel row.dimPercent 30; t wheel row.dimPercent 30; sleep 0.3
check "a touchpad's small wheel events: no step until a whole notch" "$(dimp)" "80"
t wheel row.dimPercent 30; sleep 0.3
check "...then one step" "$(dimp)" "85"
t wheel row.dimPercent 0; t wheel row.dimPercent 0; t wheel row.dimPercent 0; sleep 0.3
check "a sideways swipe changes nothing" "$(dimp)" "85"
t scrolls true; t wheel row.dimPercent 120; t wheel row.dimPercent 120; sleep 0.3
check "while the panel scrolls, the rows leave the wheel to it" "$(dimp)" "85"
from=$(ctl status | jq -r .dimFrom); t wheel row.dimFrom 120; sleep 0.3
check "...time rows too" "$(ctl status | jq -r .dimFrom)" "$from"
t scrolls false; t wheel row.dimFrom 0; t wheel row.dimFrom 0; sleep 0.3
check "...and a sideways swipe doesn't move a time" "$(ctl status | jq -r .dimFrom)" "$from"
ctl dimlevel 80 >/dev/null
before=$(requests); t slide 2600:2500:2400; sleep 0.8
check "a burst of slider releases saves once, the last value" "$(st .temperature),$(since "$before" | grep -c -E '^temperature (2600|2500)$')" "2400,0"
ctl set 2700 >/dev/null; await sun 2700 4 >/dev/null

# A hold changes only the private state file, never the tracked one (rule 7).
inode=$(stat -c %i "$settings_dir/locus.json")
check "a hold from the command line" "$(ctl hold off 60)" "ok"
check "...neutral, and only locus-state.json was written (rule 7)" "$(await sun 6500 4),$([ "$(stat -c %i "$settings_dir/locus.json")" = "$inode" ] && echo untouched || echo rewritten),$(statefile '.override.on')" "6500,untouched,false"
t expireHold; qs_look
check "a hold that runs out ends, and the night comes back" "$(await sun 2700 5),$(st .holding)" "2700,false"
cp "$settings_dir/locus-state.json" "$dir/state-before.json"
ctl hold off 60 >/dev/null; await sun 6500 4 >/dev/null
printf '{ "override": ' > "$settings_dir/locus-state.json"; sleep 0.8; cp "$settings_dir/locus-state.json" "$dir/broken-state.json"
t expireHold; qs_look
check "a hold runs out while the state file is broken: it still ends (in memory), the file untouched (rule 13)" "$(await sun 2700 5),$(st .holding),$(cmp -s "$dir/broken-state.json" "$settings_dir/locus-state.json" && echo same || echo written)" "2700,false,same"
cp "$dir/state-before.json" "$settings_dir/.s.tmp"; mv "$settings_dir/.s.tmp" "$settings_dir/locus-state.json"; sleep 0.8

# Late-night dimming: sent once, not on every look (rule 11); full brightness
# while something else holds the screen; back after a hyprsunset restart.
ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null
check "dimming on: gamma 80" "$(await gam 80 5)" "80"
before=$(requests); qs_look; qs_look; qs_look; sleep 0.5
check "...not sent again on later looks (rule 11)" "$(since "$before" | grep -c '^gamma')" "0"
echo 4000 > "$state/sunset"; qs_look
check "something else sets it: full brightness while it holds" "$(await gam 100 4),$(sun)" "100,4000"
ctl resume >/dev/null
check "...back to schedule: dimmed again" "$(await gam 80 4),$(await sun 2700 4)" "80,2700"
stop_sunset; start_sunset 6000; qs_look
check "hyprsunset restarted between two looks: the night and the dimming come back (rule 11)" "$(await sun 2700 5),$(await gam 80 4)" "2700,80"
stop_sunset; reset_calls; qs_look
check "hyprsunset killed at night: Locus starts it again" "$(await 'grep -c "^uwsm-app -- hyprsunset" "$dir/calls.txt"' 1 4)" "1"
check "...and puts the night and the dimming back (rule 11)" "$(await sun 2700 6),$(await gam 80 4)" "2700,80"

# hyprsunset.conf's own switch: put back while Locus is on, only for a
# profile's value, and only when a switch time has just passed (R1-L4). The
# switch time is two minutes back, so the second look below is over a minute
# after it and only the two-minute grace covers it.
printf 'profile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm '-2 minutes')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
echo 4000 > "$state/sunset"; t poke lastLookAt "$(( $(date +%s%3N) - 200000 ))"; qs_look
check "a hyprsunset.conf switch while Locus is on: put back" "$(await sun 2700 4),$(st .externalHold)" "2700,false"
sleep 2.5; echo 4000 > "$state/sunset"; qs_look
check "...and when hyprsunset's own switch lands over a minute after Locus's look (within the two-minute grace)" "$(await sun 2700 4),$(st .externalHold)" "2700,false"
echo 4321 > "$state/sunset"; t poke lastLookAt "$(( $(date +%s%3N) - 18000000 ))"; qs_look; sleep 0.6
check "...hours without a look: a value no profile gives is a hand, left alone (R1-L4)" "$(sun),$(st .externalHold)" "4321,true"
ctl resume >/dev/null; await sun 2700 4 >/dev/null

# hyprsunset started while a hyprsunset.conf temperature profile is current:
# 0.4.0 applies it before opening its socket, so it comes up at the profile's
# 4000K, not 6000K (R2-M1).
printf 'profile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm '-3 hours')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
# (No profile grace left over from the checks above: it would hide this.)
t poke profileGraceUntil 0
echo 4000 > "$state/boot"; stop_sunset; t poke lastStartAttempt 0; t poke applyFailed false; before=$(requests); qs_look
check "hyprsunset starting at a current profile's 4000K: Locus's night, not a hand (R2-M1)" "$(await sun 2700 15),$(st .externalHold),$(since "$before" | grep -c '^temperature 2700$')" "2700,false,1"
rm -f "$state/boot"
# (A tint set elsewhere at exactly the current profile's value can't be told
# from it here: README, Known limits.)
echo 4000 > "$state/sunset"; restart_qs; qs_look
check "a shell restart with hyprsunset at a current profile's 4000K at night: Locus's night (R2-H2)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
printf 'profile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm now)" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6

# Locus off leaves hyprsunset alone, a profile's switch included (R1-M7).
ctl off >/dev/null
check "Locus switched off at night while dimmed: the tint and the dimming come off" "$(await sun 6500 4),$(await gam 100 4)" "6500,100"
echo 4000 > "$state/sunset"; before=$(requests); t poke lastLookAt "$(( $(date +%s%3N) - 120000 ))"; qs_look; sleep 2.5; qs_look; sleep 0.5
check "Locus off: a hyprsunset.conf switch is left alone (R1-M7)" "$(sun),$(since "$before" | grep -c -E '^temperature [0-9]|^identity|^gamma [0-9]')" "4000,0"
echo 6500 > "$state/sunset"; rm -f "$home/.config/hypr/hyprsunset.conf"
ctl on >/dev/null; await sun 2700 5 >/dev/null

# Below 1000K: hyprsunset holds 1000K and a screen shader does the rest,
# set once (rule 6), again after a config reload, and never read as a hand.
touch "$state/refuse"; ctl set 800 >/dev/null; sleep 3
check "Hyprland refusing the deep-red shader: not taken as on (R2-L13)" "$(cat "$state/shader"),$(st '.shaderStep <= 0')" ",true"
runs=$(grep -c '^hyprctl getoption decoration:screen_shader' "$dir/calls.txt"); qs_look; qs_look; qs_look; sleep 1
check "...and not tried again on every look" "$(grep -c '^hyprctl getoption decoration:screen_shader' "$dir/calls.txt")" "$runs"
rm -f "$state/refuse"; ctl set 700 >/dev/null
check "...the next step tries again" "$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 5)" "1"
ctl set 800 >/dev/null
check "800K: hyprsunset at its 1000K floor, and Locus's shader on" "$(await sun 1000 5),$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 5)" "1000,1"
check "...the shader it went over remembered per Hyprland session (R9-FF6)" "$([ -f "$dir/run/locus/base-$signature" ] && echo yes || echo no)" "yes"
sleep 1; runs=$(grep -c '^hyprctl getoption decoration:screen_shader' "$dir/calls.txt"); qs_look; qs_look; qs_look; sleep 1
check "...the shader script isn't run again on later looks (rule 6)" "$(grep -c '^hyprctl getoption decoration:screen_shader' "$dir/calls.txt")" "$runs"
check "...and 1000K isn't taken for a hand" "$(st .externalHold)" "false"
echo 4000 > "$state/sunset"; qs_look
check "something else sets 4000K: Locus's deep red comes off too" "$(await 'cat "$state/shader"' '' 5)" ""
ctl resume >/dev/null
check "...and back with the schedule" "$(await sun 1000 5),$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 5)" "1000,1"
sleep 3
: > "$state/shader"; echo "configreloaded>>" >> "$state/events"
check "a config reload drops the shader: Locus puts it back" "$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 5)" "1"

# Removing Locus (or a reload) at night, deep red and dimmed: everything comes
# off the screen; a reload then puts it back (not "turned off elsewhere").
ctl dim on >/dev/null; await gam 80 5 >/dev/null; sleep 2.5
# A reload there: nothing comes off the screen, deep red and dimming included,
# and nothing neutral is sent; the deep red isn't even set again.
evals() { grep -c '^hyprctl eval' "$dir/calls.txt" 2>/dev/null || true; }
before=$(requests); ev=$(evals); t unload; sleep 1
check "a reload at night in deep red, dimmed: tint, dimming and deep red all stay through it" "$(sun),$(gam),$(grep -c "/locus/warm-" "$state/shader")" "1000,80,1"
t load; t poke previewMilliseconds 3000; sleep 3; qs_look; sleep 1
check "...and after it: still the night, nothing neutral sent, no shader set again" "$(sun),$(gam),$(grep -c "/locus/warm-" "$state/shader"),$(since "$before" | grep -c -E '^temperature 6500|^identity|^gamma 100'),$(( $(evals) - ev )),$(st .externalHold)" "1000,80,1,0,0,false"
restart_qs_graceful; sleep 2; qs_look; sleep 1
check "...a graceful shell restart there (omarchy restart shell): the same" "$(sun),$(gam),$(grep -c "/locus/warm-" "$state/shader"),$(since "$before" | grep -c -E '^temperature 6500|^identity|^gamma 100'),$(st .externalHold)" "1000,80,1,0,false"
t remove; sleep 1.5
check "removed: tint, dimming and deep red all off (teardown), the matrix to identity" "$(sun),$(gam),$(cat "$state/shader"),$(cat "$state/identity")" "6500,100,,1"
before=$(requests); t load
check "...added back (a reload): the night comes back, not taken for a hand (R1-L19)" "$(await sun 1000 6),$(st .externalHold)" "1000,false"
check "...in one step, not a sweep up from neutral" "$(since "$before" | grep -c '^temperature [0-9]')" "1"
t poke previewMilliseconds 3000
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# (Slow in its write: a run killed with the service while hyprctl is still
# writing would otherwise leave deep red on, R2-L3.)
touch "$state/sloweval"; ctl set 800 >/dev/null; sleep 0.3; t remove; sleep 4; rm -f "$state/sloweval"
check "removed while the deep-red script is still putting it on: it comes off too" "$(cat "$state/shader")" ""
t load; t poke previewMilliseconds 3000; sleep 2
ctl set 2700 >/dev/null; ctl dim off >/dev/null; await sun 2700 5 >/dev/null; await gam 100 5 >/dev/null

# Commands at sunset and sunrise were removed in 2.0.4 (the marketplace's
# review found three ways a command could reach a computer without being set
# there): one left in a 2.0.3 state file isn't run across the schedule's
# edges, is said once a session, and is dropped at the next save.
ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null
notes0=$(notes); rm -f "$dir/removed.txt"
jq --arg c "echo removed >> $dir/removed.txt" '.onCommand = $c | .offCommand = $c' "$settings_dir/locus-state.json" > "$settings_dir/.c.tmp"
chmod 600 "$settings_dir/.c.tmp"; mv "$settings_dir/.c.tmp" "$settings_dir/locus-state.json"
check "a command left from 2.0.3: said once, as no longer run" "$(await "echo \$(( \$(notes) - $notes0 ))" 1 4)" "1"
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 5 >/dev/null; qs_look; qs_look; sleep 0.5
ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null; qs_look; qs_look; sleep 0.5
check "...never run at the schedule's edges" "$([ -e "$dir/removed.txt" ] && echo ran || echo never)" "never"
# (A reload while it's still in the file: once dropped, there's nothing to say.)
t unload; sleep 0.3; t load; t poke previewMilliseconds 3000; sleep 2
check "...said once a session, not again at a reload (still in the file)" "$(( $(notes) - notes0 )),$(statefile '.onCommand | length > 0')" "1,true"
ctl hold on 30 >/dev/null; await "statefile '.override.on'" true 3 >/dev/null; ctl resume >/dev/null; await "statefile .override" null 3 >/dev/null
check "...dropped from the file at the next save" "$(statefile .onCommand),$(statefile .offCommand)" "null,null"
check "the command-line commands for them are gone" "$(ctl oncommand x 2>&1 | grep -c -i -e 'ok' || true)" "0"

# Rule 2's cost: Locus sleeps until something is due and wakes just after it,
# not just before (two looks for every fade step and edge, R2-wakes-early).
sleep 2.5; gap=$(XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest lookAfterDue 4000 2>/dev/null)
check "the next look comes just after a due moment, not before it (rule 2)" "$([ "${gap:-x}" -ge 1 ] 2>/dev/null && [ "$gap" -le 1000 ] && echo after || echo "$gap")" "after"
check "...and the hold ends then" "$(await 'st .holding' false 6)" "false"

# Omarchy's toggle starting hyprsunset in the day (Locus on, wanting neutral):
# it starts at 6000K, then sets 4000K. Locus waits instead of clearing it (R1-L2).
stop_sunset; qs_look; sleep 0.5; before=$(requests)
start_sunset 6000; sleep 0.4; echo 4000 > "$state/sunset"; sleep 3
check "Omarchy's toggle starting hyprsunset: its 4000K stays (R1-L2)" "$(sun),$(st .externalHold)" "4000,true"
check "...Locus sent nothing over it" "$(since "$before" | grep -c -E '^temperature [0-9]|^identity')" "0"
check "...and says when it takes over" "$(st '.statusLine | test("^Set elsewhere to 4000K until ")')" "true"
ctl off >/dev/null
check "switching Locus off clears a tint set elsewhere too: the night light off (controls)" "$(await sun 6500 5)" "6500"
sleep 2.5
check "...no hold left, plain Off" "$(st .externalHold),$(st .statusLine),$(st .resumeShown)" "false,Off,false"
stop_sunset; qs_look; sleep 0.5; before=$(requests); start_sunset 6000; sleep 3
check "Locus off: a hyprsunset someone else starts is left alone (R1-M7)" "$(sun),$(since "$before" | grep -c -E '^temperature [0-9]|^identity|^gamma [0-9]')" "6000,0"
ctl on >/dev/null
ctl resume >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5
# Right after a send, a reading that isn't the target is someone else's: left alone.
t poke applySettled false; t poke applyTarget 2500; before=$(requests); t probe 4000; sleep 0.5
check "a different reading right after a send is a hand, not re-sent (R1-L2)" "$(st .externalHold),$(since "$before" | grep -c '^temperature [0-9]')" "true,0"
ctl resume >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5

# Day, Locus on: Omarchy's toggle pressed twice (4000K, then back to 6500K):
# nothing holds the screen any more (R2-L4).
echo 4000 > "$state/sunset"; qs_look; sleep 0.5; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
check "a change made elsewhere, then undone: no stale hold (R2-L4)" "$(st .externalHold),$(st '.statusLine | test("elsewhere")'),$(st .resumeShown)" "false,false,false"
# A crash left Locus's own barely warm 6100K in the day (a clear-down's last
# step): a shell restart clears it, even with no note of the last value
# (6000K and up while Locus wants neutral is its own).
echo 6100 > "$state/sunset"; rm -f "$note"; restart_qs; qs_look; sleep 1; qs_look
check "a crash left 6100K in the day: a shell restart clears it (R2-H2)" "$(await sun 6500 5),$(st .externalHold)" "6500,false"
# The panel's slider over a tint set elsewhere. Locus on: Locus takes over
# (Cody, 2026-11-25); in the day that's a preview, then Locus's own neutral.
echo 4000 > "$state/sunset"; qs_look; sleep 0.5
ctl preview 2500 >/dev/null; sleep 0.2; t slide 2500; sleep 0.8
check "a slider drag over a tint set elsewhere, Locus on: it shows, and the outside hold is over" "$(sun),$(st .externalHold)" "2500,false"
check "...then Locus's own level, not that tint (controls)" "$(await sun 6500 5),$(st .externalHold),$(st '.statusLine | test("elsewhere")')" "6500,false,false"
# Locus off: a preview that ends back at the tint set elsewhere (R2-M3).
ctl off >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5; echo 4000 > "$state/sunset"; qs_look; sleep 0.5
ctl preview 2400 >/dev/null; sleep 0.2; t slide 2400; sleep 0.8
check "...Locus off: it shows, then ends back at that tint, still left alone (R2-M3)" "$(sun),$(await sun 4000 5),$(st .externalHold)" "2400,4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
check "Locus off, the outside change undone: plain Off, no End hold (R2-L4)" "$(st .statusLine),$(st .resumeShown)" "Off,false"
ctl on >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5; ctl set 2700 >/dev/null; sleep 3.5
# At night, Locus on: the slider over a tint set elsewhere takes over for
# good, and its level is Locus's own (the outside tint going back to it ends
# a later hold).
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.5
ctl preview 2500 >/dev/null; sleep 0.2; t slide 2500; sleep 0.8
check "at night, the slider over a tint set elsewhere takes over: its level, no hold, no preview (controls)" "$(sun),$(st .externalHold),$(st .previewing)" "2500,false,false"
sleep 3.5
check "...still so after a preview's length" "$(sun),$(st .externalHold)" "2500,false"
echo 4000 > "$state/sunset"; qs_look; sleep 0.5; echo 2500 > "$state/sunset"; qs_look; sleep 0.6
check "...set elsewhere again, then back at the slider's level: the hold ends (R2-L4)" "$(st .externalHold)" "false"
ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
ctl set 2700 >/dev/null; sleep 3.5
# After a drag the thumb stays where it was let go, before the save lands
# (it jumped back for 400 ms: PanelSlider resets it to its value, R3-FL2).
t slide 2500
check "a slider drag: the thumb stays where it was let go before the save" "$(st .sliderShows)" "2500"
sleep 0.8; ctl set 2700 >/dev/null; sleep 3.5
# A slider release just before the panel closes: saved with the close, and its
# preview ends with it (it used to start after, with no panel open).
t realpanel 1 true; t slide 2400; t realpanel 1 false; sleep 0.8
check "a slider change as the panel closes: saved, and no preview left showing" "$(savedtemp),$(st .previewing),$(sun)" "2400,false,6500"
ctl set 2700 >/dev/null; sleep 3.5
# A reload while another tool has dimmed the screen: Locus sends no gamma
# over it (it sent 100 at every start, R2-L10).
echo 70 > "$state/gamma"; t unload; sleep 0.5; before=$(requests); t load; sleep 3; t poke previewMilliseconds 3000
check "a reload over another tool's gamma 70: no gamma sent (R2-L10)" "$(since "$before" | grep -c '^gamma [0-9]'),$(gam)" "0,70"
echo 100 > "$state/gamma"
# No socket file at all (a fresh login): hyprsunset starting is still seen
# (R2-L15: the socket file's watch, or failing that the next check).
t unload; stop_sunset; rm -f "$sock"; t load; sleep 2; t poke previewMilliseconds 3000; qs_look; sleep 0.5; asked=$(st .sunsetRequests)
t realpanel 1 true; start_sunset 6500; sleep 7; t realpanel 1 false
check "no socket file, then hyprsunset starts: seen within a check (R2-L15)" "$([ "$(st .sunsetRequests)" -gt "$asked" ] && echo seen || echo missed)" "seen"

# A hyprsunset that accepts requests and never answers: Locus gives up on that
# request (the socket's 2 s, then hyprctl's own 3 s limit) and carries on (R1-M1).
touch "$state/hang"; qs_look; sleep 1; await 'st .probeBusy' false 15 >/dev/null; rm -f "$state/hang"
before=$(requests); qs_look
check "after a hung request, the next look still goes through (R1-M1)" "$(await "[ \$(since $before | grep -c '^temperature\$') -ge 1 ] && echo through" through 6),$(await 'st .probeBusy' false 6)" "through,false"

# hyprsunset closing a connection before it answers (exiting mid-request):
# Quickshell segfaulted on it, and with it the whole Omarchy shell (R2-H1).
touch "$state/close"; qs_look; sleep 2; qs_look; sleep 2; rm -f "$state/close"
check "a connection closed before the answer: the shell survives (R2-H1)" "$(kill -0 $qs_pid 2>/dev/null && echo alive || echo crashed)" "alive"
before=$(requests); qs_look
check "...and the next look goes through" "$(await "[ \$(since $before | grep -c '^temperature\$') -ge 1 ] && echo through" through 6)" "through"
# Removing Locus while hyprsunset hangs: its cleanup gives up after 3 s, no
# hyprctl left waiting (R2-L3).
ctl preview 2500 >/dev/null; sleep 0.5; : > "$state/hung.pids"; touch "$state/hang"; t remove; sleep 4.5
check "removed while hyprsunset hangs: no hyprctl left waiting (R2-L3)" "$(for pid in $(cat "$state/hung.pids"); do kill -0 "$pid" 2>/dev/null && echo "$pid"; done | wc -l)" "0"
rm -f "$state/hang"; echo 6500 > "$state/sunset"; t load; t poke previewMilliseconds 3000; sleep 2

# A hyprsunset that can't start: after 30 tries, no more looks a second and
# launches every 10 s all night (R1-L1).
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 5 >/dev/null
stop_sunset; touch "$state/nostart"; t poke applyAttempts 31; t poke lastStartAttempt "$(( $(date +%s%3N) - 20000 ))"; reset_calls; qs_look; sleep 3; qs_look
check "hyprsunset won't start: no launch every 10 s, no look a second (R1-L1)" "$(grep -c '^uwsm-app' "$dir/calls.txt"),$(st '.nextCheckSeconds > 1')" "0,true"
rm -f "$state/nostart"; t poke applyAttempts 0; t poke lastStartAttempt 0; qs_look
check "...once it can, it starts and warms" "$(await sun 2700 6)" "2700"

# Off till morning, then something else sets 4000K: Locus takes over at the
# next real flip, tomorrow evening, not when the hold ends at sunrise (R1-L6).
ctl morning >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
check "under Off till morning, set elsewhere: Locus takes over tomorrow evening (R1-L6)" "$(st '(.elsewhereUntil - now * 1000) > 72000000'),$(st '. as $s | $s.statusLine | endswith(" " + $s.untilText)')" "true,true"
ctl resume >/dev/null; await sun 2700 5 >/dev/null

# Mid-fade, something else sets the temperature: the next fade step doesn't
# overwrite it (rule 1, and the README's promise about Omarchy's toggle).
# Fade steps come at most every 5 s (Model.MIN_STEP_MS), so each window is 6 s.
ctl fade 5 30 >/dev/null; ctl hours "$(hm now)" "$(hm '+3 hours')" >/dev/null
# From the night's 2700K up to the warm-up's start takes the two-second switch
# fade: read the start once that's over (read during it, the warm-up needed
# far longer than the window to step below it), and await the next step
# rather than reading once (both failed under load).
await "[ \$(sun) -ge 4500 ] && echo up" up 6 >/dev/null; sleep 2.5
first=$(sun)
check "a five-minute warm-up is under way" "$(await "[ \$(sun) -lt $first ] && [ \$(sun) -gt 2700 ] && echo fading" fading 15)" "fading"
echo 4000 > "$state/sunset"; qs_look; sleep 6
check "...an outside change during it is left alone by the next steps (rule 1)" "$(sun),$(st .externalHold)" "4000,true"
ctl resume >/dev/null; sleep 6
check "...Back to schedule picks the fade up again" "$([ "$(sun)" -ne 4000 ] && echo moved || echo stuck)" "moved"

# A shell restart early in an hour's warm-up, while Locus's own tint is
# still above 6000K: Locus's own, not "turned off elsewhere" (R2-H2).
ctl fade 60 30 >/dev/null; ctl hours "$(hm now)" "$(hm '+3 hours')" >/dev/null; sleep 4
early=$(sun)
check "an hour's warm-up starting: still above 6000K, and not cleared to identity after each step (R7 fit T5)" "$([ "$early" -ge 6000 ] && [ "$early" -lt 6500 ] && echo early || echo "$early"),$(cat "$state/identity")" "early,0"
rm -f "$note"; restart_qs; qs_look; sleep 1
check "...a shell restart there (even with no note of the last value): Locus's own, not turned off elsewhere (R2-H2)" "$(st .externalHold),$(st '.statusLine | test("elsewhere")')" "false,false"
t remove; sleep 1.5
check "...removed there: its barely warm tint comes off too (R2-L3)" "$(sun)" "6500"
# Omarchy's indicator is told to look once the tint crosses 6000K, not when
# the plan turns on or Locus starts (hyprsunset still reads above 6000K then,
# R2-L7): after this reload, none while the warm-up is still neutral, then one
# at a warm value once it crosses.
refreshes_since() { grep '^omarchy-shell -q nightlight refresh' "$dir/calls.txt" | tail -n +$(( $1 + 1 )) | sed 's/.*@//' | awk '{ w += ($1 + 0 < 6000); n += ($1 + 0 >= 6000) } END { printf "%d warm, %d neutral", w, n }'; }
refbefore=$(grep -c '^omarchy-shell -q nightlight refresh' "$dir/calls.txt"); t load; t poke previewMilliseconds 3000; sleep 4
check "a reload early in a warm-up, still above 6000K: Omarchy's indicator isn't told (R2-L7)" "$(refreshes_since "$refbefore"),$([ "$(sun)" -ge 6000 ] && echo neutral || echo "$(sun)")" "0 warm, 0 neutral,neutral"
refbefore=$(grep -c '^omarchy-shell -q nightlight refresh' "$dir/calls.txt"); ctl fade 2 30 >/dev/null
check "...the warm-up crosses 6000K: told then, at a warm value (R2-L7)" "$(await "refreshes_since $refbefore" "1 warm, 0 neutral" 25)" "1 warm, 0 neutral"
ctl off >/dev/null; ctl schedule sun >/dev/null; await sun 6500 4 >/dev/null; sleep 2.5
# A preview a crash stranded: put away at the next start, as Locus's own (R2-H2).
ctl preview 2000 >/dev/null; sleep 2.6; restart_qs; qs_look
check "a preview stranded by a crash: cleared at the next start, Locus off (R2-H2)" "$(await sun 6500 5),$(st .externalHold)" "6500,false"

# Strict review round 3: restarts and reloads after the screen was handed to
# a tint set elsewhere, a preview's end, dimming across a hang or a killed
# shell, and the first look's rules one by one.
sends_since() { since "$1" | grep -c -E '^temperature [0-9]|^identity|^gamma [0-9]'; }
relaunch_qs() { launch_qs; for _ in $(seq 1 60); do [ "$(st .loaded 2>/dev/null)" = true ] && break; sleep 0.25; done; sleep 1; t poke previewMilliseconds 3000; }
ctl set 2700 >/dev/null; ctl bedtime off >/dev/null; ctl fade 60 30 >/dev/null
ctl schedule custom >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null
ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; ctl on >/dev/null
check "night: warm and dimmed" "$(await sun 2700 6),$(await gam 80 5)" "2700,80"
sleep 2.5
# Turned off elsewhere (Omarchy's toggle), then a reload, then a shell
# restart: still held after more looks; no dimming or tint sent (R3-H1).
echo 6500 > "$state/sunset"; qs_look
check "turned off elsewhere at night: full brightness, held" "$(await gam 100 5),$(st .externalHold)" "100,true"
before=$(requests); t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; await 'st .externalHold' true 6 >/dev/null; qs_look; sleep 1.5; qs_look; sleep 1
check "...a plugin reload, then more looks: still held, nothing sent (R3-H1)" "$(st .externalHold),$(sun),$(gam),$(sends_since "$before")" "true,6500,100,0"
before=$(requests); restart_qs; await 'st .externalHold' true 6 >/dev/null; qs_look; sleep 1.5; qs_look; sleep 1
check "...a shell restart, then more looks: still held, nothing sent (R3-H1)" "$(st .externalHold),$(sun),$(gam),$(sends_since "$before")" "true,6500,100,0"
# Two reloads within a minute, the night turned off elsewhere between them:
# the second doesn't take that for the first one's cleanup; nor is a warm
# reading right after a cleanup taken for it (R3-L1).
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
t unload; sleep 0.5; t load; t poke previewMilliseconds 3000
check "a reload at night: the night comes back" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
before=$(requests); t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2.5; qs_look; sleep 1
check "...turned off elsewhere, then a second reload within the minute: still off and held (R3-L1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "6500,true,0"
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
t unload; sleep 0.5; echo 4000 > "$state/sunset"; t load; t poke previewMilliseconds 3000; sleep 2.5; qs_look; sleep 1
check "a reload's cleanup, then 4000K set elsewhere before the first look: left alone (R3-L1)" "$(sun),$(st .externalHold)" "4000,true"
# A shell killed during the switch fade, a step's send out but not answered:
# the note has that step and the value before it, and the screen shows the
# one before. Locus's own: the night goes on.
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; echo 4000 > "$state/sunset"; printf '3600 m 0 w4000\n' > "$note"; relaunch_qs; qs_look
check "killed with a send of the switch fade unanswered (the screen at the value before it): the night goes on (R2-H2)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# The runtime folder's rules (the marketplace's for files in XDG_RUNTIME_DIR).
# A note that's a link isn't followed but removed: pointed at a file saying the
# 2500K on screen is Locus's, that 2500K is someone else's.
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; echo 2500 > "$state/sunset"; printf '2500 m 0\n' > "$dir/linked-note"
rm -f "$note"; ln -s "$dir/linked-note" "$note"; relaunch_qs; qs_look; sleep 1
check "a note that's a link isn't followed: the 2500K it vouches for is someone else's" "$(sun),$(st .externalHold)" "2500,true"
check "...the link removed, what it pointed at untouched" "$([ -L "$note" ] && echo link || echo gone),$(cat "$dir/linked-note")" "gone,2500 m 0"
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# A link in the folder's place isn't used: no files written through it, and
# said once. One anyone else can write to is made private again.
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; mv "$dir/run/locus" "$dir/run/locus.real"; mkdir -p "$dir/elsewhere2"
ln -s "$dir/elsewhere2" "$dir/run/locus"; relaunch_qs; qs_look; sleep 1
check "the runtime folder replaced by a link: nothing written through it, and said" "$(ls -A "$dir/elsewhere2" | wc -l),$(grep -c "isn't a private folder" "$dir/log.txt"),$(sun)" "0,1,2700"
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; rm "$dir/run/locus"; mv "$dir/run/locus.real" "$dir/run/locus"; chmod 777 "$dir/run/locus"
relaunch_qs; qs_look; sleep 1
check "...one others can write to: made private again, and used" "$(stat -c %a "$dir/run/locus"),$(head -c 64 "$dir/run/locus/claim-$signature" | grep -c -E '^[0-9]+-[0-9]+$')" "700,1"
# A note write that fails (the folder full, or briefly unwritable) isn't taken
# for written: tried again until the note catches up.
chmod 500 "$dir/run/locus"; chmod 400 "$note"; ctl set 2600 >/dev/null; await sun 2600 5 >/dev/null
await "[ \$(grep -c \"couldn't write\" '$dir/log.txt') -ge 1 ] && echo failed" failed 4 >/dev/null; sleep 0.3
chmod 700 "$dir/run/locus"; chmod 600 "$note"
check "a note write that failed is tried again: the note catches up" "$(await "awk '{ print \$1, \$2 }' '$note'" "2600 m" 4)" "2600 m"
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# 2500K set elsewhere at night (30 mireds from Locus's 2700K: not "near"),
# then a shell restart: still someone else's.
echo 2500 > "$state/sunset"; qs_look; sleep 0.6
before=$(requests); restart_qs; qs_look; sleep 1
check "2500K set elsewhere at night, then a shell restart: still left alone" "$(sun),$(st .externalHold),$(sends_since "$before")" "2500,true,0"
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# The bar icon and the indicator: right-click turns Locus off and on without
# opening the panel, left-click opens it, the wheel warms (up) or cools, and
# the tooltip says what right-click does.
check "the tooltip, Locus on: says right-click turns it off" "$(st '.tooltip | test("Right-click to turn off")')" "true"
t iconPress 2; sleep 0.4
check "right-click on the icon: Locus off, no panel" "$(st .locusOn),$(st .openPanels)" "false,0"
check "...the tooltip says right-click turns it on" "$(st '.tooltip | test("Right-click to turn on")')" "true"
t iconPress 2; await sun 2700 5 >/dev/null; sleep 2.5
t iconPress 1; sleep 0.4
check "left-click on the icon: the panel opens" "$(st .openPanels),$(st .locusOn)" "1,true"
t realpanel 1 false; sleep 0.3
t iconWheel 120; sleep 0.6
check "the icon's wheel up: 100K warmer" "$(savedtemp)" "2600"
t indicatorWheel -120; sleep 0.6
check "the indicator's wheel down: 100K cooler" "$(savedtemp)" "2700"
await sun 2700 5 >/dev/null; sleep 2.5
# The panel's pace: opening it looks at once and then every 5 s, not every
# second; a monitor's panel taken away while open is no longer counted.
check "the panel closed, nothing due: the next look is a while off" "$(st '.nextCheckSeconds > 10')" "true"
t realpanel 1 true; sleep 0.3
check "...opening the panel: the next look within 5 s, not 1 s" "$(st '.nextCheckSeconds >= 3 and .nextCheckSeconds <= 5')" "true"
t realpanel 1 false; t realpanel 2 true; sleep 0.2; t dropPanel2; sleep 0.3
check "a panel taken away while open (a monitor unplugged): no longer counted" "$(st .openPanels)" "0"
t addPanel2; sleep 0.5
# A second preview restarts the preview's time (a drag or wheel longer than it).
ctl preview 2000 >/dev/null; sleep 2; ctl preview 2100 >/dev/null; sleep 2
check "a preview renewed before it ends: still showing" "$(st .previewing),$(sun)" "true,2100"
await 'st .previewing' false 5 >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# Fullscreen pausing off: focus changes cost no Hyprland requests.
pf=$(ctl status | jq -r 'if .pauseFullscreen then "on" else "off" end'); ctl pausefullscreen off >/dev/null; sleep 0.3; hb=$(wc -l < "$state/hyprland-requests.txt" 2>/dev/null || echo 0)
for _ in 1 2 3; do echo "activewindowv2>>abc" >> "$state/events"; sleep 0.2; done
check "fullscreen pausing off: focus changes ask Hyprland nothing" "$(( $(wc -l < "$state/hyprland-requests.txt" 2>/dev/null || echo 0) - hb ))" "0"
ctl pausefullscreen "$pf" >/dev/null
# Two checks at once start one look; a look answered after a send started
# isn't judged against the new value (it would read as a hand).
# (Settled first: the look the setting just changed starts could be logged
# after the count began, failing this under load.)
sleep 1.5; before=$(requests); t lookTwice; sleep 0.6
check "two checks at once: one look" "$(since "$before" | grep -c '^temperature$')" "1"
t lookThenPreview 2600
check "a look answered after a preview's send began: no hand; the preview shows, then ends" "$(await sun 2600 3),$(await sun 2700 6),$(st .externalHold)" "2600,2700,false"
sleep 2.5
# One look that times out (a hung hyprsunset, still running) doesn't make
# Locus forget its own dimming: switching off takes it off (R3-L2).
touch "$state/nostart" "$state/hang"; qs_look; sleep 6.5
check "one look timed out, gamma still 80: Locus still knows it dimmed (R3-L2)" "$(st .dimmedByUs),$(gam)" "true,80"
ctl off >/dev/null; sleep 1; rm -f "$state/hang"
check "...switched off: once hyprsunset answers, tint and dimming come off (R3-L2)" "$(await sun 6500 12),$(await gam 100 6)" "6500,100"
rm -f "$state/nostart"
# shellcheck disable=SC2046
kill_ours $(cat "$state/hung.pids" 2>/dev/null); : > "$state/hung.pids"
# Dimming left on by a killed shell: taken off at the next start when it
# isn't wanted any more, here with Locus off (R3-L3).
ctl on >/dev/null; check "dimmed again" "$(await sun 2700 6),$(await gam 80 5)" "2700,80"
sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null
jq -c '.enabled = false' "$settings_dir/locus-state.json" > "$dir/state.tmp" && chmod 600 "$dir/state.tmp" && mv "$dir/state.tmp" "$settings_dir/locus-state.json"
relaunch_qs; qs_look
check "a shell killed while dimmed, started with Locus off: tint and dimming off (R3-L3)" "$(await sun 6500 6),$(await gam 100 5)" "6500,100"
sleep 2.5
# A preview over a tint set elsewhere ends back at it, and that tint isn't
# noted as Locus's: a reload or a shell restart leaves it, Locus off (R3-M1).
echo 4000 > "$state/sunset"; qs_look; sleep 0.5
ctl preview 2500 >/dev/null
check "Locus off, a preview over a tint set elsewhere ends back at it" "$(await sun 2500 3),$(await sun 4000 6),$(st .externalHold)" "2500,4000,true"
sleep 2.5
check "...not noted as Locus's own" "$(awk '{ print $2 }' "$note" 2>/dev/null)" "t"
before=$(requests); t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
check "...a plugin reload leaves it (R3-M1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "4000,true,0"
before=$(requests); restart_qs; qs_look; sleep 1.5
check "...and so does a shell restart (R3-M1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "4000,true,0"
# 4000K set elsewhere while Locus is at 4500K, then Locus's level passes it
# (bedtime here, a warm-up for real): a reload finds 4000K between what Locus
# last sent and its level now, but the hold had cleared that note (R3-M1).
ctl on >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; ctl set 4500 >/dev/null; await sun 4500 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl bedtimetemp 2700 >/dev/null; ctl bedtime "$(hm '-1 hours')" >/dev/null; ctl bedtime on >/dev/null; sleep 1
check "4000K set elsewhere, then bedtime's 2700K: still held, and the note no longer claims the screen" "$(sun),$(st .externalHold),$(awk '{ print $2 }' "$note")" "4000,true,t"
t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2.5; qs_look; sleep 1
check "...a reload there: 4000K stays, held (R3-M1)" "$(sun),$(st .externalHold)" "4000,true"
# The same with the hold first seen by a shell restart's first look.
ctl bedtime off >/dev/null; ctl set 4500 >/dev/null; await sun 4500 6 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; echo 4000 > "$state/sunset"; relaunch_qs; qs_look; sleep 1
check "a shell restart over 4000K set elsewhere (Locus at 4500K): held" "$(sun),$(st .externalHold)" "4000,true"
ctl bedtime on >/dev/null; sleep 1; t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2.5; qs_look; sleep 1
check "...bedtime's 2700K passes it, then a reload: 4000K stays, held (R3-M1)" "$(sun),$(st .externalHold)" "4000,true"
ctl bedtime off >/dev/null; ctl set 2700 >/dev/null; ctl off >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
# A change made during a preview with no look before its end (the command
# line's preview, the panel closed): kept (R3-M2).
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# (A longer preview here: under load the preview can take long enough to show
# that a 3 s one ended before the change was made.)
t poke previewMilliseconds 6000; ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null; echo 4000 > "$state/sunset"
check "a change made during a preview, no look before its end: kept (R3-M2)" "$(await 'st .previewing' false 10),$(sun),$(st .externalHold)" "false,4000,true"
t poke previewMilliseconds 3000; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# Locus off, a hyprsunset.conf profile's 4000K on screen at night, a shell
# restart: left alone (R1-M7; a profile's value counts as Locus's own only
# while it wants the night).
printf 'profile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm '-3 hours')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
echo 4000 > "$state/sunset"; before=$(requests); restart_qs; qs_look; sleep 1
check "Locus off, a profile's 4000K at night, a shell restart: left alone (R1-M7)" "$(sun),$(sends_since "$before")" "4000,0"
rm -f "$home/.config/hypr/hyprsunset.conf"; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# A screen shader the user already has: deep red runs it first, then warms
# on top, and puts it back afterwards. One that declares its output with a
# layout qualifier gets that output warmed, never gl_FragColor (it doesn't
# compile in GLSL ES 3.00, R3-FL1).
ctl on >/dev/null; ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
printf '#version 300 es\nprecision highp float;\nin vec2 v_texcoord;\nuniform sampler2D tex;\nlayout(location = 0) out vec4 fragColor;\nvoid main() { fragColor = texture(tex, v_texcoord); }\n' > "$dir/mine.frag"
printf '%s' "$dir/mine.frag" > "$state/shader"; ctl set 800 >/dev/null
frag=$(for _ in $(seq 1 25); do f=$(cat "$state/shader"); case $f in *"/locus/warm-"*) echo "$f"; break ;; esac; sleep 0.2; done)
check "deep red over a user's shader: theirs runs first, then the warmth on its own output" "$(grep -cE '^[[:space:]]*locusBase\(\);' "$frag" 2>/dev/null),$(grep -c 'fragColor.gb \*=' "$frag" 2>/dev/null),$(grep -c gl_FragColor "$frag" 2>/dev/null)" "1,1,0"
ctl set 2700 >/dev/null
check "...and theirs comes back after" "$(await 'cat "$state/shader"' "$dir/mine.frag" 6)" "$dir/mine.frag"
: > "$state/shader"; sleep 2.5
# warm-shader.sh's own guards, run directly with the stand-ins: a runtime
# folder that's a symlink is refused, and so is a shader path that could end
# its Lua string (a base shader named with "]]").
mkdir -p "$dir/elsewhere" "$dir/run2"; ln -s "$dir/elsewhere" "$dir/run2/locus"
XDG_RUNTIME_DIR="$dir/run2" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1; rc=$?
check "the shader script refuses a runtime folder that's a symlink" "$rc,$(ls -A "$dir/elsewhere" | wc -l)" "1,0"
mkdir -p "$dir/run3" "$dir/odd]]dir"; printf 'out vec4 fragColor;\nvoid main() { fragColor = vec4(1.0); }\n' > "$dir/odd]]dir/base.frag"
printf '%s' "$dir/odd]]dir/base.frag" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run3" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1
XDG_RUNTIME_DIR="$dir/run3" bash "$dir/repo/src/warm-shader.sh" 0 >/dev/null 2>&1; rc=$?
check "the shader script won't put back a base shader whose path could end its Lua string: the deep red still comes off" "$rc,$(grep -c 'odd\]\]dir' "$dir/calls.txt"),$(cat "$state/shader")" "0,0,"
mkdir -p "$dir/run4"; printf 'out vec4 fragColor;\nvoid main() { fragColor = vec4(1.0); }\n' > "$dir/base.frag]"
printf '%s' "$dir/base.frag]" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run4" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1
XDG_RUNTIME_DIR="$dir/run4" bash "$dir/repo/src/warm-shader.sh" 0 >/dev/null 2>&1; rc=$?; sh4=$(cat "$state/shader")
mkdir -p "$dir/run5" "$dir/hyprpaper"; printf 'out vec4 fragColor;\nvoid main() { fragColor = vec4(1.0); }\n' > "$dir/hyprpaper/base.frag"
printf '%s' "$dir/hyprpaper/base.frag" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run5" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1; rc5=$?
check "the shader script won't wrap a shader whose path hyprctl would route elsewhere (/hyprpaper)" "$rc5,$(cat "$state/shader")" "1,$dir/hyprpaper/base.frag"
printf '%s' "$dir/base.frag]" > "$state/shader"
check "...nor one whose path ends in ] (it ends the string too)" "$rc,$(grep -c 'base\.frag\]\]\]' "$dir/calls.txt"),$sh4" "0,0,"
: > "$state/shader"
# Its own deep-red file is refused too when its path could end the Lua
# string (a runtime folder whose path has "]]"): nothing goes to hyprctl eval.
mkdir -p -m 700 "$dir/odd]]run"; printf '%s' "" > "$state/shader"
XDG_RUNTIME_DIR="$dir/odd]]run" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1; rc=$?
check "the shader script refuses its own deep red when its runtime folder's path could end the Lua string" "$rc,$(grep -c 'odd\]\]run' "$dir/calls.txt")" "1,0"
: > "$state/shader"
# The script's lock is its runtime folder, not its own file (an update
# replaces the file): a copy of it run from elsewhere still waits for a run
# holding the lock (marketplace review of 2.0.1).
mkdir -p -m 700 "$dir/run9/locus" "$dir/copy"; cp "$dir/repo/src/warm-shader.sh" "$dir/copy/"
( exec 9<"$dir/run9/locus"; flock 9; sleep 1.5 ) & holder=$!; sleep 0.3
s=$(date +%s%3N); XDG_RUNTIME_DIR="$dir/run9" bash "$dir/copy/warm-shader.sh" 0 >/dev/null 2>&1; waited=$(( $(date +%s%3N) - s )); wait "$holder"
check "the shader script's lock is its runtime folder: a copy of it (as after an update) waits for a run in progress" "$([ "$waited" -ge 900 ] && echo waited || echo "didn't wait ($waited ms)")" "waited"
# The script's base file: read only as a regular file of ours (a FIFO there
# would hang the read), written through a new file renamed into place (a
# link there isn't followed).
mkdir -p -m 700 "$dir/run7/locus"; mkfifo "$dir/run7/locus/base-$signature"
printf '%s' "$dir/run7/locus/warm-3-1.frag" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run7" timeout 5 bash "$dir/repo/src/warm-shader.sh" 0 >/dev/null 2>&1; rc=$?
check "the shader script's base file a FIFO: not read (no hang), the deep red off" "$rc,$(cat "$state/shader")" "0,"
timeout 1 sh -c ': > "$1"' sh "$dir/run7/locus/base-$signature" 2>/dev/null; rm -f "$dir/run7/locus/base-$signature"
mkdir -p -m 700 "$dir/run8/locus"; printf 'untouched' > "$dir/basetarget"; ln -s "$dir/basetarget" "$dir/run8/locus/base-$signature"
printf 'out vec4 fragColor;\nvoid main() { fragColor = vec4(1.0); }\n' > "$dir/user.frag"; printf '%s' "$dir/user.frag" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run8" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1
check "...a link where it keeps the base file: replaced, not followed" "$(cat "$dir/basetarget"),$([ -L "$dir/run8/locus/base-$signature" ] && echo link || echo file),$(cat "$dir/run8/locus/base-$signature" 2>/dev/null)" "untouched,file,$dir/user.frag"
XDG_RUNTIME_DIR="$dir/run8" bash "$dir/repo/src/warm-shader.sh" 0 >/dev/null 2>&1; : > "$state/shader"
# The user's shader it wraps: only a regular file (a FIFO would hang the
# read) of at most 64 KB, else left as it is (2.0.4 sweep). And no deep-red
# file is ever deleted, an old one included: another session's screen shader
# may be one, and an unchanged one keeps its date (marketplace review of
# 2.0.4: its cleanup could delete one in use).
mkdir -p -m 700 "$dir/run10/locus"; mkfifo "$dir/user.fifo"; printf '%s' "$dir/user.fifo" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run10" timeout 5 bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1; rc=$?
check "the shader script won't wrap a user's shader that isn't a regular file (a FIFO): no hang, theirs left" "$rc,$(cat "$state/shader")" "1,$dir/user.fifo"
rm -f "$dir/user.fifo"
{ printf 'out vec4 fragColor;\nvoid main() { fragColor = vec4(1.0); }\n'; head -c 70000 /dev/zero | tr '\0' ' '; echo; } > "$dir/big.frag"
printf '%s' "$dir/big.frag" > "$state/shader"
XDG_RUNTIME_DIR="$dir/run10" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1; rc=$?
check "...nor one over 64 KB" "$rc,$(cat "$state/shader")" "1,$dir/big.frag"
: > "$state/shader"; touch -d '2 days ago' "$dir/run10/locus/warm-7-1.frag"; touch "$dir/run10/locus/warm-8-2.frag"
XDG_RUNTIME_DIR="$dir/run10" bash "$dir/repo/src/warm-shader.sh" 5 >/dev/null 2>&1
check "...and setting its deep red deletes no other deep-red file, old or new (another session's may be in use)" "$([ -e "$dir/run10/locus/warm-7-1.frag" ] && echo kept || echo deleted),$([ -e "$dir/run10/locus/warm-8-2.frag" ] && echo kept || echo deleted),$(ls "$dir/run10/locus" | grep -c '^warm-5-')" "kept,kept,1"
XDG_RUNTIME_DIR="$dir/run10" bash "$dir/repo/src/warm-shader.sh" 0 >/dev/null 2>&1; : > "$state/shader"
# Strict review round 4.
hung_cleanup() { rm -f "$state/hang" "$state/nostart"; kill_ours $(cat "$state/hung.pids" 2>/dev/null); : > "$state/hung.pids"; }
ctl on >/dev/null; ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; ctl set 2700 >/dev/null
await sun 2700 6 >/dev/null; await gam 80 6 >/dev/null; sleep 2.5
# Switching off at night while dimmed: the gamma eases with the 2 s fade, not
# one jump.
before=$(requests); ctl off >/dev/null; sleep 2.5
check "switched off at night, dimmed: the dimming eases off with the fade" "$([ "$(since "$before" | grep '^gamma [0-9]' | sort -u | wc -l)" -ge 2 ] && echo eased || echo jumped),$(gam)" "eased,100"
# A look that times out at a change (hyprsunset hung, still running) changes
# nothing; the next look that answers decides (R4-F1). Locus off, a Warm
# hold ending during a 7 s hang:
ctl hold on 60 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
touch "$state/nostart" "$state/hang"; t expireHold; qs_look; sleep 7; rm -f "$state/hang"; qs_look; sleep 1.5; qs_look
check "a warm hold ends while a look times out (Locus off): the tint comes off once hyprsunset answers (R4-F1)" "$(await sun 6500 8),$(st .statusLine),$(st .externalHold)" "6500,Off,false"
hung_cleanup; sleep 2.5
# Switching off while hyprsunset hangs longer than a request's time:
ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
touch "$state/nostart" "$state/hang"; ctl off >/dev/null; sleep 12; rm -f "$state/hang"; qs_look
check "switched off while hyprsunset hangs: once it answers, the tint comes off, not \"set elsewhere\" (R4-F1)" "$(await sun 6500 15),$(st .externalHold),$(st .statusLine)" "6500,false,Off"
hung_cleanup; sleep 2.5
# A preview over a tint set elsewhere whose end-look times out:
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl preview 2500 >/dev/null; sleep 1.5; touch "$state/nostart" "$state/hang"; sleep 9; rm -f "$state/hang"; qs_look; sleep 1.5; qs_look
check "a preview's end-look times out: once hyprsunset answers, it ends back at the tint set elsewhere (R4-F1)" "$(await sun 4000 8),$(st .previewing),$(st .externalHold)" "4000,false,true"
hung_cleanup; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# A preview that ends while hyprsunset is down (it couldn't start): ended.
stop_sunset; touch "$state/nostart"; ctl preview 2500 >/dev/null
check "a preview ending while hyprsunset is down: ended" "$(await 'st .previewing' false 8)" "false"
rm -f "$state/nostart"; start_sunset 6500; qs_look; sleep 1
# A shell restart at night below 1000K (deep red), and at 1000K: Locus's
# own, the night goes on (it read "set elsewhere to 0K", R4-F2).
ctl on >/dev/null; ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; relaunch_qs; qs_look; sleep 2; qs_look; sleep 1
check "a shell restart at night at 800K: Locus's own, deep red back (R4-F2)" "$(st .externalHold),$(st '.statusLine | test("elsewhere")'),$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8)" "false,false,1"
ctl set 1000 >/dev/null; await sun 1000 6 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; relaunch_qs; qs_look; sleep 2; qs_look; sleep 1
check "...and at 1000K (R4-F2)" "$(st .externalHold),$(st '.statusLine | test("elsewhere")')" "false,false"
# At 800K with no note of the last value: only the comparison with the level
# itself, as hyprsunset reports it (1000), can say it's Locus's own.
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; rm -f "$note"; relaunch_qs; qs_look; sleep 2; qs_look; sleep 1
check "...at 800K with no note of the last value: still Locus's own (R4-F2)" "$(st .externalHold),$(st '.statusLine | test("elsewhere")')" "false,false"
ctl set 1000 >/dev/null; await sun 1000 6 >/dev/null; sleep 2.5
# Deep red taken off while Hyprland's read fails: taken off once it answers,
# not left on (the script took a failed read for "not Locus's shader", R4-F8).
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
touch "$state/failget"; ctl set 2700 >/dev/null; sleep 3; rm -f "$state/failget"; qs_look; sleep 2; qs_look; sleep 2
check "deep red off while Hyprland's read fails: off once it answers (R4-F8)" "$(sun),$(cat "$state/shader")" "2700,"
sleep 2.5
# A change made elsewhere, then a reload before Locus looked: the teardown
# looks first and leaves it; the new instance doesn't take it for the
# cleanup (R4-F3). 4000K, then the night turned off:
echo 4000 > "$state/sunset"; t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 4; qs_look; sleep 1
check "4000K set elsewhere, then a reload before Locus looked: left alone (R4-F3)" "$(sun),$(st .externalHold)" "4000,true"
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
echo 6500 > "$state/sunset"; t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 4; qs_look; sleep 1
check "...the night turned off elsewhere, then a reload before Locus looked: still off (R4-F3)" "$(sun),$(st .externalHold)" "6500,true"
ctl resume >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# Removed during a preview over a tint set elsewhere, after a newer change
# elsewhere: the newer one stays (R4-F5).
ctl off >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5; echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl preview 2500 >/dev/null; sleep 0.5; echo 4500 > "$state/sunset"; qs_look; sleep 0.6; t remove; sleep 1.5
check "removed during a preview, a newer tint set elsewhere during it: that one stays (R4-F5)" "$(sun)" "4500"
t load; t poke previewMilliseconds 3000; sleep 2; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
check "...that tint undone after the reload: the hold ends (R2-L4 after a start: the first look knows Locus's level)" "$(st .externalHold)" "false"
# Right after Locus sends neutral, a reading of 6200K is "off" too: no hold
# ("6000K and up reads as off").
ctl on >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 6 >/dev/null; sleep 2.5
t poke applySettled false; t poke applyTarget 6500; t probe 6200; sleep 0.5
check "a reading of 6200K right after Locus sent neutral: no hold (both off)" "$(st .externalHold)" "false"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6; t poke applyTarget 6500; t probe 6490; sleep 0.5
check "...nor a reading of 6490K once settled at neutral" "$(st .externalHold)" "false"
check "the indicator in the day, Locus on: not lit" "$(st .indicatorActive)" "false"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# In the day, removed during a preview over a tint set elsewhere: that tint
# comes back, and the reloaded Locus leaves it (it lies between the preview's
# value and Locus's neutral, so the note must not claim the preview, R3-M1).
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl preview 2000 >/dev/null; sleep 0.5; t remove; sleep 1.5
check "removed in the day during a preview over a tint set elsewhere: that tint comes back" "$(sun)" "4000"
t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
check "...and the reloaded Locus leaves it (R3-M1)" "$(sun),$(st .externalHold)" "4000,true"
# The same with a plugin reload: the screen is left to the new instance,
# which ends the preview and gives that tint back itself.
ctl preview 2000 >/dev/null; sleep 0.5; t unload; sleep 0.5
check "a reload during a preview over a tint set elsewhere: the preview stays until the new instance looks" "$(sun),$(cat "$note")" "2000,2000 m 0 p4000"
t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
check "...which gives that tint back and leaves it" "$(await sun 4000 5),$(st .externalHold),$(awk '{ print $1, $2 }' "$note")" "4000,true,4000 t"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# Command-line typos are refused, the saved values kept (they reset to the
# defaults, R4-F7).
ctl schedule custom >/dev/null; ontime=$(sfile .onTime)
check "a typo in the hours: refused, the hours kept (R4-F7)" "$(ctl hours 9pm 7am),$(sfile .onTime)" "invalid,$ontime"
check "...and in the mode (R4-F7)" "$(ctl schedule Custom),$(ctl status | jq -r .mode)" "invalid,custom"
# A hyprsunset.conf switch at night while dimmed: put back, the dimming too
# (a switch sets the profile's gamma).
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; await gam 80 6 >/dev/null; sleep 2.5
printf 'profile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm '-2 minutes')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
before=$(requests); echo 4000 > "$state/sunset"; echo 100 > "$state/gamma"; t poke lastLookAt "$(( $(date +%s%3N) - 200000 ))"; qs_look
check "a hyprsunset.conf switch at night while dimmed: the night and the dimming put back" "$(await sun 2700 5),$(await gam 80 5)" "2700,80"
rm -f "$home/.config/hypr/hyprsunset.conf"; sleep 2.5
# Strict review round 4, fit.
# `omarchy restart shell` quits the shell gracefully, so the teardown runs and
# clears the night; the next shell must take that neutral screen for the
# cleanup, not "turned off elsewhere" (R4-FF1). Its marker is on disk.
ctl on >/dev/null; ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
restart_qs_graceful; qs_look; sleep 2; qs_look; sleep 1
check "omarchy restart shell (a graceful quit) at night: the night comes back (R4-FF1)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# ...and when the night was turned off elsewhere, it stays off.
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
restart_qs_graceful; qs_look; sleep 2; qs_look; sleep 1
check "...turned off elsewhere, then a graceful restart: still off, held" "$(sun),$(st .externalHold)" "6500,true"
ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Removed at night, added back seconds later: it carries on (R4-FF2); and
# removal tells Omarchy's Night Light icon to look again (R4-FF3).
before=$(grep -c '^omarchy-shell -q nightlight refresh' "$dir/calls.txt"); t remove; sleep 1.5
check "removed at night: Omarchy's Night Light icon told to look again, at neutral (R4-FF3)" "$(grep '^omarchy-shell -q nightlight refresh' "$dir/calls.txt" | tail -n +$((before + 1)) | tail -1 | sed 's/.*@//')" "6500"
check "...the indicator, with no service: no right-click offer (R4-FF4)" "$(st '.indicatorTooltip | test("Right-click")')" "false"
sleep 2; t load; t poke previewMilliseconds 3000; sleep 2; qs_look
check "...added back seconds later: the night comes back (R4-FF2)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# A graceful restart right after a reload, before the new instance looked:
# the reload's cleanup is still the one on screen (R4-FF2).
t unload; sleep 0.3; t load; restart_qs_graceful; qs_look; sleep 2; qs_look; sleep 1
check "a graceful restart right after a reload: the night comes back (R4-FF2)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# The panel's 24-hour view isn't worked out while it's closed.
key=$(st .dayViewKey); ctl bedtimetemp 2300 >/dev/null; sleep 0.5
check "a settings change with the panel closed: the 24-hour view isn't worked out" "$([ "$(st .dayViewKey)" = "$key" ] && echo idle || echo recomputed)" "idle"
ctl bedtimetemp 2700 >/dev/null
# The location field goes away with the panel.
t realpanel 1 true; t pokePanel editingLocation true; t realpanel 1 false; sleep 0.3
check "the panel closed while editing the place: the text field goes too" "$(st .editingLocation)" "false"
# Fullscreen pausing on: title changes cost no Hyprland requests (only
# focus, fullscreen and close events refresh).
ctl pausefullscreen on >/dev/null; sleep 0.3; hb=$(wc -l < "$state/hyprland-requests.txt" 2>/dev/null || echo 0)
for _ in 1 2 3; do echo "windowtitlev2>>abc,new title" >> "$state/events"; sleep 0.2; done
check "fullscreen pausing on: title changes ask Hyprland nothing" "$(( $(wc -l < "$state/hyprland-requests.txt" 2>/dev/null || echo 0) - hb ))" "0"
# A hyprsunset.conf switch's grace lasts two minutes, not longer.
printf 'profile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm '-2 minutes')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
t poke profileGraceUntil 0; t poke lastLookAt "$(( $(date +%s%3N) - 200000 ))"; qs_look; sleep 0.6
check "a profile switch's grace: two minutes" "$(st '.graceLeft > 100000 and .graceLeft <= 120000')" "true"
rm -f "$home/.config/hypr/hyprsunset.conf"; await sun 2700 5 >/dev/null; sleep 2.5
# Strict review round 5.
# Locus's own off ends at identity (even 6500K tints slightly).
ctl on >/dev/null; ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
ctl off >/dev/null
check "switched off: 6500K, then identity" "$(await sun 6500 5),$(await 'cat "$state/identity"' 1 5)" "6500,1"
sleep 2.5
# The plan's next flip takes the screen back from a tint set elsewhere (the
# README's "until its next scheduled change").
ctl on >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null
check "a tint set elsewhere in the day, then the evening's flip: Locus takes the screen back" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# A warm-up starting under 4000K set elsewhere: taken over where it is, and
# the warm-up joins it once it gets that warm, instead of clearing it and
# warming up again from neutral (R8-FF4). A one-minute warm-up starting on
# the minute (it reaches 4000K about 27 s in).
ctl fade 1 30 >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
secs=$(date +%-S); [ "$secs" -gt 12 ] && sleep $(( 61 - secs ))
before=$(requests); ctl hours "$(hm now)" "$(hm '+3 hours')" >/dev/null; sleep 3; qs_look; sleep 0.5
check "a warm-up starting under 4000K set elsewhere: taken over where it is, nothing cooler sent (R8-FF4)" "$(sun),$(st .externalHold),$(since "$before" | grep -c -E '^temperature ([4-9][0-9]{3})$'),$(tq val joinAt)" "4000,false,0,4000"
check "...and the warm-up carries on from it once it's that warm" "$(await "[ \$(sun) -lt 4000 ] && echo on" on 45)" "on"
# A night cooler than the tint never reaches it: no joining, the flip takes
# the screen back as before (R12-L1: the tint stayed all night as Locus's).
ctl set 5000 >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl hours "$(hm now)" "$(hm '+3 hours')" >/dev/null; sleep 3; qs_look; sleep 0.5
check "a warm-up under 4000K set elsewhere, the night at 5000K: no joining, the screen taken back (R12-L1)" "$(tq val joinAt),$(st .externalHold),$([ "$(sun)" -gt 4000 ] && echo cooler || sun)" "0,false,cooler"
# Anything Locus sends while joining ends the joining: here a preview.
ctl set 2700 >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
secs=$(date +%-S); [ "$secs" -gt 12 ] && sleep $(( 61 - secs ))
ctl hours "$(hm now)" "$(hm '+3 hours')" >/dev/null; sleep 2; qs_look; sleep 0.5
joined=$(tq val joinAt); ctl preview 3500 >/dev/null; sleep 0.5
check "...joining, then a preview: it ends the joining" "$joined,$(tq val joinAt)" "4000,0"
ctl fade 60 30 >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 8 >/dev/null; sleep 2.5
# A start with hyprsunset not running (the usual login): the first look's
# bookkeeping still happens: Omarchy's toggle on then off leaves no hold
# (R2-L4, R5-F1), and the note is kept from then on.
ctl off >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; stop_sunset; rm -f "$note"; relaunch_qs; qs_look; sleep 1
check "a start with hyprsunset down: the note is kept from the first look on" "$(awk '{ print $2 }' "$note" 2>/dev/null)" "m"
start_sunset 6000; sleep 0.4; echo 4000 > "$state/sunset"; sleep 3; qs_look; sleep 0.6
check "...Omarchy's toggle on: held" "$(st .externalHold)" "true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
check "...and off again: the hold ends (R5-F1)" "$(st .externalHold),$(st .resumeShown)" "false,false"
# A preview renewed after a change elsewhere seen during it: its end gives
# back that change, not the preview's own value (R5-F2).
ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null; echo 4000 > "$state/sunset"; qs_look; await 'st .externalHold' true 3 >/dev/null
ctl preview 2400 >/dev/null
check "a preview renewed after a change elsewhere: it ends back at that change (R5-F2)" "$(await sun 2400 3),$(await sun 4000 8),$(st .externalHold)" "2400,4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# A send into a hung hyprsunset: after 30 tries, the usual pace, not a look
# a second for as long as it hangs (R5-F4).
ctl on >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
t poke applySettled false; t poke applyAttempts 29; touch "$state/nostart" "$state/hang"; qs_look; sleep 6.5
check "a hang after a send: past 30 tries, back to the usual pace (R5-F4)" "$(st '.nextCheckSeconds > 2')" "true"
hung_cleanup; qs_look; await sun 2700 6 >/dev/null; sleep 2.5
# On/off commands take only on or off (R5-F6).
ramp=$(ctl status | jq -r .ramp)
check "an on/off command with neither: refused, the setting kept (R5-F6)" "$(ctl ramp true),$(ctl status | jq -r .ramp)" "invalid,$ramp"
# Strict review round 5, fit.
# An update at night from a version that kept no note (2.0.0): its teardown
# at `omarchy restart shell` cleared the night without a marker. With no note
# at all in the runtime folder, a neutral screen is Locus's own (R5-FF1).
ctl on >/dev/null; ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; rm -f "$note"; echo 6500 > "$state/sunset"
relaunch_qs; qs_look; sleep 2; qs_look; sleep 1
check "an update at night from a version with no note, its cleanup on screen: the night comes back (R5-FF1)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
# The status line's words: warm at night, warms later in the day, paused,
# Movie mode; and full brightness while an app has the night paused.
ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; await gam 80 6 >/dev/null; sleep 2.5
check "the status at night: Warm until" "$(st '.statusLine | test("^Warm until ")')" "true"
ctl pauseapp gimp on >/dev/null; t front gimp; sleep 0.5
check "a paused app at night: Paused for gimp, neutral, full brightness" "$(st .statusLine),$(await sun 6500 6),$(await gam 100 6)" "Paused for gimp,6500,100"
check "...the header says Paused, the app under it" "$(st .heroMeta),$(st .detailText)" "Paused,Paused for gimp"
t front -; ctl pauseapp gimp off >/dev/null
check "...it leaves: warm and dimmed again" "$(await sun 2700 6),$(await gam 80 6)" "2700,80"
ctl dim off >/dev/null; await gam 100 5 >/dev/null; sleep 2.5
ctl movie >/dev/null; sleep 2.5
check "Movie mode: said" "$(st '.statusLine | test("^Movie mode until ")')" "true"
ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 6 >/dev/null
check "the status in the day: Warms at" "$(st '.statusLine | test("^Warms at ")')" "true"
# "Turned off elsewhere until": the time follows a change to the hours.
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
echo 6500 > "$state/sunset"; qs_look; sleep 0.6; until1=$(st .untilText)
ctl hours "$(hm '-2 hours')" "$(hm '+3 hours')" >/dev/null; sleep 0.6
check "turned off elsewhere, then the hours changed: the until time follows" "$([ "$(st .untilText)" != "$until1" ] && [ -n "$until1" ] && echo follows || echo "$until1 -> $(st .untilText)"),$(st .externalHold)" "follows,true"
ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Strict review round 6.
# Locus off: a tint set elsewhere, then hyprsunset's own 6000K (its identity
# profile at 07:00, or a restart): the tint is gone, and so is the hold
# (R6-FF3: "Turned off elsewhere" stayed all day).
ctl off >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5; echo 4000 > "$state/sunset"; qs_look; sleep 0.6
check "Locus off, 4000K set elsewhere: held" "$(st .externalHold)" "true"
echo 6000 > "$state/sunset"; qs_look; sleep 0.6
check "...then hyprsunset's own 6000K: no hold left (R6-FF3)" "$(st .externalHold),$(st .resumeShown)" "false,false"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# Daylight saving in the shell's own engine, not only in node (R6-F4).
check "the spring gap in the shell's own engine: the night is the part that exists (R5-F5, R6-F4)" "$(XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest dstSpring 2>/dev/null)" "2"
check "the autumn repeat in the shell's own engine: off once, at the first 01:30 (R2-L5, R6-F4)" "$(XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest dstAutumn 2>/dev/null)" "05:30 off"
# Switched off during a long hang: timed-out looks don't use up the re-send
# tries; once hyprsunset answers, off, not "set elsewhere" (R6-F1).
ctl on >/dev/null; ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# (The switch-off's sends fail one by one first, 5 s each. Then, at 29 tries,
# one more look times out: given exactly, since real looks only start between
# sends and their timing is loose.)
valof() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest val "$1" 2>/dev/null; }
touch "$state/nostart" "$state/hang"; ctl off >/dev/null; sleep 3; await 'valof applyBusy' false 25 >/dev/null; t poke applyAttempts 29; t timedOutLook
check "...a look that times out then is no re-send try (R6-F1)" "$(valof applyAttempts),$(valof timedOutLooks)" "29,1"
rm -f "$state/hang"; qs_look
check "switched off during a long hang: once it answers, off, not set elsewhere (R6-F1)" "$(await sun 6500 15),$(st .externalHold),$(st .statusLine)" "6500,false,Off"
hung_cleanup; sleep 2.5
# A graceful restart during a preview over a tint set elsewhere (Locus off):
# that tint is given back and stays, the note no longer claiming the
# preview (R6-F2).
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
t poke previewMilliseconds 10000; ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null; sleep 2.5
restart_qs_graceful; qs_look; sleep 2; qs_look; sleep 1
check "a graceful restart during a preview over 4000K set elsewhere: 4000K given back and left (R6-F2)" "$(await sun 4000 5),$(st .externalHold)" "4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# A user action before the first look after a reload takes the screen over:
# it's that look's bookkeeping too (R6-F3).
ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
t unload; sleep 0.3; t load; for _ in $(seq 1 20); do [ "$(st .loaded)" = true ] && break; sleep 0.05; done; ctl off >/dev/null; sleep 2.5; t poke previewMilliseconds 3000
check "a switch before the first look after a reload: it takes the screen over, and the note says so (R6-F3)" "$(await sun 6500 5),$(st .externalHold),$(awk '{ print $1, $2 }' "$note")" "6500,false,6500 m"
sleep 2.5
# Strict review round 7.
# A crash early in a preview (Locus off): the note says a preview was
# showing, written at once, so the next start clears it (R7-F1).
ctl off >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
t poke previewMilliseconds 10000; ctl preview 2000 >/dev/null; await sun 2000 3 >/dev/null; sleep 0.3
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; relaunch_qs; qs_look; sleep 1
check "a crash half a second into a preview: cleared at the next start, no hold (R7-F1)" "$(await sun 6500 5),$(st .externalHold)" "6500,false"
sleep 2.5
# A preview over a tint set elsewhere that has gone since Locus last looked:
# nothing stale is given back (R7-F2).
echo 4000 > "$state/sunset"; qs_look; sleep 0.6; echo 6500 > "$state/sunset"
ctl preview 2500 >/dev/null
check "a preview after a tint set elsewhere went unseen: it ends at neutral, no hold (R7-F2)" "$(await sun 2500 3),$(await sun 6500 6),$(st .externalHold)" "2500,6500,false"
# ...and one over a tint that hyprsunset's restart wiped during the preview.
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
t poke previewMilliseconds 6000; ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null
stop_sunset; start_sunset 6000; qs_look; sleep 1
check "hyprsunset restarted during a preview over 4000K: the end doesn't bring 4000K back (R7-F2)" "$(await sun 6500 10),$(st .externalHold)" "6500,false"
t poke previewMilliseconds 3000; sleep 1
# A look that answers ends a run of timed-out looks (the 1 s pace's count).
t timedOutLook; qs_look; sleep 0.5
check "an answered look resets the timed-out count" "$(valof timedOutLooks)" "0"
# Removed during a preview over a tint set elsewhere, after an unseen change:
# the teardown looks first and gives nothing back over the newer tint.
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null; echo 4500 > "$state/sunset"; t remove; sleep 1.5
check "removed during a preview, a newer tint set unseen: the teardown leaves it (it looks first)" "$(sun)" "4500"
t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
check "...and the reloaded Locus leaves it too: the note's preview flag isn't trusted after a reload" "$(sun),$(st .externalHold)" "4500,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# Strict review round 7, fit (and earlier fit items it confirmed).
flipped() { [ "$1" = true ] && echo false || echo true; }
ctl on >/dev/null; ctl resume >/dev/null; ctl schedule custom >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null
ctl bedtime off >/dev/null; ctl dim off >/dev/null; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await gam 100 5 >/dev/null; sleep 2.5
# The panel's own buttons and switches, pressed (R7 fit T1: none ever was).
t realpanel 1 true; sleep 0.3
check "the panel's header switch turns Locus off" "$(clk header.switch),$(await 'st .locusOn' false 3),$(await sun 6500 5)" "ok,false,6500"
check "...and on again" "$(clk header.switch),$(await 'st .locusOn' true 3),$(await sun 2700 5)" "ok,true,2700"
sleep 2.5
check "Off 1 h: neutral, held off for an hour" "$(clk hold.off),$(await sun 6500 5),$(statefile '.override.on'),$(statefile '((.override.until / 1000 - now) / 60) | round')" "ok,6500,false,60"
check "...Back to schedule ends it" "$(clk resumeButton),$(await sun 2700 5),$(statefile .override)" "ok,2700,null"
sleep 2.5
check "Warm 1 h: held on for an hour" "$(clk hold.on),$(await "statefile '.override.on'" true 3),$(statefile '((.override.until / 1000 - now) / 60) | round')" "ok,true,60"
clk resumeButton >/dev/null; sleep 0.5
check "Movie mode: milder, and said" "$(clk hold.movie),$(await sun 5000 5),$(st '.statusLine | test("^Movie mode until ")')" "ok,5000,true"
clk resumeButton >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
check "Off till morning: neutral, held off" "$(clk hold.morning),$(await sun 6500 5),$(statefile '.override.on')" "ok,6500,false"
clk resumeButton >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
check "a preset button saves its temperature (Candle, 1900K)" "$(tq choose presets candle),$(await savedtemp 1900 3),$(await sun 1900 5)" "ok,1900,1900"
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
check "the mode buttons (Always, then Custom)" "$(tq choose modes always),$(await 'ctl status | jq -r .mode' always 3),$(tq choose modes custom),$(await 'ctl status | jq -r .mode' custom 3)" "ok,always,ok,custom"
r=$(st .ramp)
check "the Gradual switch saves Gradual" "$(clk row.ramp/switch),$(await 'st .ramp' "$(flipped "$r")" 3)" "ok,$(flipped "$r")"
clk row.ramp/switch >/dev/null; sleep 0.3
f=$(ctl status | jq -r .fadeIn)
check "the warm-up's + button: 5 minutes longer" "$(clk row.fadeIn/up),$(await 'ctl status | jq -r .fadeIn' $((f + 5)) 3)" "ok,$((f + 5))"
clk row.fadeIn/down >/dev/null; sleep 0.3
sleep 0.6; f=$(ctl status | jq -r .fadeIn)
for _ in 1 2 3 4; do t wheel row.fadeIn 120; done; unsaved=$(sfile .fadeIn)
check "four quick notches on a row: shown at once, not saved yet (R8 fit F3)" "$(ctl status | jq -r .fadeIn),$unsaved" "$((f + 20)),$f"
check "...saved once they stop" "$(await 'sfile .fadeIn' $((f + 20)) 3)" "$((f + 20))"
ctl fade "$f" "$(ctl status | jq -r .fadeOut)" >/dev/null; sleep 0.3
f=$(ctl status | jq -r .fadeOut)
check "the clear-down's - button: 5 minutes shorter" "$(clk row.fadeOut/down),$(await 'ctl status | jq -r .fadeOut' $((f - 5)) 3)" "ok,$((f - 5))"
clk row.fadeOut/up >/dev/null; sleep 0.3
check "the bedtime switch, then its rows: on, later, cooler, a later weekend" "$(clk row.bedtime/switch),$(await 'ctl status | jq -r .bedtime' true 3)" "ok,true"
b=$(ctl status | jq -r .bedtimeAt); bt=$(ctl status | jq -r .bedtimeTemperature); w=$(ctl status | jq -r .weekendDelay)
clk row.bedtimeAt/up >/dev/null; clk row.bedtimeTemperature/up >/dev/null; clk row.weekend/down >/dev/null; sleep 0.5
check "...each saved its own setting" "$(ctl status | jq -r .bedtimeAt),$(ctl status | jq -r .bedtimeTemperature),$(ctl status | jq -r .weekendDelay)" "$(date -d "$b 15 minutes" +%H:%M),$((bt + 100)),$((w > 0 ? w - 15 : 0))"
clk row.bedtime/switch >/dev/null; await 'ctl status | jq -r .bedtime' false 3 >/dev/null
check "the dimming switch, then its rows: on, earlier, dimmer" "$(clk row.dim/switch),$(await 'ctl status | jq -r .dim' true 3)" "ok,true"
d=$(ctl status | jq -r .dimFrom); dp=$(ctl status | jq -r .dimPercent)
clk row.dimFrom/down >/dev/null; clk row.dimPercent/down >/dev/null; sleep 0.5
check "...each saved its own setting" "$(ctl status | jq -r .dimFrom),$(ctl status | jq -r .dimPercent)" "$(date -d "$d 15 minutes ago" +%H:%M),$((dp > 50 ? dp - 5 : 50))"
d=$(ctl status | jq -r .dimFrom); t wheel row.dimFrom 120; sleep 0.3
check "a wheel notch up over a time row: 15 minutes later" "$(ctl status | jq -r .dimFrom)" "$(date -d "$d 15 minutes" +%H:%M)"
clk row.dim/switch >/dev/null; await 'ctl status | jq -r .dim' false 3 >/dev/null; await gam 100 5 >/dev/null
pf=$(ctl status | jq -r .pauseFullscreen)
check "the fullscreen pause switch" "$(clk row.pauseFullscreen/switch),$(await 'ctl status | jq -r .pauseFullscreen' "$(flipped "$pf")" 3)" "ok,$(flipped "$pf")"
clk row.pauseFullscreen/switch >/dev/null; sleep 0.3
t front gimp; sleep 0.3
check "the pause button for the app in front: listed, and paused" "$(clk pause.front),$(ctl status | jq -c .pauseApps),$(await sun 6500 5)" 'ok,["gimp"],6500'
check "...its remove button: unlisted, warm again" "$(clk pause.remove),$(ctl status | jq -c .pauseApps),$(await sun 2700 5)" "ok,[],2700"
t front -; sleep 2.5
check "Enter in the panel turns Locus off, and on" "$(tq keyEnter),$(await 'st .locusOn' false 3),$(sleep 0.5; tq keyEnter),$(await 'st .locusOn' true 3)" "ok,false,ok,true"
await sun 2700 5 >/dev/null; sleep 2.5
check "m in the panel steps through the modes" "$(tq keyText m),$(ctl status | jq -r .mode),$(tq keyText m),$(ctl status | jq -r .mode),$(tq keyText m),$(ctl status | jq -r .mode)" "ok,always,ok,sun,ok,custom"
await sun 2700 5 >/dev/null; sleep 2.5
# Two quick wheel notches over the slider add up: two steps warmer.
t sliderwheel 120; t sliderwheel 120
check "two quick notches over the slider: two steps warmer, saved once" "$(await savedtemp 2500 3)" "2500"
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# The arrow keys and the icon's wheel: shown at once, saved once they stop,
# as the slider is (R5-FF3: a held key wrote locus.json 30 times a second).
t key 1 0; t key 1 0; t key 1 0; unsaved=$(sfile .temperature)
check "three quick Right presses: shown at once, three steps, not saved yet (R5-FF3)" "$unsaved,$(await sun 2400 3)" "2700,2400"
check "...saved once they stop" "$(await 'sfile .temperature' 2400 3)" "2400"
sleep 2.5; before=$(requests); t key -1 0; t realpanel 1 false
check "a step waiting as the panel closes: saved, and the screen doesn't blink back" "$(await savedtemp 2500 3),$(await sun 2500 3),$(since "$before" | grep -c '^temperature 2400$')" "2500,2500,0"
ctl set 2700 >/dev/null; await sun 2700 5 >/dev/null; sleep 2.5
# (Offscreen no panel has a window, so both monitors' panels answer.)
check "the indicator's left-click opens the panel" "$(tq indicatorLeftClick),$(await "st '.openPanels > 0'" true 3)" "ok,true"
t realpanel 1 false; t realpanel 2 false; sleep 0.3
# Omarchy's bar leaves a slot with a zero side out of Tab's round (R8 fit F1).
check "the hidden icon (the indicators route): one pixel each way, not shown" "$(tq widgetSettings '{"showIcon":false}'),$(tq iconSize)" "ok,1x1 hidden"
check "...on a vertical bar too" "$(tq barVertical true),$(tq iconSize)" "ok,1x1 hidden"
tq barVertical false >/dev/null
tq widgetSettings '{}' >/dev/null
check "...and back" "$(tq iconSize | sed 's/.* //')" "shown"
# Locus off for the rest: Sun mode's rows don't depend on the time of day then.
ctl off >/dev/null; await sun 6500 5 >/dev/null; ctl schedule sun >/dev/null; t realpanel 1 true; sleep 0.3
o=$(ctl status | jq -r .sunsetOffset)
check "Sun mode's start + button: 15 minutes earlier" "$(clk row.offset/up),$(await 'ctl status | jq -r .sunsetOffset' $((o + 15)) 3)" "ok,$((o + 15))"
clk row.offset/down >/dev/null; sleep 0.3
ctl autolocation on >/dev/null; sleep 0.3; tq detected 48.86 2.35 >/dev/null; sleep 0.5
check "a detected place is kept while detection is on" "$(statefile '.detected.latitude')" "48.86"
check "...the detect button turns detection off and forgets the place" "$(clk location.detect),$(await 'statefile .detected' null 3),$(ctl status | jq -r .autoLocation)" "ok,null,false"
check "the edit button opens the place field" "$(clk location.edit),$(st .editingLocation)" "ok,true"
# The field isn't a native text input (Qt reads the clipboard into those by
# itself; the marketplace blocks them): LocationField.qml, its text a string.
check "...Locus's own field, empty for an automatic place (R10-FF5)" "$(tq fieldState)" "LocationField||false"
tq fieldType "abc" >/dev/null; tq fieldKey enter >/dev/null; sleep 0.3
check "...an entry it can't read: said, still open, all selected to be typed over" "$(st .editingLocation),$(tq fieldState),$(tq shownText locationStatus | grep -c .)" "true,LocationField|abc|true,1"
tq fieldType "52.52, 13.40" >/dev/null
check "...typing replaces the selection" "$(tq fieldState)" "LocationField|52.52, 13.40|false"
# A paste goes through the same text: one line, at most 256 bytes of UTF-8
# (a long clipboard is refused whole, not cut).
tq fieldPasted "$(printf '%.0s東京' $(seq 1 43))" >/dev/null
check "...a paste over 256 bytes (258 of Japanese): refused, nothing added (R12 nit)" "$(tq fieldState)" "LocationField|52.52, 13.40|false"
tq fieldPasted "x" >/dev/null
check "...a short one: added" "$(tq fieldState)" "LocationField|52.52, 13.40x|false"
tq fieldKey backspace >/dev/null
tq fieldPasted "$(printf 'a%.0s' $(seq 1 110))" >/dev/null
check "...one longer than the field holds (120): refused whole, not cut (R12 fit F4)" "$(tq fieldState)" "LocationField|52.52, 13.40|false"
tq fieldKey wordback >/dev/null
check "...Ctrl+Backspace takes the last word, as a native field does (R12 fit F5)" "$(tq fieldState)" "LocationField|52.52, |false"
tq fieldType "13.40" >/dev/null
tq fieldKey enter >/dev/null; sleep 0.5
check "...Enter saves the coordinates and closes it" "$(st .editingLocation),$(statefile .latitude),$(tq fieldState)" "false,52.52,none"
clk location.edit >/dev/null; sleep 0.3
check "...opened again: the typed coordinates in it" "$(tq fieldState)" "LocationField|52.52, 13.4|false"
tq fieldKey backspace >/dev/null; tq fieldKey escape >/dev/null; sleep 0.3
check "...Escape closes it, nothing saved" "$(st .editingLocation),$(statefile .latitude)" "false,52.52"
# A real paste: wl-paste (its stand-in) under its limits.
clk location.edit >/dev/null; sleep 0.3; printf 'Lagos' > "$state/clip"; : > "$state/clip.pids"
tq fieldPaste >/dev/null
check "a paste runs wl-paste and adds what it gave" "$(await 'tq fieldState' 'LocationField|52.52, 13.4Lagos|false' 3),$(grep -c '^wl-paste --no-newline --type text/plain$' "$dir/calls.txt")" "LocationField|52.52, 13.4Lagos|false,1"
# A held Ctrl+V pastes once, not at every key repeat; a held Enter's repeats
# look nothing up (Qt key codes: V 86, Return 16777220; Ctrl 67108864).
n=$(grep -c '^wl-paste ' "$dir/calls.txt")
tq fieldKeyEvent 86 67108864 "" false >/dev/null; for i in 1 2 3 4 5; do tq fieldKeyEvent 86 67108864 "" true >/dev/null; done; sleep 0.6
check "...a held Ctrl+V pastes once, not at every key repeat" "$(( $(grep -c '^wl-paste ' "$dir/calls.txt") - n ))" "1"
tq fieldKey escape >/dev/null; sleep 0.3; clk location.edit >/dev/null; sleep 0.3; tq fieldKey wordback >/dev/null; tq fieldKey wordback >/dev/null; tq fieldType "Slowtown" >/dev/null
n=$(grep -c '<<<Slowtown$' "$dir/calls.txt"); for i in 1 2 3 4 5; do tq fieldKeyEvent 16777220 0 "" true >/dev/null; done; sleep 0.4
check "...a held Enter's repeats look nothing up" "$(( $(grep -c '<<<Slowtown$' "$dir/calls.txt") - n )),$(st .editingLocation)" "0,true"
tq fieldKey escape >/dev/null; sleep 0.3; clk location.edit >/dev/null; sleep 0.3
# (GNU head -c holds a partial read back until it has all its bytes or the
# input ends, so a cancelled paste never delivers a piece; this checks that
# nothing of it lands, whatever the reason.)
rm -f "$state/clip.half"; touch "$state/clipslow"; tq fieldPaste >/dev/null
await '[ -e "$state/clip.half" ] && echo half' half 4 >/dev/null; sleep 0.5; tq fieldCancelPaste >/dev/null; sleep 1.5; rm -f "$state/clipslow"
check "...one cancelled midway: what it had read by then is dropped" "$(tq fieldState)" "LocationField|52.52, 13.4|false"
# The field destroyed mid-paste: Quickshell kills the outer timeout outright,
# so it can't take its group with it. wl-paste's own deadline still ends it,
# and the child it forked with it.
touch "$state/cliphang"; : > "$state/clip.pids"; tq fieldPaste >/dev/null; await 'wc -l < "$state/clip.pids"' 2 3 >/dev/null
pids=$(tr '\n' ' ' < "$state/clip.pids"); w=${pids%% *}
outer=""; p=$w; for _ in 1 2 3 4 5; do p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); [ -n "$p" ] || break
  tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -q -- 'timeout -k 1 2 ' && { outer=$p; break; }; done
check "...a paste that never answers: wl-paste and its child, under the outer timeout" "$(echo $pids | wc -w),$([ -n "$outer" ] && echo found)" "2,found"
grep -qaF -- "$dir/" "/proc/$outer/environ" 2>/dev/null && kill -9 "$outer"
check "...that timeout killed outright: wl-paste and its child still end, by wl-paste's own 2 s deadline" "$(await "for q in $pids; do kill -0 \$q 2>/dev/null && echo alive; done | grep -c alive" 0 4)" "0"
rm -f "$state/cliphang"; kill_ours $pids; tq fieldKey escape >/dev/null; sleep 0.3
ctl location "" >/dev/null; sleep 0.5
# The keyboard cursor (R8-FF5): hidden until Up or Down, which shows it on
# the slider; Left and Right then act on the row it's on, Enter presses it.
t realpanel 1 false; sleep 0.2; t realpanel 1 true; sleep 0.3
check "the panel opens with the keyboard cursor hidden" "$(st .cursorActive)" "false"
t key 0 1; sleep 0.2
check "...Down shows it on the temperature slider, painted there alone" "$(st .cursorActive),$(st .cursorTarget),$(tq highlights)" "true,temperatureSlider,temperatureSlider.cursor"
t key 0 1; sleep 0.2
check "...Down again: the presets, at the one in use" "$(st .cursorTarget),$(st .presetsCursor),$(tq highlights)" "presets,$(st .cursorCol),presets presets:$(st .cursorCol)"
t key 1 0; sleep 0.2; col=$(st .cursorCol); want=$(ctl status | jq -r '.savedTemperature'); t keyEnter; sleep 0.5
check "...Right then Enter: the next preset chosen" "$([ "$(ctl status | jq -r .savedTemperature)" != "$want" ] && echo chosen),$(st .presetsCursor)" "chosen,$col"
ctl set 2700 >/dev/null; sleep 0.5
t key 0 -1; sleep 0.2; t key 0 -1; sleep 0.2
check "...Up twice: the holds row, its first button, painted" "$(st .cursorTarget),$(tq highlights)" "hold.on,hold.on"
for _ in 1 2 3 4 5 6; do t key 1 0; sleep 0.1; done
check "...Right past the row's last button: stays on it" "$(st .cursorTarget)" "hold.movie"
t key -1 0; t key -1 0; sleep 0.2
for _ in $(seq 1 12); do [ "$(st .cursorTarget)" = row.ramp ] && break; t key 0 1; sleep 0.1; done
ramp=$(ctl status | jq -r .ramp); t keyEnter; sleep 0.5
check "...down to Gradual: Enter flips its switch; the row painted" "$(st .cursorTarget),$(ctl status | jq -r .ramp),$(tq highlights)" "row.ramp,$([ "$ramp" = true ] && echo false || echo true),row.ramp"
t keyEnter; sleep 0.5
t key 0 -1; sleep 0.2
o=$(ctl status | jq -r .sunsetOffset); t key 1 0; sleep 0.6
check "...up to Start: Right steps it; the row painted" "$(st .cursorTarget),$(await 'ctl status | jq -r .sunsetOffset' $((o + 15)) 3),$(tq highlights)" "row.offset,$((o + 15)),row.offset"
t key -1 0; sleep 0.6
ctl schedule custom >/dev/null; sleep 0.3
check "...its row gone with a mode change: back on the slider at once, painted there" "$(st .cursorTarget),$(tq highlights)" "temperatureSlider,temperatureSlider.cursor"
for _ in $(seq 1 12); do [ "$(st .cursorTarget)" = row.onTime ] && break; t key 0 1; sleep 0.1; done
on=$(sfile .onTime); t key 1 0; sleep 0.8
check "...in Custom mode, down to its On row: Right steps the time" "$(st .cursorTarget),$([ "$(sfile .onTime)" != "$on" ] && echo stepped)" "row.onTime,stepped"
t key -1 0; sleep 0.8
ctl schedule sun >/dev/null; sleep 0.3
for _ in $(seq 1 16); do [ "$(st .cursorTarget)" = location.detect ] && break; t key 0 1; sleep 0.1; done
t key 1 0; sleep 0.1; t keyEnter; sleep 0.4
check "...down to the location row, Right, Enter: the place field opens" "$(st .cursorTarget),$(st .editingLocation)" "location.edit,true"
tq fieldKey escape >/dev/null; sleep 0.3
for _ in $(seq 1 12); do [ "$(st .cursorTarget)" = header ] && break; t key 0 -1; sleep 0.1; done
t key 0 -1; sleep 0.2
check "...at the top, the header's switch, and it stays there" "$(st .cursorTarget),$(tq highlights)" "header,header.switch"
t keyEnter; t keyEnter; sleep 0.5
check "...Enter there turns Locus on, once for a held key's repeats (R13 fit L3)" "$(ctl status | jq -r .enabled)" "true"
# A button the press hides (Back to schedule): the cursor moves to its row's
# first button shown, not left on nothing (R12 fit F3).
ctl hold on 60 >/dev/null; sleep 0.5
for _ in $(seq 1 3); do [ "$(st .cursorTarget)" = hold.off ] && break; t key 0 1; sleep 0.1; done
for _ in $(seq 1 6); do t key 1 0; sleep 0.1; done
check "a hold on: Back to schedule is the holds row's last button" "$(st .cursorTarget)" "resumeButton"
t keyEnter; sleep 0.5
check "...pressed: the hold ends, and the cursor is on the row's first button, painted (R12 fit F3)" "$(ctl status | jq -r .override),$(st .cursorTarget),$(tq highlights)" "null,hold.off,hold.off"
# A paused app's row: Enter takes it off the list, the cursor back on the
# app-in-front row.
ctl pauseapp gimp on >/dev/null; sleep 0.5
for _ in $(seq 1 30); do [ "$(st .cursorTarget)" = app.0 ] && break; t key 0 1; sleep 0.1; done
t keyEnter; sleep 0.5
check "...on a paused app's row: Enter unlists it, the cursor on the app-in-front row" "$(ctl status | jq -c .pauseApps),$(st .cursorTarget)" "[],pause.front"
ctl off >/dev/null; await sun 6500 5 >/dev/null
t realpanel 1 false; sleep 0.2; t realpanel 1 true; sleep 0.2
check "...closing and opening the panel hides it" "$(st .cursorActive)" "false"
t key 1 0; sleep 0.8
check "...hidden, Right still changes the temperature" "$(st .cursorActive),$(ctl status | jq -r .savedTemperature)" "false,2600"
ctl set 2700 >/dev/null; sleep 0.5
# An update installed but the shell not restarted (R6-FF4): Omarchy hands
# over the new manifest while the old code runs.
t poke manifest '{"version":"9.9.9"}'; sleep 0.3
check "a newer version installed: status and the panel say to restart the shell" "$(ctl status | jq -r '[.version, .installedVersion, .restartNeeded] | join(",")'),$(st .restartShown),$(st .restartText)" "$(jq -r .version "$repo/manifest.json"),9.9.9,true,true,Locus 9.9.9 is installed: run omarchy restart shell to finish updating"
t poke manifest null; sleep 0.3
check "...the same version: nothing said" "$(ctl status | jq -r .restartNeeded),$(st .restartShown)" "false,false"
t realpanel 1 false; sleep 0.3
ctl schedule custom >/dev/null; ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Dimming that starts over a tint that settled long before (23:30 over the
# night): noted at once, so a shell killed after it doesn't restart dimmed
# with Locus off (R7 fit T6, R3-L3).
ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; await gam 80 5 >/dev/null
check "dimming starts over a settled tint: the note says so at once (R7 fit T6)" "$(await "awk '{ print \$3 }' '$note'" 1 1)" "1"
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null
jq -c '.enabled = false' "$settings_dir/locus-state.json" > "$dir/state.tmp" && chmod 600 "$dir/state.tmp" && mv "$dir/state.tmp" "$settings_dir/locus-state.json"
relaunch_qs; qs_look
check "...a shell killed then, started with Locus off: tint and dimming off (R3-L3)" "$(await sun 6500 6),$(await gam 100 5)" "6500,100"
ctl dim off >/dev/null; ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Removed with its folder deleted at once (`omarchy plugin remove` runs rm -rf
# right after disabling it): the deep red still comes off, and the shader the
# user had before is put back (R7-FF2).
printf '%s' "$dir/mine.frag" > "$state/shader"; ctl set 800 >/dev/null
await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
mv "$dir/repo/src/warm-shader.sh" "$dir/warm-shader.away"; t remove; sleep 2
check "removed with its folder already gone: the deep red off, the user's own shader back (R7-FF2)" "$(cat "$state/shader"),$(sun)" "$dir/mine.frag,6500"
mv "$dir/warm-shader.away" "$dir/repo/src/warm-shader.sh"; t load; t poke previewMilliseconds 3000; sleep 2
ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await 'cat "$state/shader"' "$dir/mine.frag" 6 >/dev/null; : > "$state/shader"; sleep 2.5
# Strict review round 8.
logcount() { grep -c "$1" "$dir/log.txt" 2>/dev/null || true; }
# Locus off in the day: a preview over a tint set elsewhere gives it back;
# that tint then turned off: no hold, at the next look either (R8-F2: it came
# back every other look).
ctl off >/dev/null; ctl schedule custom >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null; await sun 4000 6 >/dev/null; sleep 0.5
echo 6500 > "$state/sunset"; qs_look; sleep 0.6; first="$(st .externalHold),$(st .statusLine)"; qs_look; sleep 0.6
check "a tint given back after a preview, then turned off: no hold, at this look or the next (R8-F2)" "$first;$(st .externalHold),$(st .statusLine)" "false,Off;false,Off"
# A preview whose first look times out (hyprsunset stalled) over a tint set
# elsewhere: it still ends back at that tint (R8-F1: read as neutral, the end
# cleared it, Locus off too).
echo 4000 > "$state/sunset"; qs_look; sleep 0.6
t poke previewMilliseconds 10000; touch "$state/hang"; ctl preview 2400 >/dev/null; sleep 2.5; rm -f "$state/hang"
check "a preview whose first look timed out, over 4000K set elsewhere: shown, then 4000K given back, held (R8-F1)" "$(await sun 2400 8),$(await sun 4000 14),$(st .externalHold)" "2400,4000,true"
hung_cleanup; t poke previewMilliseconds 3000; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# A crash after a change elsewhere was seen during a preview: that change
# isn't taken for the stranded preview (the note's flag goes with the hold).
t poke previewMilliseconds 10000; ctl preview 2500 >/dev/null; await sun 2500 3 >/dev/null; echo 4000 > "$state/sunset"; qs_look; sleep 0.6
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; relaunch_qs; qs_look; sleep 1
check "a crash after a change elsewhere was seen during a preview: that change stays, held" "$(sun),$(st .externalHold)" "4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# An outside tint over a barely warm warm-up step (6000-6490K), then turned
# off: both read as off, so no hold, at this look or the next.
ctl on >/dev/null; ctl fade 60 30 >/dev/null; ctl hours "$(hm '-2 minutes')" "$(hm '+3 hours')" >/dev/null; sleep 4
w=$(sun); echo 4000 > "$state/sunset"; qs_look; sleep 0.6
echo 6500 > "$state/sunset"; qs_look; sleep 0.6; first=$(st .externalHold); qs_look; sleep 0.6
check "a barely warm warm-up step ($w), set elsewhere, then turned off: no hold (both read as off)" "$([ "$w" -ge 6000 ] && [ "$w" -lt 6500 ] && echo early || echo "$w"),$first,$(st .externalHold)" "early,false,false"
# A wheel or arrow-key step still waiting when Locus is switched off: saved,
# without a preview after the switch (R8-N2).
ctl fade 2 30 >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
t realpanel 1 true; t key 1 0; ctl off >/dev/null; sleep 1
check "a step waiting as Locus is switched off: saved, and no preview after the switch (R8-N2)" "$(savedtemp),$(st .previewing),$(await sun 6500 5)" "2600,false,6500"
t realpanel 1 false; ctl set 2700 >/dev/null; ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Quick saves one after another don't read Locus's own save still landing as
# a change made on disk (R8-N1: a false log line and a re-attach each).
unseen=$(logcount 'changed on disk unseen'); t saveTwice; t saveTwice; sleep 0.5
check "quick saves in a row: none taken for a change made on disk (R8-N1)" "$(( $(logcount 'changed on disk unseen') - unseen ))" "0"
# Deep red and config reloads (R8-F3): a reload after a failed re-run tries
# again; a reload landing during a run gets one more run.
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
touch "$state/refuse"; : > "$state/shader"; echo "configreloaded>>" >> "$state/events"; sleep 2.5
rm -f "$state/refuse"; echo "configreloaded>>" >> "$state/events"
check "a config reload after a re-run Hyprland refused: tried again, the deep red back (R8-F3)" "$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 6)" "1"
ctl set 2700 >/dev/null; await 'cat "$state/shader"' '' 6 >/dev/null; sleep 2.5
touch "$state/reloadafter"; ctl set 800 >/dev/null
check "a config reload landing during the deep red's run: one more run, the deep red on (R8-F3)" "$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8)" "1"
rm -f "$state/reloadafter"; sleep 2.5
# A copy of the plugin whose script lost its exec bit (not a git clone):
# the deep red still goes on (R8 fit N7: it failed at every check).
ctl set 2700 >/dev/null; await 'cat "$state/shader"' '' 6 >/dev/null; sleep 2.5
chmod -x "$dir/repo/src/warm-shader.sh"; ctl set 800 >/dev/null
check "the shader script without its exec bit: the deep red still goes on" "$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8)" "1"
chmod +x "$dir/repo/src/warm-shader.sh"; sleep 2.5
# A shader the user set over Locus's deep red stays at removal (the teardown
# takes off only a shader in Locus's own folder).
printf 'out vec4 fragColor;\nvoid main() { fragColor = vec4(1.0); }\n' > "$dir/theirs.frag"
printf '%s' "$dir/theirs.frag" > "$state/shader"; t remove; sleep 2
check "a shader set over Locus's deep red, then removal: that shader stays" "$(cat "$state/shader")" "$dir/theirs.frag"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Nor does the teardown put back a remembered shader whose path hyprctl would
# send somewhere other than Hyprland (as the script refuses to remember one).
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
printf '%s' "$dir/hyprpaper/base.frag" > "$dir/run/locus/base-$signature"; routed=$(grep -c 'hyprpaper/base.frag' "$dir/calls.txt")
t remove; sleep 2
check "removed in deep red over a remembered shader hyprctl would route elsewhere: not put back, the deep red still off" "$(( $(grep -c 'hyprpaper/base.frag' "$dir/calls.txt") - routed )),$(await 'cat "$state/shader"' '' 4)" "0,"
: > "$dir/run/locus/base-$signature"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await 'cat "$state/shader"' '' 6 >/dev/null; sleep 2.5
# Nor does it read a remembered shader that isn't a regular file (a FIFO
# would hang it, holding the script's lock).
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
rm -f "$dir/run/locus/base-$signature"; mkfifo "$dir/run/locus/base-$signature"; t remove
check "removed in deep red with a FIFO as the remembered shader: not read, the deep red off" "$(await 'cat "$state/shader"' '' 5)" ""
timeout 1 sh -c ': > "$1"' sh "$dir/run/locus/base-$signature" 2>/dev/null; rm -f "$dir/run/locus/base-$signature"; : > "$dir/run/locus/base-$signature"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await 'cat "$state/shader"' '' 6 >/dev/null; sleep 2.5
# The teardown holds the script's lock (the runtime folder) and reads the
# claim only once it has it (marketplace review of 2.0.1): a newer instance
# that claims the screen while a run holds the lock keeps its deep red.
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
( exec 9<"$dir/run/locus"; flock 9; sleep 2 ) & holder=$!; sleep 0.2
t remove; sleep 0.8; printf '%s-1\n' "$(( $(date +%s%3N) + 60000 ))" > "$dir/run/locus/claim-$signature"; wait "$holder"; sleep 1.5
check "removed in deep red while a run holds the lock, then a newer claim: the newer one's deep red isn't undone" "$(grep -c '/locus/warm-' "$state/shader")" "1"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 800 >/dev/null; sleep 2.5
# ...and a lock it can't get within its wait (12 s, longer than a run's own
# deadline): it does nothing rather than go ahead without it.
( exec 9<"$dir/run/locus"; flock 9; sleep 14 ) & holder=$!; sleep 0.2
t remove; wait "$holder"; sleep 1
check "...and with the lock held past its wait: it gives up, the deep red left as it is" "$(grep -c '/locus/warm-' "$state/shader")" "1"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await 'cat "$state/shader"' '' 8 >/dev/null; sleep 2.5
# Hyprland says [[EMPTY]] for a screen shader nothing has set yet: that's no
# shader, and the deep red goes on and comes off over it.
rm -f "$state/shader"; ctl set 800 >/dev/null
check "a screen shader never set ([[EMPTY]]): the deep red goes on" "$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8)" "1"
ctl set 2700 >/dev/null
check "...and comes off, to no shader" "$(await 'cat "$state/shader"' '' 6),$([ -e "$state/shader" ] && echo set || echo unset)" ",set"
sleep 2.5
# Strict review round 9.
ctl on >/dev/null; ctl resume >/dev/null; ctl schedule custom >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null
ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Turned off elsewhere at night (Omarchy's toggle: 6500K and identity), then
# hyprsunset's own 6000K: its identity profile (Omarchy's 07:00 one), a
# restart between two looks, or a restart after it was down. Neutral before
# and after, so that "off" holds and nothing is sent (R9-M1: the night came
# back every winter morning).
echo 6500 > "$state/sunset"; echo 1 > "$state/identity"; qs_look; sleep 0.6
check "turned off elsewhere at night: held" "$(st .externalHold),$(st '.statusLine | test("^Turned off elsewhere")')" "true,true"
printf 'profile {\n  time = %s\n  identity = true\n}\n' "$(hm '-1 minutes')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
before=$(requests); echo 6000 > "$state/sunset"; t poke lastLookAt "$(( $(date +%s%3N) - 120000 ))"; qs_look; sleep 2; qs_look; sleep 0.6
check "...then the identity profile's 6000K: still off, held, nothing sent (R9-M1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "6000,true,0"
before=$(requests); t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
check "...then a plugin reload there: still off, held, nothing sent (R11-F2)" "$(sun),$(st .externalHold),$(sends_since "$before")" "6000,true,0"
before=$(requests); restart_qs; qs_look; sleep 1
check "...and a shell restart there: still off, held, nothing sent (R11-F2)" "$(sun),$(st .externalHold),$(sends_since "$before")" "6000,true,0"
ctl preview 2500 >/dev/null
check "...a preview there ends back at it as identity, not a faint 6000K (R11-F4)" "$(await sun 2500 3),$(await sun 6000 6),$(await 'cat "$state/identity"' 1 3),$(st .externalHold)" "2500,6000,1,true"
rm -f "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
before=$(requests); stop_sunset; start_sunset 6000; qs_look; sleep 2; qs_look; sleep 0.6
check "...then hyprsunset restarted between two looks: still off, held, nothing sent (R9-M1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "6000,true,0"
before=$(requests); stop_sunset; reset_calls; qs_look
check "...then hyprsunset gone: Locus starts it again for the night (R9-M1)" "$(await 'grep -c "^uwsm-app -- hyprsunset" "$dir/calls.txt"' 1 4),$(await sun 6000 6)" "1,6000"
sleep 2; qs_look; sleep 0.6
check "...and when it's back at 6000K: still off, held, nothing sent (R9-M1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "6000,true,0"
sleep 3
check "...and the usual pace again, not a look a second (R11-F1)" "$(st '.nextCheckSeconds > 2')" "true"
# Turned off elsewhere, hyprsunset down (it can't start), then the plan's
# flips (the morning, then the evening): the hold ends, and the next night
# starts hyprsunset and warms.
touch "$state/nostart"; stop_sunset; qs_look; sleep 0.5; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; sleep 1.5
check "...the plan's flip with hyprsunset down ends the hold" "$(st .externalHold)" "false"
rm -f "$state/nostart"; t poke lastStartAttempt 0; reset_calls; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null
check "...and the next night starts hyprsunset and warms" "$(await 'grep -c "^uwsm-app -- hyprsunset" "$dir/calls.txt"' 1 12),$(await sun 2700 12)" "1,2700"
sleep 2.5
# A send that failed because hyprsunset was down, then Omarchy's toggle
# starts it at 4000K: left alone (round 11: it was taken for the old value
# and sent over).
touch "$state/nostart"; stop_sunset; qs_look; sleep 0.5; t poke applyAttempts 4; sleep 2.5
before=$(requests); start_sunset 4000; sleep 1.5; qs_look; sleep 2; qs_look; sleep 0.6
check "a send failed while hyprsunset was down, then 4000K as it starts: left alone (round 11)" "$(sun),$(st .externalHold),$(since "$before" | grep -c '^temperature [0-9]')" "4000,true,0"
rm -f "$state/nostart"; ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Idle with hyprsunset down (a paused app at night), the night over
# meanwhile; then Omarchy's toggle starts hyprsunset at 4000K in the day: left
# alone (R10-F1: the old flip, seen when hyprsunset came back, cleared it).
ctl pauseapp gimp on >/dev/null; t front gimp; await sun 6500 5 >/dev/null; sleep 2.5
stop_sunset; qs_look; sleep 0.5; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; sleep 1; t front -; ctl pauseapp gimp off >/dev/null; sleep 0.5
before=$(requests); start_sunset 4000; sleep 1.5; qs_look; sleep 2; qs_look; sleep 0.6
check "idle with hyprsunset down, the night over meanwhile, then 4000K as it starts: left alone (R10-F1)" "$(sun),$(st .externalHold),$(sends_since "$before")" "4000,true,0"
ctl resume >/dev/null; await sun 6500 5 >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null
sleep 2.5
# A preview started after a change made elsewhere that Locus hasn't looked at
# yet: it ends back at that change, held (R9-L1: it ended at neutral). The
# command line's preview, then the icon's wheel, Locus off.
ctl off >/dev/null; ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; ctl preview 2500 >/dev/null
check "a preview after an unseen 4000K set elsewhere: shown, then 4000K given back, held (R9-L1)" "$(await sun 2500 3),$(await sun 4000 6),$(st .externalHold)" "2500,4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
echo 4000 > "$state/sunset"; t iconWheel 120
check "...and the icon's wheel there: shown, then 4000K given back, held (R9-L1)" "$(await sun 2600 3),$(await sun 4000 8),$(st .externalHold)" "2600,4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6; ctl set 2700 >/dev/null; sleep 4; echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# ...and one started while a check's look is still out, which sees that
# change first: it ends back at it too (R10-F6).
echo 4000 > "$state/sunset"; t lookThenPreview 2500
check "a preview started while a look that sees a change made elsewhere is out: ends back at it, held (R10-F6)" "$(await sun 2500 3),$(await sun 4000 8),$(st .externalHold)" "2500,4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# A change made elsewhere during a preview, unseen, then a plugin reload or a
# graceful restart before any look: that change stays, held (R9-L2: the
# reload took it for Locus's own, "between" the preview and neutral).
t poke previewMilliseconds 10000; ctl preview 2000 >/dev/null; await sun 2000 3 >/dev/null
echo 4000 > "$state/sunset"; t unload; sleep 1.5; t load; sleep 2; qs_look; sleep 1
check "an unseen change during a preview, then a reload: it stays, held (R9-L2)" "$(sun),$(st .externalHold)" "4000,true"
echo 6500 > "$state/sunset"; t poke previewMilliseconds 10000; qs_look; sleep 0.6
ctl preview 2000 >/dev/null; await sun 2000 3 >/dev/null; echo 4000 > "$state/sunset"
restart_qs_graceful; qs_look; sleep 2; qs_look; sleep 1
check "...and then a graceful restart: it stays, held (R9-L2)" "$(sun),$(st .externalHold)" "4000,true"
echo 6500 > "$state/sunset"; qs_look; sleep 0.6
# Only the profile in effect counts as hyprsunset's own: at night, with the
# identity profile current, hyprsunset starting at 4000K is someone else's,
# not a profile's (R9-L3: any profile's value passed; in the day a 1.5 s wait
# hid it).
ctl on >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
printf 'profile {\n  time = %s\n  identity = true\n}\nprofile {\n  time = %s\n  temperature = 4000\n}\n' "$(hm '-1 hours')" "$(hm '+4 hours')" > "$home/.config/hypr/hyprsunset.conf"; sleep 0.6
# (Locus's own start of hyprsunset held back, so the stand-in's 4000K is
# the one that starts it.)
touch "$state/nostart"; t poke profileGraceUntil 0; stop_sunset; qs_look; sleep 0.5; before=$(requests); start_sunset 4000; sleep 1; qs_look; sleep 2.5; qs_look; sleep 0.6
check "hyprsunset starting at 4000K, a profile's value but not the current one: someone else's, left alone (R9-L3)" "$(sun),$(st .externalHold),$(sends_since "$before")" "4000,true,0"
rm -f "$state/nostart"
# ...nor within a switch's grace: Omarchy's 4000K just after the identity
# profile's switch is a hand, not that switch.
ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
before=$(requests); echo 4000 > "$state/sunset"; t poke lastLookAt "$(( $(date +%s%3N) - 7200000 ))"; qs_look; sleep 0.6
check "...nor 4000K just after a switch, within its grace: left alone (R9-L3)" "$(sun),$(st .externalHold),$(sends_since "$before")" "4000,true,0"
# ...nor at a shell restart's first look at night, when it isn't the current one.
ctl resume >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; restart_qs; qs_look; sleep 1
check "...nor 4000K at a shell restart at night, a profile's value but not the current one: held (R9-L3)" "$(sun),$(st .externalHold)" "4000,true"
rm -f "$home/.config/hypr/hyprsunset.conf"; sleep 0.6; ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Locus on: its own presets over an unseen tint set elsewhere take over (the
# controls decision), no tint given back at the end.
ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null; sleep 2.5
t realpanel 1 true; sleep 1; echo 4000 > "$state/sunset"; tq choose presets candle >/dev/null
check "Locus on, a preset over an unseen tint set elsewhere: shown, then Locus's own level, no hold" "$(await sun 1900 3),$(await sun 6500 6),$(st .externalHold)" "1900,6500,false"
t realpanel 1 false; ctl set 2700 >/dev/null; sleep 4
# A wheel step, or a stepper's change, waiting when Locus reloads: saved
# (R9-N1; the stepper's was untested).
ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
t iconWheel 120; t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2
check "a wheel step waiting at a reload: saved (R9-N1)" "$(savedtemp)" "2600"
ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
f=$(ctl status | jq -r .fadeIn); t realpanel 1 true; t wheel row.fadeIn 120; t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2
check "a stepper's change waiting at a reload: saved" "$(ctl status | jq -r .fadeIn),$(sfile .fadeIn)" "$((f + 5)),$((f + 5))"
t realpanel 1 false; ctl fade "$f" "$(ctl status | jq -r .fadeOut)" >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# The slider shows a wheel or arrow step that's waiting to be saved.
t realpanel 1 true; t key 1 0
check "an arrow step waiting to be saved: the slider shows it already" "$(st .sliderShows),$(savedtemp)" "2600,2700"
sleep 0.8; t realpanel 1 false; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# A stepper's change refused at its save (the file broke within the 400 ms):
# the step goes back, not kept unsaved and shown (R9 fit N5).
cp "$settings_dir/locus.json" "$dir/good.json"; f=$(ctl status | jq -r .fadeIn); t realpanel 1 true; t wheel row.fadeIn 120
printf '{ "temperature": 2700, }\n' > "$settings_dir/.b.tmp"; chmod 600 "$settings_dir/.b.tmp"; mv "$settings_dir/.b.tmp" "$settings_dir/locus.json"; sleep 1.2
check "a stepper's change refused as the file broke: the step goes back (R9 fit N5)" "$(ctl status | jq -r .fadeIn),$(st '.problem | test("isn.t valid JSON")')" "$f,true"
cp "$dir/good.json" "$settings_dir/.b.tmp"; chmod 600 "$settings_dir/.b.tmp"; mv "$settings_dir/.b.tmp" "$settings_dir/locus.json"; sleep 1; t realpanel 1 false
await 'st .problem' '' 5 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Locus off: a change made elsewhere doesn't make Locus tell Omarchy's Night
# Light to look again (its toggle already does, R9-FF5).
ctl off >/dev/null; await sun 6500 5 >/dev/null; sleep 3; reset_calls
echo 4000 > "$state/sunset"; qs_look; sleep 3; echo 6500 > "$state/sunset"; qs_look; sleep 3
check "Locus off, a tint set elsewhere and taken off: Omarchy's Night Light isn't told by Locus (R9-FF5)" "$(grep -c '^omarchy-shell -q nightlight refresh' "$dir/calls.txt")" "0"
ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 3; reset_calls
echo 4000 > "$state/sunset"; qs_look; sleep 3; echo 6500 > "$state/sunset"; qs_look; sleep 3
check "...nor with Locus on, for a change made elsewhere and undone (R9-FF5)" "$(grep -c '^omarchy-shell -q nightlight refresh' "$dir/calls.txt")" "0"
ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Switching on at night into deep red (500K): the two-second fade sends
# hyprsunset only what changes it, and the shader in a few steps (round 10
# fit: 11 sends of the same 1000K and 9 shader runs, an eval each).
ctl set 500 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
ctl off >/dev/null; await sun 6500 6 >/dev/null; sleep 3; before=$(requests); reset_calls; ctl on >/dev/null; sleep 4
evals=$(grep -c '^hyprctl eval' "$dir/calls.txt"); between=$(grep -cE '/locus/warm-[2-9]-' "$dir/calls.txt")
check "switched on at night into deep red: a few sends and shader runs, not one a step nor a snap at the end (a step between shown), and it ends at full red (rounds 10, 11 fit)" "$(( $(since "$before" | grep -c '^temperature 1000$') <= 5 )),$(( evals <= 5 && between >= 1 )),$(await 'grep -c "/locus/warm-10-" "$state/shader" 2>/dev/null' 1 4)" "1,1,1"
ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await 'cat "$state/shader"' '' 6 >/dev/null; sleep 2.5
# A dimming change hyprsunset refuses is tried again, not taken as done.
touch "$state/failgamma"; ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; sleep 2
refused=$(gam); rm -f "$state/failgamma"; qs_look
check "a dimming change refused: tried again once hyprsunset takes it" "$refused,$(await gam 80 6)" "100,80"
ctl dim off >/dev/null; await gam 100 5 >/dev/null; sleep 2.5
# Removed while a send of Locus's own is still in flight (its answer not in
# yet): the teardown's look accepts it, and the tint comes off (R9-N2).
touch "$state/slowreply"; ctl set 2500 >/dev/null; sleep 2.7
check "a send whose answer is still to come: the note has its value and the one before it" "$(awk '{ print $1, $2, $NF }' "$note")" "2500 m w2700"
t remove; rm -f "$state/slowreply"; sleep 3
check "removed with a send's answer still to come: the tint comes off (R9-N2)" "$(sun)" "6500"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Removed during the switch fade, one step on its way and the rest queued
# behind it (the last, 6500K): that step doesn't stay on screen (R10-F3).
touch "$state/slowreply"; ctl off >/dev/null; sleep 2.5; t remove; rm -f "$state/slowreply"; sleep 3
check "removed during the switch fade off, a step still on its way: cleared to identity (R10-F3)" "$(sun),$(cat "$state/identity")" "6500,1"
t load; t poke previewMilliseconds 3000; sleep 2; ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Removed while Locus's first dimming change hasn't been answered: it comes
# off too (R10-F3).
touch "$state/slowreply"; ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; sleep 2.7; t remove; rm -f "$state/slowreply"; sleep 3
check "removed with its first dimming change unanswered: full brightness again (R10-F3)" "$(gam)" "100"
t load; t poke previewMilliseconds 3000; sleep 2; await gam 80 5 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# 2.0.4 sweep: the dimming comes off at removal only over Locus's own value
# (hyprsunset may answer it with decimals); another tool's gamma since stays.
echo 70 > "$state/gamma"; t remove; sleep 1.5
check "removed dimmed, the gamma changed elsewhere since (70): left at 70" "$(gam)" "70"
t load; t poke previewMilliseconds 3000; sleep 2; await gam 80 5 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
echo 80.000000 > "$state/gamma"; t remove; sleep 1.5
check "...over its own dimming read back as 80.000000: full brightness again" "$(gam)" "100"
t load; t poke previewMilliseconds 3000; sleep 2; await gam 80 5 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# The tint and dimming come off under the runtime folder's lock, the claim
# read once it's held (as the deep red's): a newer instance that claims the
# screen while a deep-red run holds the lock keeps its tint and dimming.
( exec 9<"$dir/run/locus"; flock 9; sleep 2 ) & holder=$!; sleep 0.2
t remove; sleep 0.8; printf '%s-1\n' "$(( $(date +%s%3N) + 60000 ))" > "$dir/run/locus/claim-$signature"; wait "$holder"; sleep 1.5
check "removed dimmed while the folder's lock is held, then a newer claim: tint and dimming stay" "$(sun),$(gam)" "2700,80"
t load; t poke previewMilliseconds 3000; sleep 2; await sun 2700 6 >/dev/null; sleep 2.5
# A starting instance takes the same lock before writing its claim and
# reading the note: a teardown under way finishes first, and its note is the
# one read.
t unload; sleep 0.5; claim=$(cat "$dir/run/locus/claim-$signature")
( exec 9<"$dir/run/locus"; flock 9; sleep 2 ) & holder=$!; sleep 0.2
t load; sleep 1; held=$(cat "$dir/run/locus/claim-$signature"); wait "$holder"
check "a start while the folder's lock is held: its claim written only once the lock is free" "$([ "$held" = "$claim" ] && echo waited || echo early),$(await '[ "$(cat "$dir/run/locus/claim-$signature")" != "$claim" ] && echo written' written 5)" "waited,written"
t poke previewMilliseconds 3000; sleep 2; ctl dim off >/dev/null; await gam 100 5 >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Strict review round 12, fit: removed during a preview over an "off" set
# elsewhere: that off comes back as identity, not 6500K's faint tint (F2).
echo 6500 > "$state/sunset"; echo 1 > "$state/identity"; qs_look; sleep 0.6
t poke previewMilliseconds 10000; ctl preview 2000 >/dev/null; await sun 2000 3 >/dev/null; sleep 0.5
t remove; sleep 2
check "removed during a preview over an off set elsewhere: given back as identity (R12 fit F2)" "$(sun),$(cat "$state/identity")" "6500,1"
t load; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
ctl resume >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
# Strict review round 12, safety.
# A reload or a crash during the switch fade with hyprsunset answering more
# slowly than its steps: sends queue behind the one in flight, which is the
# one on screen; the note names it, not the queued one (R12-M1).
ctl off >/dev/null; await sun 6500 6 >/dev/null; sleep 2.5
echo 0.3 > "$state/slowreply"; ctl on >/dev/null; sleep 1.1
check "switching on with slow answers: the note names the send in flight" "$(n=$(awk '{ print $1 }' "$note"); [ "$n" = "$(sun)" ] && echo on-screen || echo "note $n, screen $(sun)")" "on-screen"
t unload; t load; rm -f "$state/slowreply"; t poke previewMilliseconds 3000; sleep 3; qs_look; sleep 1
check "...a reload there: the night goes on, not set elsewhere (R12-M1)" "$(await sun 2700 6),$(st .externalHold)" "2700,false"
sleep 2.5
touch "$state/slowreply"; ctl off >/dev/null; sleep 2.5
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; rm -f "$state/slowreply"; relaunch_qs; qs_look
check "switching off with a step in flight, then a crash: off, cleared to identity (R12-M1)" "$(await sun 6500 6),$(await 'cat "$state/identity"' 1 3),$(st .externalHold)" "6500,1,false"
ctl on >/dev/null; await sun 2700 6 >/dev/null; sleep 2.5
echo 0.3 > "$state/slowreply"; for k in 2000 2100 2200 2300 2400 2500; do ctl preview "$k" >/dev/null; sleep 0.08; done
t unload; t load; rm -f "$state/slowreply"; t poke previewMilliseconds 3000; sleep 3; qs_look; sleep 1
check "a slider drag's previews queued behind slow answers, then a reload: the preview ends, the night back (R12-M1)" "$(await sun 2700 6),$(st .externalHold),$(st .previewing)" "2700,false,false"
sleep 2.5
# Locus's own send going out over a change it has just seen elsewhere: the
# value before it, in the note, is that change.
echo 4000 > "$state/sunset"; qs_look; sleep 0.6; touch "$state/slowreply"; ctl resume >/dev/null; sleep 0.5
check "a send over a change just seen elsewhere: the note's value before it is that change" "$(awk '{ print $NF }' "$note")" "w4000"
rm -f "$state/slowreply"; await sun 2700 8 >/dev/null; sleep 2.5; qs_look; sleep 0.5
check "...once the sends have settled: the note no longer has a value before" "$(cat "$note")" "2700 m 0"
# Disabled and enabled again at once (Omarchy reading shell.json empty while
# an editor saves it in place): the old instance's cleanup waits, sees the
# new one has claimed the screen, and leaves it; the night goes on (R12-M3).
before=$(requests); reset_calls; t flap; sleep 2.5; qs_look; sleep 1
check "disabled and enabled again at once at night: the night goes on, nothing cleared (R12-M3)" "$(sun),$(st .externalHold),$(since "$before" | grep -c -E '^temperature 6500|^identity'),$(grep -c -E '^hyprctl hyprsunset (temperature 6500|identity|gamma 100)' "$dir/calls.txt")" "2700,false,0,0"
sleep 2.5
# A typo in locus.json at night, then a reload: with nothing good read the
# new instance waits until it's fixed, but the night the one before left on
# screen comes off, as with Locus off; fixed, the night comes back (R12-M2).
ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; await gam 80 6 >/dev/null; sleep 2.5
cp "$settings_dir/locus.json" "$dir/good.json"; { cat "$dir/good.json"; echo ","; } > "$settings_dir/locus.json"
t unload; t load; sleep 3
check "a typo in locus.json, then a reload at night: the night the instance before left comes off (R12-M2)" "$(await sun 6500 6),$(await gam 100 4),$(cat "$state/identity"),$(st .loaded)" "6500,100,1,false"
put "$(cat "$dir/good.json")"; t poke previewMilliseconds 3000
check "...the file fixed: the night comes back, not taken for turned off elsewhere" "$(await sun 2700 8),$(st .externalHold),$(await gam 80 6)" "2700,false,80"
ctl dim off >/dev/null; await gam 100 5 >/dev/null; sleep 2.5
# Strict review round 13, safety.
# Removed before its first look (a re-enable or a reload just before, the
# first look slowed): the instance clears from the note it was handed
# (R13-L1). The old instance's cleanup stood down for it.
echo 1.0 > "$state/slowreply"; t flap; t remove; rm -f "$state/slowreply"; sleep 2.5
check "disabled, enabled and disabled again before the new instance looked: cleared (R13-L1)" "$(sun),$(cat "$state/identity")" "6500,1"
t load; t poke previewMilliseconds 3000; await sun 2700 8 >/dev/null; sleep 2.5
echo 1.0 > "$state/slowreply"; t unload; t load; t remove; rm -f "$state/slowreply"; sleep 2.5
check "a reload, then removed before the new instance looked: cleared (R13-L1)" "$(sun),$(cat "$state/identity")" "6500,1"
t load; t poke previewMilliseconds 3000; await sun 2700 8 >/dev/null; sleep 2.5
# Removed with a send queued behind a slow look, never written: the screen
# still shows the value before it, Locus's, and it comes off (R13-L3).
echo 1.0 > "$state/slowreply"; t look; sleep 0.1; ctl set 2500 >/dev/null; sleep 0.1
t remove; rm -f "$state/slowreply"; sleep 3
check "removed with a send queued behind a slow look: cleared, the note neutral and Locus's (R13-L3)" "$(sun),$(cat "$state/identity"),$(cat "$note")" "6500,1,6500 m 0"
t load; t poke previewMilliseconds 3000; sleep 2; ctl set 2700 >/dev/null; await sun 2700 8 >/dev/null; sleep 2.5
# A send that failed (hyprsunset stalled past both limits), then a change
# made elsewhere: re-sent only over the old value, so that change stays (R13-L4).
touch "$state/hang"; ctl set 2500 >/dev/null; await "tq val applyFailed" true 16 >/dev/null
echo 4000 > "$state/sunset"; rm -f "$state/hang"; sleep 5
check "a failed send, then 4000K set elsewhere: left alone, held (R13-L4)" "$(sun),$(st .externalHold)" "4000,true"
ctl set 2700 >/dev/null; await sun 2700 8 >/dev/null; sleep 2.5
# Round 12's claim and leftover take-off in the shapes its tests skipped
# (the reviewer's scenarios): a flap dimmed and in deep red keeps all
# three; a typo and a reload in deep red takes the deep red off and puts it
# back once fixed; over a tint set elsewhere since the note, or with a note
# saying it's someone else's, it leaves the screen.
ctl dim "$(hm '-3 hours')" >/dev/null; ctl dimlevel 80 >/dev/null; ctl dim on >/dev/null; await gam 80 6 >/dev/null
ctl set 800 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8 >/dev/null; sleep 2.5
t flap; sleep 3; qs_look; sleep 1
check "a flap dimmed and in deep red: tint, dimming and deep red all stay (R12-M3)" "$(sun),$(gam),$(grep -c '/locus/warm-' "$state/shader" 2>/dev/null)" "1000,80,1"
cp "$settings_dir/locus.json" "$dir/good.json"; { cat "$dir/good.json"; echo ","; } > "$settings_dir/locus.json"
t unload; t load; sleep 3
check "a typo and a reload in deep red: tint, dimming and deep red come off (R12-M2)" "$(await sun 6500 6),$(await gam 100 4),$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 0 6)" "6500,100,0"
put "$(cat "$dir/good.json")"; t poke previewMilliseconds 3000
check "...fixed: the night and its deep red come back" "$(await sun 1000 8),$(await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 1 8),$(st .externalHold)" "1000,1,false"
ctl dim off >/dev/null; await gam 100 5 >/dev/null; ctl set 2700 >/dev/null; await sun 2700 6 >/dev/null; await 'grep -c "/locus/warm-" "$state/shader" 2>/dev/null' 0 6 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"
cp "$settings_dir/locus.json" "$dir/good.json"; { cat "$dir/good.json"; echo ","; } > "$settings_dir/locus.json"
t unload; t load; sleep 3
check "a typo and a reload over a tint set elsewhere since the note: left alone (R12-M2)" "$(sun)" "4000"
put "$(cat "$dir/good.json")"; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
ctl resume >/dev/null; await sun 2700 8 >/dev/null; sleep 2.5
echo 4000 > "$state/sunset"; qs_look; await 'st .externalHold' true 4 >/dev/null
cp "$settings_dir/locus.json" "$dir/good.json"; { cat "$dir/good.json"; echo ","; } > "$settings_dir/locus.json"
t unload; t load; sleep 3
check "a typo and a reload with a note saying the tint is someone else's: left alone (R12-M2)" "$(sun)" "4000"
put "$(cat "$dir/good.json")"; t poke previewMilliseconds 3000; sleep 2; qs_look; sleep 1
ctl resume >/dev/null; await sun 2700 8 >/dev/null; sleep 2.5
# Back as the checks below expect: Locus off, Sun mode, no dimming.
ctl dim off >/dev/null; ctl fade 2 30 >/dev/null; ctl off >/dev/null; ctl schedule sun >/dev/null; await sun 6500 5 >/dev/null; await gam 100 5 >/dev/null; sleep 2.5

# Location: no IP lookup once coordinates are typed; a city typed as @file is
# sent as text, never as curl's "read this file".
reset_calls
ctl location "52.52, 13.40" >/dev/null; ctl autolocation on >/dev/null; sleep 1
check "typed coordinates: no IP lookup" "$(grep -c 'geo.omarchy.org' "$dir/calls.txt")" "0"
ctl location "" >/dev/null; sleep 1
check "...cleared: the IP lookup runs" "$([ "$(grep -c 'geo.omarchy.org' "$dir/calls.txt")" -ge 1 ] && echo ran || echo none)" "ran"
lookups=$(grep -c 'geo.omarchy.org' "$dir/calls.txt"); t poke lastTickAt "$(( $(date +%s%3N) - 600000 ))"; qs_look; sleep 1
check "...and again after a long sleep (somewhere new, maybe)" "$(( $(grep -c 'geo.omarchy.org' "$dir/calls.txt") - lookups ))" "1"
lookups=$(grep -c 'geo.omarchy.org' "$dir/calls.txt"); t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2
check "...but not at a plugin reload within three hours of one that answered (R9-FF3)" "$(( $(grep -c 'geo.omarchy.org' "$dir/calls.txt") - lookups ))" "0"
ctl autolocation off >/dev/null; ctl location "@/etc/passwd" >/dev/null; sleep 1
check "a city typed as @/path goes to curl as text on stdin (no file read)" "$(grep -c -- '--data-urlencode name@- .*<<<@/etc/passwd$' "$dir/calls.txt")" "1"
check "the typed city is never in curl's command line (other accounts can read that)" "$(grep '^curl ' "$dir/calls.txt" | sed 's/ <<<.*//' | grep -c -e 'passwd' -e 'name=')" "0"
check "curl reads no config file of the user's, https only, no redirects" "$(grep '^curl ' "$dir/calls.txt" | grep -v -c '^curl -q -fsS --proto =https --proto-redir =https --max-redirs 0 ')" "0"
ctl location "" >/dev/null
# Location detection is each computer's from 2.0.4: left on in locus.json
# (synced or shared), it isn't used (no IP lookup), it's said once, and the
# next save drops it from that file.
notes0=$(notes); lookups=$(grep -c 'geo.omarchy.org' "$dir/calls.txt")
jq '.autoLocation = true' "$settings_dir/locus.json" > "$settings_dir/.a.tmp"; chmod 600 "$settings_dir/.a.tmp"; mv "$settings_dir/.a.tmp" "$settings_dir/locus.json"
said=$(await "echo \$(( \$(notes) - $notes0 ))" 1 4); sleep 1; looked=$(( $(grep -c 'geo.omarchy.org' "$dir/calls.txt") - lookups ))
check "location detection left on in locus.json: not used, no IP lookup, said once" "$said,$(ctl status | jq -r .autoLocation),$looked" "1,false,0"
ctl twilight on >/dev/null; await "sfile .twilight" true 3 >/dev/null; ctl twilight off >/dev/null; await "sfile .twilight" false 3 >/dev/null
check "...dropped from locus.json at the next save; set here, it's in the state file" "$(sfile .autoLocation),$(ctl autolocation on >/dev/null; await 'statefile .autoLocation' true 3)" "null,true"
ctl autolocation off >/dev/null; ctl location "52.52, 13.40" >/dev/null; sleep 0.5; ctl location "" >/dev/null
# Each lookup has its own process: a stopped one's answer, here Paris found
# after 1.5 s, isn't taken for the next one's (a name that finds nothing).
place=$(ctl status | jq -r .place); ctl location Slowparis >/dev/null; sleep 0.3; ctl location Nowhere >/dev/null
check "a stopped lookup's late answer isn't taken for the next one's" "$(await 'ctl status | jq -r .lookup' notfound 4),$(sleep 1.6; ctl status | jq -r .place)" "notfound,$place"
# The same city asked again while it's being looked up (Enter pressed again,
# or held): not asked again.
n=$(grep -c '<<<Slowtown$' "$dir/calls.txt"); ctl location Slowtown >/dev/null; ctl location Slowtown >/dev/null; ctl location Slowtown >/dev/null; sleep 0.3
check "...the same city asked again while it's looked up: asked once" "$(( $(grep -c '<<<Slowtown$' "$dir/calls.txt") - n ))" "1"
await 'ctl status | jq -r .lookup' notfound 4 >/dev/null; ctl location "" >/dev/null

# A city looked up while an earlier lookup still runs: the new one's answer
# is saved, no "failed" (R9-L4: the stopped one's empty answer was taken for it).
ctl location Slowtown >/dev/null; sleep 0.3; ctl location Paris >/dev/null
check "a second city lookup while the first still runs: found and saved, no failure (R9-L4)" "$(await 'ctl status | jq -r .place' 'Paris, France' 5),$(ctl status | jq -r .lookup)" "Paris, France,"
ctl location "" >/dev/null; sleep 0.5
# The time zone changed (Omarchy's menu, travel): read again after a long
# sleep, not at every look (R7-FF4). Here the fallback location is the zone's.
ln -sf /usr/share/zoneinfo/Europe/Berlin "$dir/localtime"; t poke zoneLinkPath "\"$dir/localtime\""
reset_calls; qs_look; qs_look; sleep 0.5
check "the time zone isn't read again at every look" "$(grep -c '^readlink' "$dir/calls.txt")" "0"
t poke lastTickAt "$(( $(date +%s%3N) - 600000 ))"; qs_look
check "...after a long sleep it is, and the fallback place follows (R7-FF4)" "$(await 'ctl status | jq -r .place' Europe/Berlin 5),$(ctl status | jq -r .location)" "Europe/Berlin,timezone"
t poke zoneLinkPath '"/etc/localtime"'; t poke lastTickAt "$(( $(date +%s%3N) - 600000 ))"; qs_look; sleep 0.5

# Values Locus can't use in a valid file: a problem, Locus keeps what it had,
# and nothing is saved over the file (R1-M4).
printf '{ "enabled": "false" }\n' > "$settings_dir/.s.tmp"; chmod 600 "$settings_dir/.s.tmp"; cp "$settings_dir/locus-state.json" "$dir/state-good.json"
mv "$settings_dir/.s.tmp" "$settings_dir/locus-state.json"; sleep 0.8
check "\"enabled\": \"false\" (quoted) is a problem, not Locus on (R1-M4)" "$(st '.problem | test("locus-state.json has values Locus can.t use \\(enabled\\)")')" "true"
check "...the switch is refused, and nothing is saved over the file" "$(ctl on >/dev/null; sleep 0.4; statefile .enabled)" '"false"'
geo=$(grep -c '<<<Paris$' "$dir/calls.txt"); place=$(ctl status | jq -r .place)
check "...and the commands say so: refused, not ok (a switch, coordinates, a city, a hold)" "$(ctl on),$(ctl location '52.52, 13.40'),$(ctl location Paris),$(ctl hold off 30)" "refused,refused,refused,refused"
check "...the city isn't looked up at all, the place unchanged, the reason in status" "$(( $(grep -c '<<<Paris$' "$dir/calls.txt") - geo )),$(ctl status | jq -r .place),$(ctl status | jq -r .lookup)" "0,$place,refused"
cp "$dir/state-good.json" "$settings_dir/.s.tmp"; mv "$settings_dir/.s.tmp" "$settings_dir/locus-state.json"; sleep 0.8
check "...fixed: the problem goes, and the refused place's message with it" "$(st .problem),$(ctl status | jq -r .lookup)" ","
# A city found after a problem appeared: not saved, and said (it used to
# report it found and close the field as if saved).
place=$(ctl status | jq -r .place)
check "a city lookup starts" "$(ctl location Slowparis)" "searching"
cp "$settings_dir/locus-state.json" "$dir/state-good.json"; printf '{ "enabled": "false" }\n' > "$settings_dir/.s.tmp"; chmod 600 "$settings_dir/.s.tmp"; mv "$settings_dir/.s.tmp" "$settings_dir/locus-state.json"
check "...found after the state file broke: refused, said, the place unchanged" "$(await 'ctl status | jq -r .lookup' refused 5),$(ctl status | jq -r .place)" "refused,$place"
cp "$dir/state-good.json" "$settings_dir/.s.tmp"; mv "$settings_dir/.s.tmp" "$settings_dir/locus-state.json"; sleep 0.8
# A state key typed into locus.json: reported, not dropped, the file left alone (R2-L6).
jq '.enabled = false' "$settings_dir/locus.json" > "$settings_dir/.m.tmp"; chmod 600 "$settings_dir/.m.tmp"; mv "$settings_dir/.m.tmp" "$settings_dir/locus.json"
check "a state key typed into locus.json is reported (R2-L6)" "$(await "st '.problem | test(\"belong in locus-state.json\")'" true 5)" "true"
check "...and not erased from the file" "$(jq -c .enabled "$settings_dir/locus.json")" "false"
jq 'del(.enabled)' "$settings_dir/locus.json" > "$settings_dir/.m.tmp"; chmod 600 "$settings_dir/.m.tmp"; mv "$settings_dir/.m.tmp" "$settings_dir/locus.json"
check "...taken out again: the problem goes" "$(await 'st .problem' '' 5)" ""

# Broken while running: the last good settings keep running, nothing is
# saved to that file, the state file still saves.
before=$(notes)
printf '{ "temperature": 2100, }\n' > "$settings_dir/locus.json"; sleep 0.8
cp "$settings_dir/locus.json" "$dir/broken.json"
check "a typo while running is reported" "$(st '.problem | test("isn.t valid JSON. Changes to it aren.t saved")')" "true"
check "...and Locus keeps what it last read (not the defaults)" "$(st .temperature)" "2700"
ctl preview 1900 >/dev/null; sleep 0.3; ctl set 1900 >/dev/null; sleep 0.6
check "...a refused slider change doesn't stay on screen (R1-M5)" "$(sun),$(st .previewing)" "6500,false"
ctl twilight off >/dev/null; sleep 0.4
check "...changes to that file are refused, nothing saved over it" "$(cmp -s "$dir/broken.json" "$settings_dir/locus.json" && echo same),$(st .temperature)" "same,2700"
t front gimp
check "...pausing for the app in front is refused too, and says so" "$(ctl pausefront)" "refused"
t front -
check "...a hold still works (it lives in the state file)" "$(ctl hold off 60),$(await "statefile '.override.on'" false 3)" "ok,false"
ctl resume >/dev/null
check "...one notification for it" "$(( $(notes) - before ))" "1"

put '{ "temperature": 2500, "twilight": true, "_note2": "kept" }'; sleep 0.8
check "fixed again: read, the problem gone" "$(st .problem),$(st .temperature)" ",2500"
ctl twilight off >/dev/null; sleep 0.4
check "...saving works again and keeps unknown keys" "$(sfile .twilight),$(sfile ._note2)" 'false,"kept"'

# An editor saving in place: it empties the file, then writes into the same
# open file. Filling the empty file at once replaced it under the editor,
# whose write then went nowhere.
before=$(notes)
text=$(jq -c '.temperature = 2300 | ._inplace = true' "$settings_dir/locus.json")
exec 3>"$settings_dir/locus.json"; sleep 0.2; printf '%s\n' "$text" >&3; exec 3>&-
sleep 1.2
check "an in-place save is kept, not written over" "$(sfile ._inplace),$(st .temperature)" "true,2300"
check "...and doesn't notify" "$(( $(notes) - before ))" "0"

printf '{ "temperature": 1234, "latitude": 1.5, "longitude": 2.5 }\n' > "$settings_dir/heliotrope.json"
rm "$settings_dir/locus.json" "$settings_dir/locus-state.json"; sleep 1.5
check "a deleted settings file comes back with the settings in use" "$(sfile .temperature),$(sfile ._inplace)" "2300,true"
check "...and Sundown's old file isn't imported again (R1-L7)" "$(statefile .latitude)" "null"
rm -f "$settings_dir/heliotrope.json"
check "...readable only by its owner" "$(stat -c %a "$settings_dir/locus.json")" "600"

# A symlinked settings file replaced by a plain one (a dotfiles manager): the
# watcher can miss it, so a click must read the file again before saving.
cp "$settings_dir/locus.json" "$dir/target.json"; chmod 600 "$dir/target.json"
rm "$settings_dir/locus.json"; ln -s "$dir/target.json" "$settings_dir/locus.json"; sleep 1.5
rm "$settings_dir/locus.json"; jq '.temperature = 1950' "$dir/target.json" > "$settings_dir/locus.json"; chmod 600 "$settings_dir/locus.json"; sleep 0.8
seen=$(st .temperature)
ctl twilight on >/dev/null; sleep 0.5
check "a symlink replaced by a plain file: the next change keeps what's there (watcher saw it: $([ "$seen" = 1950 ] && echo yes || echo no))" "$(sfile .temperature)" "1950"
check "...and saves its change on top" "$(sfile .twilight)" "true"
statepath="$settings_dir/locus-state.json"
cp "$statepath" "$dir/state-target.json"; chmod 600 "$dir/state-target.json"
rm "$statepath"; ln -s "$dir/state-target.json" "$statepath"; sleep 1.5
rm "$statepath"; jq '._mark = "kept"' "$dir/state-target.json" > "$statepath"; chmod 600 "$statepath"; sleep 0.8
ctl hold off 60 >/dev/null; sleep 0.5
check "the state file replaced the same way: a hold keeps what's there (rule 13)" "$(statefile ._mark),$(statefile '.override.on')" '"kept",false'
ctl resume >/dev/null; sleep 0.5
# At start, a symlinked settings file is left as it is: touch and chmod would
# follow the link, and its target's permissions are the user's (2.0.4 sweep).
cp "$settings_dir/locus.json" "$dir/linked.json"; chmod 644 "$dir/linked.json"
rm "$settings_dir/locus.json"; ln -s "$dir/linked.json" "$settings_dir/locus.json"; t unload; sleep 0.5; t load; sleep 2
check "a start with a symlinked settings file: its target keeps its permissions (644)" "$(stat -c %a "$dir/linked.json")" "644"
rm "$settings_dir/locus.json"; cp "$dir/linked.json" "$settings_dir/locus.json"; chmod 600 "$settings_dir/locus.json"
t unload; sleep 0.5; t load; t poke previewMilliseconds 3000; sleep 2

# A failed save (read-only file and folder): rolled back, said until a save works.
chmod 444 "$settings_dir/locus.json"; chmod 555 "$settings_dir"
ctl twilight off >/dev/null; sleep 0.6
check "a save that fails rolls back and says so" "$(st '.problem | test("couldn.t be saved")'),$(st .twilight),$(sfile .twilight)" "true,true,true"
sleep 0.6
check "...and keeps saying so" "$(st '.problem | test("couldn.t be saved")')" "true"
chmod 755 "$settings_dir"; chmod 600 "$settings_dir/locus.json"
ctl twilight off >/dev/null; sleep 0.6
check "...until a save works" "$(st .problem),$(sfile .twilight)" ",false"

# A settings file Locus can't open (a root-owned copy after a sudo edit): said,
# not a silent wait (R1-L8).
# (Locus's own start-up chmod repairs a mode-000 file it owns, so a folder in
# its place stands in for one it can't read.)
cp "$settings_dir/locus.json" "$dir/readable.json"
t unload; rm "$settings_dir/locus.json"; mkdir "$settings_dir/locus.json"; t load
check "a settings file Locus can't read is said (R1-L8)" "$(await "st '.problem | test(\"locus.json can.t be read\")'" true 6)" "true"
t unload; rmdir "$settings_dir/locus.json"; cp "$dir/readable.json" "$settings_dir/locus.json"; chmod 600 "$settings_dir/locus.json"; t load
check "...readable again: the problem goes" "$(await 'st .problem' '' 6),$(st .loaded)" ",true"

# Sundown's file isn't read at all, even at a first run with no settings (its
# import was dropped in 2.0.4: the marketplace's review found it could carry a
# command in); here it holds state fields (Locus off, unlike a new
# install's default) and commands.
cp "$settings_dir/locus.json" "$dir/keep-settings.json"; cp "$settings_dir/locus-state.json" "$dir/keep-state.json"
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; rm -f "$settings_dir/locus.json" "$settings_dir/locus-state.json" "$dir/imported.txt"
printf '{ "enabled": false, "latitude": 1.5, "longitude": 2.5, "onCommand": "echo imported >> %s/imported.txt", "offCommand": "echo imported >> %s/imported.txt" }\n' "$dir" "$dir" > "$settings_dir/heliotrope.json"
relaunch_qs; qs_look; sleep 0.5
check "Sundown's file at a first run: nothing of it comes over" "$(statefile .latitude),$(statefile .onCommand),$(statefile .enabled)" 'null,null,true'
ctl schedule custom >/dev/null; ctl hours "$(hm '-2 hours')" "$(hm '+2 hours')" >/dev/null; await sun 2700 5 >/dev/null; qs_look; qs_look; sleep 0.5
ctl hours "$(hm '+3 hours')" "$(hm '+5 hours')" >/dev/null; await sun 6500 5 >/dev/null; qs_look; qs_look; sleep 0.5
check "...and nothing of it runs at the schedule's edges" "$([ -e "$dir/imported.txt" ] && echo ran || echo never)" "never"
kill -9 "$qs_pid" 2>/dev/null; wait "$qs_pid" 2>/dev/null; rm -f "$settings_dir/heliotrope.json"
cp "$dir/keep-settings.json" "$settings_dir/.k.tmp"; chmod 600 "$settings_dir/.k.tmp"; mv "$settings_dir/.k.tmp" "$settings_dir/locus.json"
cp "$dir/keep-state.json" "$settings_dir/.k.tmp"; chmod 600 "$settings_dir/.k.tmp"; mv "$settings_dir/.k.tmp" "$settings_dir/locus-state.json"
relaunch_qs; sleep 1

check "no connection to hyprsunset left open (the real one serves one client at a time)" "$(cat "$state/leftopen.txt" 2>/dev/null | wc -l)" "0"
errors=$(grep -aE 'ReferenceError|TypeError|is not defined|Cannot assign|unavailable|Failed to load|Unable to assign|Invalid write|Error:' "$dir/log.txt" | grep -v qmlscanner || true)
check "no QML errors" "$errors" ""
check "the panel found the service" "$(st .panelReady)" "true"
# Allowed: hyprsunset requests through hyprctl (the hung-socket fallback and the
# teardown), starting hyprsunset, the shader script's read and write of
# screen_shader, Omarchy's Style reading options, the Night Light indicator
# refresh, notifications, the location lookups and the time zone's name.
# Nothing else, no other
# hyprctl command (no dispatch, keyword or reload).
check "nothing else ran" "$(grep -v -E -e '^hyprctl hyprsunset (temperature|identity|gamma)( [0-9]+)?$' -e '^hyprctl getoption decoration:screen_shader -j$' \
  -e '^hyprctl eval hl\.config\(\{ decoration = \{ screen_shader = \[\[[^]]*\]\] \} \}\)$' -e '^hyprctl -j getoption ' -e '^hyprctl -j --batch getoption decoration:rounding ; getoption general:gaps_out ; getoption animations:enabled$' -e '^uwsm-app -- hyprsunset$' \
  -e '^omarchy-shell -q nightlight refresh @[0-9]*$' -e '^notify-send ' -e '^wl-paste --no-newline --type text/plain( --primary)?$' \
  -e '^curl -q -fsS --proto =https --proto-redir =https --max-redirs 0 --max-time 6 --max-filesize 65536 --get --data-urlencode name@- --data count=1 --data language=en --data format=json https://geocoding-api\.open-meteo\.com/v1/search( <<<.*)?$' \
  -e '^curl -q -fsS --proto =https --proto-redir =https --max-redirs 0 --max-time 4 --max-filesize 65536 https://geo\.omarchy\.org/$' -e '^readlink -f ' <(cat "$dir/all-calls.txt" "$dir/calls.txt" 2>/dev/null))" ""

[ $fail = 0 ] || { echo "--- shell log (last 40 lines)"; tail -40 "$dir/log.txt"; }
exit $fail
