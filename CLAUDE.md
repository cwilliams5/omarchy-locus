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
location by city name, and keeps the screen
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
manifest.json      plugin id io.github.cwilliams5.locus; service + bar widget (entry points in src/)
Indicator.qml      optional: the icon among Omarchy's indicators instead. Stays at the
                   root: users who followed the README point their shell.json at it
src/Model.js       all the logic that can be tested: sun times, schedules,
                   fades, what's due next, pausing, settings, hyprsunset.conf
src/Service.qml    the one part that talks to hyprsunset: checks, decides,
                   sends, holds, pausing, the IPC commands
src/Panel.qml      the bar icon and its panel (with a keyboard cursor, as Omarchy's panels have)
src/LocationField.qml  the panel's location field: not a native text input (see the platform facts)
src/Status.js      the status line and tooltip text, shared by Panel.qml and Indicator.qml
src/ArcIcon.qml    the Locus mark drawn in QML, for the bar icon and the panel header
src/Registry.js    hands the service to widgets under replacement bars
src/warm-shader.sh the screen shader for temperatures below 1000K
src/i18n/en.json   the panel's strings (Omarchy picks the language)
tests/run          every test (`tests/run quick`: node only)
tests/model.test.js  node tests for Model.js
tests/service.test.sh  the real Service.qml and Panel.qml offscreen, on scratch
                   files and stand-in commands (settings files, previews)
tests/mutate.js    plants tests/mutations.json one at a time; each must fail a test
docs/PLAN.md       what's open, decisions not to reopen, accepted limits
branding/          the name, logo and palette (BRANDING.md, build.py)
media/             README images; tint.sh applies hyprsunset's matrix to a screenshot
icon.svg           the app tile
preview.png        the marketplace listing card (a smaller copy of media/hero.png)
```

The code moved into `src/` for 2.0.1 so the GitHub page reaches the README
quickly; only what people expect at a repo's root stays there.

## Rules that must not be broken (and why)

1. **Look before you send, and leave a change made elsewhere alone.** Every
   check reads hyprsunset's temperature first (`startProbe` ->
   `handleProbe`) and only then decides what to send (`step`): sending first
   let a fade step overwrite a change made elsewhere (Omarchy's toggle)
   before Locus had seen it. A reading Locus didn't cause is `externalHold`,
   left alone until the plan's next on/off flip (`plan.on`, not a paused app
   coming and going), Back to schedule, Locus being switched on or off, its
   slider or presets used while it's on (Cody's decision, 2026-11-25: making
   them leave the tint felt backwards), or the screen coming back to Locus's
   own level (`ownTarget`: never "what Locus last sent", which after a
   preview's give-back is the outside tint itself). The rule in one sentence:
   **Locus only touches the screen while it still shows what Locus last put
   there, and no instance ever has to recognize another's cleanup.** It holds
   through:
   - **reloads and restarts:** a plugin reload or update, and a graceful
     shell quit (`omarchy restart shell`), leave the screen exactly as it is;
     only Locus being disabled or removed clears it. The teardown tells them
     apart by Omarchy's registry view (`pluginRegistry`; see the platform
     facts); without one it can't, and leaves the screen. A clearing
     teardown waits half a second and clears only if no newer instance has
     claimed the screen (each writes its id to `claim-<session>` in Locus's
     runtime folder as it starts): disabled and
     enabled again at once, the new one takes the screen over instead of
     finding the old one's cleanup on it. Each of the teardown's commands
     takes the runtime folder's lock before it reads the claim (the deep
     red's lock, rule 6), and a starting instance takes it before writing
     its claim, so one enabled again while a cleanup runs waits for it and
     reads the note it leaves. The teardown takes the dimming off only
     while hyprsunset still reads Locus's own value (the last it set, or one
     on its way; unknown, as before). The running
     instance keeps a note of the screen (`Model.noteText`: what's on it,
     whose, Locus's dimming, a preview and the tint it was shown over, and
     while a send is out, the send in flight and the value before it, the
     two the screen can show) in
     `Registry.note` and `$XDG_RUNTIME_DIR/locus/note-<Hyprland instance>`,
     written at once, from its first look on (a failed write is retried). A
     new instance reads it through the runtime check (see the platform
     facts, "Files under XDG_RUNTIME_DIR"), and its first look waits for
     that. The next instance's first look
     judges the screen against that note in one pure function,
     `Model.firstLook`, node tested rule by rule: the screen as the note says,
     a fade between that and Locus's level, Locus's level itself, or neutral
     while Locus wants neutral is taken over; anything else was set elsewhere.
     No note at all (a fresh login, the update from 2.0.0, whose teardown
     cleared the screen) makes a neutral screen blank. 2.0.1's development
     had each reload clear the screen and the next instance tell that
     cleanup from a hand turning the tint off; nine review rounds kept finding
     ways that broke, and this replaced it (the plan's Decisions);
   - **hyprsunset's own resets:** exactly 6000K is a restart or its identity
     profile (Omarchy's at 07:00). Nothing deliberate sends 6000K: Omarchy's
     toggle and Locus switch off at 6500K and identity, and Locus never sends
     6000K in a fade (`Model.roundKelvin`). A reset keeps an "off" set
     elsewhere (nothing changed on screen; `screenShown` keeps the last value
     through hyprsunset going down) and ends a tint set elsewhere; otherwise
     Locus puts its level back (it was winter mornings bringing the night
     back over an "off" that showed this mattered);
   - a preview (over an outside tint it ends back at it, `previewOutside`,
     taken from a look made as the preview starts, also when no tint set
     elsewhere was known yet: one made since the last look; Locus's own
     controls while it's on take over instead; a change made during it is
     kept, since its end is a look too: `endPreview` then `finishPreview`):
     the command line's `preview`, and the slider and presets while Locus is
     off. The note says a preview is showing, and its value, at once, so a
     crash's stranded preview is cleared and a tint set during it isn't;
   - the moment right after a send (a different reading is a hand, unless
     it's a profile's value or the send itself failed, `applyFailed`);
   - the teardown at removal: its detached shell reads hyprsunset first and
     clears, or gives a preview's outside tint back, only over what Locus
     last put there, and then writes the note (a neutral screen Locus's, or
     someone else's tint), for a Locus turned back on in the same session;
   - a look that times out (a hung hyprsunset): it changes nothing at all;
     the next look that answers decides, a preview's first look included (it
     keeps the tint last seen to give back);
   - the hold's end when the screen comes back to Locus's own level: what's
     on screen is then Locus's (`applyTarget = ownTarget`), or after a
     give-back the next look took it for a new hand;
   - idle while hyprsunset is down, the plan's flips are still recorded
     (step()'s bookkeeping, in `tick`): a flip first seen when hyprsunset came
     back undid whatever had started it;
   - only the `hyprsunset.conf` profile in effect counts as hyprsunset's
     own (`Model.currentProfileValue`: matched against every profile,
     Omarchy's toggle's 4000K passed for the 4000K profile Omarchy's stock
     file suggests);
   - a warm-up starting under a warmer tint set elsewhere (Omarchy's toggle
     at 4000K in the day), when the night is at least that warm, takes that
     tint over where it is, and the warm-up joins it once it gets that warm
     (`joinAt`; anything Locus sends ends it): clearing it to warm up again
     from neutral left the screen cooler than chosen for half an hour. A
     night cooler than the tint takes the screen back at the flip, as before.
   The one exception: Locus's own two-second switch fade (`fadeTimer`) sends
   without looking. The strict-review findings behind each line are in git:
   the commits, and `docs/PLAN.md`'s history up to the 2.0.1 release.
2. **Never sleep longer than `Model.CHECK_MS` (60 s), and don't poll faster
   than needed.** (One exception: while hyprsunset isn't running and no tint
   is needed, the socket file's watch replaces the looks; see the platform
   facts.) `scheduleNext` wakes for whatever `Model.nextDueAt` says is
   due (a switch, the clear-down starting, the next visible fade step, a hold
   ending, just after a `hyprsunset.conf` switch time), 5 s while the panel
   is open, 1 s only while hyprsunset is starting or a send hasn't settled
   (at most 30 tries, a look that timed out counting as one, then the usual
   pace and a launch every 5 minutes). The fork began at a fixed
   15 s (5,760 checks a day); this is about 1,470 checks a day with the
   defaults, about 1,600 looks with the look after each send (simulated,
   also a node test: about 1,800 with twilight fades, bedtime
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
   when the shader's step changes, and at the fade's end (`Model.sameOnScreen`:
   every step re-sent `temperature 1000`, and hyprsunset re-commits its
   matrix to every monitor each time). A jump is judged on what hyprsunset
   is told and against the schedule's own step (`Model.nextSend`: each
   shader step had become a two-second fade), and the two-second switch fade
   sends only what changes hyprsunset, and below 1000K a step only when the
   shader moves three of its ten steps (11 sends of the same 1000K and 9
   shader runs, a Hyprland eval each, per switch into deep red; holding it
   all to the end was a pause and a snap).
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
   ignored while the step was -1, two quick reloads lost the deep red), and
   once after the first look of a start to clear a leftover (it exits at
   once, creating nothing, when the shader on screen isn't Locus's; not
   before that look, which would blink the deep red a reload leaves).
   Running
   it on every check cost about 29,000 short-lived processes a day (and each
   run is about 80 ms and a dozen processes). Removing Locus while it's on
   takes the shader off in the teardown itself (`shaderOffScript`, the
   script's step 0 inline: `omarchy plugin remove` deletes the plugin's
   folder, script included, right after disabling it). One run at a time,
   the teardown included, by a lock on the runtime folder (not on the
   script, whose file an update replaces: an old teardown and a new
   instance's run then held "the lock" on two files, and the old one could
   undo the new deep red; the marketplace's review of 2.0.1). The teardown
   takes it after its half-second wait, gives up if it can't within 12 s
   (longer than a run's own 10 s deadline), and reads the claim only once it
   has it. The script runs with
   `pipefail` (a failed read once passed as "not Locus's shader" and left
   the deep red on), and a failed run taking the deep red off is retried at
   the next checks, up to 5 times; other failed steps wait for the
   step to change.
7. **Two files, each written only when its half changed.** Settings (Cody's
   choices) in `locus.json`, tracked by his dotfiles; state (holds, Locus
   on/off, typed and detected coordinates, and whether to detect the place
   from the IP address: each computer's choice from 2.0.4, never taken from
   the synced file, `syncedAutoLocation`) in `locus-state.json`, never
   tracked, so location never reaches git and a hold never rewrites the
   tracked file. **Locus runs no commands of the user's:** commands at
   sunset and sunrise were removed in 2.0.4 (Cody, 2026-12-04: the
   marketplace's review found three ways in a row a command could reach a
   computer without being set there: the synced file, Sundown's import, and
   a copied state file); one left in a file is never run, is said once a
   session, and is dropped at the next save (`Model.RETIRED_KEYS`). Every key has one home (`Model.SETTING_KEYS` /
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
    Locus's dimming then left the screen dim after off or removal.
    A reload or a crash leaves Locus's dimming on screen, so the note says
    whether it's there, and the next first look sends whatever is wanted,
    once (a reset since, exactly 6000K, means it's back at 100%).
12. **Run the privacy scan before the repo goes public, and before every push
    once it is** (the maintainer's own tooling:
    `~/.claude/skills/go-public/scripts/privacy-scan.sh .`),
    as the last step, after every file (this one included) is final.
13. **Never save over a settings file Locus couldn't fully read** (the
    omarchy-plugin skill's settings rules, applied 2026-11-24 for 2.0.1).
    `Model.readHalf` reports text that isn't a JSON object, or values Locus
    can't use (`Model.invalidKeys`: the wrong type, a time it can't read, a
    mode it doesn't know; `"enabled": "false"` in quotes used to turn Locus
    on), or a file it can't open (`unreadable`); while a file has
    a problem nothing is saved to it (`saveHalves`), a change that belongs
    in it is refused (`Model.patchBlocked`; automatic ones, a hold ending or
    a detected place, apply in memory), the panel says so, and one
    notification is sent once it has lasted half a second. Running, Locus
    keeps the settings it last read; at start-up, with nothing good read
    yet, it does nothing at all until the file is fixed (the defaults would
    turn on a Locus the user had switched off), except that Locus's own
    leftover from the instance before (a reload or restart leaves the night
    on screen) comes off, looking first, as with Locus off (`takeOffLeftover`). Keys Locus doesn't know are
    kept (`Model.unknownKeys`, written back by `splitSettings`). Before every
    save both files are read again (`refreshFromDisk`), so a change the
    watcher missed (a replaced symlink) is never saved over (one exception:
    the teardown's last-moment write of a step still waiting, which can't
    look or re-read from there). A failed save
    rolls memory back to the file and says so until a save works. A refused
    change is never reported as done: commands answer `refused`, and a place
    the files can't take isn't looked up, or is said and kept open when it
    was found. An empty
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
  `panelNavigationSlots`; 1x0 on a top bar did), keeps Locus on, and opens the panel for the indicator. Losing
  that setting (the widget removed and re-added) only brings the icon back,
  which the skill allows in a bar entry.
- **Settings** live only in Locus's own two files (rule 7), protected by rule 13.
- **Locus off is hands off**: while it's off with no hold of its own
  and no preview (`Service.inCharge`), Locus sends hyprsunset nothing: no
  putting back after a `hyprsunset.conf` switch or a freshly started
  hyprsunset, no gamma it didn't set. Switching off is an explicit act and
  clears the screen, a tint set elsewhere included (Cody, 2026-11-25; a
  review had made it leave that tint). Removal is not an act about the tint, so it
  leaves another tool's tint alone. While on, Locus does override the
  user's own `hyprsunset.conf` profiles (README, Known limits).
- **Omarchy's own Night Light** stays as it is; Locus never edits
  `shell.json` (README: how to take it out of the indicators by hand). Its
  indicator only reads hyprsunset at start and after its own toggle, so Locus
  runs `omarchy-shell -q nightlight refresh` once its tint settles warm or
  neutral (`nightLightRefresh`): about two short commands a night
  (each a handful of processes), plus one each way when an app pauses it.

## How it works, in one screen

- **The sun is counted in the place's own solar days** (`Model.solarDate`:
  the UTC date at its mean solar time, four minutes per degree), and a day is
  stepped as exactly 24 hours. Local days once read the local date as a UTC
  date: Samoa was "night" all year, Tokyo's coordinates on a Los Angeles
  clock most of it. A sun that never sets is a day with no night.
  `tests/zones-check.js` checks it on date-line clocks and with distant
  coordinates against an independent formula. A sun that never rises
  (the polar night: the solver puts sunrise and sunset both at noon) is a
  night with no fades at that noon (`sun.noDay`, `polarEdge`); they cleared
  the screen to about 6300K every noon.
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
  value changes (rule 11).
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
  changes the zone live); a same-offset move waits for a sleep.
- Settings load from two files (`Model.combineSettings`) and save back split
  (`Model.splitSettings`). Nothing is imported: Sundown's `heliotrope.json`
  was brought over until 2.0.4, and the marketplace's review found two ways in
  a row it could carry a command in, so Cody dropped it (2026-12-04). A
  settings file that still holds state (the single file from before the
  split) is split into the two files once.

## Platform facts this depends on (re-check after updates)

Tested on Omarchy 4.6.1, Hyprland 0.57.2 (Lua config), hyprsunset 0.4.0,
Quickshell 0.3.2 (Arch's `0.3.2.r7`). Written on Omarchy 4.5.0 and Hyprland
0.56.2; re-checked 2026-12-22 against 4.6.1's and 0.57.2's source, with the
full suite, and live for the deep red. Nothing Locus runs had to change:

- Omarchy still destroys a disabled plugin's registry view before its service
  (`syncPluginApis`, then `_syncServices`), and a reload still keeps it, so
  the teardown still tells a removal from a reload. `omarchy plugin update`
  now ends in `reloadPlugins` (it was `rescanPlugins`).
- `omarchy restart shell` is still a graceful quit, and this Quickshell still
  has no `Qt.clearComponentCache`: an update still needs the restart.
- Hyprland's fullscreen modes are plain 0, 1 and 2 now, so the bit-2 test
  (rule 4) holds; `eval` still clears `configerrors`.
- The deep red, live: a `hyprctl reload` posts one `configreloaded` (up to
  four on 4.5) and a theme switch two; each drops the shader and Locus had it
  back within a quarter of a second. Its handling is a flag, not a count.
- For the tests only: `PanelKeyCatcher.activateRequested` takes the modifiers
  (emitted without them it does nothing), and Omarchy's Style reads its
  options in one `hyprctl -j --batch getoption` call.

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
  down, then none. Two reviewers measured the watch firing within
  milliseconds of the socket being bound (stale socket or none). The watch
  only acts once a look has found hyprsunset down: killed while Locus
  thought it running, it's noticed at the next look (within the minute),
  which explains one of the 2.0.1 live-test misses. Locus logs "hyprsunset
  started; looking" when the watch fires. Re-check this after hyprsunset
  updates (it's hyprctl's protocol, not a documented API).
- **Never close a Quickshell `Socket` inside its own `error` signal**:
  when hyprsunset closed a connection before answering (exiting
  mid-request), doing so segfaulted Quickshell 0.3.2, and with it the whole
  Omarchy shell, even with Locus off (reproduced offscreen). The
  reaction runs a moment later (`socketFailedSoon`, a zero-length timer of
  the instance's own, then `sunsetSocketFailed`; not `Qt.callLater`, whose
  call left pending at a reload ran on the destroyed instance).
- **hyprsunset 0.4.0 applies the current `hyprsunset.conf` profile before it
  opens its socket** (`main.cpp` `loadCurrentProfile`, then `init()`): a
  fresh hyprsunset reports the profile's value, not 6000K, whenever a
  temperature profile is current. A profile's value on the first answer
  after hyprsunset was down counts as its start.
- **The socket file's watch also sees it created when there was none:**
  measured 2026-11-25 in the offscreen harness, with no file when the watch
  started and with the file deleted under it. A review once saw it
  miss with no file at all and added a fallback, kept since it costs nothing:
  while hyprsunset is down, each check asks again (`sunsetWatch.reload()`:
  opening a socket file fails with something other than "not found"). Its
  mutant can't fail a test, because the watch fires first.
- **An update needs a shell restart:** Quickshell 0.3.2 has no
  `Qt.clearComponentCache`, so a plugin reload keeps the old compiled QML
  (and the old `.pragma library` state). The README's Updating section says
  so. Omarchy hands the service the new manifest at that reload while the
  old code runs, so `Model.VERSION` (kept equal to `manifest.json`'s by a
  node test) differing from it means a restart is due: `status` and the
  panel say so (from the release after 2.0.1 on, since the code saying it
  must already be running).
- **`hyprctl` waits forever on a socket that accepts and never answers** (a
  hung hyprsunset; a reviewer measured it still waiting at 30 s). The fallback
  runs it under `timeout 3`, with a watchdog, and drops a late answer; one
  hung request used to stop every later look and send.
- **A `.pragma library` JS module survives a plugin reload** (it's cached per
  engine) and **refuses writes to anything it doesn't declare**: an
  undeclared value made the teardown throw silently, before it took the
  tint off. Declare every shared value in `Registry.js`.
- **Omarchy's Night Light indicator** (`plugins/services/nightlight`) reads
  hyprsunset only at shell start and after its own toggle;
  `omarchy-shell -q nightlight refresh` makes it look again.
- `hyprctl hyprsunset temperature [K]`, `identity`, `gamma`. Even 6500K tints
  slightly, so "off" also sends `identity`. **`identity` doesn't change what
  `temperature` reports** (0.4.0 keeps the last value set). 0.4.0 does answer
  `identity get` (`true`/`false`), but Locus asks only `temperature`, one
  request a look, so a bare `identity` from elsewhere goes unseen (README,
  Known limits). The fake hyprsunset keeps an `identity` file the same way.
- An identity profile in `hyprsunset.conf` (Omarchy ships one at 07:00), or a
  profile without a temperature, reads back as 6000K afterwards.
- **hyprsunset 0.4.0 doesn't ignore SIGPIPE** (it answers with a plain
  `write()` and handles only SIGTERM and SIGINT): a client that gives up on a
  request (Locus's 2 s socket limit, a `timeout`-killed `hyprctl`) can kill a
  hyprsunset that was stalled when it finally answers, which clears any
  tint. Upstream's to fix (`MSG_NOSIGNAL`); noted in a review, not seen live.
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
  shader must change, never above 1000K.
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
  cost is limited to while a panel is open. The marketplace reviewer blocks
  native text inputs (`TextField`, `TextInput`, `TextEdit`, `TextArea`)
  anyway, so Locus has none: `LocationField.qml` keeps its text in a string,
  drawn as plain Text, and pastes only on Ctrl+V, Shift+Insert or a
  middle-click, through `wl-paste` under `timeout` (2 s, at most 256 bytes,
  timeout's process group killed at the end), with a deadline on `wl-paste`
  itself too (`timeout -s KILL 2`, a process group of its own: Quickshell
  kills the outer `timeout` outright when the field is destroyed mid-paste,
  and that group kill never comes; and `wl-paste` 2.3.0 forks `cat` to do
  the reading, which `--foreground` would leave holding the pipe) and a
  cancelled paste's output dropped (each paste is a process of its own). That's the reviewer's bar for a paste (Legato's
  sign-in field, whose paste is run by its service instead). A node test
  fails on any native text input in the plugin. What it gives up against a native field, fine for a city or a pair
  of coordinates: it edits only at the end (typing, Backspace, Ctrl+Backspace
  for a word, select-all to type over), with no caret to move, no copy, cut
  or undo, and no dead keys, compose or input method (a `FocusScope` gets no
  composed text: an accented name typed with a dead key loses its accent;
  pasting it works).
- **Files under `XDG_RUNTIME_DIR`: the marketplace reviewer's bar** (a Medium
  for another plugin, #16243, 2026-12): only in a private folder (the
  user's, not a link, nobody else can write), read only as a bounded
  regular file, never by a blocking read in the shell, and no write that
  follows a link. Locus's runtime check (`startRuntimeCheck`, one short
  process under `timeout` at each start) makes and checks
  `$XDG_RUNTIME_DIR/locus` (also the deep red's folder; `warm-shader.sh` checks
  it the same way), tightens it to 700, writes the claim through a new file
  renamed into place, removes a note that's a link or someone else's, and
  prints the note (at most 128 bytes), all under the folder's lock (waiting
  out a teardown or a deep-red run, at most 15 s, then going ahead). Until it
  answers nothing ticks; a
  folder that fails it means no files (Registry still carries the note across
  a reload). The teardown's note writes go through a new file and `mv`, and
  its reads of the claim are `head -c 64`; it goes ahead only over its own
  claim or an older one (ids start with the time: an instance destroyed
  mid-check can have its check write its claim late). The deep red's `base`
  files there are read the same way (a regular file of the user's, at most
  4 KB) and written through a new file and `mv`, and `warm-shader.sh` runs
  under `timeout 10` with a bounded wait for its lock (the folder itself,
  which an update doesn't replace; rule 6). Its generated `warm-*.frag` files
  are never deleted: another Hyprland session's screen shader may be one, and
  an unchanged file keeps its old date (2.0.4's cleanup of files unused for a
  day was the review's fourth Medium). A failed note write is retried with the
  FileView pointed at the file afresh (it skips a text equal to the one it
  last tried, even when that write failed).
- **Never declare a QML property named `enabled`** (or another `Item`
  property) on a component: it hides the built-in one, and Omarchy's bar
  (`Util.itemContainsPoint`) reads `item.enabled` up the parent chain to
  decide what can be clicked. Locus's on/off is `locusOn` for that reason.
- Touching a plugin file in the installed copy makes the shell reload its
  plugins in place ("Local plugin changed, reloading"): `reloadPlugins`
  unloads every plugin's service, so any plugin's file changing (Locus's or
  another's, or an install) runs Locus's `Component.onDestruction` (which,
  at a reload, leaves the screen as it is), then a new one starts.
- **`omarchy plugin remove` deletes the plugin's folder right after
  disabling it** (`omarchy-plugin-remove`: `setPluginEnabled false`, then
  `rm -rf`), while the teardown's detached commands may still be starting:
  the teardown can't use a file from the plugin's folder.
- **Omarchy starts the shell with `QS_DISABLE_FILE_WATCHER=1`**
  (`omarchy-launch-shell`); that only stops Quickshell reloading its own QML.
  `FileView` watches still fire with it set, a socket file created where
  there was none and one re-bound included (a reviewer measured it).
- **`omarchy restart shell` runs the teardown too:** it stops the shell with
  `quickshell kill`, a graceful quit (`omarchy-restart-shell`). Only a crash
  or `kill -9` skips it.
- **Omarchy hands a plugin's service its own view of the plugin registry**
  when the service declares `property var pluginRegistry`
  (`shell.qml` `ensureService`; `PluginRegistryApi.qml`, a "read-only,
  self-scoped registry view for an installed third-party plugin"; not in
  Omarchy's plugin docs). Disabling or removing the plugin, or dragging its
  widget off the bar, destroys that view (`prunePluginApis`, in
  `syncPluginApis`) before the service (`_syncServices`), so the teardown
  finds `pluginRegistry` null; a plugin reload or update
  (`unloadPluginServices`) and a graceful shell quit leave it there with
  `enabled` true. Measured 2026-11-26 on Omarchy 4.5's own shell (a scratch
  copy with its windows taken out, a probe plugin): reload, graceful quit,
  `setPluginEnabled false`, `omarchy plugin remove`, re-enable. Qt's
  `aboutToQuit` doesn't fire at a graceful quit. Some cases still look like
  a reload and leave the tint: a plugin folder deleted by hand without
  disabling it; `omarchy plugin remove` of a Locus kept running from
  `plugins[]` with its widget off the bar (the script disables a bar-widget
  plugin only when its widget is on the bar, `listPlugins`' `enabled`, so it
  deletes the folder without disabling); a disable within ~150 ms of an
  unrelated plugin reload; and the shell quit and never started again (as a
  crash always has). An Omarchy
  that stops handing the view over: Locus logs it once, and its teardown
  leaves the screen. Re-check after Omarchy updates.
- `omarchy plugin update` fetches `origin HEAD` and only fast-forwards: a
  commit made inside the installed copy blocks updates.
- `omarchy plugin add` and `update` sometimes print "omarchy-shell is not
  responding" for their rescan; harmless.

## Working on it

- Tests: `tests/run` before every commit (about 25 minutes, nothing on
  screen, nothing written outside temp folders):
  - `node tests/model.test.js`, in New York, Los Angeles and UTC (the
    fixtures are New York's clock; the sun test runs other zones itself, in
    child processes, through `tests/zones-check.js`). A failing test doesn't
    stop the rest.
  - `tests/service.test.sh` (about 430 checks, 25 minutes): the real `Service.qml` and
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
    reload right after an `eval`. The fake hyprsunset reads an empty state
    file again: the tests set the temperature with a plain `echo 4000 >`,
    which empties the file first, and a look in that instant read as a
    restarted hyprsunset's 6000 (R5-F2 failed about 1 try in 30 under load;
    a real hyprsunset has no such moment). Two limits of the fakes: the fake
    hyprsunset answers each connection on its own thread (the real one
    serves one at a time), and its `slowreply` slows only its socket, not
    the stand-in `hyprctl`, so the removal's own look is answered at once
    even in the slow-answer tests: they prove the teardown's decisions, not
    what a hyprsunset that slow would do to it (its 1 s look would give up
    and leave the tint). Test seams: `frontForTests` (the app in front, a
    class name: no Wayland toplevels offscreen), `previewMilliseconds`, the
    rows' `wheel()` and the slider's `sliderWheel()`, object names on the
    key catcher, the bar icon, the twilight row and the slider (the bar
    icon's and indicator's own `pressed`/`wheelMoved` are called), two
    checks at once and a look racing a preview's send, and properties set
    through the harness's `poke`. The real panel is opened and closed (two of
    them for two monitors, one destroyed while open), its own buttons,
    switches, button groups and keys are pressed by firing their signals
    (`click`, `choose`, `key`; none ever had been; no real pointer
    or key events reach them offscreen), the indicator is loaded, and a shell
    restart is a real `kill -9` and relaunch. It fails if any of the logged
    stand-ins (`hyprctl`, `uwsm-app`, `omarchy`, `omarchy-shell`,
    `notify-send`, `curl`, `readlink`, `wl-paste`) ran in a way it doesn't expect, over
    the whole run (`reset_calls` keeps what each count-check clears); other
    commands (`sh`, `bash`, `jq`, `timeout`) run unlogged. No display, session bus or GTK theme
    reaches it (unset for the whole script: the IPC client finds the test
    shell by display). **How it's sealed, and how it proves it:** with no bus
    address and its own `XDG_RUNTIME_DIR`, the test Quickshell finds no
    session bus (libdbus and GDBus fall back to that folder's `bus`, which
    doesn't exist), no Wayland socket and no Hyprland. Unsetting the bus
    address alone would not be a seal: in the real runtime folder that
    fallback is the real bus. `launch_qs` refuses to start Quickshell while
    the script still has a bus address, a display or a GTK theme, and right
    after the first start the suite reads the running process's own
    environment (`/proc/<pid>/environ`: none of those, the scratch runtime
    folder with no `bus` in it, scratch HOME and XDG folders, the made-up
    Hyprland); either failing stops the run at once, before 25 minutes on
    the real session. Processes are stopped by the PIDs the run recorded,
    each checked against its own environment first (`kill_ours`: a PID from
    25 minutes ago may be someone else's now), with a scratch-path `pkill`
    as a fallback. Nothing of the user's is linked in (Omarchy's theme isn't
    needed: the panel runs on Omarchy's default colours). The mutants
    `seal-*` break each seal and must be caught. A check that reads a
    settings file right after a change must `await` it: saves go through
    Qt's safe write (written, flushed, renamed), and with `TMPDIR` on disk
    (the maintainer's, since 2026-12) the file lands milliseconds later, so
    two checks that read at once failed every run. **Run it from a snapshot**
    (`git ls-files` copied to a scratch folder) when you'll keep editing:
    bash reads the script as it goes, so edits made during a run reach it
    halfway and test new checks against the old code (2026-12-04). It runs on New York's clock (`TZ`), and checks both
    daylight-saving changes inside the shell's own engine (QV4 builds local
    times differently from node).
  - **Mutation check:** `node tests/mutate.js --all --jobs 4` (each mutant
    a full service run, about 25 minutes, so about 40 hours for all 413:
    run batches, as each round's own; a run that hits the 45-minute limit is
    TIMEOUT, undecided; `--confirm` runs the service test again for each
    mutant it killed and confirms the kill only when one of the same checks
    fails again, else FLAKY: timing checks failing under load once
    "confirmed" kills of mutants no test reached; every failing check is
    named)
    plants each entry of `tests/mutations.json` (the fixes, and the reviews'
    own one-line breaks to the core: `from` says which) on a scratch copy and
    expects a test to fail; plain `node tests/mutate.js` runs only the node
    tests. Add an entry for every fix. It copies only files git knows (`git add`
    new tests).
  - **Not covered by a test** (checked by reading): the late-answer guard
    after the `hyprctl` watchdog gives up (the `timeout` normally ends it
    first), an empty-file recheck cancelled by a broken read, Qt's own
    `WheelHandler`/`MouseArea` delivering wheel events (the rows' `wheel()`
    and the slider's `sliderWheel()` are tested), the keyboard cursor
    scrolling a control into view (`revealCursor`; the stub panel never needs
    to scroll), the panel and indicator's service
    lookup backing off, a backward clock jump ending a switch fade, and
    Locus's own two-second switch fade overwriting a change made during it
    (by design), the socket watch's fallback `reload()` while hyprsunset
    is down (the watch itself fires first), the IP lookup's 3-hour pace (the
    stand-in never answers), the 24-hour strip's minute timer, the location
    field's real key presses (its `type`, `erase`, Enter and Escape are
    called), a real clipboard behind `wl-paste` (its stand-in prints what a
    test gives it, slowly or never; the limits are also checked in the
    source by a node test, and the command was run by hand against a
    stand-in that floods and forks), the mouse hiding the
    keyboard cursor (no pointer offscreen),
    the indicator's peek hold (no bar to hold offscreen), a paste's output
    dropped when it ends just as it's cancelled (a cancelled paste delivers
    nothing anyway: GNU `head -c` holds a partial read back, so that mutant
    is equivalent), the runtime
    check's note not overwriting a send or preview already started (it
    answers in milliseconds, before anything can start), its "no answer"
    fallback after 25 s (the check's own `timeout 20` ends first), its going
    ahead without the folder's lock after 15 s, a working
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
  `nextCheckSeconds`, `paused`, `frontApp`, and `version`, `installedVersion`
  and `restartNeeded`: the code running against the manifest on disk).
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

## Status and open ideas (2026-12-05)

**Released and public:** v2.0.5 (2026-12-05), after v2.0.4 (2026-12-05),
v2.0.3 and v2.0.2 (2026-12-04), v2.0.1 (2026-12-03) and v2.0.0 (2026-11-20).
2.0.5 removes 2.0.4's cleanup of old deep-red files (the review's fourth
finding). 2.0.2 and 2.0.3
fixed the marketplace review's first two findings (the deep red's lock, rule
6; commands taken from the synced file). 2.0.4 answers its third (Sundown's
import could copy commands in) and, at Cody's request, everything a
whole-plugin "predict the reviewer" check found, in one release: commands
and the import removed (rule 7), location detection set on each computer,
the city and IP lookups hardened, the location field's key repeat and paste,
the pause list, the teardown's tint and dimming under the folder lock (rule
1), and the lows; what it left is in the plan's "Accepted".
What's open and the decisions not to reopen are in `docs/PLAN.md`; how it
got here is git history. The go-public run (Cody's skill) is done; its trial
log is kept outside the repo.

**Marketplace: listed 2026-11-22** (omacom/omarchy-plugin-marketplace#15493,
closed approved-and-verified at 25ff262; category Appearance; tags bar,
hyprland, quickshell). The reviewer (HANCORE-linux) reads every file and
cites file:line. The "Plugin verification" request for 2.0.1 is #16774: the
maintainer's review found a Medium at each of 2.0.1 (the deep red's lock,
fixed in 2.0.2), 2.0.2 (commands taken from the synced file, fixed in
2.0.3), 2.0.3 (Sundown's import copying commands, fixed in 2.0.4 by
removing commands and the import) and 2.0.4 (its new cleanup of old deep-red
files could delete another session's shader, fixed in 2.0.5 by removing
it); the request's target commit moved with each. **Closed
approved-and-verified at e170fd7 (2.0.5) on 2026-12-05.**
- The listing follows the default branch only (the marketplace's
  `scripts/build-catalog.mjs`), as `omarchy plugin update` does. So work
  waiting for the next release goes on the pushed branch `next`, never on
  `main`, and the listing stays verified.
- Any commit after the verified one shows as "Update unverified" on the
  listing until a "Plugin verification" request (the issue form, full
  40-character SHA) is approved. Docs-only commits wait for the next release.
  Every issue and reply is public: show Cody the exact text first.

**2.0.1** went through thirteen strict-review rounds (2026-11-24 to 27): the
first eleven patched one knot (reloads clearing the screen) until it was
redesigned (the plan's Decisions), with every open item folded in (Cody: one
release, one verification); rounds 12 and 13 reviewed the redesign, the last
finding nothing above low (Cody's rule: no critical or high, and Claude
comfortable). The live test of the final code passed on 2026-12-03; then the
test suite's seal became something it checks itself, the code moved into
`src/`, and the four findings a "predict the reviewer" check expected were
fixed (the runtime folder, the paste's own deadline, refusals reported, the
README's processes and limits). Nothing further is planned.

**Upstream:** hyprwm/hyprsunset#103 fixed 2026-11-24 (7d75ea3), unreleased;
see the platform fact for what to do when it arrives.

## Distribution

The Omarchy plugin marketplace (submitted 2026-11-20 as #15493, listed
2026-11-22): it's a shell plugin, so users install it with `omarchy plugin add https://github.com/cwilliams5/omarchy-locus.git --enable`.
No `git clone` install alternative in the README: the marketplace's security
baseline flags it.
