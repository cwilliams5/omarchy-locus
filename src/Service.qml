import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model
import "Registry.js" as Registry

// The single night light brain, one per shell however many bars are showing the
// button. It owns the settings and the schedule, and is the only part of the
// plugin that talks to hyprsunset.
//
// The screen follows Model.kelvinAt, which is steady except during a ramp. If
// `omarchy toggle nightlight` or a hand-typed hyprctl command changes it, that is
// noticed and stays put until the next scheduled change, even in mid-ramp.
//
// Every check looks at hyprsunset first and only then decides what to send
// (step), so nothing Locus sends can overwrite a change it hasn't seen yet.
// Checks happen when something is due (Model.nextDueAt) and at least once a
// minute, more often only while the panel is open or hyprsunset is starting.
Item {
  id: root

  Component.onCompleted: {
    Registry.service = root
    // What the instance before left on screen, and whose: after a reload
    // Registry has it at once; after a shell restart it's the file, which the
    // runtime check reads once it has found Locus's folder private (and where
    // it writes this instance's claim: a teardown of one before it, clearing
    // for a Locus going away, leaves the screen to this one instead). Used
    // once, by the first look, which waits for that check.
    if (Registry.note !== null) useBootNote(Registry.note)
    startRuntimeCheck()
  }

  // Omarchy hands a plugin's service its own view of the plugin registry.
  // Disabling or removing the plugin (or dragging its widget off the bar)
  // destroys that view before the service, so the teardown finds it gone; a
  // plugin reload or update, or the shell quitting, leaves it there and
  // enabled (measured on Omarchy 4.5's shell, 2026-11-26).
  property var pluginRegistry: null
  // The plugin's manifest as Omarchy has it on disk (injected too): its
  // version ahead of this code's (Model.VERSION) means an update is
  // installed and the shell must restart to run it.
  property var manifest: null
  readonly property string installedVersion: manifest && manifest.version ? String(manifest.version) : Model.VERSION
  readonly property bool restartNeeded: installedVersion !== Model.VERSION
  property bool registryGiven: false
  property bool registryWarned: false
  onPluginRegistryChanged: if (pluginRegistry) registryGiven = true

  Component.onDestruction: {
    if (Registry.service === root) Registry.service = null
    // A stepper's change or a wheel step still waiting: written now, or a
    // reload within its 400 ms lost it. Best effort, and no look or
    // re-read from here.
    var unsaved = deferredPatch !== null
    if (nudgedTemperature) {
      var nudgePatch = Model.temperaturePatch(settings, location, nudgedTemperature, Date.now())
      var withNudge = {}
      for (var key in settings) withNudge[key] = settings[key]
      for (var changed in nudgePatch) withNudge[changed] = nudgePatch[changed]
      settings = Model.normalizeSettings(withNudge)
      nudgedTemperature = 0
      unsaved = true
    }
    if (unsaved) {
      deferredPatch = null
      saveHalves(false, false)
    }
    // A plugin reload or update, or the shell quitting (`omarchy restart
    // shell`): the screen stays exactly as it is, tint, dimming, deep red and
    // preview, and the next instance takes it over from the note. Only
    // Locus going away (disabled or removed) clears it. Without Omarchy's
    // registry view there's no telling, and the screen is left too: clearing
    // at every reload made each new instance tell that cleanup from a hand
    // turning the tint off, which kept breaking.
    var leaving = registryGiven && (!pluginRegistry || !pluginRegistry.enabled)
    if (!leaving) return
    // Before its first look an instance knows the screen only from the note
    // it was handed (disabled again right after a re-enable or a reload): it
    // clears from that, as it would from what it had seen.
    var record = lastPlanOn === null ? bootRecord : null
    var recordMine = !!record && record.mine
    // Dimming lives in hyprsunset's gamma, which nothing else resets: removing
    // or disabling Locus at night mustn't leave the screen dim. Keyed off what
    // Locus did (dimmedByUs), not the last known value, which a failed change
    // or a profile switch leaves unknown.
    // Every hyprctl here under `timeout`: it waits forever on a hung hyprsunset.
    // (Also one sent but not answered yet.)
    // Each of them first waits half a second, takes the runtime folder's lock
    // (teardownLock), and does nothing if a newer instance has claimed the
    // screen meanwhile (disabled and enabled again at once: Omarchy reads
    // shell.json empty while an editor saves it in place). That instance
    // takes the screen over from the note instead of finding this cleanup on
    // it; and one starting while this runs waits for it (its runtime check
    // takes the same lock), so it reads the note this leaves.
    // Full brightness only over Locus's own dimming: the value it last set,
    // or one still on its way. Another tool's gamma since is left alone. Not
    // known (a failed change, a profile switch, or before the first look):
    // reset as before.
    if (dimmedByUs || (gammaBusy && gammaRunValue !== Model.FULL_GAMMA) || (recordMine && record.dim)) {
      var gammaRun = gammaBusy ? String(gammaRunValue) : ""
      var gammaLast = gammaSent !== null ? String(gammaSent) : ""
      Quickshell.execDetached(["bash", "-c", teardownLock + 'cf=$1; ci=$2; ' + claimCheck
        + 'if [ -n "$3$4" ]; then g=$(timeout 3 hyprctl hyprsunset gamma) || exit 0; '
        + 'case $g in ""|*[!0-9.]*) exit 0 ;; esac; g=$(LC_ALL=C printf "%.0f" "$g") || exit 0; '
        + '[ "$g" = "$3" ] || [ "$g" = "$4" ] || exit 0; fi; '
        + 'timeout 3 hyprctl hyprsunset gamma 100',
        "locus-teardown", claimPath, instanceId, gammaRun, gammaLast])
    }
    // Nor deep red: the shader would stay until the next config reload. Also
    // when a run that puts it on is still under way. Taken off right here,
    // not by warm-shader.sh: `omarchy plugin remove` deletes the plugin's
    // folder as soon as Locus is disabled, script included. The
    // script's lock (on the runtime folder) first, so a run putting the
    // shader on finishes before this looks, and then the claim. What it puts back is the shader
    // that was there before Locus's (the script's `base`), refused the same
    // way when its path could end the Lua string.
    if (shaderStep > 0 || (shaderProcess.running && shaderRunStep > 0)
        || (recordMine && record.shown > 0 && record.shown < 1000))
      Quickshell.execDetached(["bash", "-c", shaderOffScript, "locus-teardown", shaderScript, claimPath, instanceId])
    // Nor warm, if the tint is ours (one set by Omarchy's toggle is left alone,
    // and a preview shown over one gives it back). Ours includes the barely
    // warm 6000-6490K of a fade's ends. Both look first, as every send does:
    // only if the screen still shows what Locus last put there (a change made
    // elsewhere since its last look is left alone; a preview's tint is given
    // back only over the preview). The note then says what's on screen and
    // whose, for a Locus turned back on later in the session.
    var shown = record ? (recordMine && record.shown > 0 ? String(Model.hyprsunsetKelvin(record.shown)) : "")
      : !externalHold && screenShown > 0 ? String(Model.hyprsunsetKelvin(screenShown)) : ""
    // And what a look or an answer last confirmed: a send queued behind
    // another never went out, and the screen still shows this.
    var confirmed = record ? (recordMine && record.was > 0 ? String(Model.hyprsunsetKelvin(record.was)) : "")
      : !externalHold && screenConfirmed > 0 ? String(Model.hyprsunsetKelvin(screenConfirmed)) : ""
    // A send of Locus's own whose reply isn't in yet (the switch fade, a
    // hyprctl fallback) is on screen too: the one being sent, not the next one
    // queued behind it.
    var sending = applyBusy && !sendingOutside && sendingTarget > 0 ? String(Model.hyprsunsetKelvin(sendingTarget)) : ""
    var look = teardownLock + 'cf=$5; ci=$6; ' + claimCheck
      + 't=$(timeout 1 hyprctl hyprsunset temperature) || exit 0; '
      + 'if ! { { [ -n "$1" ] && [ "$t" = "$1" ]; } || { [ -n "$4" ] && [ "$t" = "$4" ]; } || { [ -n "$7" ] && [ "$t" = "$7" ]; }; }; then '
      + 'case $t in ""|*[!0-9]*) ;; *) [ -z "$3" ] || { printf "%s t 0\\n" "$t" > "$3.$$" && mv -f "$3.$$" "$3"; } ;; esac; exit 0; fi; '
    var giveBack = record ? (recordMine && record.preview && record.outside > 0 ? record.outside : 0)
      : previewing && previewOutside !== null && !externalHold ? previewOutside : 0
    var ownTint = record ? recordMine && record.shown > 0 && record.shown !== Model.OFF_TEMP
      : !externalHold && ((applyTarget > 0 && applyTarget !== Model.OFF_TEMP)
        || (applyBusy && !sendingOutside && sendingTarget > 0 && sendingTarget !== Model.OFF_TEMP))
    if (giveBack > 0) {
      Registry.note = null
      // A neutral tint given back is identity too, not 6500K's faint tint.
      Quickshell.execDetached(["bash", "-c", look + 'timeout 3 hyprctl hyprsunset temperature "$2" '
        + '&& { [ "$2" -lt 6000 ] || timeout 3 hyprctl hyprsunset identity; } && { [ -z "$3" ] || { printf "%s t 0\\n" "$2" > "$3.$$" && mv -f "$3.$$" "$3"; }; }',
        "locus-teardown", shown, String(giveBack), notePath, sending, claimPath, instanceId, confirmed])
    } else if (ownTint) {
      // (A fade step still on its way counts: a switch fade's queued 6500
      // would leave its last step on screen.)
      Registry.note = null
      // Omarchy's Night Light icon only reads hyprsunset when told: tell it,
      // once the tint it would read as on is gone.
      var refresh = (record ? record.shown : screenShown) < Model.FRESH_TEMP ? "; omarchy-shell -q nightlight refresh 9<&-" : ""
      Quickshell.execDetached(["bash", "-c", look
        + 'timeout 3 hyprctl hyprsunset temperature 6500 && timeout 3 hyprctl hyprsunset identity '
        + '&& { [ -z "$3" ] || { printf "6500 m 0\\n" > "$3.$$" && mv -f "$3.$$" "$3"; }; }' + refresh,
        "locus-teardown", shown, "", notePath, sending, claimPath, instanceId, confirmed])
    }
  }

  // The note of what's on screen and whose (Model.noteText), for the
  // instance that replaces this one: kept current in Registry.note (a plugin
  // reload) and in this file (a shell restart, or a crash). Per Hyprland
  // session, as hyprsunset is.
  // The note and the claim live in Locus's own folder, $XDG_RUNTIME_DIR/locus
  // (the deep red's too), and only once the runtime check has found it a real
  // folder of this user's that no one else can write to (runtimeDir). Until
  // then, or if it isn't, there are no files: Registry still carries the
  // note across a reload. Per Hyprland session, as hyprsunset is.
  readonly property string runtimeBase: {
    var runtime = Quickshell.env("XDG_RUNTIME_DIR") || ""
    return runtime === "" ? "" : runtime + "/locus"
  }
  readonly property string sessionSuffix: {
    var instance = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    return /^[A-Za-z0-9_]+$/.test(instance) ? "-" + instance : ""
  }
  property string runtimeDir: ""
  property bool runtimeChecked: false
  readonly property string notePath: runtimeDir === "" ? "" : runtimeDir + "/note" + sessionSuffix
  // Which instance started last: each writes its id here as it starts (see
  // Component.onDestruction).
  readonly property string instanceId: Date.now() + "-" + Math.floor(Math.random() * 1000000000)
  readonly property string claimPath: runtimeDir === "" ? "" : runtimeDir + "/claim" + sessionSuffix
  // The teardown's claim check, shared by all three of its commands, given the
  // claim's path and this instance's id in $cf and $ci: it goes ahead only
  // over its own claim or an older one (ids start with the time: an instance
  // destroyed while its runtime check ran can have that check write its claim
  // late). A newer claim, or one it can't read, stands it down.
  readonly property string claimCheck: '[ -z "$cf" ] || { c=$(head -c 64 "$cf" 2>/dev/null); [ "$c" = "$ci" ] || [ "${c%%-*}" -lt "${ci%%-*}" ]; } 2>/dev/null || exit 0; '
  // The start of the teardown's tint and dimming commands (bash): the
  // half-second wait, then the runtime folder's lock, the one the deep red's
  // script and its take-off hold (shaderOffScript) and the runtime check takes
  // before writing a claim. Not taken within 12 s, it does nothing. No folder
  // of Locus's to lock (the check failed): no claim either, so it goes ahead.
  // The lock is held until the command ends; the icon's refresh lets it go.
  readonly property string teardownLock: 'd="${XDG_RUNTIME_DIR:-}/locus"; '
    + 'if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ] && exec 9<"$d"; '
    + 'then sleep 0.5; flock -w 12 9 || exit 0; else sleep 0.5; fi; '

  // The runtime check, once at start: makes the folder if it isn't there,
  // checks it's a real folder of this user's (not a link) and makes it 700,
  // takes its lock (waiting out a teardown or a deep-red run in progress, so
  // a teardown never clears under this instance's claim and the note read is
  // the one it leaves; at most 15 s, then it goes ahead), writes this
  // instance's claim (a new file renamed into place), removes a
  // note that's a link or someone else's (rather than follow or trust it),
  // then prints "ok" and the note the instance before left: only a regular
  // file of this user's, and at most 128 bytes. A folder that fails prints
  // nothing, and Locus runs without its files. Never a blocking read in the
  // shell, and under a deadline.
  Process {
    id: runtimeCheck
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.finishRuntimeCheck(text)
    }
  }
  Timer {
    id: runtimeCheckLimit
    interval: 25000
    onTriggered: root.finishRuntimeCheck("", true)
  }
  function startRuntimeCheck() {
    if (runtimeBase === "") {
      if (Registry.note === null) useBootNote("")
      runtimeChecked = true
      return
    }
    runtimeCheck.command = ["timeout", "20", "sh", "-c",
      'd=$1; mkdir -p -m 700 "$d" 2>/dev/null; '
      + '{ [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ] && chmod 700 "$d"; } || exit 0; '
      + 'exec 9<"$d" || exit 0; flock -w 15 9 || true; '
      + '{ printf "%s\\n" "$4" > "$d/.claim.$$" && mv -f "$d/.claim.$$" "$d/$3"; } || exit 0; '
      + 'n="$d/$2"; if [ -L "$n" ] || { [ -e "$n" ] && [ ! -O "$n" ]; }; then rm -f "$n"; fi; '
      + 'echo ok; if [ -f "$n" ] && [ ! -L "$n" ] && [ -O "$n" ]; then head -c 128 "$n"; fi; exit 0',
      "sh", runtimeBase, "note" + sessionSuffix, "claim" + sessionSuffix, instanceId]
    runtimeCheck.running = true
    runtimeCheckLimit.start()
  }
  function finishRuntimeCheck(text, timedOut) {
    if (runtimeChecked) return
    runtimeCheckLimit.stop()
    var out = String(text)
    if (out.slice(0, 3) === "ok\n") {
      runtimeDir = runtimeBase
      if (Registry.note === null) useBootNote(out.slice(3))
    } else {
      console.warn("locus: " + runtimeBase + " isn't a private folder of this user's, or its check failed"
        + (timedOut ? " (no answer)" : "") + "; running without its note and claim files")
      if (Registry.note === null) useBootNote("")
    }
    runtimeChecked = true
  }
  function useBootNote(text) {
    bootRecord = Model.parseNote(text)
    // (Not over a send or preview already started meanwhile: what's on
    // screen is then known better than the note.)
    if (lastPlanOn !== null || applyBusy || previewing) return
    screenShown = bootRecord ? bootRecord.shown : 0
    screenConfirmed = screenShown
  }
  onRuntimeDirChanged: writeNote()
  onRuntimeCheckedChanged: {
    tickSoon.restart()
    if (!settingsLoaded && settingsProblem !== "") takeOffLeftover()
  }
  // The note the instance before left (Model.parseNote), for the first look.
  property var bootRecord: null
  // What Locus last knew on screen (hyprsunset's reading, or what it set;
  // below 1000K its own level): kept while hyprsunset is down, so an "off"
  // set elsewhere is still known when it comes back. 0 for unknown.
  property int screenShown: 0
  // What a look last read or a send last had answered: while a send is out,
  // the screen shows this or the send's value.
  property int screenConfirmed: 0
  onScreenConfirmedChanged: writeNote()
  onApplySettledChanged: writeNote()
  onApplyBusyChanged: writeNote()
  onSendingTargetChanged: writeNote()
  property string noteWritten: ""

  // Kept current from the first look on (before it, the instance before's
  // note still stands: a second reload then reads it again).
  function writeNote() {
    if (lastPlanOn === null) return
    // While a send is out, the screen shows it or what was there before
    // (hyprsunset applies a change as it gets it): the send requested (on its
    // way, or waiting behind a look), not one queued behind it; the value
    // before it goes in `was`.
    var shown = applyBusy && sendingTarget > 0 ? sendingTarget : screenShown
    var text = Model.noteText({ shown: shown, mine: !externalHold, dim: dimmedByUs,
      preview: previewing && !externalHold, outside: previewOutside || 0, was: applySettled ? 0 : screenConfirmed })
    // (Registry too: a reload reads the file as well, written at once, but
    // without a runtime folder Registry is all there is.)
    Registry.note = text
    if (notePath === "" || text === noteWritten) return
    if (noteFailed) {
      noteFailed = false
      noteFile.path = ""
      noteFile.path = Qt.binding(function() { return root.notePath })
    }
    noteWritten = text
    noteFile.setText(text)
  }
  onScreenShownChanged: writeNote()
  onLastPlanOnChanged: writeNote()
  onPreviewOutsideChanged: writeNote()

  // Written at once (a tmpfs file of a few bytes), so a crash leaves it current.
  FileView {
    id: noteFile
    path: root.notePath
    preload: false
    blockWrites: true
    printErrors: false
    onSaved: root.noteRetries = 0
    onSaveFailed: root.noteSaveFailed()
  }
  // A failed write isn't taken for written: tried again a second after the
  // last failure, up to five tries of its own in a row (a moment's permission
  // change; Quickshell 0.3.2 reports a write that fails only at commit, a full
  // folder, as saved). Writes for a new screen (a fade's steps) don't use up
  // those tries. The FileView remembers the text it last tried, even when that
  // write failed, and silently skips the same text again: so after a failure
  // the next write of any kind (writeNote, not inside the FileView's signal)
  // points it at the file afresh first.
  property int noteRetries: 0
  property bool noteFailWarned: false
  property bool noteFailed: false
  function noteSaveFailed() {
    noteWritten = ""
    noteFailed = true
    if (!noteFailWarned) {
      noteFailWarned = true
      console.warn("locus: couldn't write " + notePath + "; trying again")
    }
    if (noteRetries < 5) noteRetry.restart()
  }
  Timer {
    id: noteRetry
    interval: 1000
    onTriggered: {
      root.noteRetries++
      root.writeNote()
    }
  }


  readonly property int minTemp: Model.MIN_TEMP
  readonly property int maxTemp: Model.MAX_TEMP
  // How long a preview shows (a test shortens it).
  property int previewMilliseconds: 10000
  readonly property string home: Quickshell.env("HOME")
  readonly property string settingsDirectory: home + "/.local/state/omarchy/settings"
  // The user's choices, safe to keep in dotfiles. Holds, the on/off switch and typed
  // coordinates go in the state file instead: they change by themselves or are
  // private, so they never reach the dotfiles, and a hold never rewrites this.
  readonly property string settingsPath: settingsDirectory + "/locus.json"
  readonly property string statePath: settingsDirectory + "/locus-state.json"

  // A city typed into the panel is looked up once (Open-Meteo's geocoding),
  // never in the background: "searching", "notfound" or "failed" while the
  // panel should say so, "" otherwise.
  property string lookupState: ""
  property string lookupQuery: ""
  signal lookupFinished(bool found)

  // The icon asks for the panel through here; Panel.qml answers.
  signal panelToggleRequested(var window)
  // How many panels are open (each monitor's bar has its own). The icon holds
  // the bar's hover peek open while one is; a preview ends when the last closes.
  property int openPanels: 0
  readonly property bool panelOpen: openPanels > 0
  function panelOpened(opened) {
    openPanels = Math.max(0, openPanels + (opened ? 1 : -1))
    if (openPanels === 0) endPreview()
  }

  property var settings: Model.normalizeSettings(null)
  property bool settingsLoaded: false
  // Each file as last read or written (parsed), whether it was read empty, and
  // its half as last saved, so a file is written only when its own half changed.
  property var settingsRaw: null
  property var stateRaw: null
  property bool settingsHalfLoaded: false
  property bool stateHalfLoaded: false
  property bool settingsHalfEmpty: false
  property bool stateHalfEmpty: false
  property string writtenSettingsJson: ""
  property string writtenStateJson: ""
  // Each file's text as last read or saved: to spot a change the file watcher
  // missed (refreshFromDisk), to tell our own write coming back from an
  // outside one, and to go back to after a failed save. The text handed to
  // the last save, until it lands.
  property string settingsDiskText: ""
  property string stateDiskText: ""
  property string settingsPendingText: ""
  property string statePendingText: ""
  // The text last read, good or not, so refreshFromDisk reads again only what's new.
  property string settingsSeenText: ""
  property string stateSeenText: ""
  // Each file's keys Locus doesn't know (a newer version's, a note), written back with it.
  property var settingsExtra: ({})
  property var stateExtra: ({})
  // What's wrong with each file ("" when fine), as Model.readHalf's code:
  // invalidJson, notObject, badValues (with the keys), or unreadable (the
  // file can't be opened). While a file has one, nothing is saved to it, so a
  // typo in a hand edit can't turn into the defaults on the next click.
  // Running, Locus keeps the settings it last read; at start-up, with nothing
  // good read yet, it does nothing until the file is fixed.
  property string settingsFileProblem: ""
  property string stateFileProblem: ""
  property var settingsFileKeys: []
  property var stateFileKeys: []
  // The last save of each file failed (read-only?): memory went back to the
  // file, and this says so until a save works.
  property bool settingsSaveProblem: false
  property bool stateSaveProblem: false
  // A file read empty while running: an editor saving in place empties it for
  // a moment, so look again before filling it from memory.
  property bool settingsEmptyPending: false
  property bool stateEmptyPending: false
  property bool reattaching: false
  // For the panel, the status command and the notification: "" when fine.
  // In the panel's language (i18n/en.json).
  readonly property string settingsProblem: {
    var files = []
    if (settingsFileProblem !== "") files.push(fileProblemText("locus.json", settingsFileProblem, settingsFileKeys))
    if (stateFileProblem !== "") files.push(fileProblemText("locus-state.json", stateFileProblem, stateFileKeys))
    if (files.length > 0)
      return strings.t(settingsLoaded ? "problem.notSaved" : "problem.waits").arg(files.join("; "))
    var saves = []
    if (settingsSaveProblem) saves.push(strings.t("problem.saveFailed").arg("locus.json"))
    if (stateSaveProblem) saves.push(strings.t("problem.saveFailed").arg("locus-state.json"))
    return saves.join("; ")
  }

  function fileProblemText(file, code, keys) {
    if (code === "invalidJson") return strings.t("problem.invalidJson").arg(file)
    if (code === "notObject") return strings.t("problem.notObject").arg(file)
    if (code === "badValues") return strings.t("problem.badValues").arg(file).arg(keys.join(", "))
    if (code === "misplaced") return strings.t("problem.misplaced").arg(file).arg(keys.join(", "))
    return strings.t("problem.unreadable").arg(file)
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  property bool directoryReady: false
  property bool settingsSecured: false

  property var weather: null
  property string zone: ""
  property var zoneLocation: null
  readonly property var location: Model.resolveLocation(settings, weather, zoneLocation)
  // Nothing happens to the screen until these have answered, or a restart at
  // night would briefly clear the tint while the location loads.
  property bool weatherChecked: false
  property bool zoneNameChecked: false
  property bool zoneTableChecked: false
  readonly property bool locationChecked: weatherChecked && zoneNameChecked && zoneTableChecked

  property var plan: ({ on: false, until: 0 })
  // What the status line says: Model.statusAt, worked out on each check.
  property var status: ({ kind: "off", at: 0 })
  // Bedtime has come tonight, so the slider and presets set the bedtime level.
  // Worked out on each check, since it depends on the clock.
  property bool bedtimeNow: false
  // The fades of the night under way or the next one, in minutes: with
  // twilight they change with the date.
  property int fadeInNow: 0
  property int fadeOutNow: 0
  property real sunrise: 0
  property real sunset: 0

  // What hyprsunset last reported; null while it is not answering.
  property var actualTemp: null
  // Tinting while the plan says off, so it can be seen. Clears by itself.
  property bool previewing: false

  property var lastPlanOn: null
  // The temperature tick() last sent, to spot the next ramp step.
  property var lastLevel: null
  // Something else set the temperature (usually Omarchy's Night Light toggle,
  // at 4000K or off), so ramp steps wait for the next change. The status line
  // says so, and Back to schedule (hold "clear") hands the screen back.
  property bool externalHold: false
  // What the panel says about it: whether the outside change turned the tint
  // off (anything from 6000K up reads as off, as Omarchy's toggle reads it).
  readonly property bool elsewhere: externalHold && actualTemp !== null
  readonly property bool elsewhereOff: elsewhere && actualTemp >= Model.FRESH_TEMP
  // When Locus takes over from an outside change by itself: the plan's next
  // real on/off flip (Model.planFlipAt), 0 for never. Worked out on each check.
  property real elsewhereUntil: 0
  onExternalHoldChanged: {
    elsewhereUntil = externalHold ? Model.planFlipAt(settings, location, Date.now()) : 0
    // The note says whose the screen is.
    writeNote()
  }
  // A preview started while something else held the screen: what to put back
  // when it ends, instead of Locus's own level.
  property var previewOutside: null
  // Whether the screen should be warm, as of the last look (want: the plan and
  // no paused app in front). lastPlanOn is the plan alone; only its changes
  // end an outside hold, a paused app coming or going doesn't.
  property var lastWant: null
  // Locus sent a gamma under 100 that it hasn't put back, for the teardown.
  property bool dimmedByUs: false
  // In the note: the next instance takes over Locus's dimming, and puts it
  // back if it's no longer wanted (a crash can't take it off).
  onDimmedByUsChanged: writeNote()
  // The last level Locus applied for itself (not a preview, not an outside
  // tint it gave back): what a stale outside hold is checked against.
  property int ownTarget: 0
  // The last send failed (no "ok"): the look after it shows the old value,
  // which is no hand, so it's sent again.
  property bool applyFailed: false
  // The previous look found hyprsunset not answering: a profile's value now is
  // hyprsunset's own start (0.4.0 applies the current profile before it opens
  // its socket), not a hand.
  property bool lastLookDown: false
  // A shader run that failed, not retried until the wanted step changes.
  property int shaderFailedStep: -2
  // While hyprsunset is down: no socket file at all (a fresh login). The
  // watch sees one appear (measured), and each check also asks, as a fallback.
  property bool sunsetSocketMissing: false
  // A freshly started hyprsunset (6000K) seen while Locus wants the screen
  // neutral: Omarchy's toggle may have just started it to set its own value,
  // so Locus waits a moment before clearing it.
  property real freshSeenAt: 0
  // A tint set elsewhere, taken over at a warm-up's start, that the warm-up
  // joins once it gets that warm (0 for none).
  property int joinAt: 0
  property int fadeFrom: 0
  property int fadeTarget: 0
  property real fadeStart: 0
  property real lastTickAt: 0
  property bool detectSucceeded: false
  property int applyTarget: 0
  // A preview's time is up; it ends at the next look's answer (endPreview).
  property bool previewEnding: false
  onPreviewingChanged: {
    if (!previewing) previewEnding = false
    // The note says a preview is on screen, at once: a crash during one left
    // its tint, read as set elsewhere.
    writeNote()
  }
  onActualTempChanged: if (actualTemp !== null) screenShown = actualTemp
  // The tint being sent is one set elsewhere, given back (a preview's end):
  // not noted as Locus's own.
  property bool applyOutside: false
  property bool applySettled: true
  property int applyAttempts: 0
  // Looks that timed out in a row (a hung hyprsunset). They count toward the
  // 1 s pace's 30-try limit but not toward re-sending a failed change, which
  // must still happen once hyprsunset answers (counted as tries, a
  // long hang stopped the re-send and Locus took its own old tint for a hand).
  property int timedOutLooks: 0
  property int queuedTarget: 0
  // The send in flight: its value, and whether it gives back a tint set
  // elsewhere (the teardown's look accepts it).
  property int sendingTarget: 0
  property bool sendingOutside: false
  // A look, a send or a gamma change in flight (see sunsetRequest).
  property bool probeBusy: false
  property bool applyBusy: false
  property bool gammaBusy: false

  // hyprsunset's own socket, the one hyprctl uses: one request per connection,
  // a reply without a newline ("ok", a value, or an error message), and the
  // connection left open for the client to close. About 0.1 ms a request,
  // against about 9 ms for a hyprctl process, and no process at all. hyprctl
  // is the fallback, request by request, if the socket fails or is silent.
  readonly property string sunsetSocketPath: {
    var runtime = Quickshell.env("XDG_RUNTIME_DIR") || ""
    var instance = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    return runtime !== "" && instance !== "" ? runtime + "/hypr/" + instance + "/.hyprsunset.sock" : ""
  }
  property var sunsetQueue: []
  property var sunsetCurrent: null
  // How many requests Locus has made of hyprsunset, ever (the test checks
  // none are made while it's down and not needed).
  property int sunsetRequests: 0
  // The request the hyprctl process is answering, so a late answer isn't taken
  // for the next request's.
  property var sunsetProcessFor: null
  // The last look found hyprsunset not running (no socket, or a stale one).
  // That's normal: Omarchy starts it on demand, and Locus only when it needs
  // a tint. While it's down and not needed, Locus stops looking and watches
  // its socket file instead (hyprsunset makes a new one when it starts): a
  // failed connection makes Quickshell log a warning, once a minute, all day.
  property bool sunsetDown: false
  property real lastStartAttempt: 0
  property bool shaderQueued: false
  // The step warm-shader.sh last applied, and the one it is applying now. -1
  // until a run has worked, so the first check clears a shader an earlier shell
  // left on the screen.
  property int shaderStep: -1
  property int shaderRunStep: 0
  // Failed runs taking the deep red off, retried (onExited).
  property int shaderOffRetries: 0
  // The step Locus wants on screen now (0 for none): none while something
  // else holds the screen.
  readonly property int shaderWanted: externalHold || !applyTarget ? 0 : Model.extraWarmStep(applyTarget)
  readonly property string shaderScript: String(Qt.resolvedUrl("warm-shader.sh")).replace(/^file:\/\//, "")
  // The teardown's take-off of the deep red (warm-shader.sh 0's steps, inline:
  // see Component.onDestruction). Only when the shader on screen is Locus's.
  // It holds the script's lock (on the runtime folder, which stays put across
  // an update) for all of it: the half-second wait, then the lock (waiting
  // out a run in progress, longer than that run's own 10 s deadline; not
  // taken, it does nothing), then the claim, then the shader. So a newer
  // instance that has claimed the screen, or whose run has put its deep red
  // on, is never undone by an older one's teardown. ($1, the script's path,
  // isn't used: `omarchy plugin remove` deletes it right after.)
  readonly property string shaderOffScript: '[ -n "$XDG_RUNTIME_DIR" ] || exit 0; d="$XDG_RUNTIME_DIR/locus"; '
    + '{ [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ]; } || exit 0; exec 9<"$d" || exit 0; sleep 0.5; '
    + 'flock -w 12 9 || exit 0; '
    + 'cf=$2; ci=$3; ' + claimCheck
    + 'cur=$(timeout 3 hyprctl getoption decoration:screen_shader -j | jq -r \'.str // ""\') || exit 0; '
    + 'case $cur in "$d"/*) ;; *) exit 0 ;; esac; '
    + 'f="$d/base"; case ${HYPRLAND_INSTANCE_SIGNATURE:-} in ""|*[!A-Za-z0-9_]*) ;; *) f="$d/base-$HYPRLAND_INSTANCE_SIGNATURE" ;; esac; '
    + 'rb() { [ -f "$1" ] && [ ! -L "$1" ] && [ -O "$1" ] && head -c 4096 -- "$1"; }; base=$(rb "$f" || rb "$d/base"); '
    + 'case $base in *"]]"*|*"]"|*$\'\\n\'*|*"/hyprsunset"*|*"/hyprpaper"*|*"/--batch"*|*"/instances"*) base="" ;; esac; '
    + 'timeout 3 hyprctl eval "hl.config({ decoration = { screen_shader = [[$base]] } })" >/dev/null'

  // Late-night dimming: the gamma last set (a whole percent), or null when not
  // known. Nothing else in Omarchy sets gamma, so it isn't read back on every
  // check; a restarted hyprsunset starts at 100, and a hyprsunset.conf switch
  // sets its own, so those reset it. Sent only when the wanted value changes.
  property var gammaSent: null
  property int gammaRunValue: 100
  property bool gammaQueued: false
  property var fadeGammaFrom: null

  // hyprsunset.conf's own switch times (Omarchy's goes neutral at 07:00), so a
  // change they make is put right promptly instead of taken for a hand.
  property var profiles: ({ minutes: [], values: [] })
  property real lastLookAt: 0
  property real profileGraceUntil: 0
  // When the next check is due, for the status command.
  property real nextCheckAt: 0

  // The app in front, and whether it's really fullscreen. Hyprland reports a
  // maximized window as fullscreen 1 and a real one with bit 2 set, so only bit
  // 2 counts, as in Omarchy's own bar.
  readonly property var frontWindow: ToplevelManager.activeToplevel
  // For tests/service.test.sh only (no Wayland toplevels offscreen): the app
  // in front, as a class name. Always null in the shell. Fullscreen always
  // comes from Hyprland (the test serves a stand-in Hyprland).
  property var frontForTests: null
  readonly property string frontApp: frontForTests !== null ? String(frontForTests)
    : frontWindow ? String(frontWindow.appId || "") : ""
  readonly property bool frontFullscreen: {
    var window = Hyprland.activeToplevel
    var ipc = window ? window.lastIpcObject : null
    return !!ipc && Model.realFullscreen(ipc.fullscreen)
  }
  readonly property bool pausedNow: settingsLoaded && Model.pausedFor(settings, frontApp, frontFullscreen)
  readonly property string frontLabel: Model.displayName(frontApp)
  readonly property bool frontAppPausable: Model.cleanAppName(frontApp) !== null
  readonly property bool frontAppListed: frontAppPausable
    && settings.pauseApps.some(function(app) { return Model.appMatches(app, frontApp) })

  // Counts as on through the first, barely tinted part of a ramp, and shows where
  // a fade is heading so the switch doesn't flicker.
  readonly property bool nightOn: fadeTimer.running
    ? fadeTarget < Model.FRESH_TEMP
    : actualTemp !== null && (actualTemp < Model.FRESH_TEMP || (plan.on && !externalHold && !pausedNow))
  // Locus on or off: the panel's switch. Off does nothing until turned on.
  // Not named "enabled": that would hide Item.enabled, which Omarchy's bar
  // code reads to decide whether something can be clicked.
  readonly property bool locusOn: settings.enabled
  readonly property string mode: settings.mode
  readonly property int temperature: settings.temperature
  readonly property string onTime: settings.onTime
  readonly property string offTime: settings.offTime
  readonly property bool ramp: settings.ramp
  readonly property bool autoLocation: settings.autoLocation
  readonly property int sunsetOffset: settings.sunsetOffset
  readonly property int fadeIn: settings.fadeIn
  readonly property int fadeOut: settings.fadeOut
  readonly property bool pauseFullscreen: settings.pauseFullscreen
  readonly property var pauseApps: settings.pauseApps
  readonly property bool holding: settings.override !== null
  // A hold with its own, milder temperature.
  readonly property bool movie: holding && settings.override.temperature !== undefined
  readonly property int movieTemp: Model.MOVIE_TEMP
  readonly property var presets: Model.PRESETS
  // The temperature the slider shows and steps from: Movie mode's own while it
  // lasts, the bedtime one once bedtime has come, else the saved one
  // (Model.shownTemperature).
  readonly property int activeTemperature: {
    // Worked out again at each check (bedtimeNow changes with the clock).
    var checked = bedtimeNow
    return Model.shownTemperature(settings, location, Date.now())
  }
  // The preset that temperature matches, or "".
  readonly property string preset: Model.presetName(activeTemperature)
  readonly property bool bedtime: settings.bedtime
  readonly property string bedtimeAt: settings.bedtimeAt
  readonly property int bedtimeTemperature: settings.bedtimeTemperature
  readonly property int weekendDelay: settings.weekendDelay
  readonly property bool dim: settings.dim
  readonly property string dimFrom: settings.dimFrom
  readonly property int dimPercent: settings.dimPercent
  readonly property bool twilight: settings.twilight
  // Twilight fades apply in Sun mode with a location.
  readonly property bool followsTwilight: twilight && mode === "sun" && location !== null
  // Following a schedule, rather than the switch alone.
  readonly property bool scheduled: locusOn && mode !== "always" && !(mode === "sun" && location === null)
  // "Off until morning" needs a schedule to know when morning is.
  readonly property bool canHoldUntilMorning: scheduled

  // (A moment later, for the reason onLocationChanged gives.)
  onPausedNowChanged: tickSoon.restart()

  // Omarchy's own Night Light indicator reads hyprsunset only at start and
  // after its own toggle, so while Locus drives the screen it showed the
  // wrong state (and a click then did the opposite of what it showed). Tell
  // it to look again once what it reads (under 6000K is on) has changed and
  // settled: in a warm-up that's when the tint crosses 6000K, not when the
  // plan turns on (then hyprsunset still reads 6500K). Two short commands a
  // night, none while nothing changes.
  readonly property bool omarchyReadsOn: actualTemp !== null && actualTemp < Model.FRESH_TEMP
  // Only for Locus's own changes: one it sent, or any while it's in charge
  // (Locus off, it ran one for every press of Omarchy's toggle, which
  // already refreshes its own).
  onOmarchyReadsOnChanged: if (sentChange || inCharge()) nightLightRefresh.restart()
  // True while apply() sets the value it's sending.
  property bool sentChange: false
  Timer {
    id: nightLightRefresh
    interval: 2500
    // Not for a change made elsewhere (Omarchy's toggle refreshes its own;
    // Locus off, it ran one for every press).
    onTriggered: if (root.actualTemp !== null && !root.externalHold) Quickshell.execDetached(["omarchy-shell", "-q", "nightlight", "refresh"])
  }
  onPanelOpenChanged: tick()

  // Applies a change and saves it. False when it wasn't made: before the files
  // have loaded, or when it belongs in a file with a problem. `automatic`
  // changes (a hold ending, a detected place) happen anyway, in memory, and
  // are saved to whichever file can take them.
  function updateSettings(patch, automatic) {
    // Saving before the file has loaded would replace it with the defaults.
    if (!settingsLoaded) {
      console.warn("locus: settings not loaded yet, ignoring change")
      return false
    }
    refreshFromDisk()
    if (!automatic && Model.patchBlocked(patch, { settings: settingsFileProblem !== "", state: stateFileProblem !== "" })) {
      console.warn("locus: not saved: " + settingsProblem)
      return false
    }
    var next = {}
    for (var key in settings) next[key] = settings[key]
    for (var changed in patch) next[changed] = patch[changed]
    settings = Model.normalizeSettings(next)
    saveHalves(false, false)
    tick()
    return true
  }

  // A change from one of the panel's steppers: in memory at once (shown, and
  // the schedule follows), saved once the steps stop (400 ms), when the panel
  // closes or before a switch, as the temperature's steps are. Saved per
  // step, a wheel over a row wrote locus.json once a notch. If
  // the file changes meanwhile, the save puts these keys on top of it.
  property var deferredPatch: null
  function updateSettingsSoon(patch) {
    if (!settingsLoaded) return false
    if (Model.patchBlocked(patch, { settings: settingsFileProblem !== "", state: stateFileProblem !== "" })) {
      console.warn("locus: not saved: " + settingsProblem)
      return false
    }
    var merged = {}
    for (var waiting in deferredPatch || {}) merged[waiting] = deferredPatch[waiting]
    var next = {}
    for (var key in settings) next[key] = settings[key]
    for (var changed in patch) {
      merged[changed] = patch[changed]
      next[changed] = patch[changed]
    }
    deferredPatch = merged
    settings = Model.normalizeSettings(next)
    deferredSave.restart()
    tick()
    return true
  }
  function saveDeferred() {
    deferredSave.stop()
    var patch = deferredPatch
    deferredPatch = null
    // Refused (the file broke meanwhile): the step goes too, back to what was
    // last read, not kept unsaved and shown.
    if (patch && !updateSettings(patch)) combineLoaded()
  }
  Timer {
    id: deferredSave
    interval: 400
    onTriggered: root.saveDeferred()
  }

  function halves() {
    return Model.splitSettings(settings, { settings: settingsExtra, state: stateExtra })
  }

  // Writes each file only when its half changed, or when forced: a file just
  // created empty, or the one-time split of the old single file. Never a file
  // with a problem.
  function saveHalves(forceSettings, forceState) {
    var parts = halves()
    var settingsJson = JSON.stringify(parts.settings)
    var stateJson = JSON.stringify(parts.state)
    if (settingsFileProblem === "" && (forceSettings || settingsJson !== writtenSettingsJson)) {
      writtenSettingsJson = settingsJson
      settingsRaw = parts.settings
      settingsPendingText = JSON.stringify(parts.settings, null, 2) + "\n"
      settingsFile.setText(settingsPendingText)
    }
    if (stateFileProblem === "" && (forceState || stateJson !== writtenStateJson)) {
      writtenStateJson = stateJson
      stateRaw = parts.state
      statePendingText = JSON.stringify(parts.state, null, 2) + "\n"
      stateFile.setText(statePendingText)
    }
  }

  // Reads both files again right before a change is saved, so a change the
  // file watcher missed is never saved over: once a symlinked file is replaced
  // or re-pointed, a watching FileView keeps reading the old target, even on
  // reload (the omarchy-plugin skill's platform facts). Anything new is read
  // in, and the change goes on top of it.
  function refreshFromDisk() {
    refreshHalf("settings")
    refreshHalf("state")
  }

  function refreshHalf(which) {
    var text = readNow(which === "settings" ? settingsPath : statePath)
    var known = which === "settings" ? settingsSeenText : stateSeenText
    // Locus's own save still landing, or the text before it: nothing new
    // (every quick second change used to log an unseen change and re-attach
    // the watcher).
    var pending = which === "settings" ? settingsPendingText : statePendingText
    var disk = which === "settings" ? settingsDiskText : stateDiskText
    if (text === "" || text === known || text === pending || text === disk) return
    console.log("locus: " + which + " file changed on disk unseen; reading it again before saving")
    loadHalf(which, text)
    reattach(which)
  }

  // A file's text now, read synchronously (diskCheck blocks on its read).
  function readNow(path) {
    diskCheck.path = path
    diskCheck.reload()
    return diskCheck.text()
  }

  // Points a watching FileView at its path afresh, after a change it missed.
  // Its load while re-attaching changes nothing: the text is what Locus has.
  function reattach(which) {
    reattaching = true
    var view = which === "settings" ? settingsFile : stateFile
    view.path = ""
    view.path = Qt.binding(function() { return root.directoryReady ? (which === "settings" ? root.settingsPath : root.statePath) : "" })
    reattaching = false
  }

  function setMode(value) {
    return updateSettings(Model.modePatch(settings, value))
  }

  // Whether Locus acts on the screen at all: while it's on, a hold of its own
  // is running, or a preview shows. Off, it leaves hyprsunset alone: no putting
  // back after a hyprsunset.conf switch or a fresh hyprsunset, no gamma.
  function inCharge() {
    return settings.enabled || settings.override !== null || previewing
  }

  // Locus on or off. Either way any hold ends, a tint set elsewhere included,
  // and the screen fades to match: off is the night light off, an explicit act
  // (Cody, 2026-11-25). Removing Locus is not, and leaves that tint alone.
  function setEnabled(on) {
    if (!settingsLoaded) return false
    return switchTo(Model.enablePatch(on))
  }

  // A hold from the panel or the command line: "off" or "on" for some minutes,
  // "morning" or "clear" (Model.holdPatch). False when it doesn't apply.
  function hold(kind, minutes) {
    if (!settingsLoaded) return false
    var patch = Model.holdPatch(settings, location, Date.now(), kind, minutes)
    if (!patch) return false
    return switchTo(patch)
  }

  // A hold for the command line: "ok", notApplicable when it doesn't apply
  // here, or "refused" when a settings file with a problem keeps it from
  // being saved.
  function holdReply(kind, minutes, notApplicable) {
    if (!Model.holdPatch(settings, location, Date.now(), kind, minutes)) return settingsLoaded ? notApplicable : "refused"
    return hold(kind, minutes) ? "ok" : "refused"
  }

  // Saves a change to Locus on/off or a hold, then fades to where it leaves the screen.
  function switchTo(patch) {
    if (!settingsLoaded) return false
    // A stepper's change still waiting is saved first.
    if (deferredPatch) saveDeferred()
    // A wheel or arrow-key step still waiting to be saved is saved first, as
    // a setting only: its preview would otherwise show after the switch.
    if (nudgedTemperature) {
      var nudged = nudgedTemperature
      nudgedTemperature = 0
      nudgeSave.stop()
      saveTemperature(nudged)
    }
    // Read the files first, so a problem found now refuses the switch before
    // anything on screen changes.
    refreshFromDisk()
    if (Model.patchBlocked(patch, { settings: settingsFileProblem !== "", state: stateFileProblem !== "" })) {
      console.warn("locus: not saved: " + settingsProblem)
      return false
    }
    // (Its save's own check can't step the screen before the fade below
    // starts: step() runs only from a look's answer, which comes later.)
    if (!updateSettings(patch)) return false
    // (Before the first look, this takes the screen over instead: an explicit act.)
    previewTimer.stop()
    previewing = false
    previewOutside = null
    lastPlanOn = plan.on
    lastWant = wantOn()
    // Also covers a switch that already matched the plan, like after the menu's toggle.
    var level = currentLevel()
    lastLevel = level
    externalHold = false
    fadeTo(level)
    return true
  }

  // Shows a temperature for a while (previewMilliseconds), then puts back what
  // was there. Showing what the schedule shows anyway (the slider's saved
  // value at night) needs no preview. Anything else always ends: at night at
  // rest it once didn't, and a previewed 2000K stayed until morning.
  // takeOver: Locus's own slider or presets while it's on (setTemperature):
  // no tint set elsewhere is given back at the end.
  function preview(kelvin, takeOver) {
    if (!settingsLoaded) return
    var clamped = Model.clampTemp(kelvin)
    fadeTimer.stop()
    // A look is under way before this preview's first send (below): the
    // latest value waits for it.
    if (previewLooking) {
      previewPending = clamped
      return
    }
    if (clamped === currentLevel() && !externalHold && previewOutside === null) {
      previewing = false
      previewTimer.stop()
    } else if (externalHold || (!previewing && takeOver !== true)) {
      // Look first, so what's given back at the end is what's on screen now:
      // over a tint set elsewhere, not what a look up to a minute ago saw
      // (a tint turned off since came back); and at any preview's
      // start, a change made since the last look (it ended at
      // neutral). A preview renewed after such a change gives back that
      // newer one. Another change during it is watched for.
      var heldBefore = externalHold
      previewing = true
      previewEnding = false
      previewTimer.restart()
      previewLooking = true
      previewPending = clamped
      sunsetRequest(["temperature"], function(reply) {
        root.previewLooking = false
        if (!root.previewing) return
        var text = String(reply).trim()
        var seen = /^[0-9]+$/.test(text) ? Number(text) : null
        // A look that only timed out (hyprsunset stalled, not down) says
        // nothing about the screen: the tint last seen is still the
        // one to give back. Read as neutral, the preview's end cleared it,
        // Locus off too.
        if (seen === null && text === "" && !root.sunsetDown) seen = root.actualTemp
        // Below 1000K hyprsunset reads 1000 for Locus's own deep red.
        if (seen !== null && root.applyTarget > 0 && seen === Model.hyprsunsetKelvin(root.applyTarget)) seen = root.applyTarget
        // Not Locus's: a tint held as set elsewhere, or one this look is the
        // first to see (not what Locus last knew on screen; both neutral is
        // no change).
        // (A hold seen by a check's look answered meanwhile counts too:
        // actualTemp is that tint then.)
        var foreign = heldBefore || root.externalHold || (seen !== null && seen !== root.actualTemp
          && !(seen >= Model.FRESH_TEMP && root.actualTemp !== null && root.actualTemp >= Model.FRESH_TEMP))
        // Give that back at the end. Neutral while Locus wants neutral (or
        // hyprsunset down): there's nothing to give back.
        var neutral = seen === null || (seen >= Model.FRESH_TEMP && root.currentLevel() >= Model.FRESH_TEMP)
        root.previewOutside = foreign && !neutral ? seen : null
        root.externalHold = false
        root.apply(root.previewPending, "preview")
      })
      return
    } else {
      previewing = true
      previewEnding = false
      previewTimer.restart()
    }
    apply(clamped, "preview")
  }

  // A preview's first look over a tint set elsewhere is under way, and the
  // value to show once it answers.
  property bool previewLooking: false
  property int previewPending: 0

  // The temperature showing now: the bedtime one once bedtime has come. In Movie
  // mode this also ends the milder temperature, keeping the hold's end.
  function setTemperature(kelvin) {
    var clamped = Model.clampTemp(kelvin)
    // Refused (a settings file with a problem): the slider's preview ends now,
    // so the screen doesn't keep a temperature that wasn't saved.
    if (!updateSettings(Model.temperaturePatch(settings, location, clamped, Date.now()))) {
      endPreview()
      return false
    }
    // Locus on: the slider and presets take over (Cody, 2026-11-25), so a tint
    // set elsewhere ends and Locus's own level follows the preview. Locus off:
    // over such a tint this is a preview that ends back at it.
    if (locusOn) {
      externalHold = false
      previewOutside = null
    }
    preview(clamped, locusOn)
    return true
  }

  // A step of the temperature from the wheel (the bar icon's, the
  // indicator's) or the panel's arrow keys: shown at once, saved once the
  // steps stop, as the slider's are. Saved per step, a held arrow key wrote
  // locus.json about 30 times a second. 0 when none is waiting.
  property int nudgedTemperature: 0
  // What the next step starts from: one still waiting, else what shows.
  readonly property int stepFromTemperature: nudgedTemperature || activeTemperature
  function nudgeTemperature(deltaKelvin) {
    if (!settingsLoaded) return
    nudgedTemperature = Model.clampTemp(stepFromTemperature + deltaKelvin)
    preview(nudgedTemperature)
    nudgeSave.restart()
  }
  // Saves a waiting step now (the panel closing, or the steps stopped).
  function saveNudge() {
    nudgeSave.stop()
    var kelvin = nudgedTemperature
    nudgedTemperature = 0
    if (kelvin) setTemperature(kelvin)
  }
  Timer {
    id: nudgeSave
    interval: 400
    onTriggered: root.saveNudge()
  }

  // Saves a temperature as a setting only, with no preview (a step still
  // waiting when Locus is switched on or off).
  function saveTemperature(kelvin) {
    return updateSettings(Model.temperaturePatch(settings, location, Model.clampTemp(kelvin), Date.now()))
  }

  // True when it's a preset's name.
  function setPreset(name) {
    var kelvin = Model.presetKelvin(name)
    if (kelvin === null) return false
    setTemperature(kelvin)
    return true
  }

  // Coordinates, a city to look up, or empty for the automatic location.
  // "ok" when saved, "searching" while a city is looked up (lookupFinished
  // follows), "invalid" when it can't be either, "refused" when a settings
  // file with a problem keeps it from being saved (the panel says why).
  function setLocation(text) {
    var request = Model.locationRequest(text)
    if (!request) return "invalid"
    if (request.kind !== "city") {
      stopLookup()
      lookupState = ""
      var saved = request.kind === "clear" ? updateSettings({ latitude: null, longitude: null, placeName: "" })
        : updateSettings({ latitude: request.latitude, longitude: request.longitude, placeName: "" })
      if (!saved) lookupState = "refused"
      return saved ? "ok" : "refused"
    }
    // The same city already being looked up (Enter pressed again, or held):
    // left to answer, not asked again.
    if (geocodeRun && lookupState === "searching" && lookupQuery === request.query) return "searching"
    stopLookup()
    // A place the files can't take now isn't looked up at all.
    refreshFromDisk()
    if (!settingsLoaded || Model.patchBlocked({ latitude: 0, longitude: 0, placeName: "" },
        { settings: settingsFileProblem !== "", state: stateFileProblem !== "" })) {
      lookupState = "refused"
      return "refused"
    }
    lookupQuery = request.query
    lookupState = "searching"
    // curl reads no config file of the user's (-q, first: a ~/.curlrc could add
    // redirects or a proxy), only https, no redirects. The name goes in on
    // stdin, never in the command line (which other accounts can read), and
    // as text (name@- reads it, whatever it starts with); stdin is closed once
    // it's written.
    var query = request.query
    var run = geocodeProcessComponent.createObject(root, {
      command: ["curl", "-q", "-fsS", "--proto", "=https", "--proto-redir", "=https", "--max-redirs", "0",
        "--max-time", "6", "--max-filesize", "65536", "--get", "--data-urlencode", "name@-",
        "--data", "count=1", "--data", "language=en", "--data", "format=json",
        "https://geocoding-api.open-meteo.com/v1/search"],
      stdinEnabled: true })
    if (!run) {
      lookupState = "failed"
      return "searching"
    }
    run.started.connect(function() {
      run.write(query)
      run.stdinEnabled = false
    })
    run.stdout.streamFinished.connect(function() {
      if (root.geocodeRun === run) {
        root.geocodeRun = null
        root.handleGeocode(run.stdout.text)
      }
      run.destroy()
    })
    geocodeRun = run
    run.running = true
    return "searching"
  }

  // The city lookup under way (a process made for it), or null. Each lookup has
  // its own, so a stopped one's answer, empty or not, is never taken for the
  // next one's.
  property var geocodeRun: null
  function stopLookup() {
    var run = geocodeRun
    geocodeRun = null
    if (run) run.running = false
  }

  // Empty means the request failed (offline, or an error from the service).
  function handleGeocode(text) {
    if (lookupState !== "searching") return
    if (String(text).trim() === "") {
      lookupState = "failed"
      lookupFinished(false)
      return
    }
    var place = Model.geocodeResult(text)
    if (!place) {
      lookupState = "notfound"
      lookupFinished(false)
      return
    }
    lookupState = ""
    // Found, but a problem since keeps it from being saved: said, and the
    // field stays open, rather than closing as if it had worked.
    if (!updateSettings({ latitude: place.latitude, longitude: place.longitude, placeName: place.name })) {
      lookupState = "refused"
      lookupFinished(false)
      return
    }
    lookupFinished(true)
  }

  function setRamp(enabled) {
    return updateSettings({ ramp: enabled })
  }

  // Turning it off forgets the detected place along with the lookups.
  function setAutoLocation(enabled) {
    if (enabled) {
      if (!updateSettings({ autoLocation: true })) return false
      detectLocation(true)
      return true
    }
    return updateSettings({ autoLocation: false, detected: null })
  }

  // `force`: after a long sleep, or detection just turned on. Otherwise not
  // within three hours of the last lookup that answered: every plugin reload
  // (any plugin installed, updated or touched) starts a new instance, and
  // each sent the IP lookup again.
  function detectLocation(force) {
    // Typed coordinates always win, so a lookup would be thrown away.
    if (!settingsLoaded || !settings.autoLocation || settings.latitude !== null || detectProcess.running) return
    if (force !== true && Registry.detectedAt && Math.abs(Date.now() - Registry.detectedAt) < 10800000) {
      detectSucceeded = true
      return
    }
    detectProcess.running = true
  }

  // A failed lookup keeps the last place, so this works offline.
  function handleDetected(text) {
    var place = Model.weatherLocation(text)
    detectSucceeded = place !== null
    if (place !== null) Registry.detectedAt = Date.now()
    if (settings.autoLocation && Model.movedFar(settings.detected, place))
      updateSettings({ detected: place }, true)
  }

  function setTime(key, text) {
    var patch = {}
    patch[key] = text
    return updateSettings(patch)
  }

  // onTime, offTime or bedtimeAt.
  // The panel's steppers (a row's wheel, its - and + buttons) go through
  // updateSettingsSoon: shown at once, saved once they stop.
  function stepTime(key, deltaMinutes) {
    var patch = {}
    patch[key] = Model.stepTime(settings[key], deltaMinutes)
    updateSettingsSoon(patch)
  }

  function setBedtime(enabled) {
    return updateSettings({ bedtime: enabled === true })
  }

  function setBedtimeTemperature(kelvin) {
    return updateSettings({ bedtimeTemperature: Model.clampTemp(kelvin) })
  }

  function stepBedtimeTemperature(deltaKelvin) {
    updateSettingsSoon({ bedtimeTemperature: Model.clampTemp(bedtimeTemperature + deltaKelvin) })
  }

  // How much later bedtime is when the night starts on a Friday or Saturday.
  function setWeekendDelay(minutes) {
    return updateSettings({ weekendDelay: Number(minutes) })
  }

  function stepWeekendDelay(deltaMinutes) {
    updateSettingsSoon({ weekendDelay: weekendDelay + deltaMinutes })
  }

  function setTwilight(enabled) {
    return updateSettings({ twilight: enabled === true })
  }

  function setDim(enabled) {
    return updateSettings({ dim: enabled === true })
  }

  // How bright the screen gets at its dimmest, 50 to 100 percent.
  function setDimPercent(percent) {
    return updateSettings({ dimPercent: Number(percent) })
  }

  function stepDimPercent(delta) {
    updateSettingsSoon({ dimPercent: dimPercent + delta })
  }

  // Minutes before sunset that Sun mode turns on; negative is after it.
  function setSunsetOffset(minutes) {
    return updateSettings({ sunsetOffset: Number(minutes) })
  }

  function stepSunsetOffset(deltaMinutes) {
    updateSettingsSoon({ sunsetOffset: sunsetOffset + deltaMinutes })
  }

  // Warm-up and clear-down lengths in minutes; 0 switches at once.
  function setFades(inMinutes, outMinutes) {
    return updateSettings({ fadeIn: Number(inMinutes), fadeOut: Number(outMinutes) })
  }

  function stepFade(key, deltaMinutes) {
    var patch = {}
    patch[key] = (key === "fadeIn" ? fadeIn : fadeOut) + deltaMinutes
    updateSettingsSoon(patch)
  }

  function setPauseFullscreen(enabled) {
    return updateSettings({ pauseFullscreen: enabled === true })
  }

  // True when saved; false for a name that can't be a window class.
  // True when saved. Adding to a full list (Model.PAUSE_APPS_MAX) saves
  // nothing and is false too: see pauseListFull.
  function setPausedApp(appClass, enabled) {
    if (Model.cleanAppName(appClass) === null) return false
    if (enabled && pauseListFull(appClass)) return false
    return updateSettings({ pauseApps: Model.withPausedApp(settings, appClass, enabled) })
  }
  function pauseListFull(appClass) {
    var name = Model.cleanAppName(appClass)
    return name !== null && Model.withPausedApp(settings, name, true).indexOf(name) === -1
  }

  function toggleFrontApp() {
    if (frontAppPausable) setPausedApp(frontApp, !frontAppListed)
  }

  // Whether the screen should be warm now: the schedule (or a hold) says on,
  // and no paused app is in front.
  function wantOn() {
    return plan.on && !pausedNow
  }

  // A preview's end looks first, like every other send (rule 1): a change
  // made during the preview is then seen and kept, even with no look in
  // between (the command line's preview, the panel closed). The look
  // under way, or the one after a send, does it if one is busy.
  function endPreview() {
    if (!previewing || previewEnding) return
    previewTimer.stop()
    previewEnding = true
    if (!probeBusy && !applyBusy && !queuedTarget) startProbe()
  }

  // The look at a preview's end has answered (handleProbe).
  function finishPreview() {
    previewEnding = false
    if (!previewing) return
    previewing = false
    lastLevel = currentLevel()
    // Something else changed the screen during the preview: leave that.
    if (externalHold) {
      previewOutside = null
      return
    }
    // Started over a tint set elsewhere: put that back, and keep leaving it alone.
    if (previewOutside !== null) {
      var outside = previewOutside
      previewOutside = null
      apply(outside, "outside")
      externalHold = true
      return
    }
    apply(lastLevel)
  }

  // For the panel's 24-hour view: where it starts, and what the schedule does
  // across it (Model.daySamples). Worked out only while the panel is open.
  function dayView(nowMs, stepMs, count) {
    var from = Model.viewStart(nowMs)
    var key = JSON.stringify([from, stepMs, count, settings, location])
    if (dayViewCache && dayViewCache.key === key) return dayViewCache.view
    var view = { from: from, stepMs: stepMs, samples: Model.daySamples(settings, location, from, stepMs, count) }
    dayViewCache = { key: key, view: view }
    return view
  }
  // The last view and what it was worked out from, so reopening the panel on
  // an unchanged day doesn't redo it.
  property var dayViewCache: null

  function viewPaint(sample) { return Model.viewPaint(sample, settings.temperature) }

  function currentLevel() {
    return Model.kelvinAt(settings, location, Date.now(), pausedNow)
  }

  // A couple of seconds rather than a jump (below 1000K, where the shader
  // does the rest, in a few coarse steps). Needs a temperature to start from, so
  // a hyprsunset that isn't answering is just told where to end up.
  function fadeTo(kelvin) {
    fadeTimer.stop()
    if (actualTemp === null || actualTemp === kelvin) {
      apply(kelvin)
      return
    }
    fadeFrom = actualTemp
    fadeTarget = kelvin
    fadeStart = Date.now()
    fadeGammaFrom = gammaSent
    fadeTimer.start()
  }

  function fadeStep() {
    var progress = (Date.now() - fadeStart) / Model.FADE_MS
    // A clock that jumped back would stretch the fade by the jump: finish it.
    if (progress < 0) progress = 1
    if (progress >= 1) fadeTimer.stop()
    // Near the end several 100 ms steps round to the same value: send it once.
    // Below 1000K hyprsunset is told 1000 whatever the step, so there a step
    // goes only when the shader moves three of its ten steps, and at the end:
    // into or out of deep red a fade sent the same 1000 about 11 times and
    // ran the shader script, a Hyprland eval each, about 9;
    // holding the shader to the end instead was a 2 s pause and a snap. Three or four runs now.
    var kelvin = Model.mixKelvin(fadeFrom, fadeTarget, progress)
    if (kelvin !== applyTarget && (progress >= 1 || Model.hyprsunsetKelvin(kelvin) !== Model.hyprsunsetKelvin(applyTarget)
        || Math.abs(Model.extraWarmStep(kelvin) - Model.extraWarmStep(applyTarget)) >= 3)) apply(kelvin)
    syncGamma()
  }

  // Full brightness while something else holds the temperature; during the
  // switch's two-second fade, part way from where it was.
  function wantedGamma() {
    if (externalHold) return Model.FULL_GAMMA
    var target = Model.gammaAt(settings, location, Date.now(), pausedNow)
    if (fadeTimer.running && fadeGammaFrom !== null) {
      var progress = Math.min(1, (Date.now() - fadeStart) / Model.FADE_MS)
      return Math.round(fadeGammaFrom + (target - fadeGammaFrom) * progress)
    }
    return target
  }

  function syncGamma() {
    // A hyprsunset that isn't running has nothing to set, and starts at 100.
    if (actualTemp === null) return
    // Off, Locus doesn't touch a gamma it didn't set (a hyprsunset.conf
    // profile's), but still puts back its own dimming as it turns off.
    if (!inCharge() && !dimmedByUs) return
    var want = wantedGamma()
    // Full brightness Locus never changed: nothing to send (it used to send
    // 100 at every start, over another tool's dimming).
    if (want === Model.FULL_GAMMA && gammaSent === null && !dimmedByUs) return
    if (want === gammaSent) return
    if (gammaBusy) {
      gammaQueued = true
      return
    }
    gammaBusy = true
    gammaRunValue = want
    sunsetRequest(["gamma", String(want)], function(reply) {
      root.gammaBusy = false
      // A failed change is tried again at the next check.
      root.gammaSent = reply === "ok" ? root.gammaRunValue : null
      if (reply === "ok") root.dimmedByUs = root.gammaRunValue !== Model.FULL_GAMMA
      if (!root.gammaQueued) return
      root.gammaQueued = false
      root.syncGamma()
    })
  }

  // Sends one request to hyprsunset (args as for `hyprctl hyprsunset`, like
  // ["temperature", "3000"]), one at a time in order; done(reply) gets the
  // reply trimmed, or hyprctl's error text if nothing answered.
  function sunsetRequest(args, done) {
    sunsetRequests++
    sunsetQueue.push({ args: args, done: done, viaHyprctl: false })
    // Later, so a request made from a reply's callback starts on a fresh
    // connection (on a timer of this instance's own: a call left pending at
    // a reload would run on the destroyed instance).
    if (!sunsetCurrent) sunsetSoon.restart()
  }
  Timer {
    id: sunsetSoon
    interval: 0
    onTriggered: root.sunsetNext()
  }

  function sunsetNext() {
    if (sunsetCurrent || sunsetQueue.length === 0) return
    sunsetCurrent = sunsetQueue.shift()
    if (sunsetSocketPath === "") {
      sunsetFallback()
      return
    }
    sunsetTimeout.restart()
    sunsetSocket.connected = true
  }

  function sunsetStarted() {
    if (!sunsetDown) return
    sunsetDown = false
    console.log("locus: hyprsunset started; looking")
    tick()
  }

  function sunsetSocketReady() {
    sunsetDown = false
    if (!sunsetCurrent || sunsetCurrent.viaHyprctl) return
    sunsetSocket.write(sunsetCurrent.args.join(" "))
    sunsetSocket.flush()
  }

  function sunsetFinish(reply) {
    sunsetTimeout.stop()
    sunsetWatchdog.stop()
    var current = sunsetCurrent
    sunsetCurrent = null
    if (sunsetSocket.connected) sunsetSocket.connected = false
    if (current) current.done(String(reply).trim())
    if (!sunsetCurrent) sunsetSoon.restart()
  }

  // No socket, an error, or no answer in time: the same request through hyprctl.
  function sunsetFallback() {
    sunsetTimeout.stop()
    if (sunsetSocket.connected) sunsetSocket.connected = false
    if (!sunsetCurrent || sunsetCurrent.viaHyprctl) return
    sunsetCurrent.viaHyprctl = true
    // hyprctl waits forever on a socket that accepts and never answers (a hung
    // hyprsunset), and one request that never finished stopped every later
    // look and send. So: a 3 s limit, a watchdog in case the process never
    // even starts, and an answer that comes after giving up is dropped.
    sunsetProcessFor = sunsetCurrent
    sunsetProcess.command = ["timeout", "3", "hyprctl", "hyprsunset"].concat(sunsetCurrent.args)
    sunsetProcess.running = true
    sunsetWatchdog.restart()
  }

  function sunsetGiveUp() {
    if (!sunsetProcessFor || sunsetCurrent !== sunsetProcessFor) return
    console.warn("locus: hyprctl hyprsunset didn't answer; giving up on that request")
    sunsetProcessFor = null
    sunsetProcess.running = false
    sunsetFinish("")
  }

  function startProbe() {
    probeBusy = true
    sunsetRequest(["temperature"], function(reply) {
      root.probeBusy = false
      root.handleProbe(reply)
    })
  }

  function tick() {
    if (!settingsLoaded || !locationChecked || !runtimeChecked) return
    var now = Date.now()
    if (!registryGiven && !registryWarned) {
      registryWarned = true
      console.warn("locus: Omarchy didn't hand over its plugin registry view; disabling or removing Locus won't clear the screen")
    }
    if (settings.override && now >= settings.override.until) {
      // An automatic change: applied in memory even when a file can't be saved.
      // If it isn't (not loaded yet), carry on rather than retry every check.
      if (updateSettings(Model.holdEndPatch(settings.override, settings, location), true)) return
    }

    // Asleep for a while, so this may be somewhere new: the IP lookup and the
    // time zone. The zone also when the clock's offset changed (the shell's
    // JavaScript follows a new zone at once; a same-offset move waits for a
    // sleep).
    var offset = new Date(now).getTimezoneOffset()
    var slept = lastTickAt && now - lastTickAt > 300000
    if (slept) detectLocation(true)
    if (slept || offset !== zoneOffset) readZone()
    zoneOffset = offset
    lastTickAt = now

    // The next of each, so the panel agrees with "on until" after today's has passed.
    if (location) {
      var today = Model.sunTimes(now, location.latitude, location.longitude)
      var tomorrow = Model.sunTimes(now + 86400000, location.latitude, location.longitude)
      sunrise = now < today.sunrise ? today.sunrise : tomorrow.sunrise
      sunset = now < today.sunset ? today.sunset : tomorrow.sunset
    } else {
      sunrise = 0
      sunset = 0
    }
    plan = Model.desiredState(settings, location, now)
    status = Model.statusAt(settings, location, now)
    elsewhereUntil = externalHold ? Model.planFlipAt(settings, location, now) : 0
    bedtimeNow = Model.bedtimeReached(settings, location, now)
    var lengths = Model.fadeLengths(settings, location, now)
    fadeInNow = Math.round(lengths.inMs / 60000)
    fadeOutNow = Math.round(lengths.outMs / 60000)
    // Look first; step() decides what to send once hyprsunset has answered. A
    // look already under way, or the one that follows a send, does the same.
    // While hyprsunset is down and not needed, the socket watch below wakes us.
    var idleDown = sunsetDown && currentLevel() === Model.OFF_TEMP && !previewing && !applyBusy
    // Idle while hyprsunset is down, the plan still flips: step()'s
    // bookkeeping follows here (nothing on screen to change), as a look's
    // would. Left behind, the next look acted on a flip long past and undid
    // whatever had started hyprsunset (Omarchy's toggle's 4000K).
    if (idleDown && lastPlanOn !== null) {
      if (lastPlanOn !== plan.on) externalHold = false
      lastPlanOn = plan.on
      lastWant = wantOn()
      lastLevel = Model.OFF_TEMP
    }
    if (!probeBusy && !applyBusy && !idleDown) startProbe()
    else if (idleDown && sunsetSocketMissing) sunsetWatch.reload()
    syncShader()
    scheduleNext(now)
  }

  // What to send, now that hyprsunset's reading is known.
  function step() {
    if (applyBusy || queuedTarget) return
    var level = currentLevel()
    var planOn = plan.on
    var want = wantOn()
    if (lastPlanOn === null) {
      // The first look after a start or a reload: whose is what's on screen,
      // from the note the instance before kept (Model.firstLook). Locus's own
      // is taken over; anything set elsewhere is left alone.
      var record = bootRecord
      // Locus's own level from the start, even when it sends nothing now: an
      // outside hold ends only when the screen comes back to it. (Left at 0,
      // any neutral reading ended "turned off elsewhere" at the second look,
      // and the night came back.)
      ownTarget = level
      // hyprsunset reset itself since the note (exactly 6000K): its gamma is
      // back at 100 too. Otherwise Locus's own dimming may still be on
      // screen: whatever is wanted is sent once (syncGamma below), so it isn't
      // left dim with Locus off or the night over.
      if (actualTemp === Model.FRESH_TEMP && !(record && Model.hyprsunsetKelvin(record.shown) === Model.FRESH_TEMP)) {
        gammaSent = Model.FULL_GAMMA
        dimmedByUs = false
      } else if (record && record.dim && gammaSent === null) {
        dimmedByUs = true
      }
      var first = previewing ? { own: true, giveBack: 0 }
        : Model.firstLook(actualTemp, record, level, want, Model.currentProfileValue(profiles, Date.now()))
      externalHold = !first.own
      lastWant = want
      lastLevel = level
      lastPlanOn = planOn
      if (first.giveBack > 0) {
        // A preview over a tint set elsewhere was showing: that comes back.
        apply(first.giveBack, "outside")
        externalHold = true
      } else if (first.own && !previewing) {
        // No fade the first time, or a restart at night would sweep up from nothing.
        if (inCharge()) apply(level)
        // Off, Locus still takes its own leftover tint away (a preview a crash
        // stranded, a switch-off fade cut short).
        else if (actualTemp !== null && actualTemp < Model.FRESH_TEMP) apply(Model.OFF_TEMP)
      }
    } else if (lastPlanOn !== planOn) {
      // The schedule's own change, or a hold's: it ends an outside hold. A
      // warm-up starting under a warmer tint set elsewhere (Omarchy's toggle
      // at 4000K in the day) takes that tint over where it is, and the
      // warm-up joins it once it gets that warm: clearing it to warm up again
      // from neutral left the screen cooler than chosen for half an hour.
      // Only when the night itself is at least that warm: one cooler than
      // the tint never reaches it, and the tint stayed all night as Locus's.
      var join = externalHold && planOn && want && !previewing && actualTemp !== null
        && actualTemp < Model.FRESH_TEMP && Model.hyprsunsetKelvin(level) > actualTemp
        && Model.hyprsunsetKelvin(Model.targetKelvin(settings, location, Date.now())) <= actualTemp
      lastPlanOn = planOn
      lastWant = want
      externalHold = false
      previewTimer.stop()
      previewing = false
      previewOutside = null
      if (join) {
        joinAt = actualTemp
        lastLevel = actualTemp
        ownTarget = actualTemp
        applyTarget = actualTemp
      } else {
        lastLevel = level
        fadeTo(level)
      }
    } else if (lastWant !== want) {
      // A paused app came or went: follow it, unless something else holds the
      // screen (pausing used to end that hold, and leaving the app re-tinted).
      lastWant = want
      if (!externalHold && !previewing) {
        lastLevel = level
        fadeTo(level)
      }
    } else if (!externalHold && !previewing && !fadeTimer.running) {
      // A fade's next step goes straight on; a bigger jump, like waking up in the
      // middle of a fade or changing a setting during one, fades over 2 seconds.
      // (Model.nextSend: the node tests' day simulations use the same call.)
      // Joining a tint taken over at the warm-up's start: nothing is sent
      // while the warm-up is still cooler than it.
      var joining = joinAt > 0 && Model.hyprsunsetKelvin(level) > joinAt
      if (!joining) {
        joinAt = 0
        var send = Model.nextSend(lastLevel, level, settings, location, Date.now())
        if (send !== null) {
          lastLevel = level
          if (send === "fade") fadeTo(level)
          else apply(level)
        }
      }
    }
    syncGamma()
    // Deep red comes off with an outside hold, at once rather than at the next check.
    syncShader()
  }

  // Sleep until the next thing is due, and never longer than a minute, so a
  // change made elsewhere (Omarchy's key, a restarted hyprsunset) is still seen.
  function scheduleNext(now) {
    var due = Model.nextDueAt(settings, location, now, profiles.minutes)
    var wait = due === null ? Model.CHECK_MS : due - now + 250
    wait = Math.min(wait, panelOpen ? 5000 : Model.CHECK_MS)
    if (!applySettled && applyAttempts + timedOutLooks < 30) wait = 1000
    checkTimer.interval = Math.max(1000, Math.round(wait))
    checkTimer.restart()
    nextCheckAt = now + checkTimer.interval
  }

  // While hyprsunset is starting or hasn't taken a change, look again every second.
  function checkSoon() {
    if (checkTimer.interval <= 1000 && checkTimer.running) return
    checkTimer.interval = 1000
    checkTimer.restart()
    nextCheckAt = Date.now() + 1000
  }

  // `kind`: "preview" (a temperature shown for a while) or "outside" (giving
  // back a tint set elsewhere); otherwise Locus's own level (ownTarget).
  function apply(kelvin, kind) {
    // Anything Locus sends ends a warm-up's joining of a tint it took over.
    joinAt = 0
    if (kind !== "preview" && kind !== "outside") ownTarget = kelvin
    applyTarget = kelvin
    applyOutside = kind === "outside"
    applySettled = false
    applyAttempts = 0
    sentChange = true
    if (actualTemp !== null || kelvin < Model.FRESH_TEMP) actualTemp = kelvin
    sentChange = false
    runApply()
  }

  function runApply() {
    if (applyBusy) {
      queuedTarget = applyTarget
      return
    }
    // Even 6500K tints the screen, so off also restores the identity matrix.
    var target = Number(applyTarget)
    var outside = applyOutside
    sendingTarget = target
    sendingOutside = outside
    applyBusy = true
    sunsetRequest(["temperature", String(Model.hyprsunsetKelvin(target))], function(reply) {
      // (Not when hyprsunset was down: the next reading isn't the old value
      // then, and taking it for one overwrote Omarchy's toggle starting it.)
      root.applyFailed = reply !== "ok" && !root.sunsetDown
      if (reply === "ok") root.screenConfirmed = target
      // A neutral tint given back is identity too, not a faint 6000K.
      if ((target === Model.OFF_TEMP || (outside && target >= Model.FRESH_TEMP)) && reply === "ok") root.sunsetRequest(["identity"], root.applyDone)
      else root.applyDone()
    })
    syncShader()
  }

  // After a send: the next one if another came in meanwhile, else a look to
  // confirm it took.
  function applyDone() {
    applyBusy = false
    if (queuedTarget) {
      queuedTarget = 0
      runApply()
      return
    }
    if (!probeBusy) startProbe()
  }

  // The part below hyprsunset's 1000K. The script runs only when the step
  // changes (taking it off, including when something else set the temperature,
  // is one run), after a config reload drops the shader (shaderStep goes back
  // to -1), and once at start to clear a leftover. Not on every check: a run
  // costs about 80 ms and a dozen processes.
  function syncShader() {
    // Not before the first look has decided: at a reload the deep red the
    // instance before left is still Locus's, and taking it off first would
    // blink it.
    if (lastPlanOn === null) return
    // Nothing applied yet: only the start-up clear of a leftover (step -1 to 0).
    if (!applyTarget && shaderStep !== -1) return
    // Queued even at 0: the run in progress may be putting the shader on.
    if (shaderProcess.running) {
      shaderQueued = true
      return
    }
    var step = shaderWanted
    // Only when it changes: a config reload (which drops the shader) sets
    // shaderStep back to -1 (see the configreloaded event below).
    if (step === shaderStep || step === shaderFailedStep) return
    shaderRunStep = step
    // Through bash, not by its exec bit: a copy that lost the bit (not a git
    // clone) failed to start at every check, all day.
    shaderProcess.command = ["timeout", "10", "bash", shaderScript, String(step)]
    shaderProcess.running = true
  }

  function handleProbe(text) {
    var trimmed = String(text).trim()
    var reported = /^[0-9]+$/.test(trimmed) ? Number(trimmed) : null
    if (applyBusy || queuedTarget) return

    var now = Date.now()
    var profileSwitched = Model.profileSwitchBetween(profiles.minutes, lastLookAt, now)
    lastLookAt = now
    // hyprsunset can carry out its own switch up to a minute late, so for two
    // minutes a reading one of its profiles would leave counts as that switch.
    // A switch also sets the profile's gamma.
    if (profileSwitched) {
      profileGraceUntil = now + 120000
      gammaSent = null
    }

    // A look that only timed out (a hung hyprsunset, still running: no
    // socket error, and hyprctl gave up without a word) says nothing about the
    // screen. Nothing is changed and nothing launched: what Locus last knew
    // stands, and the next look that answers decides (a hold that ended, a
    // send that failed, a preview's end). Read as "down", it once left
    // Locus's tint on for good with the status saying "Off", and
    // forgot its dimming.
    if (reported === null && trimmed === "" && !sunsetDown) {
      // Counted for the 1 s pace, so a long hang falls back to the usual
      // pace after 30 (a look a second and a hyprctl every 5 s, for
      // as long as it hung); not as a re-send try.
      timedOutLooks++
      return
    }
    timedOutLooks = 0

    if (reported === null) {
      actualTemp = null
      // Not running (the socket said so, or hyprctl couldn't connect): it
      // starts again at full brightness.
      gammaSent = Model.FULL_GAMMA
      dimmedByUs = false
      freshSeenAt = 0
      lastLookDown = true
      // A preview ending while hyprsunset is down: nothing of it is on screen,
      // nor a tint to give back.
      if (previewEnding) {
        previewOutside = null
        previewing = false
      }
      if (currentLevel() !== Model.OFF_TEMP || previewing) {
        // Not running, and needed. Starting it only when needed keeps days free
        // of it. Every 10 s and a look a second while it starts; if it still
        // isn't up after 30 tries, every 5 minutes at the usual pace (rule 2),
        // not all night.
        var gap = applyAttempts > 30 ? 300000 : 10000
        if (Math.abs(now - lastStartAttempt) > gap) {
          lastStartAttempt = now
          Quickshell.execDetached(["uwsm-app", "--", "hyprsunset"])
        }
        applySettled = false
        applyTarget = previewing ? applyTarget : currentLevel()
        applyAttempts++
        if (applyAttempts % 5 === 0 && applyAttempts <= 30) runApply()
        if (applyAttempts <= 30) checkSoon()
      } else {
        // Off and not needed: nothing to send, but remember where things stand
        // so the next scheduled change fades instead of jumping. If this was
        // the first look, it's also the first look's bookkeeping (it skips
        // step()): Locus's own level (a hold never ended after such a start).
        if (lastPlanOn === null) ownTarget = Model.OFF_TEMP
        applySettled = true
        lastPlanOn = plan.on
        lastWant = wantOn()
        lastLevel = Model.OFF_TEMP
      }
      return
    }

    // hyprsunset says 1000 for anything warmer, which the shader handles.
    // Not before anything was applied: at a start applyTarget is 0, and its
    // 1000 made Locus's own deep red read as "set elsewhere to 0K".
    if (applyTarget > 0 && reported === Model.hyprsunsetKelvin(applyTarget)) reported = applyTarget
    // Whether the screen was turned off elsewhere (neutral, held), before this
    // reading: screenShown keeps the last value through hyprsunset going down.
    var wasHeldOff = externalHold && screenShown >= Model.FRESH_TEMP
    // What the screen showed before this look, for a failed send's re-send.
    var confirmedBefore = screenConfirmed
    actualTemp = reported
    screenConfirmed = reported
    var booted = lastLookDown
    lastLookDown = false
    if (lastPlanOn === null) {
      // The first look after a start or reload: step() judges the screen as a
      // whole, from the note the instance before kept (Model.firstLook),
      // hyprsunset's resets included.
      freshSeenAt = 0
      step()
      return
    }
    // A just-started hyprsunset: 6000K, or the current profile's value when it
    // had one to apply before opening its socket.
    if (reported === Model.FRESH_TEMP || (booted && reported === Model.currentProfileValue(profiles, now))) {
      // hyprsunset just restarted, or an identity profile in hyprsunset.conf
      // (Omarchy's 07:00 one) cleared it: either way, put the schedule back.
      // Both leave gamma at full brightness. Not while Locus is off: then
      // it's none of Locus's business.
      gammaSent = Model.FULL_GAMMA
      dimmedByUs = false
      if (!inCharge()) {
        // Whatever tint was set elsewhere is gone too (hyprsunset restarted,
        // or its identity profile ran): no hold left to show ("Turned off
        // elsewhere" stayed all day with Locus off).
        externalHold = false
        freshSeenAt = 0
        step()
        return
      }
      // Turned off elsewhere, and neutral still: a restarted hyprsunset, or its
      // identity profile (Omarchy's 07:00 one), changed nothing on screen, so
      // that "off" holds and nothing is sent (Locus put its night
      // back over it every winter morning).
      if (wasHeldOff && reported === Model.FRESH_TEMP && !previewing) {
        freshSeenAt = 0
        // Nothing to send, so nothing is waiting to settle: after Locus had
        // started hyprsunset itself it looked every second till morning.
        applySettled = true
        applyAttempts = 0
        step()
        return
      }
      // Wanting it neutral, wait a moment: Omarchy's toggle starts hyprsunset
      // and then sets its own temperature, which clearing at once would race.
      if (currentLevel() === Model.OFF_TEMP && !previewing) {
        if (!freshSeenAt) freshSeenAt = now
        if (Math.abs(now - freshSeenAt) < 1500) {
          checkSoon()
          return
        }
      }
      freshSeenAt = 0
      fadeTimer.stop()
      externalHold = false
      // hyprsunset restarted: a tint a preview was shown over is gone, so
      // nothing to give back at its end (it came back). A preview
      // ending now ends here; the schedule goes back.
      previewOutside = null
      if (previewEnding) previewing = false
      lastLevel = currentLevel()
      // A slider preview keeps showing until it ends: in the day hyprsunset is
      // usually down, so a preview is what starts it, and putting the schedule
      // back here undid the preview the moment hyprsunset came up.
      apply(previewing ? applyTarget : lastLevel)
      syncGamma()
      return
    }
    freshSeenAt = 0
    // A reading hyprsunset's own profile would give: its clock, not a hand.
    // Only within a profile switch's grace (hours without a look once counted
    // any reading as one), and only while Locus is in charge.
    var profileMove = (profileSwitched || now < profileGraceUntil) && reported === Model.currentProfileValue(profiles, now)
    // Both neutral (6000K and up, as Omarchy's toggle reads it): nothing differs.
    var bothOff = reported >= Model.FRESH_TEMP && (applyTarget === 0 || applyTarget >= Model.FRESH_TEMP)
    if (!applySettled && reported === applyTarget) {
      applySettled = true
    } else if (!applySettled && applyAttempts < 30 && (profileMove || (applyFailed && confirmedBefore > 0
               && Model.hyprsunsetKelvin(reported) === Model.hyprsunsetKelvin(confirmedBefore)))) {
      // A booting hyprsunset applied a profile over the send, or the send
      // itself failed (the reading is the old value, no hand): send again.
      applyAttempts++
      runApply()
      checkSoon()
      return
    } else if (!applySettled) {
      // Something else changed it right after the send: leave it, as a hand.
      // (Re-sending up to 30 times fought any other writer.)
      applySettled = true
      externalHold = !bothOff
    } else if (externalHold && (reported === ownTarget
               || (reported >= Model.FRESH_TEMP && ownTarget >= Model.FRESH_TEMP))) {
      // The change made elsewhere is gone (Omarchy's toggle pressed twice):
      // the screen is back at Locus's own level. (Not "back at what Locus last
      // sent": that's the outside tint itself after a preview gives it back.)
      externalHold = false
      // And what's on screen is Locus's own again: after a give-back,
      // applyTarget still held the outside tint, so the next look took the
      // screen for a new hand, and the hold came back every other minute.
      applyTarget = ownTarget
    } else if (reported !== applyTarget && !fadeTimer.running) {
      if (profileMove && inCharge()) {
        // hyprsunset's own clock moved it, not a hand: put it back (or the
        // preview under way, or what its end leaves).
        externalHold = false
        if (previewEnding) {
          finishPreview()
          syncGamma()
          return
        }
        lastLevel = currentLevel()
        apply(previewing ? applyTarget : lastLevel)
        syncGamma()
        return
      }
      if (!bothOff) externalHold = true
    }
    // A preview's time is up, and this look has seen whether anything else
    // changed the screen during it (externalHold): end it now.
    if (previewEnding) finishPreview()
    step()
  }

  // One of the two files was read. Nothing is decided until both have been
  // read well once; after that, a file with a problem keeps its last good
  // contents (its Raw) and the other file's changes still apply.
  function loadHalf(which, text) {
    var isSettings = which === "settings"
    text = text === undefined || text === null ? "" : String(text)
    var loaded = isSettings ? settingsHalfLoaded : stateHalfLoaded
    var problem = isSettings ? settingsFileProblem : stateFileProblem
    if (isSettings) settingsSeenText = text
    else stateSeenText = text
    // Our own save coming back through the watcher, or a re-read of the same text.
    if (loaded && problem === "" && text !== ""
        && (text === (isSettings ? settingsPendingText : statePendingText) || text === (isSettings ? settingsDiskText : stateDiskText))) {
      if (isSettings) settingsDiskText = text
      else stateDiskText = text
      return
    }
    var read = Model.readHalf(text)
    if (read.problem !== "") {
      // Whatever an empty read was waiting for, this is what came of it.
      if (isSettings) {
        settingsFileProblem = read.problem
        settingsFileKeys = read.keys
        settingsEmptyPending = false
      } else {
        stateFileProblem = read.problem
        stateFileKeys = read.keys
        stateEmptyPending = false
      }
      console.warn("locus: the " + which + " file has a problem (" + read.problem + (read.keys.length ? ": " + read.keys.join(", ") : "") + "); not saving to it until it's fixed")
      return
    }
    if (read.empty && settingsLoaded) {
      // Running, and the file is empty: deleted and made again, or an editor
      // saving in place. Look again in half a second before filling it.
      if (isSettings) settingsEmptyPending = true
      else stateEmptyPending = true
      emptyCheck.restart()
      return
    }
    if (isSettings) {
      settingsFileProblem = ""
      settingsEmptyPending = false
      settingsDiskText = text
      settingsRaw = read.values
      settingsExtra = Model.unknownKeys(read.values)
      settingsHalfEmpty = read.empty
      settingsHalfLoaded = true
    } else {
      stateFileProblem = ""
      stateEmptyPending = false
      stateDiskText = text
      stateRaw = read.values
      stateExtra = Model.unknownKeys(read.values)
      stateHalfEmpty = read.empty
      stateHalfLoaded = true
    }
    if (settingsHalfLoaded && stateHalfLoaded) combineLoaded()
  }

  // Half a second after a file was read empty while running: still empty, so
  // it was really emptied or deleted. Fill it from memory, so nothing already
  // chosen is lost. Written again meanwhile (an editor's save): read that.
  function recheckEmpty(which) {
    var isSettings = which === "settings"
    if (!(isSettings ? settingsEmptyPending : stateEmptyPending)) return
    if (isSettings) settingsEmptyPending = false
    else stateEmptyPending = false
    var text = readNow(isSettings ? settingsPath : statePath)
    if (Model.readHalf(text).empty) {
      console.log("locus: the " + which + " file was emptied; writing the current settings back")
      if (isSettings) {
        settingsFileProblem = ""
        settingsDiskText = ""
        settingsHalfEmpty = true
      } else {
        stateFileProblem = ""
        stateDiskText = ""
        stateHalfEmpty = true
      }
      combineLoaded()
    } else {
      loadHalf(which, text)
    }
  }

  Timer {
    id: emptyCheck
    interval: 500
    onTriggered: {
      root.recheckEmpty("settings")
      root.recheckEmpty("state")
    }
  }

  // A save that failed (a read-only file or folder): memory goes back to
  // what's on disk, and the problem shows until a save works.
  function halfSaveFailed(which) {
    var isSettings = which === "settings"
    if (isSettings) {
      settingsSaveProblem = true
      settingsPendingText = ""
    } else {
      stateSaveProblem = true
      statePendingText = ""
    }
    console.warn("locus: the " + which + " file couldn't be saved")
    var disk = isSettings ? settingsDiskText : stateDiskText
    if (disk === "") return
    var read = Model.readHalf(disk)
    if (read.problem !== "" || read.empty) return
    if (isSettings) settingsRaw = read.values
    else stateRaw = read.values
    combineLoaded()
  }

  function halfSaved(which) {
    if (which === "settings") {
      settingsDiskText = settingsPendingText
      settingsSeenText = settingsPendingText
      settingsSaveProblem = false
    } else {
      stateDiskText = statePendingText
      stateSeenText = statePendingText
      stateSaveProblem = false
    }
  }

  // A problem is notified once it has lasted half a second (an editor saving
  // in place empties a file for a moment), and a later one again once the
  // first has cleared. The panel says it for as long as it lasts.
  property string notifiedProblem: ""
  onSettingsProblemChanged: {
    if (settingsProblem === "") {
      notifiedProblem = ""
      problemNotice.stop()
      // A place refused for it can be saved now: the message goes.
      if (lookupState === "refused") lookupState = ""
    } else {
      problemNotice.restart()
      if (!settingsLoaded) takeOffLeftover()
    }
  }

  // At start-up with no good settings read (a typo in a hand edit), Locus
  // does nothing until the file is fixed; but a reload or restart leaves the
  // night the instance before had on screen, so Locus's own tint, dimming
  // and deep red come off, as with Locus off. Looking first: only while the
  // screen still shows what the note says Locus put there.
  property bool leftoverChecked: false
  function takeOffLeftover() {
    var record = bootRecord
    if (leftoverChecked || settingsLoaded || !runtimeChecked || !record || !record.mine) return
    var tinted = record.shown > 0 && record.shown !== Model.OFF_TEMP
    if (!tinted && !record.dim) return
    leftoverChecked = true
    sunsetRequest(["temperature"], function(reply) {
      var text = String(reply).trim()
      if (root.settingsLoaded || !/^[0-9]+$/.test(text)) return
      var reading = Number(text)
      var was = record.was > 0 ? Model.hyprsunsetKelvin(record.was) : 0
      if (!Model.nearKelvin(reading, Model.hyprsunsetKelvin(record.shown > 0 ? record.shown : Model.OFF_TEMP), 8)
          && !(was > 0 && Model.nearKelvin(reading, was, 8))) return
      if (record.dim) root.sunsetRequest(["gamma", String(Model.FULL_GAMMA)], function() {})
      if (tinted) root.sunsetRequest(["temperature", String(Model.OFF_TEMP)], function(sent) {
        if (sent === "ok") root.sunsetRequest(["identity"], function() {})
      })
      if (record.shown > 0 && record.shown < 1000 && !shaderProcess.running) {
        root.shaderRunStep = 0
        shaderProcess.command = ["timeout", "10", "bash", root.shaderScript, "0"]
        shaderProcess.running = true
      }
      // What's on screen now is Locus's neutral: so the first look, once the
      // file is fixed, puts the night back rather than holding it as off.
      root.bootRecord = { shown: Model.OFF_TEMP, mine: true, dim: false, preview: false, outside: 0, was: 0 }
      root.screenShown = Model.OFF_TEMP
      root.screenConfirmed = Model.OFF_TEMP
      var neutralNote = Model.noteText(root.bootRecord)
      Registry.note = neutralNote
      if (root.notePath !== "") {
        root.noteWritten = neutralNote
        noteFile.setText(neutralNote)
      }
    })
  }

  Timer {
    id: problemNotice
    interval: 500
    onTriggered: {
      var problem = root.settingsProblem
      if (problem === "" || problem === root.notifiedProblem) return
      root.notifiedProblem = problem
      console.warn("locus: " + problem)
      Quickshell.execDetached(["notify-send", "-a", "Locus", strings.t("problem.title"),
        problem + " (" + root.settingsDirectory + ")"])
    }
  }

  // blockAllReads: text() waits for the read, so refreshFromDisk and
  // recheckEmpty have the file's text before they go on.
  FileView {
    id: diskCheck
    blockAllReads: true
    printErrors: false
  }

  // A file that can't be created: run on the defaults for it, saving nothing.
  function markHalfMissing(which) {
    if (which === "settings") {
      settingsRaw = null
      settingsHalfEmpty = false
      settingsHalfLoaded = true
    } else {
      stateRaw = null
      stateHalfEmpty = false
      stateHalfLoaded = true
    }
    if (settingsHalfLoaded && stateHalfLoaded) combineLoaded()
  }

  // Commands at sunset and sunrise (onCommand, offCommand) were removed in
  // 2.0.4 (Model.RETIRED_KEYS): one still in a file isn't run, and is said in
  // the log and once in a notification per shell session, until the next save
  // drops it.
  // Location detection is each computer's choice from 2.0.4 (Model.STATE_KEYS):
  // one left on in locus.json isn't used, and is said once a session.
  function noteSyncedAutoLocation(on) {
    if (!on || Registry.autoLocationNoticed) return
    Registry.autoLocationNoticed = true
    console.warn("locus: autoLocation in locus.json isn't used: location detection is set on each computer")
    Quickshell.execDetached(["notify-send", "-a", "Locus", strings.t("autoLocation.syncedTitle"), strings.t("autoLocation.synced")])
  }
  function noteRemovedCommands(keys) {
    if (keys.length === 0 || Registry.commandsNoticed) return
    Registry.commandsNoticed = true
    console.warn("locus: " + keys.join(" and ") + " in the settings files no longer run (removed in 2.0.4)")
    Quickshell.execDetached(["notify-send", "-a", "Locus", strings.t("commands.removedTitle"),
      strings.t("commands.removed").arg(keys.join(", "))])
  }

  function combineLoaded() {
    // A file read empty was just created by settingsSetup. Once running, fill
    // it from memory (it was deleted), so nothing already chosen is lost.
    var memory = halves()
    var fromSettings = settingsHalfEmpty && settingsLoaded ? memory.settings : settingsRaw
    var fromState = stateHalfEmpty && settingsLoaded ? memory.state : stateRaw
    var result = Model.combineSettings(fromSettings, fromState)
    noteRemovedCommands(result.removedCommands)
    noteSyncedAutoLocation(result.syncedAutoLocation)
    if (result.misplaced.length > 0) {
      settingsFileProblem = "misplaced"
      settingsFileKeys = result.misplaced
    }
    var changed = JSON.stringify(result.settings) !== JSON.stringify(settings)
    settings = result.settings
    var parts = halves()
    writtenSettingsJson = JSON.stringify(parts.settings)
    writtenStateJson = JSON.stringify(parts.state)
    settingsLoaded = true
    var writeSettings = settingsHalfEmpty || result.migrate
    var writeState = stateHalfEmpty || result.migrate
    settingsHalfEmpty = false
    stateHalfEmpty = false
    if (writeSettings || writeState) saveHalves(writeSettings, writeState)
    if (changed || lastPlanOn === null) tick()
  }

  // A moment later, not inside the change: a settings change makes a new
  // location, and a check run right there could change the settings again
  // (a hold ending), re-entering this binding (Qt's "binding loop"). A timer
  // of this instance's own, not Qt.callLater: a call left pending at a
  // reload ran on the destroyed instance.
  onLocationChanged: tickSoon.restart()
  onLocationCheckedChanged: tickSoon.restart()
  Timer {
    id: tickSoon
    interval: 0
    onTriggered: root.tick()
  }

  // Both files are owner-only before anything is saved to them (the state file
  // holds coordinates). Saves replace a file but keep its permissions, and this
  // also tightens a file made by an earlier version. A symlinked file is left
  // as it is: touch and chmod would follow the link, and its target's
  // permissions are the user's. (Nothing is imported:
  // Sundown's settings were brought over until 2.0.4, and the marketplace's
  // review found each way of doing it could carry a command in.)
  Process {
    id: settingsSetup
    running: true
    command: ["sh", "-c",
      "mkdir -p \"$1\" || exit 1; for f in \"$2\" \"$3\"; do [ -L \"$f\" ] || { touch \"$f\" && chmod 600 \"$f\"; } || exit 1; done",
      "locus", root.settingsDirectory, root.settingsPath, root.statePath]
    onExited: function(exitCode) {
      root.settingsSecured = exitCode === 0
      if (!root.settingsSecured)
        console.warn("locus: could not make the settings files private")
      root.directoryReady = true
    }
  }

  FileView {
    id: settingsFile
    path: root.directoryReady ? root.settingsPath : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.loadHalf("settings", text())
    onLoadFailed: function(error) { root.halfLoadFailed("settings", error) }
    onSaved: root.halfSaved("settings")
    onSaveFailed: root.halfSaveFailed("settings")
  }

  FileView {
    id: stateFile
    path: root.directoryReady ? root.statePath : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.loadHalf("state", text())
    onLoadFailed: function(error) { root.halfLoadFailed("state", error) }
    onSaved: root.halfSaved("state")
    onSaveFailed: root.halfSaveFailed("state")
  }

  function halfLoadFailed(which, error) {
    if (reattaching) return
    if (error !== FileViewError.FileNotFound) {
      // A file Locus can't open (a root-owned copy after a sudo edit): say so,
      // instead of waiting silently. Reading it fine later clears it.
      console.warn("locus: could not read the " + which + " file: " + FileViewError.toString(error))
      if (which === "settings") {
        settingsFileProblem = "unreadable"
        settingsFileKeys = []
      } else {
        stateFileProblem = "unreadable"
        stateFileKeys = []
      }
      return
    }
    // Deleted while running. A plain save would recreate it readable by others.
    if (settingsSecured) {
      settingsSecured = false
      directoryReady = false
      settingsSetup.running = true
      return
    }
    // Setup couldn't create it, so run on the defaults without saving a new file.
    markHalfMissing(which)
  }

  // Omarchy's own location, which owns this file's format (omarchy-weather-location).
  FileView {
    path: root.settingsDirectory + "/weather.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.weather = Model.weatherLocation(text())
      root.weatherChecked = true
    }
    onLoadFailed: function() {
      root.weather = null
      root.weatherChecked = true
    }
  }

  FileView {
    id: zoneTable
    path: "/usr/share/zoneinfo/zone1970.tab"
    printErrors: false
    onLoaded: {
      root.zoneLocation = Model.zoneCoordinates(text(), root.zone)
      root.zoneTableChecked = true
    }
    onLoadFailed: function() { root.zoneTableChecked = true }
  }

  // The time zone's name, for the fallback location: read at start, and again
  // when the clock's offset changes or after a long sleep (readZone). Omarchy
  // changes the zone live (its menu, the clock, the elsewhen panel), and it
  // used to stay the old city's until the next login.
  // zoneLinkPath is a seam for tests/service.test.sh.
  property string zoneLinkPath: "/etc/localtime"
  property int zoneOffset: new Date().getTimezoneOffset()
  function readZone() {
    if (!zoneProcess.running) zoneProcess.running = true
  }

  Process {
    id: zoneProcess
    running: true
    command: ["readlink", "-f", root.zoneLinkPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.zone = Model.zoneName(text)
        root.zoneLocation = Model.zoneCoordinates(zoneTable.text(), root.zone)
        root.zoneNameChecked = true
      }
    }
  }

  Socket {
    id: sunsetSocket
    path: root.sunsetSocketPath
    // The reply has no newline: take each chunk as it comes.
    parser: SplitParser {
      splitMarker: ""
      onRead: function(data) {
        if (root.sunsetCurrent && !root.sunsetCurrent.viaHyprctl) root.sunsetFinish(data)
      }
    }
    onConnectionStateChanged: if (connected) root.sunsetSocketReady()
    // Never close the socket inside its own error signal: when hyprsunset
    // closed a connection before answering (exiting mid-request), doing so
    // segfaulted Quickshell 0.3.2, and with it the whole Omarchy shell. The
    // reaction runs just after, for the request that failed.
    onError: function(error) {
      var failed = root.sunsetCurrent
      if (!failed || failed.viaHyprctl) return
      root.socketFailure = { request: failed, error: error }
      socketFailedSoon.restart()
    }
  }
  // The failed request and its error, for the reaction just after.
  property var socketFailure: null
  Timer {
    id: socketFailedSoon
    interval: 0
    onTriggered: {
      var failure = root.socketFailure
      root.socketFailure = null
      if (failure) root.sunsetSocketFailed(failure.request, failure.error)
    }
  }

  // Refused (0) or no socket (2): hyprsunset isn't running, and hyprctl would
  // only say the same. Anything else: try hyprctl.
  function sunsetSocketFailed(failed, error) {
    if (sunsetCurrent !== failed || failed.viaHyprctl) return
    if (error === 0 || error === 2) {
      sunsetDown = true
      sunsetSocketMissing = error === 2
      sunsetFinish("")
    } else {
      sunsetFallback()
    }
  }

  // hyprsunset (re)creates its socket when it starts: look again then. The
  // watch sees the file created even when there was none (measured
  // 2026-11-25, at start and after a deletion); a review once saw it miss
  // with no file at all, not reproduced since, so each check while down asks
  // again whether it exists (`reload`, no connection, no warning). Opening a
  // socket file fails with something other than "not found": it's there.
  FileView {
    id: sunsetWatch
    path: root.sunsetSocketPath
    watchChanges: true
    printErrors: false
    onFileChanged: root.sunsetStarted()
    onLoaded: root.sunsetStarted()
    onLoadFailed: function(error) { if (error !== FileViewError.FileNotFound) root.sunsetStarted() }
  }

  Process {
    id: sunsetProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!root.sunsetProcessFor || root.sunsetCurrent !== root.sunsetProcessFor) return
        root.sunsetProcessFor = null
        root.sunsetFinish(text)
      }
    }
  }

  Timer {
    id: sunsetWatchdog
    interval: 5000
    onTriggered: root.sunsetGiveUp()
  }

  Timer {
    id: sunsetTimeout
    interval: 2000
    onTriggered: root.sunsetFallback()
  }

  Process {
    id: shaderProcess
    onExited: function(exitCode) {
      // A run that failed is tried again when the wanted step changes or a
      // config reload comes, not on every check (a base shader the script
      // can't wrap used to cost a run per look all night).
      if (exitCode === 0) {
        root.shaderStep = root.shaderRunStep
        root.shaderFailedStep = -2
        root.shaderOffRetries = 0
      } else if (root.shaderRunStep === 0 && root.shaderOffRetries < 5) {
        // Taking the deep red off failed (a read or a change that didn't go
        // through): tried again at the next checks, a few times, rather than
        // left on until the next config reload.
        root.shaderOffRetries++
      } else {
        root.shaderFailedStep = root.shaderRunStep
      }
      // A config reload came during this run: whatever it set may be gone,
      // so run once more (hyprlandEvent queued it).
      if (root.shaderReloadedDuringRun) {
        root.shaderReloadedDuringRun = false
        root.shaderStep = -1
        root.shaderFailedStep = -2
      }
      if (!root.shaderQueued) return
      root.shaderQueued = false
      root.syncShader()
    }
  }

  Timer {
    id: previewTimer
    interval: root.previewMilliseconds
    onTriggered: root.endPreview()
  }

  Timer {
    id: fadeTimer
    interval: 100
    repeat: true
    onTriggered: root.fadeStep()
  }

  // The same lookup the weather widget makes. Never waited for: the saved place,
  // or the next location in line, is used until it answers.
  Process {
    id: detectProcess
    // No config file of the user's (-q), only https, no redirects.
    command: ["curl", "-q", "-fsS", "--proto", "=https", "--proto-redir", "=https", "--max-redirs", "0",
      "--max-time", "4", "--max-filesize", "65536", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.handleDetected(text)
    }
  }

  Component {
    id: geocodeProcessComponent
    Process {
      stdout: StdioCollector { waitForEnd: true }
    }
  }

  // Every few hours, or soon again if the network wasn't up yet.
  Timer {
    interval: root.detectSucceeded ? 10800000 : 300000
    running: root.settingsLoaded && root.settings.autoLocation && root.settings.latitude === null
    repeat: true
    triggeredOnStart: true
    onTriggered: root.detectLocation()
  }

  // The next check. scheduleNext() sets the gap each time; repeating keeps it
  // going even if a check ever ends early.
  Timer {
    id: checkTimer
    interval: Model.CHECK_MS
    repeat: true
    onTriggered: root.tick()
  }

  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || (root.home + "/.config")) + "/hypr/hyprsunset.conf"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.profiles = Model.hyprsunsetProfiles(text())
      root.tick()
    }
    onLoadFailed: root.profiles = { minutes: [], values: [] }
  }

  // A window's fullscreen mode is only in Hyprland's window list, so refresh it
  // when focus or fullscreen changes, and only while it matters.
  Connections {
    target: Hyprland
    enabled: root.settings.pauseFullscreen
    function onRawEvent(event) {
      var name = String(event.name)
      if (name === "fullscreen" || name === "activewindowv2" || name === "closewindow") fullscreenRefresh.restart()
    }
  }

  // A config reload drops the screen shader: put it back, only while it's ours
  // or wanted. (Wanted too: after one reload the step is -1 until its re-run
  // ends, and a second reload then was ignored.)
  Connections {
    target: Hyprland
    enabled: root.shaderStep > 0 || root.shaderWanted > 0
    function onRawEvent(event) { root.hyprlandEvent(String(event.name)) }
  }

  // Hyprland's events that matter here (the test harness calls this too).
  // A reload during a run may drop what that run sets: one more run after it.
  // A step whose run failed is tried again.
  function hyprlandEvent(name) {
    if (name !== "configreloaded" || (shaderStep <= 0 && shaderWanted <= 0)) return
    if (shaderProcess.running) shaderReloadedDuringRun = true
    shaderStep = -1
    shaderFailedStep = -2
    syncShader()
  }
  property bool shaderReloadedDuringRun: false

  Timer {
    id: fullscreenRefresh
    interval: 50
    onTriggered: Hyprland.refreshToplevels()
  }

  ShellIpc {
    target: "io.github.cwilliams5.locus.control"

    function status(): string {
      return JSON.stringify({
        on: root.nightOn,
        enabled: root.locusOn,
        status: root.status.kind,
        next: root.status.at ? new Date(root.status.at).toLocaleString() : "",
        temperature: root.actualTemp,
        savedTemperature: root.temperature,
        mode: root.mode,
        location: root.location ? root.location.source : "none",
        place: root.location ? Model.displayName(root.location.label) : "",
        lookup: root.lookupState,
        planOn: root.plan.on,
        until: root.plan.until ? new Date(root.plan.until).toLocaleString() : "",
        previewing: root.previewing,
        settingsProblem: root.settingsProblem,
        ramp: root.ramp,
        autoLocation: root.autoLocation,
        externalHold: root.externalHold,
        override: root.settings.override,
        movie: root.movie,
        target: Model.targetKelvin(root.settings, root.location, Date.now()),
        bedtime: root.bedtime,
        bedtimeAt: root.bedtimeAt,
        bedtimeTemperature: root.bedtimeTemperature,
        weekendDelay: root.weekendDelay,
        bedtimeNow: root.bedtimeNow,
        dim: root.dim,
        dimFrom: root.dimFrom,
        dimPercent: root.dimPercent,
        gamma: root.gammaSent,
        twilight: root.twilight,
        fadeInNow: root.fadeInNow,
        fadeOutNow: root.fadeOutNow,
        sunsetOffset: root.sunsetOffset,
        fadeIn: root.fadeIn,
        fadeOut: root.fadeOut,
        paused: root.pausedNow,
        frontApp: Model.displayName(root.frontApp),
        frontFullscreen: root.frontFullscreen,
        pauseFullscreen: root.pauseFullscreen,
        pauseApps: root.pauseApps,
        nextCheckSeconds: Math.max(0, Math.round((root.nextCheckAt - Date.now()) / 1000)),
        version: Model.VERSION,
        installedVersion: root.installedVersion,
        restartNeeded: root.restartNeeded
      })
    }
    // Locus on (follow the mode) or off (until turned on again); either ends any hold.
    // Every command that changes a setting answers "ok" when it's taken, and
    // "refused" when a settings file with a problem keeps it from being saved
    // (the panel and a notification say why); "invalid" for input it can't use.
    // (A write that then fails is rolled back and said, as for the panel.)
    function on(): string { return root.setEnabled(true) ? "ok" : "refused" }
    function off(): string { return root.setEnabled(false) ? "ok" : "refused" }
    function toggle(): string { return root.setEnabled(!root.locusOn) ? "ok" : "refused" }
    function set(kelvin: int): string { return root.setTemperature(kelvin) ? "ok" : "refused" }
    // Save a preset's temperature: mild, night, warm or candle.
    function preset(name: string): string {
      var kelvin = Model.presetKelvin(name)
      if (kelvin === null) return "invalid"
      return root.setTemperature(kelvin) ? "ok" : "refused"
    }
    // A warmer level later in the night: on, off, or its time (22:30).
    function bedtime(value: string): string {
      if (value === "on" || value === "off") return root.setBedtime(value === "on") ? "ok" : "refused"
      if (Model.parseTime(value) === null) return "invalid"
      return root.setTime("bedtimeAt", value) ? "ok" : "refused"
    }
    function bedtimetemp(kelvin: int): string { return root.setBedtimeTemperature(kelvin) ? "ok" : "refused" }
    // Sun mode's fades follow twilight (sunset to civil dusk, civil dawn to sunrise): on or off.
    // Every on/off command takes only "on" or "off": anything else used to
    // mean off ("ramp true" turned Gradual off).
    function twilight(value: string): string {
      if (value !== "on" && value !== "off") return "invalid"
      return root.setTwilight(value === "on") ? "ok" : "refused"
    }
    // Dimmer late at night: on, off, or the time it starts (23:30).
    function dim(value: string): string {
      if (value === "on" || value === "off") return root.setDim(value === "on") ? "ok" : "refused"
      if (Model.parseTime(value) === null) return "invalid"
      return root.setTime("dimFrom", value) ? "ok" : "refused"
    }
    // How bright at the dimmest, 50 to 100 percent.
    function dimlevel(percent: int): string { return root.setDimPercent(percent) ? "ok" : "refused" }
    // Minutes later on Friday and Saturday nights, 0 to 180.
    function weekend(minutes: int): string { return root.setWeekendDelay(minutes) ? "ok" : "refused" }
    // Milder (5000K) for two and a half hours, then back to the schedule.
    function movie(): string { return root.holdReply("movie", 0, "invalid") }
    function preview(kelvin: int): void { root.preview(kelvin) }
    // sun, custom or always ("manual" still means always). Anything else is
    // refused: it used to fall back to the default mode.
    function schedule(mode: string): string {
      if (["sun", "custom", "always", "manual"].indexOf(mode) === -1) return "invalid"
      return root.setMode(mode) ? "ok" : "refused"
    }
    // "52.52, 13.40", a city (looked up once; see status), or "" for automatic.
    function location(place: string): string { return root.setLocation(place) }
    function ramp(value: string): string {
      if (value !== "on" && value !== "off") return "invalid"
      return root.setRamp(value === "on") ? "ok" : "refused"
    }
    function autolocation(value: string): string {
      if (value !== "on" && value !== "off") return "invalid"
      return root.setAutoLocation(value === "on") ? "ok" : "refused"
    }
    // Custom hours as 21:00 07:00. A time it can't read is refused: it used
    // to reset both to the defaults.
    function hours(onTime: string, offTime: string): string {
      if (Model.parseTime(onTime) === null || Model.parseTime(offTime) === null) return "invalid"
      return root.updateSettings({ onTime: onTime, offTime: offTime }) ? "ok" : "refused"
    }
    // Minutes before sunset that Sun mode turns on; negative is after sunset.
    function offset(minutes: int): string { return root.setSunsetOffset(minutes) ? "ok" : "refused" }
    // Warm-up and clear-down lengths, in minutes.
    function fade(warmUp: int, clearDown: int): string { return root.setFades(warmUp, clearDown) ? "ok" : "refused" }
    function pausefullscreen(value: string): string {
      if (value !== "on" && value !== "off") return "invalid"
      return root.setPauseFullscreen(value === "on") ? "ok" : "refused"
    }
    // An app class to keep neutral for, or a prefix ending in *: on or off.
    function pauseapp(appClass: string, value: string): string {
      if (value !== "on" && value !== "off") return "invalid"
      if (Model.cleanAppName(appClass) === null) return "invalid"
      if (value === "on" && root.pauseListFull(appClass)) return "full (" + Model.PAUSE_APPS_MAX + " apps)"
      return root.setPausedApp(appClass, value === "on") ? "ok" : "refused"
    }
    // Off or on for some minutes, then back to the schedule: hold off 60.
    function hold(kind: string, minutes: int): string {
      return root.holdReply(kind, minutes, "invalid")
    }
    // Off for the rest of the night (tonight, if it's daytime).
    function morning(): string { return root.holdReply("morning", 0, "needs Locus on, in Sun or Custom mode") }
    // End any hold and follow the schedule again.
    function resume(): string { return root.holdReply("clear", 0, "ok") }
    // Pause for the app in front, or stop pausing for it.
    function pausefront(): string {
      if (!root.frontAppPausable) return "no app in front"
      if (!root.frontAppListed && root.pauseListFull(root.frontApp)) return "full (" + Model.PAUSE_APPS_MAX + " apps)"
      if (!root.setPausedApp(root.frontApp, !root.frontAppListed)) return "refused"
      // What the list says now (a pattern like steam_app_* still covers an app
      // whose own name came off it).
      return (root.frontAppListed ? "pausing for " : "not pausing for ") + Model.displayName(root.frontApp)
    }
  }
}
