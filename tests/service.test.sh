#!/bin/bash
# The real Service.qml and Panel.qml in a throwaway Quickshell, driven through
# Locus's own IPC commands. Node tests cover Model.js; this covers what only
# shows when the QML runs: how the settings files are read, saved and
# protected (the omarchy-plugin skill's settings rules), and the start of a
# slider preview while hyprsunset is down.
#
# Nothing can reach the desktop or the user's files:
# - Qt's offscreen platform, so no window appears; Omarchy's KeyboardPanel (a
#   full-screen layer-shell surface) is swapped for a stub that builds the
#   panel's content in place; every other Ui component is Omarchy's own.
# - HOME, XDG_RUNTIME_DIR and the XDG folders point into a throwaway folder,
#   so locus.json and locus-state.json are scratch files.
# - No Hyprland connection (HYPRLAND_INSTANCE_SIGNATURE unset), so Locus finds
#   no hyprsunset socket and sends every request through hyprctl, which here
#   is a stand-in that keeps a pretend hyprsunset's temperature in a file.
# - Logging stand-ins for every command Locus can run come first on PATH;
#   the test fails if any ran but the expected ones.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
dir=$(mktemp -d -t locus-service.XXXXXX)
qs_pid=""
trap '[ -n "$qs_pid" ] && kill $qs_pid 2>/dev/null; [ -n "${KEEP:-}" ] && echo "kept: $dir" || { chmod -R u+w "$dir" 2>/dev/null; rm -rf "$dir"; }' EXIT

mkdir -p "$dir/repo"
(cd "$repo" && tar --exclude=.git --exclude=media --exclude=branding --exclude=preview.png -cf - .) | (cd "$dir/repo" && tar -xf -)

home="$dir/home"
settings_dir="$home/.local/state/omarchy/settings"
mkdir -p "$dir/cfg/Ui" "$home/.config/omarchy" "$settings_dir" "$home/.cache" "$home/.local/share" "$dir/bin" "$dir/run"
chmod 700 "$dir/run"
[ -e "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/current" ] && ln -s "$(readlink -f "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/current")" "$home/.config/omarchy/current"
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

# Every command Locus runs, logged. hyprctl answers like hyprsunset from a
# file ("down" while it isn't running); uwsm-app "starts" it, and like the
# real one it reports 6000K once it's up.
for c in omarchy omarchy-shell notify-send curl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.txt"\n' "$c" "$dir" > "$dir/bin/$c"
  chmod +x "$dir/bin/$c"
done
cat > "$dir/bin/hyprctl" <<EOF
#!/bin/bash
echo "hyprctl \$*" >> "$dir/calls.txt"
if [ "\${1:-}" = hyprsunset ]; then
  cur=\$(cat "$dir/sunset" 2>/dev/null || echo down)
  if [ "\$cur" = down ]; then echo "Couldn't connect to hyprsunset"; exit 1; fi
  case "\${2:-}" in
    temperature) if [ -n "\${3:-}" ]; then echo "\$3" > "$dir/sunset"; echo ok; else echo "\$cur"; fi ;;
    *) echo ok ;;
  esac
  exit 0
fi
case "\$*" in
  *getoption*screen_shader*) echo '{"str":"","set":false}' ;;
esac
exit 0
EOF
cat > "$dir/bin/uwsm-app" <<EOF
#!/bin/bash
echo "uwsm-app \$*" >> "$dir/calls.txt"
case "\$*" in *hyprsunset*) (sleep 1; echo 6000 > "$dir/sunset") >/dev/null 2>&1 & ;; esac
exit 0
EOF
chmod +x "$dir/bin/hyprctl" "$dir/bin/uwsm-app"
echo down > "$dir/sunset"

cat > "$dir/cfg/shell.qml" <<EOF
import QtQuick
import Quickshell
import qs.Commons
import "file://$dir/repo" as L
ShellRoot {
  L.Service { id: svc }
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
  ShellIpc {
    target: "locus.servicetest"
    function state(): string {
      var p = panelLoader.item
      var line = find(p, "settingsProblem")
      return JSON.stringify({
        loaded: svc.settingsLoaded, problem: svc.settingsProblem, previewing: svc.previewing,
        temperature: svc.temperature, twilight: svc.twilight, holding: svc.holding,
        panelReady: !!p && p.serviceReady, lineShown: !!line && line.visible, lineText: line ? line.text : "missing",
        statusLine: p ? p.statusText() : "", resumeShown: !!find(p, "resumeButton") && find(p, "resumeButton").visible
      })
    }
    // A look now, instead of waiting up to a minute for the next one.
    function look(): string { svc.tick(); return "ok" }
  }
}
EOF

