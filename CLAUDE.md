# CLAUDE.md: Locus

For an agent (or the maintainer, months later) picking this up with no memory
of how it was built. Read this first, then `README.md` (what users see) and
`branding/BRANDING.md` (the name and the logo). The reasons below matter as
much as the rules.

## What Locus is

Locus is a night light for Omarchy, written as an Omarchy shell plugin (QML
and JavaScript inside the long-running Quickshell shell). It warms the
screen through `hyprsunset`: at sunset (optionally earlier or later), at
hours you pick, or by hand. It fades in and out over lengths you choose (or
with twilight), has a temperature slider from 500K to 5500K with presets
(below 1000K a screen shader takes over), holds for a set time (Off 1 h,
Warm 1 h, Movie mode, Off till morning), an optional warmer bedtime level
and late-night dimming (`hyprsunset` gamma), a 24-hour view in its panel,
location by city name, commands at sunset and sunrise, and keeps the screen
neutral while a chosen app, or any real fullscreen app, is in front.

It replaces nothing. Omarchy's own Night Light (a 4000K on/off toggle in the
menu and the indicators) keeps working; Locus treats a change made that way
as a hold until its next scheduled change. It never edits `hyprsunset.conf`
or anything else of Omarchy's; it reads `hyprsunset.conf` only to know when
hyprsunset will switch by itself.

## The people and the projects around it

- **Maintainer: Cody** (GitHub `cwilliams5`). Came to Linux from Windows and
  knows Windows deeply. Explain Linux things plainly, with Windows
  comparisons where they help. Cody reviews anything outward-facing
  (publishing, posting, filing upstream) before it happens.
- **Where it came from:** a hard fork of
  [Sundown](https://github.com/WilliamJohnDavisIII/omarchy-sundown) by
  William John Davis III (MIT), renamed on 2026-11-19. The full history is
  kept: their commits stay theirs. `LICENSE` keeps their copyright line with
  Cody's under it, and the README credits them near the top. Keep all three
  that way. The git remote `sundown` points at their repository (listed in
  the marketplace as Heliotrope). Cody is he/him; William John Davis III,
  they/them.
- **The old fork** `cwilliams5/omarchy-sundown` exists only to carry two pull
  requests to the original (#1: run the shader script only while the shader
  is on; #2: allow up to 5500K). They are left open on purpose. Don't touch
  them, and don't open more: Locus is its own project now.
- **Ideas from elsewhere** are credited in the README's Credits section:
  Dusk (`ReidenXerx/omarchy-dusk`), f.lux, Kenny Keeton's Night Light,
  agkrishnendu's Sunset Night Light, Moonshine, Redshift and gammastep. When
  a feature borrows an idea, add its source there in the same commit. Ideas
  only: no code was copied from any of them.
- **Sister projects** (Cody's, independent of Locus):
  - **Transom** (`cwilliams5/omarchy-transom`), the bottom taskbar.
  - **Sash** (`cwilliams5/omarchy-sash`), Windows-style maximize on floating
    workspaces. Sash catches Hyprland's maximize (fullscreen mode 1) there and
    turns it into a resize. Locus only pauses for real fullscreen (bit 2), so
    the two never interact.
- **On the maintainer's machine:** the working copy is a clone of its own,
  separate from the installed copy,
  `~/.config/omarchy/plugins/io.github.cwilliams5.locus`, a plain clone that
  updates with `omarchy plugin update`. The maintainer's dotfiles (chezmoi)
  list it by URL and describe it. Settings live in
  `~/.local/state/omarchy/settings/locus.json`, which the dotfiles track;
  holds, Locus on/off and coordinates in `locus-state.json`, never
  tracked.

## Layout

```
manifest.json      plugin id io.github.cwilliams5.locus; service + bar widget
Model.js           all the logic that can be tested: sun times, schedules,
                   fades, what's due next, pausing, settings, hyprsunset.conf
Service.qml        the one part that talks to hyprsunset: checks, decides,
                   sends, holds, pausing, the IPC commands
Panel.qml          the bar icon and its panel
Status.js          the status line and tooltip text, shared by Panel.qml and Indicator.qml
ArcIcon.qml        the Locus mark drawn in QML, for the bar icon and the panel header
Indicator.qml      optional: the icon among Omarchy's indicators instead
Registry.js        hands the service to widgets under replacement bars
warm-shader.sh     the screen shader for temperatures below 1000K
i18n/en.json       the panel's strings (Omarchy picks the language)
tests/run          every test (`tests/run quick`: node only)
tests/model.test.js  node tests for Model.js
tests/service.test.sh  the real Service.qml and Panel.qml offscreen, on scratch
                   files and stand-in commands (settings files, previews)
tests/mutate.js    plants tests/mutations.json one at a time; each must fail a test
docs/PLAN.md       the development plan and its status list
branding/          the name, logo and palette (BRANDING.md, build.py)
media/             README images; tint.sh applies hyprsunset's matrix to a screenshot
icon.svg           the app tile
preview.png        the marketplace listing card (a smaller copy of media/hero.png)
```

## Rules that must not be broken (and why)

1. **Look before you send, and leave a change made elsewhere alone.** Every
   check reads hyprsunset's temperature first (`startProbe` ->
   `handleProbe`) and only then decides what to send (`step`). Sending first
   let a fade step overwrite a change made elsewhere (Omarchy's toggle)
   before Locus had seen it. A reading Locus didn't cause is `externalHold`,
   left alone until the plan's next on/off flip (`plan.on`, not a paused app
   coming and going), Back to schedule, Locus being switched on or off, its
   slider or presets used while it's on, or the screen coming back to
   Locus's own level (`ownTarget`: never "what Locus last sent", which is the
   outside tint itself after a preview gives it back). Locus's own controls
   taking over is Cody's decision (2026-11-25): rounds 1 and 2 had made them
   leave the tint, which he found backwards. That holds through:
   - the first look after a start or reload (`isOwnReading`): the screen is
     Locus's own when it's within 8 mireds of what Locus would show now, of
     what it last set (`Registry.lastApplied` for a reload, the
     `$XDG_RUNTIME_DIR/locus-last` note for a shell restart) or between the
     two (mid-fade), all compared as hyprsunset reports them (below 1000K it
     reads 1000: R4-F2), a reload's own cleanup (`Registry.clearedAt`: a
     neutral reading, judged once, R3-L1, and only when the teardown left
     its `locus-cleared` marker, R4-F3), neutral while Locus wants neutral, or at
     night a `hyprsunset.conf` profile's value. Judging by the 6000K line
     once took Locus's own early warm-up for "turned off elsewhere" and lost
     the night (R2-H2). The note means Locus's own tint or its preview, never
     another's: a tint given back after a preview isn't noted (and the
     teardown's give-back writes the note as 0 on disk too, R6-F2), and the note is cleared (0) whenever
     an outside hold starts (`forgetApplied`), or a restart cleared that
     tint, Locus off too (R3-M1). The first look also sets `ownTarget` to
     Locus's level, or a fresh instance dropped "turned off elsewhere" at
     its second look (R3-H1);
   - a preview (over an outside tint it ends back at it, `previewOutside`,
     taken from a look made as the preview starts, R7-F2, also when no tint
     set elsewhere was known yet: one made since the last look, R9-L1;
     Locus's own controls while it's on take over instead; a change made
     during it is kept, since its end is a look too: `endPreview` then
     `finishPreview`, R3-M2): the command line's `preview`, and the slider
     and presets while Locus is off. While one shows, the note carries a
     "p" flag at once, so a crash's stranded preview is cleared (R7-F1);
   - the moment right after a send (a different reading is a hand, unless
     it's a profile's value or the send itself failed, `applyFailed`).
   - the teardown (removal, every plugin reload): its detached shell reads
     hyprsunset first and clears, or gives a preview's outside tint back,
     only over what Locus last sent (R4-F3, F5);
   - a look that times out (a hung hyprsunset): it changes nothing at all;
     the next look that answers decides (R4-F1), a preview's first look
     included (it keeps the tint last seen to give back, R8-F1);
   - the hold's end when the screen comes back to Locus's own level: what's
     on screen is then Locus's (`applyTarget = ownTarget`), or after a
     give-back the next look took it for a new hand (R8-F2);
   - "turned off elsewhere" (neutral, held) through hyprsunset's own 6000K
     (its identity profile, Omarchy's at 07:00, or a restart, including one
     Locus makes for the night after it went down: `heldOffDown` remembers
     the gap): nothing changed on screen, so nothing is sent (R9-M1: every
     winter morning the night came back). Round 9 also stopped Locus
     starting hyprsunset and looking in that state; round 10 found five ways
     around that, so it was taken out;
   - idle while hyprsunset is down, the plan's flips are still recorded
     (step()'s bookkeeping, in `tick`): a flip first seen when hyprsunset came
     back undid whatever had started it (R10-F1);
   - a reload's first look after a preview: "between" the last value and the
     level counts only for a fade cut short, not a preview's far value
     (`Registry.previewAtTeardown`), and a teardown that finds someone
     else's tint clears the note on disk, its preview flag included (R9-L2);
   - only the `hyprsunset.conf` profile in effect counts as hyprsunset's
     own (`Model.currentProfileValue`; R9-L3: Omarchy's toggle's 4000K passed
     for the 4000K profile Omarchy's stock file suggests, at any hour).
   The one exception: Locus's own two-second switch fade (`fadeTimer`) sends
   without looking. Strict review rounds 1 to 10 found twenty-eight ways
   this used to break (R1-M2, M3, L2, L3, L19; R2-H2, M3, L1, L2, L4; R3-H1,
   M1, M2; R4-F1, F3, F5; R5-F2; R6-F2; R7-F1, F2; R8-F1, F2; R9-M1, L1, L2,
   L3; R10-F1, F6).
2. **Never sleep longer than `Model.CHECK_MS` (60 s), and don't poll faster
   than needed.** (One exception: while hyprsunset isn't running and no tint
   is needed, the socket file's watch replaces the looks; see the platform
   facts.) `scheduleNext` wakes for whatever `Model.nextDueAt` says is
   due (a switch, the clear-down starting, the next visible fade step, a hold
   ending, just after a `hyprsunset.conf` switch time), 5 s while the panel
   is open, 1 s only while hyprsunset is starting or a send hasn't settled
   (at most 30 tries, a look that timed out counting as one, then the usual
   pace and a launch every 5 minutes: R1-L1, R5-F4). The fork began at a fixed
   15 s (5,760 checks a day); this is about 1,470 checks a day with the
   defaults, about 1,600 looks with the look after each send (round 10's
   simulations, also a node test: about 1,800 with twilight fades, bedtime
   and dimming; about 2,900 with three-hour fades into deep red, up to about
   3,100 with twilight at high latitudes). A one-minute ceiling is
   what lets changes made elsewhere, and a restarted hyprsunset, be noticed.
3. **Fade steps are spaced `STEP_MIREDS` (3) apart and sent only from
   `MIN_SEND_MIREDS` (1.5).** The half step is not a typo: temperatures are
   rounded to 10K (about 1 mired at 3000K), so a due step can measure 2.9.
   With a threshold of 3, real steps doubled to 6 mireds. The tests simulate
   whole fades and days and fail on that. (On screen, hyprsunset 0.4.0 only
   changes colour at whole hundreds of Kelvin, see the platform facts; Locus
   stays fine-grained so it's right the day hyprsunset is.) Below 1000K,
   though, hyprsunset is told 1000 whatever the step, so a step is sent only
   when the shader's step changes, and at the fade's end (`Model.sameOnScreen`;
   R7-FF1: every step re-sent `temperature 1000`, and hyprsunset re-commits
   its matrix to every monitor each time). A jump is judged on what
   hyprsunset is told and against the schedule's own step (`Model.nextSend`,
   R9-FF1: each shader step had become a two-second fade), and the
   two-second switch fade sends only what changes hyprsunset, and below
   1000K a step only when the shader moves three of its ten steps (round 10
   fit: 11 sends of the same 1000K and 9 shader runs, a Hyprland eval each,
   per switch into deep red; round 11: holding it all to the end was a pause
   and a snap).
4. **Real fullscreen only: Hyprland's fullscreen bit 2.** A maximized window
   reports fullscreen 1 (Omarchy's Super+Shift+F can use maximized mode),
   and a workspace reports both as `hasFullscreen`. Omarchy's own bar uses the
   same bit-2 test (`Model.realFullscreen`, node-tested).
5. **`MAX_TEMP` stays below `FRESH_TEMP` (6000K).** 6000K is what a
   just-started hyprsunset reports, and how Locus recognizes a restart (or an
   identity profile in `hyprsunset.conf`); it's also the line both Locus and
   `omarchy-toggle-nightlight` read as off. A test enforces it.
6. **The shader script runs only when its step changes** (`shaderStep`), after
   Hyprland's `configreloaded` event (a reload drops the shader, so the step
   goes back to -1; listened to whenever Locus's deep red is on or wanted,
   `shaderWanted`, and a reload during a run gets one more run after it:
   ignored while the step was -1, two quick reloads lost the deep red,
   R8-F3), and once after a shell start to clear a leftover (it
   exits at once, creating nothing, when the shader on screen isn't Locus's:
   R1-L9). Running
   it on every check cost about 29,000 short-lived processes a day (and each
   run is about 80 ms and a dozen processes). Removing Locus while it's on
   takes the shader off in the teardown itself (`shaderOffScript`, the
   script's step 0 inline: `omarchy plugin remove` deletes the plugin's
   folder, script included, right after disabling it, R7-FF2). The script runs with
   `pipefail` (a failed read once passed as "not Locus's shader" and left
   the deep red on), and a failed run taking the deep red off is retried at
   the next checks, up to 5 times (R4-F8); other failed steps wait for the
   step to change (R2-L14).
7. **Two files, each written only when its half changed.** Settings (Cody's
   choices) in `locus.json`, tracked by his dotfiles; state (holds, Locus
   on/off, typed and detected coordinates) in `locus-state.json`,
   never tracked, so location never reaches git and a hold never rewrites the
   tracked file. Every key has one home (`Model.SETTING_KEYS` /
   `STATE_KEYS`; a test fails if a new setting has none). Both files are mode
   600. Only the service writes them (`updateSettings` -> `saveHalves`).
   Change settings through the panel or the IPC commands; hand edits are
   safe too (rule 13).
8. **Text from outside is untrusted.** App classes and titles go through
   `Model.displayName` before any label, and through `Model.cleanAppName`
   before they're stored (no markup characters survive). Omarchy's plugin
   guide requires this; its components render plain text today, but that
   isn't something to rely on.
9. **Heavier features go behind a toggle, off by default.** Cody's rule:
   anything that adds steady work (a screen shader effect, polling a sensor)
   must be opt-in. Features that only add a scheduled change cost nothing and
   can just be on.
10. **Never edit Omarchy's files** (`/usr/share/omarchy`); read them freely.
11. **Gamma (late-night dimming) is sent only when the wanted value changes,
    and not read back on every check** (`syncGamma`, `gammaSent`). Nothing
    in Omarchy sets gamma, so reading it would cost a second process per
    check for nothing. What does reset it is known: a restarted hyprsunset
    starts at 100%, and a `hyprsunset.conf` switch sets the profile's, so
    `handleProbe` marks it 100 or unknown there and it is sent again. Only
    when hyprsunset is known down (a socket error, hyprctl's own message):
    a look that merely timed out says nothing about gamma, and forgetting
    Locus's dimming then left the screen dim after off or removal (R3-L2).
    A killed shell can't take its dimming off, so the `locus-last` note
    also says whether Locus's dimming is on screen (`Registry.dimLeft` for
    a reload), and the next first look sends whatever is wanted, once (R3-L3).
12. **Run the privacy scan before the repo goes public, and before every push
    once it is** (the maintainer's own tooling:
    `~/.claude/skills/go-public/scripts/privacy-scan.sh .`),
    as the last step, after every file (this one included) is final.
13. **Never save over a settings file Locus couldn't fully read** (the
    omarchy-plugin skill's settings rules, applied 2026-11-24 for 2.0.1).
    `Model.readHalf` reports text that isn't a JSON object, or values Locus
    can't use (`Model.invalidKeys`: the wrong type, a time it can't read, a
    mode it doesn't know; `"enabled": "false"` in quotes used to turn Locus
    on, R1-M4), or a file it can't open (`unreadable`); while a file has
    a problem nothing is saved to it (`saveHalves`), a change that belongs
    in it is refused (`Model.patchBlocked`; automatic ones, a hold ending or
    a detected place, apply in memory), the panel says so, and one
    notification is sent once it has lasted half a second. Running, Locus
    keeps the settings it last read; at start-up, with nothing good read
    yet, it does nothing at all until the file is fixed (the defaults would
    turn on a Locus the user had switched off). Keys Locus doesn't know are
    kept (`Model.unknownKeys`, written back by `splitSettings`). Before every
    save both files are read again (`refreshFromDisk`), so a change the
    watcher missed (a replaced symlink) is never saved over (one exception:
    the teardown's last-moment write of a step still waiting, which can't
    look or re-read from there). A failed save
    rolls memory back to the file and says so until a save works. An empty
    read while running (deleted and recreated, or an editor saving in place)
    waits half a second and looks again before filling the file from memory:
    filling it at once replaced the file under an editor, whose write then
    went nowhere. Why: in 2.0.0 a typo made Locus switch to the defaults at
    once, and the next click wrote them over the whole file.

## Omarchy plugin design

The omarchy-plugin skill's questions, answered (Cody, 2026-11-24):

- **The top-bar widget:** Locus works without it (the service does the
  work), but it doesn't get the skill's optional-widget treatment (a hide
  switch in its own UI, a way back, a drag-off warning). Users want the
  button to manage it, and someone who removes it probably doesn't want
  Locus. On an `omarchy plugin add --enable` install, removing the widget
  turns Locus off; its teardown takes the tint, dimming and shader off the
  screen, and its settings stay in its own files for when it's turned back on.
- **Hiding the icon** is only for the indicators route (README, "Show it
  with Omarchy's indicators"): the widget setting `showIcon`, set with
  `omarchy-shell shell setBarWidget io.github.cwilliams5.locus showIcon false '{}'`.
  The widget stays on the bar at almost no size (one pixel each way: a zero
  side on either axis and the bar skips it for Tab, `Bar.qml`
  `panelNavigationSlots`; 1x0 on a top bar did, R8 fit F1), keeps Locus on, and opens the panel for the indicator. Losing
  that setting (the widget removed and re-added) only brings the icon back,
  which the skill allows in a bar entry.
- **Settings** live only in Locus's own two files (rule 7), protected by rule 13.
- **Locus off is hands off** (R1-M7): while it's off with no hold of its own
  and no preview (`Service.inCharge`), Locus sends hyprsunset nothing: no
  putting back after a `hyprsunset.conf` switch or a freshly started
  hyprsunset, no gamma it didn't set. Switching off is an explicit act and
  clears the screen, a tint set elsewhere included (Cody, 2026-11-25; R1-L10
  had made it leave that tint). Removal is not an act about the tint, so it
  leaves another tool's tint alone. While on, Locus does override the
  user's own `hyprsunset.conf` profiles (README, Known limits).
- **Omarchy's own Night Light** stays as it is; Locus never edits
  `shell.json` (README: how to take it out of the indicators by hand). Its
  indicator only reads hyprsunset at start and after its own toggle, so Locus
  runs `omarchy-shell -q nightlight refresh` once its tint settles warm or
  neutral (`nightLightRefresh`, R1-L14): about two short commands a night
  (each a handful of processes), plus one each way when an app pauses it.

## How it works, in one screen

- **The sun is counted in the place's own solar days** (`Model.solarDate`:
  the UTC date at its mean solar time, four minutes per degree), and a day is
  stepped as exactly 24 hours. Local days once read the local date as a UTC
  date: Samoa was "night" all year, Tokyo's coordinates on a Los Angeles
  clock most of it (R1-H1). A sun that never sets is a day with no night.
  `tests/zones-check.js` checks it on date-line clocks and with distant
  coordinates against an independent formula. A sun that never rises
  (the polar night: the solver puts sunrise and sunset both at noon) is a
  night with no fades at that noon (`sun.noDay`, `polarEdge`); they cleared
  the screen to about 6300K every noon (R3-L4).
- `Model.kelvinAt(settings, location, now, paused)` is the whole schedule as
  a pure function of the time: off, the temperature, or a point along a fade
  (`rampAt`; even steps in mireds via `mixKelvin`). A paused app forces off.
- `Model.desiredState` holds the on/off logic: a hold first (`override`: a
  set time or till morning, optionally with its own temperature for Movie
  mode; it works even while Locus is off), then Locus off (`enabled`, the
  panel's switch: off until turned on), then the mode: Sun, Custom, or
  Always (warm whenever on; Sun mode with no location acts the same).
  `Model.statusAt` / `nextChange` give the status line the next time the
  screen really changes, not when a hold expires. The switch used to mean
  "warm now" and held until the next change; Cody found that confusing (off
  read "off until 6:30 AM"), so it became Omarchy-style on/off on 2026-11-20.
  Old files migrate in `combineSettings` (Manual becomes Always, on only if
  its `manualOn` was).
- Over the night, `Model.targetKelvin` moves from the saved temperature to
  the bedtime level (`bedtimeAt`), and `Model.gammaAt` eases dimming in
  (`dimAt`) and back out with the clear-down (`clearDownShare`). `nightAt`
  is the night under way and `clockInNight` places clock times like bedtime
  in it: their first time inside the night, else a time within 12 hours
  before the start covers the whole night. (Placing them "nearest the
  start" broke nights longer than 12 hours.) With twilight on, `fadeInMs` /
  `fadeOutMs` come from civil dusk and dawn (`twilightTimes`).
- `Model.nextDueAt` lists every moment something changes by itself (switches,
  fade steps, bedtime, dimming, hold ends, `hyprsunset.conf` times); the
  service sleeps until the next, never more than a minute.
- `Service.tick()` runs on `checkTimer`: work out the plan, start a look,
  sync the shader, schedule the next check. `handleProbe` reads the answer,
  spots a restarted hyprsunset (6000K), a `hyprsunset.conf` switch (put it
  back) or a hand (hold until the next change), then calls `step()`, which
  sends a change if one is due and visible, fading big jumps over 2 s.
- Gamma (dimming) has its own request, `syncGamma`, sent only when the wanted
  value changes (rule 11). The schedule's own on and off edges run the
  user's `onCommand` / `offCommand` (`scheduleCommand`; never on the first
  look after a restart).
- The panel's 24-hour strip comes from `Model.daySamples`, worked out only
  while the panel is open.
- A change Locus didn't make (Omarchy's toggle, a `hyprctl` command) is
  `externalHold`: left alone until the plan's next on/off change
  (`plan.until`), shown as "Set elsewhere" / "Turned off elsewhere" (6000K
  and up reads as off, as Omarchy's toggle reads it), and ended at once by
  Back to schedule, Locus's switch, or its slider or presets while it's on.
- Pausing is bindings, not polling: `ToplevelManager.activeToplevel` for the
  app's class, `Hyprland.activeToplevel.lastIpcObject.fullscreen` for real
  fullscreen, refreshed on Hyprland's `fullscreen`/`activewindowv2`/
  `closewindow` events only while "pause for fullscreen" is on.
- Location, in order: a city or coordinates typed in the panel (a city is
  looked up once with Open-Meteo's geocoding, on Enter, never in the
  background), IP detection (off by default, `geo.omarchy.org`), Omarchy's
  weather location if it has coordinates, the time zone's main city from
  `zone1970.tab`. The zone's name (`readlink -f /etc/localtime`) is read at
  start, after a long sleep, and when the clock's offset changes (Omarchy
  changes the zone live; R7-FF4); a same-offset move waits for a sleep.
- Settings load from two files (`Model.combineSettings`) and save back split
  (`Model.splitSettings`). The first time Locus runs with no settings, it
  copies Sundown's `heliotrope.json` once (owner-only); a settings file that
  still holds state (that import, or the single file from before the split)
  is split into the two files once.

## Platform facts this depends on (re-check after updates)

Tested on Omarchy 4.5.0, Hyprland 0.56.2 (Lua config), hyprsunset 0.4.0,
Quickshell 0.3.2.

- **Locus talks to hyprsunset over its socket**,
  `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.hyprsunset.sock`, the
  one `hyprctl hyprsunset` uses (`sunsetRequest` in Service.qml): one request
  per connection (`temperature`, `temperature 3000`, `identity`, `gamma 80`),
  a reply without a newline (`6500`, `ok`, or an error message), and the
  connection left open, so the client must close it (a client waiting for
  the server to close hangs). About 0.1 ms against 9 ms for a `hyprctl`
  process; in normal running Locus starts no processes. If the socket errors
  or is silent for 2 s, that one request goes through `hyprctl` instead.
- **hyprsunset is often not running,** and that's normal: Omarchy 4.5 doesn't
  start it at login (its toggle starts it on demand), and Locus starts it only
  when it needs a tint. A failed connection makes Quickshell log a warning,
  and the socket file can be stale after hyprsunset is killed (connection
  refused). So when a look finds it down and no tint is needed, Locus stops
  looking (`sunsetDown`) and watches the socket file, which hyprsunset
  recreates when it starts. Measured 2026-11-21: one warning when it goes
  down, then none. Both round 1 reviewers measured the watch firing within
  milliseconds of the socket being bound (stale socket or none). The watch
  only acts once a look has found hyprsunset down: killed while Locus
  thought it running, it's noticed at the next look (within the minute),
  which explains one of the 2.0.1 live-test misses. Locus logs "hyprsunset
  started; looking" when the watch fires. Re-check this after hyprsunset
  updates (it's hyprctl's protocol, not a documented API).
- **Never close a Quickshell `Socket` inside its own `error` signal**:
  when hyprsunset closed a connection before answering (exiting
  mid-request), doing so segfaulted Quickshell 0.3.2, and with it the whole
  Omarchy shell, even with Locus off (R2-H1, reproduced offscreen). The
  reaction runs a moment later (`Qt.callLater`, `sunsetSocketFailed`).
- **hyprsunset 0.4.0 applies the current `hyprsunset.conf` profile before it
  opens its socket** (`main.cpp` `loadCurrentProfile`, then `init()`): a
  fresh hyprsunset reports the profile's value, not 6000K, whenever a
  temperature profile is current. A profile's value on the first answer
  after hyprsunset was down counts as its start (R2-M1).
- **The socket file's watch also sees it created when there was none:**
  measured 2026-11-25 in the offscreen harness, with no file when the watch
  started and with the file deleted under it. Round 2 (R2-L15) once saw it
  miss with no file at all and added a fallback, kept since it costs nothing:
  while hyprsunset is down, each check asks again (`sunsetWatch.reload()`:
  opening a socket file fails with something other than "not found"). Its
  mutant can't fail a test, because the watch fires first.
- **An update needs a shell restart:** Quickshell 0.3.2 has no
  `Qt.clearComponentCache`, so a plugin reload keeps the old compiled QML
  (and the old `.pragma library` state). The README's Updating section says
  so (R2-L8).
- **`hyprctl` waits forever on a socket that accepts and never answers** (a
  hung hyprsunset; round 1 measured it still waiting at 30 s). The fallback
  runs it under `timeout 3`, with a watchdog, and drops a late answer
  (R1-M1); one hung request used to stop every later look and send.
- **A `.pragma library` JS module survives a plugin reload** (it's cached per
  engine) and **refuses writes to anything it doesn't declare**: an
  undeclared `Registry.clearedAt` made the teardown throw silently, before
  it took the tint off. Declare every shared value in `Registry.js`.
- **Omarchy's Night Light indicator** (`plugins/services/nightlight`) reads
  hyprsunset only at shell start and after its own toggle;
  `omarchy-shell -q nightlight refresh` makes it look again.
- `hyprctl hyprsunset temperature [K]`, `identity`, `gamma`. Even 6500K tints
  slightly, so "off" also sends `identity`. **`identity` doesn't change what
  `temperature` reports** (0.4.0 keeps the last value set). 0.4.0 does answer
  `identity get` (`true`/`false`), but Locus asks only `temperature`, one
  request a look, so a bare `identity` from elsewhere goes unseen (README,
  Known limits; round 9 found the request), and a reload's cleanup must have finished before the new
  instance sends (its marker says "done" after its `identity`; the first
  look waits for it, up to 5 s: R5-F3). The fake hyprsunset keeps an
  `identity` file the same way.
- An identity profile in `hyprsunset.conf` (Omarchy ships one at 07:00), or a
  profile without a temperature, reads back as 6000K afterwards.
- **hyprsunset 0.4.0 doesn't ignore SIGPIPE** (it answers with a plain
  `write()` and handles only SIGTERM and SIGINT): a client that gives up on a
  request (Locus's 2 s socket limit, a `timeout`-killed `hyprctl`) can kill a
  hyprsunset that was stalled when it finally answers, which clears any
  tint. Upstream's to fix (`MSG_NOSIGNAL`); noted by round 9, not seen live.
- **hyprsunset serves one client at a time** and waits for the client to
  close: a connection Locus left open would block every other client. The
  fake notes any left open over 3 s, and the test fails on it.
- hyprsunset waits for its next profile in one-minute naps on a clock that
  stops during sleep, so a switch time passed while asleep lands up to a
  minute late. Locus looks at +2 s and +62 s and keeps a two-minute grace.
- **hyprsunset 0.4.0 applies colour in whole steps of 100K.** `matrixForKelvin`
  took an integer and divided it by 100, truncating; upstream issue #94 was
  closed with `temp /= 100.F`, which still truncated because `temp` stayed an
  integer (checked 2026-11-20 by compiling it: 3000 to 3099 give the same
  matrix). So a 6500K-to-3000K fade changes the screen 35 times, steps of
  about 2 mireds near 6500K and 11 near 3000K. Reported as hyprwm/hyprsunset#103
  (2026-11-20, approved by Cody); **fixed upstream 2026-11-24** in 7d75ea3
  (`matrixForKelvin(float temp)`, read and correct), not yet released (the
  latest is still 0.4.0). It reaches users with hyprsunset's next release,
  then Arch's package, then Omarchy's stable mirror. When the new hyprsunset
  is installed: check a fade really steps finer, then drop the README's
  Known limit and update "Tested with" here and in the README.
- **Screenshots don't show hyprsunset's tint** (it's a CTM applied after
  capture); they do show the below-1000K screen shader. README images apply
  hyprsunset's own matrix with `media/tint.sh` and say so.
- `hyprctl hyprsunset gamma [percent]`: gamma multiplies whatever matrix is
  set, identity included, so dimming works with the tint off. hyprsunset
  starts at 100%, and every profile switch sets the profile's gamma (100%
  unless it names one).
- Hyprland reports a cleared `decoration:screen_shader` as `""` with
  `set: true` once anything has set it, and `[[EMPTY]]` before.
- **Every `hyprctl eval` empties `hyprctl configerrors`** (Hyprland 0.56's
  `CConfigManager::eval` starts with `m_errors.clear()`): putting the deep
  red back after a config reload hides that reload's errors from scripts and
  agents that read the list. README, Known limits. Locus evals only when the
  shader must change, never above 1000K (round 8 fit F2).
- The Omarchy UI kit (`qs.Ui`: `KeyboardPanel`, `Button`, `PanelHero`...)
  renders text as plain text.
- **Clipboard reads** (Qt 6.12, QTBUG-149610, omarchy#15083): editable text
  fields are reported to make the shell read the whole clipboard on every
  copy. Measured 2026-11-21 with
  `~/.claude/skills/go-public/scripts/omarchy-qt-pitfalls.sh --measure`
  (an 8 MB copy): **any open shell panel with keyboard focus reads it**,
  Locus's (7,993 KiB, with or without its text field) and Omarchy's own
  audio panel with no text field at all (8,010 KiB); with every panel closed,
  nothing, even after Locus's panel had been opened (its content stays
  loaded). Wayland offers the clipboard only to the focused window, so the
  cost is limited to while a panel is open. Locus keeps its location field
  in a `Loader` active only while editing anyway (a source check in the node
  tests enforces it). Don't
  toggle `readOnly` instead: setting it triggers a read too.
- **Never declare a QML property named `enabled`** (or another `Item`
  property) on a component: it hides the built-in one, and Omarchy's bar
  (`Util.itemContainsPoint`) reads `item.enabled` up the parent chain to
  decide what can be clicked. Locus's on/off is `locusOn` for that reason.
- Touching a plugin file in the installed copy makes the shell reload its
  plugins in place ("Local plugin changed, reloading"): `reloadPlugins`
  unloads every plugin's service, so any plugin's file changing (Locus's or
  another's, or an install) runs Locus's `Component.onDestruction` (gamma
  back to 100%), then a new one starts.
- **`omarchy plugin remove` deletes the plugin's folder right after
  disabling it** (`omarchy-plugin-remove`: `setPluginEnabled false`, then
  `rm -rf`), while the teardown's detached commands may still be starting:
  the teardown can't use a file from the plugin's folder (R7-FF2).
- **Omarchy starts the shell with `QS_DISABLE_FILE_WATCHER=1`**
  (`omarchy-launch-shell`); that only stops Quickshell reloading its own QML.
  `FileView` watches still fire with it set, a socket file created where
  there was none and one re-bound included (round 7's reviewer, measured).
- **`omarchy restart shell` runs the teardown too:** it stops the
  shell with `quickshell kill`, a graceful quit (`omarchy-restart-shell`),
  so the tint comes off and the next shell must recognize that cleanup: the
  `locus-cleared` marker is on disk for that reason (R4-FF1: the next shell
  took the neutral screen for "turned off elsewhere" all night). Only a
  crash or `kill -9` skips the teardown.
- `omarchy plugin update` fetches `origin HEAD` and only fast-forwards: a
  commit made inside the installed copy blocks updates.
- `omarchy plugin add` and `update` sometimes print "omarchy-shell is not
  responding" for their rescan; harmless.

## Working on it

- Tests: `tests/run` before every commit (about 13 minutes, nothing on
  screen, nothing written outside temp folders):
  - `node tests/model.test.js`, in New York, Los Angeles and UTC (the
    fixtures are New York's clock; the sun test runs other zones itself, in
    child processes, through `tests/zones-check.js`). A failing test doesn't
    stop the rest.
  - `tests/service.test.sh` (about 370 checks, 13 minutes): the real `Service.qml` and
    `Panel.qml` in a throwaway Quickshell on Qt's offscreen platform, HOME,
    XDG folders and `XDG_RUNTIME_DIR` in a temp folder, a made-up
    `HYPRLAND_INSTANCE_SIGNATURE` (so no Hyprland socket exists to reach),
    Omarchy's `KeyboardPanel` stubbed. hyprsunset is `tests/fake-hyprsunset.py`
    on the real socket path, speaking its protocol; `uwsm-app` starts it,
    `hyprctl` (the fallback, and the shader script's) reads the same files.
    `tests/fake-hyprland.py` serves Hyprland's two sockets, so Quickshell's
    own Hyprland integration runs: fullscreen comes from its events and
    `j/clients`, config reloads from its `configreloaded` event. The fake
    hyprsunset can hang, close a connection without answering, and start at
    a profile's value; the stand-in `hyprctl` answers `[[EMPTY]]` for a
    screen shader never set, as Hyprland does, and can drop a shader with a
    reload right after an `eval`. Test seams: `frontForTests` (the app in front, a
    class name: no Wayland toplevels offscreen), `previewMilliseconds`, the
    rows' `wheel()` and the slider's `sliderWheel()`, object names on the
    key catcher, the bar icon, the twilight row and the slider (the bar
    icon's and indicator's own `pressed`/`wheelMoved` are called), two
    checks at once and a look racing a preview's send, and properties set
    through the harness's `poke`. The real panel is opened and closed (two of
    them for two monitors, one destroyed while open), its own buttons,
    switches, button groups and keys are pressed by firing their signals
    (`click`, `choose`, `key`: R7 fit T1, none ever had been; no real pointer
    or key events reach them offscreen), the indicator is loaded, and a shell
    restart is a real `kill -9` and relaunch. It fails if any of the logged
    stand-ins (`hyprctl`, `uwsm-app`, `omarchy`, `omarchy-shell`,
    `notify-send`, `curl`, `readlink`) ran in a way it doesn't expect, over
    the whole run (`reset_calls` keeps what each count-check clears); other
    commands (`sh`, `bash`, `jq`, `timeout`) run unlogged. No display, session bus or GTK theme
    reaches it (unset for the whole script: the IPC client finds the test
    shell by display). It runs on New York's clock (`TZ`), and checks both
    daylight-saving changes inside the shell's own engine (QV4 builds local
    times differently from node, R6-F4).
  - **Mutation check:** `node tests/mutate.js --all --jobs 4` (about 15 to
    19 hours for all 350-odd
    for all of them; a run that hits the 25-minute limit is TIMEOUT,
    undecided; `--confirm` runs the service test again for each mutant it
    killed and calls a kill that doesn't repeat FLAKY: a racy check once
    "killed" two mutants it never read, R7 fit T3)
    plants each entry of `tests/mutations.json` (the fixes, and the reviews'
    own one-line breaks to the core: `from` says which) on a scratch copy and
    expects a test to fail; plain `node tests/mutate.js` runs only the node
    tests. Add an entry for every fix. It copies only files git knows (`git add`
    new tests).
  - **Not covered by a test** (checked by reading): the late-answer guard
    after the `hyprctl` watchdog gives up (the `timeout` normally ends it
    first), an empty-file recheck cancelled by a broken read, Qt's own
    `WheelHandler`/`MouseArea` delivering wheel events (the rows' `wheel()`
    and the slider's `sliderWheel()` are tested), Up/Down scrolling (the
    stub panel never needs to scroll), the panel and indicator's service
    lookup backing off, a backward clock jump ending a switch fade, and
    Locus's own two-second switch fade overwriting a change made during it
    (by design), the socket watch's fallback `reload()` while hyprsunset
    is down (the watch itself fires first), the IP lookup's 3-hour pace (the
    stand-in never answers), the 24-hour strip's minute timer, the location
    field's own Enter and Escape (a `TextField`; `setLocation` is tested),
    the indicator's peek hold (no bar to hold offscreen), a working
    connection clearing "down" when the socket watch hasn't (the watch fires
    first), which monitor's
    panel the indicator opens (offscreen no panel has a window, so every
    panel answers), Qt delivering real clicks and key presses to the panel's
    controls (their signals are fired instead), and the time zone read again
    when the clock's offset changes (the test's clock is a fixed `TZ`; the
    long-sleep path is tested).