# A typo in a hand edit (the trailing comma), there from the start.
printf '{ "temperature": 2700, }\n' > "$settings_dir/locus.json"
printf '{ "enabled": false }\n' > "$settings_dir/locus-state.json"
chmod 600 "$settings_dir"/*.json

export PATH="$dir/bin:$PATH"
unset HYPRLAND_INSTANCE_SIGNATURE
HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_STATE_HOME="$home/.local/state" \
  XDG_CACHE_HOME="$home/.cache" XDG_DATA_HOME="$home/.local/share" XDG_RUNTIME_DIR="$dir/run" \
  QT_QPA_PLATFORM=offscreen qs -p "$dir/cfg" > "$dir/log.txt" 2>&1 &
qs_pid=$!

fail=0
st() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest state 2>/dev/null | jq -r "$1"; }
ctl() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call io.github.cwilliams5.locus.control "$@" 2>/dev/null; }
qs_look() { XDG_RUNTIME_DIR="$dir/run" qs ipc -p "$dir/cfg" call locus.servicetest look >/dev/null 2>&1; }
sfile() { jq -c "$1" "$settings_dir/locus.json" 2>/dev/null; }
statefile() { jq -c "$1" "$settings_dir/locus-state.json" 2>/dev/null; }
notes() { grep -c '^notify-send' "$dir/calls.txt" 2>/dev/null || true; }
check() { if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "not ok - $1"; echo "    got:  $2"; echo "    want: $3"; fail=1; fi; }
# Like an editor that saves atomically (a temp file renamed over), as chezmoi does.
put() { printf '%s\n' "$1" > "$settings_dir/.put.tmp" && chmod 600 "$settings_dir/.put.tmp" && mv "$settings_dir/.put.tmp" "$settings_dir/locus.json"; }
for _ in $(seq 1 60); do [ -n "$(st .loaded 2>/dev/null)" ] && break; sleep 0.25; done
sleep 1.5

# Broken at start-up: nothing good read, so Locus waits and saves nothing.
cp "$settings_dir/locus.json" "$dir/broken.json"
check "a settings file broken at start-up: not loaded, and said" "$(st .loaded),$(st '.problem | test("locus.json isn.t valid JSON. Locus waits")')" "false,true"
check "...the panel says it too" "$(st .lineShown),$(st '.lineText | test("isn.t valid JSON")')" "true,true"
ctl set 2000 >/dev/null; ctl twilight on >/dev/null; sleep 0.5
check "...a change isn't saved over it" "$(cmp -s "$dir/broken.json" "$settings_dir/locus.json" && echo same)" "same"
check "...and nothing is sent to hyprsunset (no defaults run)" "$(grep -c '^hyprctl hyprsunset' "$dir/calls.txt" 2>/dev/null || true)" "0"
check "...one notification says so" "$(notes)" "1"

put '{ "temperature": 2700, "_note": "mine" }'; sleep 0.8
check "fixed: loaded, the problem gone, the panel line hidden" "$(st .loaded),$(st .problem),$(st .lineShown)" "true,,false"
check "...its values are used" "$(st .temperature)" "2700"
ctl twilight on >/dev/null; sleep 0.4
check "a change saves, and keeps keys Locus doesn't know" "$(sfile .twilight),$(sfile ._note)" 'true,"mine"'

# A preview while hyprsunset is down (the day, usually): the preview starts
# hyprsunset, which comes up at 6000K. The preview must stay (2.0.0 put the
# schedule back there, undoing it).
: > "$dir/calls.txt"
ctl preview 2500 >/dev/null; sleep 3.5
check "a preview starts hyprsunset" "$(grep -c '^uwsm-app -- hyprsunset' "$dir/calls.txt")" "1"
check "...and still shows once hyprsunset is up" "$(st .previewing),$(cat "$dir/sunset")" "true,2500"
check "...without a clear in between" "$(grep -c '^hyprctl hyprsunset identity' "$dir/calls.txt")" "0"
sleep 7.5
check "...then ends after its ten seconds (Locus is off)" "$(st .previewing),$(cat "$dir/sunset")" "false,6500"
check "...the status line says Off, no Back to schedule button" "$(st .statusLine),$(st .resumeShown)" "Off,false"

# Something else sets the temperature (Omarchy's Night Light toggle): the
# panel says so instead of "Off", and the button hands the screen back.
echo 4000 > "$dir/sunset"; qs_look; sleep 0.6
check "set elsewhere while Locus is off: said, with the button" "$(st .statusLine),$(st .resumeShown)" "Set elsewhere to 4000K,true"
check "...and left alone" "$(cat "$dir/sunset")" "4000"
ctl resume >/dev/null; sleep 2.6
check "...the button clears it (Locus is off)" "$(cat "$dir/sunset"),$(st .statusLine),$(st .resumeShown)" "6500,Off,false"
# Locus on and warm (custom hours around now), then turned off elsewhere.
ctl hours "$(date -d '-2 hours' +%H:%M)" "$(date -d '+2 hours' +%H:%M)" >/dev/null; ctl schedule custom >/dev/null; ctl on >/dev/null; sleep 2.6
warm=$(cat "$dir/sunset")
echo 6500 > "$dir/sunset"; qs_look; sleep 0.6
check "turned off elsewhere while warm: said, with when Locus takes over" "$(st '.statusLine | test("^Turned off elsewhere until ")'),$(st .resumeShown)" "true,true"
check "...and left alone" "$(cat "$dir/sunset")" "6500"
ctl resume >/dev/null; sleep 2.6
check "...Back to schedule warms it again" "$(cat "$dir/sunset"),$(st '.statusLine | test("elsewhere")')" "$warm,false"
ctl off >/dev/null; ctl schedule sun >/dev/null; sleep 2.6

# Broken while running: the last good settings keep running, nothing is
# saved to that file, the state file still saves.
before=$(notes)
printf '{ "temperature": 2100, }\n' > "$settings_dir/locus.json"; sleep 0.8
cp "$settings_dir/locus.json" "$dir/broken.json"
check "a typo while running is reported" "$(st '.problem | test("isn.t valid JSON. Changes to it aren.t saved")')" "true"
check "...and Locus keeps what it last read (not the defaults)" "$(st .temperature),$(st .twilight)" "2700,true"
ctl set 1900 >/dev/null; ctl twilight off >/dev/null; sleep 0.4
check "...changes to that file are refused, nothing saved over it" "$(cmp -s "$dir/broken.json" "$settings_dir/locus.json" && echo same),$(st .temperature)" "same,2700"
check "...a hold still works (it lives in the state file)" "$(ctl hold off 60),$(statefile '.override.on')" "ok,false"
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

rm "$settings_dir/locus.json"; sleep 1.5
check "a deleted settings file comes back with the settings in use" "$(sfile .temperature),$(sfile ._inplace)" "2300,true"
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

# A failed save (read-only file and folder): rolled back, said until a save works.
chmod 444 "$settings_dir/locus.json"; chmod 555 "$settings_dir"
ctl twilight off >/dev/null; sleep 0.6
check "a save that fails rolls back and says so" "$(st '.problem | test("couldn.t be saved")'),$(st .twilight),$(sfile .twilight)" "true,true,true"
sleep 0.6
check "...and keeps saying so" "$(st '.problem | test("couldn.t be saved")')" "true"
chmod 755 "$settings_dir"; chmod 600 "$settings_dir/locus.json"
ctl twilight off >/dev/null; sleep 0.6
check "...until a save works" "$(st .problem),$(sfile .twilight)" ",false"

errors=$(grep -aE 'ReferenceError|TypeError|is not defined|Cannot assign|unavailable|Failed to load|Unable to assign' "$dir/log.txt" | grep -v qmlscanner || true)
check "no QML errors" "$errors" ""
check "the panel found the service" "$(st .panelReady)" "true"
# Allowed: the pretend hyprsunset, starting it, the shader script's reads and
# writes of Hyprland's screen_shader (through the stand-in), Omarchy's Style
# reading options, and notifications.
check "nothing else ran" "$(grep -v -e '^hyprctl ' -e '^uwsm-app -- hyprsunset$' -e '^notify-send ' "$dir/calls.txt" 2>/dev/null)" ""

[ $fail = 0 ] || { echo "--- shell log (last 30 lines)"; tail -30 "$dir/log.txt"; }
exit $fail