- `omarchy plugin validate .` checks the manifest.
- To try a branch live: `git -C ~/.config/omarchy/plugins/io.github.cwilliams5.locus fetch <working copy> <branch>`,
  check out `FETCH_HEAD`, `omarchy restart shell`. **The restart is not
  optional:** changing the files makes the shell reload the plugin by itself
  ("Local plugin changed, reloading"), but with the QML it already compiled,
  so a test without the restart tests the old code (2026-11-21: a fix looked
  broken, and debug lines never appeared, until the shell was restarted). Afterwards put it back on
  `main` and `omarchy plugin update`. QML already loaded stays cached, so
  always restart the shell after changing it.
- Status: `omarchy-shell io.github.cwilliams5.locus.control status` (includes
  `nextCheckSeconds`, `paused`, `frontApp`).
- The shell log: `/run/user/$UID/quickshell/by-pid/<pid>/log.log`, pid from
  `pgrep -f 'quickshell -n -p /usr/share/omarchy/shell'`. Right after
  `omarchy restart shell` the pid can still change; the newest folder
  (`ls -t /run/user/$UID/quickshell/by-pid | head -1`) is safer. Locus logs
  as `locus: ...`.
- Before testing anything visible, save the user's settings with the status
  command and restore them through IPC afterwards, never by rewriting the
  file (rule 7).

## Releasing

1. Bump `version` in `manifest.json`; tests and `omarchy plugin validate .`
   pass; README up to date.
2. Privacy scan, commit, push.
3. `gh release create vX.Y.Z` with notes Cody has approved.
4. The marketplace: its "Plugin verification" issue form with the full
   40-character commit SHA (see the go-public skill's `omarchy.md`; the
   ship-update skill walks through it).
5. Before a public release, the go-public skill's checks: the privacy scan
   last, an independent review by a fresh agent, and the marketplace's own
   security baseline run offline.

## Voice and conventions

Plain, practical, Windows terms where they help, no hype, no emoji. See
`branding/BRANDING.md` for the project's own voice notes (no health claims;
temperatures as `3000K`). Commit messages say what changed and why.

## Status and open ideas (2026-11-26)

**Released and public.** v2.0.0 (tag on e590349, 2026-11-20); the history of
how it got here is `docs/PLAN.md`. The go-public run (Cody's skill) is done;
its trial log is kept outside the repo.

**Marketplace: listed 2026-11-22** (omacom/omarchy-plugin-marketplace#15493,
closed approved-and-verified at 25ff262; category Appearance; tags bar,
hyprland, quickshell). The reviewer (HANCORE-linux) reads every file and
cites file:line. Round 1 found a Medium (coordinates in
degrees/minutes/seconds sent to the geocoder) and a Low (Sundown's import
passing through the synced file): fixed in fb8763a. Then 25ff262 (quiet
while hyprsunset isn't running).
- Any commit after 25ff262 shows as "Update unverified" on the listing until
  a "Plugin verification" request (the issue form, full 40-character SHA)
  is approved. Docs-only commits can wait for the next release. Every issue
  and reply is public: show Cody the exact text first.

**Strict review on `release-2.0.1`** (findings, fixes and tests in
`docs/PLAN.md`): rounds 1 and 2 on 2026-11-24; Cody's controls decision
built (`docs/PLAN.md`, "Controls": Locus's slider and presets take over
while Locus is on, its off switch clears an outside tint, removal and the
command-line preview leave it); rounds 3 to 6 overnight 2026-11-24/25 and
round 7 the next day, none of 5 to 7 with a critical or high issue. The live
test passed on 2026-11-25 (Cody's installed copy is on `c65e522`, not main).
Round 7's fit lows were built the same evening, then rounds 8 to 11 (8, 10
and 11 with no critical or high, 11 nothing above low; 9 one medium). Round
11 is the stopping point for patching (Cody's rule: no critical or high, and
Claude comfortable); `docs/PLAN.md` round 11 has why, the redesign (a
teardown the next instance cancels) and what the rounds cost. Cody then chose
to do that redesign, the text-field swap, the finding-ID cleanup and the
smaller open items before releasing 2.0.1 (one release, one verification):
see the plan's "Where things stand".

**Next release: 2.0.1, on branch `release-2.0.1`** (unreleased work stays
off main: `omarchy plugin update` ships main to every user). Since the tag:
fb8763a, 25ff262 (marketplace review), then on the branch: the preview fix
(a daytime preview starts hyprsunset, which came up at 6000K and Locus put
the schedule back, undoing it), the settings rules (rule 13), the offscreen
service test and mutation check, and the README (hyprsunset#103 fixed
upstream; the indicators route hides the icon by command, with a warning
not to drag it off). Version is 2.0.1 in `manifest.json`. Also the "set elsewhere" status line (below). Left: the
review rounds' end, a live test of the final code, release notes Cody
approves, merge, release, then the Plugin verification form.

**Omarchy's own Night Light** (Cody, 2026-11-24): no `shell.json` writes to
remove it (rule 10 and the README's promise; and a disabled Locus would
leave no night light). Instead, while something outside Locus holds the
temperature (`externalHold`, usually Omarchy's toggle), the status line says
so ("Set elsewhere to 4000K until 6:42 PM", "Turned off elsewhere until
6:30 AM"; `Service.elsewhere`, `Status.line`) instead of what Locus would
show, and Back to schedule (`hold("clear")`) shows to hand the screen back.
In 2.0.1.

**Upstream:** hyprwm/hyprsunset#103 fixed 2026-11-24 (7d75ea3), unreleased;
see the platform fact for what to do when it arrives.

**Decided, don't re-open without Cody:** no daytime tint (B8); none of the
heavier features (screen effects, ambient light sensor, calls, per-monitor,
smart bulbs); the header switch is Locus on/off (B11).

## Distribution

The Omarchy plugin marketplace (submitted 2026-11-20 as #15493, listed
2026-11-22): it's a shell plugin, so users install it with `omarchy plugin add https://github.com/cwilliams5/omarchy-locus.git --enable`.
No `git clone` install alternative in the README: the marketplace's security
baseline flags it.
