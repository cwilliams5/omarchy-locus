# Locus development plan

The working plan for the development phase between branding and publishing.
It's written to survive a lost context: **if you're picking this up cold,
read "Resuming" first**, then the status list, then the item you're on.

Started 2026-11-19. Update the status list (and the item's notes) as you go,
in the same commit as the work.

## Resuming

1. Read `CLAUDE.md` (rules and why), then this file.
2. `git log --oneline -15` in the working copy to see what landed.
3. Check the live install matches: `git -C ~/.config/omarchy/plugins/io.github.cwilliams5.locus log --oneline -1`,
   and `omarchy-shell io.github.cwilliams5.locus.control status`.
4. The maintainer's dotfiles have their own rules (their CLAUDE.md; start
   with `chezmoi status`).
5. This whole phase sits inside a run of Cody's go-public skill, which is
   paused at the end of stage 3. Its trial log is kept outside this repo;
   after development, go-public resumes at stage 4 (README + media).

## Where things stand (update this when you stop)

- **2026-12-03: the live test of the final code passed** (`f0a1a4f`
  installed, "Release 2.0.1" below). Release notes rewritten to cover
  everything since 2.0.0 (kept outside the repo, in `~/Work/locus-review`),
  waiting for Cody's approval. Cody has one more fix to discuss before the
  release; then the notes, privacy scan, merge, tag, push on his OK, one
  verification request.
- **2026-11-27: round 13 done: the stopping point.** Neither review found a
  critical, high or medium issue; both called the reload/restart knot
  settled; every low is fixed with a test (`885a80f`, 439 service checks).
  Cody's rule (no critical or high, and Claude comfortable shipping): met.
  The redesign's mutation batch killed 33 of 35 (two equivalent); round
  12's and round 13's service mutants run after it in `~/Work/omarchy-locus-mut`
  (logs `mut12.log`, `mut13.log` in the session scratchpad). Next: the live
  test with Cody, release notes for his approval, privacy scan, merge
  `redesign` into `release-2.0.1` and main, tag v2.0.1, push on his OK, one
  verification request.
- **2026-11-27: round 12 done, round 13 running.** Round 12 (the first on
  the redesign) found no critical or high; its safety mediums (the note's
  queued send, a broken settings file freezing the night, a disable and
  re-enable racing the cleanup) and every low are fixed with tests ("Strict
  review, round 12"). Round 13 (prompts `~/Work/locus-review/prompt13-*`)
  reviews round 12's fixes at `7d6fa12`. Mutation batches run from the
  worktree `~/Work/omarchy-locus-mut` (the redesign's 35, then round 12's
  25). Next: round 13's findings; then the live test with Cody (it restarts
  his shell), release notes, privacy scan, merge `redesign` into
  `release-2.0.1` and main, tag, push on his OK, one verification request.
- **2026-11-26 (evening): the redesign and every open item built** on
  branch `redesign` (from `release-2.0.1`), tests green: the teardown knows
  why it runs, one note of the screen, `Model.firstLook` ("Redesign" below),
  then the location field, the keyboard cursor, the evening dip, the version
  in `status`, per-session runtime files and the finding IDs out of the
  code ("The open items"). Next: fresh strict-review rounds on the result
  (the skill's rule after a redesign), until one has no critical or high a
  user could hit and Claude is comfortable shipping; then the live test,
  release notes, release, verification.
- **2026-11-26: Cody's decision after round 11:** everything goes into
  2.0.1, one release and one marketplace verification ("why release twice
  and await validation twice?"): the cancellable-teardown redesign (round
  11's last paragraphs; show him the design in a few lines first, then fresh
  review rounds on it, per the strict-review skill), R10-FF5 (the native
  text field replaced with Omarchy's non-native input), the finding IDs taken
  out of code comments, and the smaller open items he agrees to (R8-FF4,
  R8-FF5, R9-FF6, a version in `status`, the timing-sensitive warm-up check:
  confirm which). Then the live test, release notes, release, verification.
- **2026-11-26: round 11 done:** no critical, high or medium in either
  review; its lows fixed (round 11, below). The stopping point for the
  patch-and-review rounds: see round 11's last paragraphs.
- **2026-11-26: round 10 done** (no critical or high; one fit medium, and
  round 9's own down-state machinery behind four safety lows, so not the
  stopping point); fixed on `r10-fixes` (round 10, below). Next: round 11.
  For Cody: R10-FF5 (the location field), and the 2.1 items.
- **2026-11-26: round 9 done** (no critical or high; one medium, R9-M1,
  so not a stopping point); every finding fixed or decided on `r9-fixes`
  (round 9, below). Next: round 10.
- **2026-11-25 (late evening): round 8 done, no critical, high or medium
  finding in either review.** Round 7's fit lows and R5-FF3 built
  (`0b8276c`), then round 8's lows and nits fixed on `r8-fixes`, each with a
  test (round 8, below). Open for Cody: R8-FF4 and R8-FF5 (2.1 design), the
  cancellable teardown and a version in `status` (2.1), then the release.

- **2026-11-24 and 25: 2.0.1 on branch `release-2.0.1`, local only.** Rounds
  1 and 2 (11-24), Cody's controls decision, rounds 3 to 6 overnight, round 7
  and the live test (11-25: passed; Cody's installed copy is on `c65e522`).
  Rounds 5 to 8 found no critical or high issue.
- **2026-11-22: released and listed on the marketplace** (#15493,
  approved-and-verified at 25ff262). Every phase is done (B8 and phase C
  skipped by Cody's decision); v2.0.0 is public; fixes since the tag are
  fb8763a and 25ff262. For what's next (2.0.1 and its verification request,
  the 2.1 quirk), see CLAUDE.md's "Status". Earlier session notes are in the
  status list below.
- Cody's own Locus settings are tracked in his dotfiles; his state file
  (holds, location) is not. Tests that change his settings: save both
  files first and restore them byte for byte by writing a temp file and
  renaming it over (never `cat >`), or through the IPC commands.

## Ground rules for every item

- **Resources:** a feature that only adds scheduled changes is free and can
  be on. Anything that adds steady work (polling, a per-frame screen shader)
  goes behind a toggle, off by default (Cody's rule).
- **Keep the loop shape** (CLAUDE.md rules 1 to 3): look before sending; every
  new timed behavior (a start time, a fade) must show up in `Model.nextDueAt`
  so the service wakes for it; never sleep past `CHECK_MS`. The day-long
  simulation tests must stay around 1,470 checks and steps under 5 mireds.
- **Logic in `Model.js`, tested in node.** Service and Panel stay thin. Every
  feature gets tests, including a simulation when it changes timing.
- **Test live before it lands on `main`** (CLAUDE.md "Working on it"): fetch
  the branch into the installed clone, restart the shell, check status and
  the log, try it. Save Cody's settings first and restore them through IPC,
  never by rewriting a file. Warn Cody before anything visible on screen.
- **Credits:** when a feature borrows an idea, add its source to the README's
  Credits in the same commit.
- **After it lands:** push, `omarchy plugin update io.github.cwilliams5.locus`,
  `omarchy restart shell` if QML changed, update the Locus row in the
  dotfiles' customizations doc, commit and push the dotfiles.
- Commit messages say what changed and why, ending with the Co-Authored-By
  line.

## Status

Phase A, foundation:

- [x] A1. Split settings from state: `locus.json` (settings, tracked by Cody's dotfiles) and `locus-state.json` (holds, coordinates; untracked). Option (b), Cody's choice (9953ed0, tested live: the split, per-file writes, atomic outside writes)
- [x] A2. Finer rounding for very warm fades (5be21b1, tested live)

Phase B, features that cost nothing to run:

- [x] B1. Holds for a set time ("off for an hour", "warm for an hour") (8ae66f3, tested live: holds, expiry, resume, the panel)
- [x] B2. Presets, and Movie mode (88a000d, tested live: presets, Movie mode, a temperature chosen during it, the panel; also fixed B1's warm hold ending in the day skipping that evening's warm-up)
- [x] B3. Bedtime level, with weekend sleep-in (b74bb74, tested live: bedtime on, its level mid-fade, the slider setting the bedtime level after bedtime, bad input, the panel)
- [x] B4. Late-night dimming (287f41f, tested live: easing with the switch fade, put back after a simulated hyprsunset restart, full brightness in Movie mode)
- [x] B5. The Arc mark as the bar icon (tested live: bar off and on, the panel header; the vertical bar not tried, the icon is centred by Omarchy's own bounds code)
- [x] B6. A 24-hour view of the night in the panel (tested live: with bedtime and dimming, and with a hold)
- [x] B7. Fades that follow twilight (option) (4578241, tested live: the lengths for Los Angeles tonight, 27 min each, and the panel rows)
- [-] B8. Daytime tint: **skipped** (Cody, 2026-11-20; see "Decisions")
- [x] B9. Location by city name (74f87f4, tested live: Berlin found and shown, a miss, a typo, back to automatic)
- [x] Review fixes (e101b82, 2026-11-20 overnight): an independent review found twilight after midnight, long winter nights, Movie-mode steps, a property hiding Item.enabled, a dimming jump, and gamma left dim on removal; all fixed with tests that fail on the old code, tested live
- [x] B11. The header switch turns Locus on or off, Omarchy-style (Cody's call, 2026-11-20; tested live: migration of his files, off, a warm hold while off, on at night, "manual" as Always, the status line, the icon without its point)
- [x] B10. Run a command at sunset and sunrise (tested live: runcommand, and a real on and off edge, each run once, on the minute, under a hold)

Phase C, heavier, each behind a toggle: **none wanted for now** (Cody, 2026-11-20):

- [ ] C1. Screen effects (Darkroom red)
- [ ] C2. Ambient light sensor
- [ ] C3. Off during calls or screen sharing
- [ ] C4. A strength per monitor (probably skip)
- [ ] C5. Smart bulbs (skip unless Cody has them)

Phase D, back to go-public:

- [x] D1. README and media (go-public stage 4), then publish (5), marketplace (6): **all done 2026-11-20** (public, v2.0.0, marketplace #15493). Stage 4 done 2026-11-20 (README, media, every command and link checked, install test from a file URL); stages 5 and 6 prepared, waiting for Cody's go (public, release, marketplace issue)
- [x] D2. Point the old fork's README at Locus once Locus is public (936e08e)

## Working procedure (the exact steps used for A1 to B1)

```bash
cd <working copy> && git switch -c <item-branch>
# ... edit Model.js (+ tests), Service.qml, Panel.qml, i18n/en.json, README.md ...
for tz in America/New_York America/Los_Angeles UTC; do TZ=$tz node tests/model.test.js >/dev/null && echo "$tz ok"; done
omarchy plugin validate .
/usr/lib/qt6/bin/qmllint -I /usr/lib/qt6/qml -I /usr/share/omarchy/shell Service.qml Panel.qml 2>&1 | grep '^Error'
git commit ...                       # what and why, ending with the Co-Authored-By line
# Live test: load the branch into the installed clone and restart the shell
D=~/.config/omarchy/plugins/io.github.cwilliams5.locus
git -C $D fetch -q <working copy> <item-branch> && git -C $D checkout -q --detach FETCH_HEAD
omarchy restart shell; sleep 5
omarchy-shell io.github.cwilliams5.locus.control status | jq .
L=$(ls -td /run/user/$UID/quickshell/by-pid/*/ | head -1)log.log; grep -ciE 'ReferenceError|TypeError|SyntaxError' $L
# Panel screenshot (warn Cody; the panel opens on screen): grim takes LOGICAL
# coordinates (on a 2x-scaled screen, half the pixel size)
omarchy-shell io.github.cwilliams5.locus open; sleep 0.8
grim -g "780,0 420x800" <scratch>/panel.png; omarchy-shell io.github.cwilliams5.locus close
# ...look at it, then delete it (it shows part of Cody's screen)
# Land it
git switch main && git merge --ff-only <item-branch> && git branch -d <item-branch>
# tick the item in this file's Status (with the commit and "tested live"), commit, push
git -C $D checkout -q main && omarchy plugin update io.github.cwilliams5.locus --yes
# (plus omarchy restart shell if QML changed since the live test)
# Dotfiles: update the Locus row in the dotfiles' customizations doc; if
# Locus's settings changed shape, chezmoi re-add ~/.local/state/omarchy/settings/locus.json
chezmoi status && chezmoi git -- add -A && chezmoi git -- commit -m ... && chezmoi git -- push
```

Gotchas met so far:
- `omarchy plugin add/update` and status calls right after them can print
  "omarchy-shell is not responding": the shell is rescanning. Wait and retry.
- Visible tests at night: warn Cody first, keep them to seconds, restore the
  hold afterwards (see "Where things stand").
- Never edit the settings files by hand (`cat >`): Locus reads a half-written
  file as empty and saves its memory over it. Use IPC; to simulate chezmoi,
  write a temp file and rename it over (keeps working).
- When a test should fail on the old code, prove it: `git stash push Model.js`,
  run, `git stash pop`.

## Code map, for adding a feature

- **`Model.js`** (pure, tested): `defaultSettings`, `normalizeSettings`
  (validate every new key here), `SETTING_KEYS` / `STATE_KEYS` (every new key
  needs a home; a test enforces it), `scheduleAt` / `scheduleStart` /
  `sunOn`, `desiredState` (holds first, then Locus off, then Always or the
  schedule), `statusAt` / `nextChange` (the status line),
  `kelvinAt` (the screen's temperature now) and `rampAt` (the fade in
  progress), `nextDueAt` (**every new timed change must appear here**),
  `fadeStepMs`, `isVisibleStep`, `isBigJump`, `holdPatch`, `switchPatch`,
  `modePatch`, `pausedFor`, `hyprsunsetProfiles`, exports at the bottom.
- **`Service.qml`**: `updateSettings(patch)` (saves each file's half only if
  changed), `switchTo(patch)` (holds and the switch, fading), `tick()` ->
  probe -> `handleProbe()` -> `step()`, `scheduleNext()`, `apply()` /
  `runApply()` (the hyprctl call; B4's gamma goes next to the temperature
  here), `syncShader()`, readonly properties the panel binds to, and the
  `ShellIpc` block at the end (one function per command; document each in the
  README's Commands).
- **`Panel.qml`** top to bottom: `PanelHero` (title, status, switch) -> the
  hold buttons (`Flow`) -> separator -> Temperature (`PanelSlider`; B2's
  preset buttons go here) -> separator -> Schedule column (mode
  `ButtonGroup`, Custom's `TimeRow`s, sunset/sunrise, Start `StepRow`,
  Gradual `SwitchRow`, the fade `StepRow`s, location row and field; B3's
  bedtime and B4's dimming rows go here, or in their own section) ->
  separator -> Pause column. Local components at the end: `SwitchRow`,
  `StepRow`, `TimeRow`. All text `Text.PlainText`; strings in `i18n/en.json`
  via `strings.t()`. The panel scrolls (`Flickable`) when the screen is short.
- **Holds with their own temperature** (B2's Movie mode): `override` is
  `{ on, until, temperature? }`; `Model.targetKelvin` is what the night light
  heads for now (the hold's temperature, else the saved one). Anything that
  compares against "the temperature" (the service's `step`, simulations)
  must use `targetKelvin`, not `settings.temperature`.
- **Bedtime** (B3): `bedtimeAt` (the night's bedtime fade: `{start, lengthMs}`),
  `bedtimeReached`; `exactTargetKelvin` is unrounded so a warm-up mixed with
  bedtime's fade rounds once (rounding twice made 5.8-mired steps);
  `fadeStepMs` adds the rates of overlapping fades.
- **Dimming** (B4): `nightAt` (the night under way; shared with bedtime),
  `dimAt`, `gammaAt`, `gammaStepMs`. The service's gamma is its own process
  (`syncGamma`, `gammaSent`), run only when the wanted value changes, and
  not read back (see CLAUDE.md rule 11).
- Screenshots: a password manager's window blanks itself out of screen captures
  (a black rectangle), even under the panel. Don't move it; read around it.

## Phase A

### A1. Settings in Omarchy's settings panel

**Why first:** every later feature adds settings. Defining them once, in the
manifest schema, beats adding them to `locus.json` and migrating later.
Cody also gets them in Omarchy's own settings panel, and in his dotfiles
(which track `shell.json`) for free.

**What Omarchy offers** (read on 2026-11-19, `/usr/share/omarchy/shell`):
- `manifest.json` `barWidget.schema`: a list of `{ key, type, label,
  description, defaultValue, ... }`. Types seen: `boolean`, `integer`
  (`min`, `max`, `step`), `enum` (`options`), `string`, `path`.
- Values live in the widget's entry in `shell.json`'s `bar.layout` (or the
  top-level `plugins` list). Widgets read them with `setting(name, fallback)`.
- `shell.updateEntryInline(moduleName, settings)` (shell.qml ~line 1107)
  writes the *whole* merged settings object into that entry, only if it
  changed. Settings exist only while the entry exists (the widget on the bar,
  or listed in `plugins`).
- The service is not handed the bar entry. Dusk reads `shell.json` itself
  with a FileView and finds its entry; check first whether `shell.shellConfig`
  is reachable from the service (it would be a live binding, no file reads).

**Found on 2026-11-19, changes the premise (decision pending with Cody):**
- **There is no settings GUI for plugins**, in Omarchy 4.5.0 or in current
  upstream `omacom/omarchy` (code search). The registry keeps each widget's
  `schema` and `settingsForm`, but nothing renders them: they look reserved
  for a future UI. Dusk's README mentions "Shell Settings"; not found.
- What does exist: `omarchy bar set <id> <key> <value> [--json]` and
  `omarchy bar get <id> <key>` (they write the bar entry without checking the
  schema), and Cody's dotfiles already track `shell.json`.
- **The service can't rely on `shell.barConfig`:** a plugin service's copy is
  refreshed only when plugins or bar widgets change (`syncPluginApis`), not
  when a setting changes. So option (a) below must watch `shell.json` with a
  FileView (as Dusk does) and write through `shell.updateEntryInline`.
- Options put to Cody:
  - **(a) shell.json as designed below:** Omarchy-native, `omarchy bar set`
    works, captured by the dotfiles, ready if Omarchy ships a settings UI.
    Medium work; settings live only while the widget's entry exists.
  - **(b) Split files:** `locus.json` keeps settings only (tracked by the
    dotfiles as a private file), state moves to `locus-state.json`. Simpler,
    independent of Omarchy's internals; a later move to (a) would migrate again.
  - **(c) Skip for now,** revisit if Omarchy ships a settings UI.

**Decision (2026-11-19): option (b).** Cody's reasoning, agreed: the
benefit available today (settings in the dotfiles) is the same either way,
and Locus's own IPC already covers `omarchy bar set`. Move to (a) only once
Omarchy ships a settings UI, when its behavior can be seen rather than guessed.

**Design (option b, being built):**
- `locus.json` (settings, mode 600, Cody's dotfiles track it):
  `mode, temperature, onTime, offTime, ramp, fadeIn, fadeOut, sunsetOffset,
  pauseFullscreen, pauseApps, autoLocation`, and phase B's new settings.
- `locus-state.json` (state, mode 600, never tracked): `manualOn, override,
  rampSkipUntil, latitude, longitude, detected`. Coordinates live here so they
  never reach git.
- The rest of the code keeps one combined `settings` object. `Model.js`
  splits it for saving and combines the two files for loading; each key is
  read only from its home file.
- Each half is written only when it changed, so a hold never rewrites the
  tracked file (no dotfiles churn).
- Migration, once: a `locus.json` holding state keys (the old combined file,
  or Sundown's imported one) is split into the two files.
- After it lands: `chezmoi add ~/.local/state/omarchy/settings/locus.json`
  in the dotfiles, and document it.

**Design (option a, not chosen, kept for later):**
- **Settings** (user choices, in `shell.json`, tracked by Cody's dotfiles):
  `mode, temperature, onTime, offTime, ramp, fadeIn, fadeOut, sunsetOffset,
  pauseFullscreen, pauseApps` (a comma-separated string in the schema),
  `autoLocation`, and every new setting from phase B.
- **State** (changes on its own, private, untracked, `locus.json`, mode 600):
  `manualOn, override, rampSkipUntil, detected`, and **typed coordinates**
  (`latitude, longitude`). Coordinates stay out of `shell.json` because that
  file goes into Cody's dotfiles git repo.
- `Model.js` gets pure helpers, all tested: split a combined object into
  settings and state, merge them back into what the rest of the code uses
  today, validate both halves, and the one-time migration.
- **Migration, once:** if the bar entry has no Locus settings yet and
  `locus.json` holds the old combined object, write the settings half to the
  entry with `updateEntryInline` and rewrite `locus.json` as state only.
- The panel, the IPC commands and the rest of the service keep their current
  API (`updateSettings(patch)`), which now routes each key to its home.
- Schema labels and descriptions written for Omarchy's settings panel, in
  the voice of BRANDING.md. Check how the panel renders each type (find the
  settings UI in the shell source) and that a value edited there reaches the
  service live.

**Done when:** settings show in Omarchy's settings panel and edits there take
effect; the Locus panel and IPC still work; Cody's current settings and hold
survived the migration; `shell.json` re-added in the dotfiles; tests for
split, merge, validation and migration.

### A2. Finer rounding for very warm fades

`Model.mixKelvin` rounds to 10K, about 1 mired at 3000K but about 10 at
1000K, so fades to deep red step visibly. Round to 1K below about 2500K (keep
10K above, where it's invisible, so readings stay tidy). Keep the rule that a
fade never lands on exactly 6000K. Tests: the deep-red day simulation's
biggest step drops under 5 mireds.

## Phase B

### B1. Holds for a set time

Today the switch holds until the next scheduled change. Add "Off for an
hour", "Warm for an hour" and "Until morning" (the end of the night: sunrise
in Sun mode, the off time in Custom). The `override` becomes
`{ on, until, temperature? }` (a temperature only for B2's Movie mode). Panel:
a small row of hold buttons, and "Back to the schedule" while a hold is on.
IPC: `hold off 60`, `hold on 60`, `hold clear`. Holds stay in `locus.json`
(state). `nextDueAt` already wakes for `override.until`. Credit f.lux (disable
for an hour), Kenny's Night Light and Dusk.

### B2. Presets, and Movie mode

One-click temperatures (proposed: Candle 1900K, Warm 2700K, Night 3400K, Mild
4500K; Cody to confirm) that set the saved temperature. **Movie mode:** a
B1 hold at a milder temperature (proposed 5000K) for 2.5 hours, after f.lux.
IPC: `preset candle`, `movie`. Credit f.lux and Kenny's Night Light.

### B3. Bedtime level

A second, warmer level later in the night (f.lux's bedtime;
agkrishnendu's Sunset Night Light has a "late" level). Settings (proposed
defaults, Cody to confirm): `bedtime` off, `bedtimeAt` "22:30",
`bedtimeTemperature` 2200, `weekendDelay` 60 minutes (bedtime that much later
when the night starts on a Friday or Saturday, like f.lux's weekend
sleep-in). From bedtime, the night temperature fades to the bedtime one over
the warm-up length. Sun and Custom modes only. `kelvinAt`, `rampAt` and
`nextDueAt` learn the second level. Tests: weekday, weekend, DST night,
bedtime after the night ends (ignored), interaction with holds and pausing.
Credit f.lux and agkrishnendu.

### B4. Late-night dimming

Software dimming through `hyprctl hyprsunset gamma <percent>`, below the
panel's own minimum. Settings: `dim` off, `dimFrom` "23:30", `dimPercent` 80
(50 to 100). Eases in over 15 minutes, eases back out with the morning
clear-down. The service tracks the gamma it sent and re-sends it after a
hyprsunset restart, like the temperature. Gamma steps of about 2% go into
`nextDueAt`. Tests, including that dimming adds no checks outside its fades.
Credit Dusk, Moonshine and f.lux.

### B5. The Arc mark as the bar icon

Replace the font glyph with the Locus arc drawn in QML (QtQuick.Shapes, or
Canvas painted only on change): the arc in the bar's foreground colour, the
point in the accent while on, dimmed while off. It must stay crisp at bar
size (check 16 to 24 px and the vertical bar) and follow themes. Keep
`Indicator.qml` working (it may stay a glyph if indicators need text).

### B6. A 24-hour view of the night

In the panel: a ring or strip for the day with the warm hours, fades,
bedtime and dimming, and a "now" marker. Painted when the panel opens and
when the schedule changes, once a minute while open, never while closed.

### B7. Fades that follow twilight

Option `fadeWith`: `minutes` (today) or `twilight`. With twilight, the
warm-up runs from the start (sunset, with the offset) to the end of civil
dusk (sun 6 degrees below the horizon), and the clear-down from civil dawn to
sunrise, so fades stretch and shrink with the season. Sun mode only. Credit
Redshift and gammastep.

### B8. Daytime tint

Off by default: `dayTemperature` neutral. When set (say 5800K), days use it
instead of neutral, so hyprsunset must run all day (negligible). Never land
on exactly 6000K. Credit f.lux and Redshift.

### B9. Location by city name

Type a city in the panel's location field (today it takes coordinates). One
request when you press Enter, to Open-Meteo's geocoding API (no key), never
in the background. Saved in `locus.json` with the coordinates. README: say
it sends the typed name, and give Open-Meteo/GeoNames the attribution their
licence asks for. Credit Kenny's Night Light (which geocodes with
Open-Meteo).

### B10. Run a command at sunset and sunrise

Settings `onCommand`, `offCommand` (empty by default): run when the schedule
turns on and off (not for holds or pausing), detached. Use: switching to a
dark theme at night. Credit f.lux (dark mode at sunset) and Redshift's hooks.

## Phase C (ask Cody before starting any)

- **C1. Screen effects:** Darkroom (inverted red), pure red, grayscale, via a
  Hyprland screen shader like `warm-shader.sh`. A per-frame GPU cost while on:
  toggle, off by default.
- **C2. Ambient light sensor:** check what the laptop's sensor reports
  (`/sys/bus/iio/devices/*`); it may give brightness only, which could drive
  dimming. Needs polling: toggle, off by default.
- **C3. Off during calls or screen sharing:** find what Omarchy exposes (its
  screen-recording indicator). Pausing for Zoom or Teams by name already works.
- **C4. A strength per monitor:** hyprsunset applies one setting to every
  screen; this needs shaders or a helper program. Probably skip.
- **C5. Smart bulbs:** network calls; skip unless Cody has them.

## Decisions

**2026-11-20, Cody:** skip B8 (daytime tint) and all of phase C for now;
the bar icon's point keeps the theme's accent (not the brand amber); and
the header switch becomes Locus on/off (B11, below), with right-click on the
icon doing the same and the hold buttons unchanged.

### B11. Locus on/off (why the switch changed)

Cody turned the switch off at night and the status said "Off until 6:30 AM":
the switch meant "warm now" and held until the next scheduled change, so
there was no plain "off until I say", short of Manual mode. Options weighed:
an "off indefinitely" hold button; Windows' model (a "now" switch plus a
separate schedule switch); or Omarchy's model, where a panel's header
switch turns the thing on or off. Chosen: Omarchy's. `enabled` (state file)
is Locus on/off; off does nothing until turned on (a warm hold or Movie
mode still works, then it's off again); Manual mode became Always (warm
whenever on); the status line names the next real change (`statusAt`). Old
files migrate once in `combineSettings`.

### Earlier decisions (kept for the record)

- ~~B2 preset temperatures and Movie mode's temperature.~~ **Settled
  2026-11-19:** Cody let the proposed defaults stand (Candle 1900K, Warm 2700K,
  Night 3400K, Mild 4500K; Movie mode 5000K for 2.5 h). Go ahead.
- ~~B3 default bedtime, bedtime temperature, weekend delay.~~ **Settled:**
  proposed defaults stand (bedtime off by default, 22:30, 2200K, 60 min later
  on Friday and Saturday nights).
- **B8 whether daytime tint is wanted at all.** Found while starting it: a
  day level under 6000K crosses the line Locus, Omarchy's Night Light icon
  and `omarchy toggle nightlight` all read as "on", so Omarchy's icon would
  show the night light on all day and its toggle would switch the day tint
  off (Locus would take that as a hold until sunset). Building it also means
  every fade mixes from a day level instead of neutral (rampAt, fadeStepMs,
  the 24-hour view) and "on" in the service compares against that level.
  Recommendation: skip it unless Cody wants it; the bedtime level covers the
  "warmer later" need, and nothing else asks for a daytime tint.
- Phase C: which, if any.
- Housekeeping, optional: hide Omarchy's own Night Light icon so there's one
  control (`omarchy.indicators` `items`, then re-add `shell.json`).

## Release 2.0.0 checklist (Cody approved 2026-11-20; work top to bottom)

Cody approved: the release notes, the marketplace issue, the old fork's notice,
and the plan below, with his tweaks: drop the screenshot note under the hero,
**Cody is he/him** (William John Davis III: they/them), credit hyprsunset and
the other things Locus is built on, and **make the socket change now** (a
selling point, with a battery section in the README).

- [x] Socket: talk to hyprsunset's socket (`$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.hyprsunset.sock`)
      instead of spawning `hyprctl` for the look, the sends and gamma; keep
      `hyprctl` as the fallback; rules 1 and 2 unchanged; CLAUDE.md platform fact.
- [x] Sun-time cache in Model.js (pure memo of sunMinutesUtc; results identical)
- [x] Skip IP lookups when typed coordinates win (timer condition + detectLocation)
- [x] Reuse the 24-hour view on reopen when settings, location and day are unchanged
- [x] Shader: rerun warm-shader.sh on Hyprland's `configreloaded` event, not every check (update rule 6)
- [x] Fullscreen-pause Connections: `enabled: root.settings.pauseFullscreen`
- [x] warm-shader.sh: require XDG_RUNTIME_DIR, mkdir -m 700, owner/no-symlink check, refuse `]]` or newline in shader paths
- [x] Shader off on teardown (like gamma); README uninstall: shader too
- [x] Apply: numbers as arguments, no shell string (moot if the socket replaces it)
- [x] README: remove the hero's screenshot note; battery section; credits for hyprsunset,
      Quickshell, Omarchy, NOAA's solar equations, Tanner Helland's colour fit, Open-Meteo/GeoNames;
      "Sundown (listed as Heliotrope)"; indicators path labelled unofficial; commands in
      shared locus.json warning; dev tools (ImageMagick, Python, rsvg-convert)
- [x] Pronouns in the repo: Cody he/him (keep), William John Davis III they/them; code comments generic
- [x] Tests (3 time zones), live test (deep red + `hyprctl reload`, deep red across a shell restart, hyprsunset stopped (no processes) and restarted, teardown on a plugin reload). Known for 2.1: a slider preview in the first seconds after a shell start can be undone by the start-up check.
- [x] Privacy scan; marketplace scanner (`scratchpad/driver/run-baseline.mjs` if still there)
- [x] Lock 2.0.0, make public, install test from the public URL, release (notes approved),
      marketplace issue (approved; maintainer notes updated for the socket and fork), old fork notice
      (2026-11-20: public; v2.0.0 at e590349; install test PASS from the public URL;
      omacom/omarchy-plugin-marketplace#15493; old fork 936e08e)
- [x] Remind Cody: upload media/social-preview.png in Settings (done 2026-11-20)
- [x] Listed on the marketplace 2026-11-22 (#15493, approved-and-verified at 25ff262)

## Release 2.0.1 (started 2026-11-24, branch `release-2.0.1`)

Cody asked for: the README after hyprwm/hyprsunset#103 was fixed, the preview
fix (the 2.1 quirk), Locus's settings checked against the omarchy-plugin
skill (but not its optional-widget part: Cody's call, CLAUDE.md "Omarchy
plugin design"), and thoughts on Omarchy's own Night Light.

- [x] Already on main since the tag: fb8763a, 25ff262 (marketplace review)
- [x] Preview fix: `handleProbe` keeps a preview when hyprsunset comes up at
      6000K (and through a `hyprsunset.conf` switch). Worse than the note
      said: in the day hyprsunset is usually down, so every daytime preview
      started it and was undone the moment it came up.
- [x] Settings rules (CLAUDE.md rule 13): a broken file is never saved over
      (memory kept while running; nothing runs at start-up until fixed),
      unknown keys kept, re-read before saving, failed saves rolled back and
      said, an empty read waits half a second, a panel line and one
      notification. `Model.readHalf`, `unknownKeys`, `patchBlocked` with node tests.
- [x] `tests/service.test.sh` (38 checks with the item below, offscreen),
      `tests/run`, `tests/mutate.js` with 17 mutants, all killed with `--all`. Dropped one,
      `reattach-load-failure-not-ignored` (removing `if (reattaching) return`
      in `halfLoadFailed`): measured equivalent, since clearing and re-setting
      a FileView's path emits no load failure in Quickshell 0.3.2 (a mutant
      that logged instead of returning never logged in a full run). The
      guard stays, as Transom's does.
- [x] README: the hyprsunset limit says 0.4.0 and that #103 is fixed
      upstream; settings section (hand edits are safe now); the indicators
      route hides the icon with `omarchy-shell shell setBarWidget` and warns
      not to drag it off; Developing lists the new tests.
- [x] `manifest.json` 2.0.1; `omarchy plugin validate .` passes
- [x] Omarchy's Night Light (Cody chose 2026-11-24): no shell.json writes;
      the status line says "Set elsewhere to 4000K until ..." / "Turned off
      elsewhere until ..." while an outside change holds the screen, and Back
      to schedule shows to hand it back. 7 service-test checks, 3 mutants.
- [x] Live test on Cody's machine, 2026-11-24 evening, 850fc44 (Locus off,
      hyprsunset down, so the daytime case): a 3000K preview started
      hyprsunset and held for its ten seconds, then cleared; Omarchy's toggle
      showed "Set elsewhere to 4000K" with End hold, which cleared it; a typo
      in locus.json showed the red panel line and one notification, a change
      was refused with the file untouched, and the restored file read clean.
      No QML errors. Both files byte-identical afterwards; back on main.
      Found, existing since 25ff262 (for the strict review): when Omarchy's
      toggle starts hyprsunset, Locus noticed only at its next one-minute
      look, not through the socket watch (twice: with and without a look
      since hyprsunset went down). Within rule 2's minute, but the "within
      about 2 s" platform fact didn't hold here; check whether Locus is
      probing every minute while hyprsunset is down (the cost 25ff262 removed).
- [x] Live test on Cody's machine, 2026-11-25 late morning, `c65e522`
      (after round 6): installed by fetch into the installed copy, then
      `omarchy restart shell` (the 2.0.0-to-2.0.1 path). A simulated night
      (Custom hours around now): warm at 4500K, Omarchy's Night Light icon
      lit (Cody saw it), and dark again after; a graceful restart while warm
      brought the night back (R4-FF1); Omarchy's toggle turned it off and a
      restart before Locus looked kept it off and held (R4-F3); Locus's
      slider path took over (Cody's controls); Locus's off switch cleared
      Omarchy's 4000K; Locus off left Omarchy's toggle alone. No crash, no
      errors in the shell log. Settings restored through IPC, both files
      byte-identical. Cody keeps 2.0.1 installed (main has R2-H1).
- [x] Live test of the final code on Cody's machine, 2026-12-03 evening,
      `f0a1a4f` (after round 13; Omarchy 4.5.0, Hyprland 0.56.2, hyprsunset
      0.4.0, Quickshell 0.3.2, all unchanged since 11-25): fetched into the
      installed copy over `c65e522`, `omarchy restart shell`. Status 2.0.1,
      `restartNeeded` false, no QML errors. A watcher read hyprsunset's
      temperature, identity and gamma ten times a second through each step.
      Locus on in a real San Diego evening: hyprsunset started, 4500K (its
      start sets the level at once, as in 2.0.0; Hyprland's own CTM
      animation still shows Cody a two-second fade), note "4500 m 0". A
      plugin reload (a file touched) and a graceful `omarchy restart shell`
      while warm: a new instance each time, nothing changed on screen at all.
      `omarchy toggle nightlight`: held as turned off elsewhere at the next
      look (note "6500 t 0"), through a plugin reload watched for 75 s;
      `resume` faded back to 4500K in 1.8 s, skipping 6000K. Cody: the
      keyboard cursor and the location field (typing, Backspace,
      Ctrl+Backspace, paste, Escape) "all worked exactly as hoped"; the saved
      place unchanged. Restored: Locus off, Sun mode, both files
      byte-identical; the installed copy stays on `f0a1a4f` until the release.
- [ ] Release notes (Cody approves), privacy scan, merge to main, tag,
      `gh release create v2.0.1`
- [ ] Marketplace "Plugin verification" request with the full SHA (Cody
      approves the text)


## Strict review, round 1 (2026-11-24, on e63254a)

Cody's strict-review skill, Locus's first: two fresh reviewers, reports
`locus-review1-safety.md` and `locus-review1-fit.md`, kept outside the repo
with the reviewers' harnesses and mutant lists.
Every item below was verified by the author too (by running, or by reading
the cited code). Mutation kill rates before fixing: safety reviewer 5 of 25,
fit reviewer 26 of 53 (service and panel side 2 of 27); the shipped list
(17) re-plants only 2.0.1's own fixes.

High:
- [x] R1-H1. The Sun schedule is a day off where the clock is far from solar
      time: `sunTimes` read the local date as a UTC date. Samoa, Tonga,
      Kiritimati, Tokelau, the Chathams on all year; Tokyo's coordinates on a
      Los Angeles clock most of it; tints in the polar midnight sun. Fix:
      count in the place's solar days. (Verified: node, a year every 5 min.)
      Fixed: solar days (`Model.solarDate`), no night in the midnight sun; `tests/zones-check.js` checks on/off and the next change on nine clocks against an independent formula.

Medium:
- [x] R1-M1. The `hyprctl` fallback has no deadline: one hung request wedges
      every later look and send for good.
      Fixed: `timeout 3` + watchdog + late answers dropped; service test "after a hung request".
- [x] R1-M2. A shell start or plugin reload overwrites what's on screen
      (Omarchy's 4000K, even with Locus off): the first look clears
      `externalHold`.
      Fixed: the first look keeps an outside tint unless it agrees with the plan or is a reload's cleanup; tested off (4000K) and on ("turned off elsewhere").
- [x] R1-M3. A paused app coming and going ends an outside hold and re-tints.
      Fixed: only `plan.on` flips end an outside hold (`lastWant` for pausing); tested.
- [x] R1-M4. Wrong-type values in a valid file are silently defaulted and
      then saved over (`"enabled": "false"` turns Locus on); a test asserted
      it as intended.
      Fixed: `Model.invalidKeys` -> problem `badValues` naming the keys; node and service tests.
- [x] R1-M5. A preview at night never ends (`preview 2000` stays); a slider
      change refused by a settings problem stays on screen while status says
      the saved value; a refused switch leaves a preview showing.
      Fixed: a preview ends unless it shows what the schedule shows; a refused change ends its preview; tested at night and refused.
- [x] R1-M6. Scrolling the panel changes settings: row wheel handlers step
      once per touchpad event (sideways = minus), swallow the panel's own
      scrolling, and write locus.json each step; the slider saves on every
      wheel event.
      Fixed: rows take the wheel only while the panel doesn't scroll, whole notches, up/down only; slider saves after 400 ms; tested through `wheel()` and slider releases.
- [x] R1-M7. Locus off still overrides hyprsunset: a `hyprsunset.conf`
      profile and a freshly started hyprsunset are "put back" to neutral.
      Fixed: `Service.inCharge`; off, no profile put-back, no fresh clear, no gamma; tested.

Low:
- [x] R1-L1. hyprsunset that can't start (or answers oddly): a look a second
      and a launch every 10 s, all night (rule 2).
      Fixed: after 30 tries, the usual pace and a launch every 5 minutes; tested.
- [x] R1-L2. The settle loop re-sends over any outside reading; with a
      fresh hyprsunset (6000K) Locus can race Omarchy's toggle starting it.
      Fixed: re-send only for a profile value; a fresh hyprsunset waits 1.5 s while Locus wants neutral; tested with an emulated Omarchy toggle start.
- [x] R1-L3. A preview's end clears an outside tint instead of restoring it.
      Fixed: `previewOutside`; tested.
- [x] R1-L4. After hours without a look, any reading counts as
      `hyprsunset.conf`'s own switch and is overwritten.
      Fixed: a profile switch counts only for a profile's value; tested.
- [x] R1-L5. Teardown keys off cached values (gamma unknown, a shader run in
      flight).
      Fixed: `dimmedByUs`, a shader run in flight; teardown tested (and a missing `Registry.clearedAt` declaration found by it).
- [x] R1-L6. "Set elsewhere ... until X" names the plan's next change, not
      the next real on/off flip (wrong under holds).
      Fixed: `Model.planFlipAt`, `elsewhereUntil`; tested under Off till morning.
- [x] R1-L7. Sundown's one-time import isn't one-time: deleting both files
      brings its old coordinates and hold back.
      Fixed: `importAllowed`; tested.
- [x] R1-L8. A settings file Locus can't read (permissions) leaves it
      waiting with no panel line or notification.
      Fixed: problem `unreadable`; tested with a folder in the file's place (Locus's own chmod repairs a mode-000 file it owns).
- [x] R1-L9. The start-up shader clear can be skipped (Locus off, hyprsunset
      down), and when it runs it creates `$XDG_RUNTIME_DIR/locus` for
      everyone, unlike the README's "What it changes".
      Fixed: the start-up clear runs once nothing is applied, and `warm-shader.sh` exits creating nothing when the shader isn't Locus's; tested both ways. Also: deep red now comes off as an outside hold starts (found by the new test).
- [x] R1-L10. Switching Locus off clears an outside tint; removing it leaves
      it. One rule for both.
      Fixed: switching off leaves an outside tint (End hold clears it); tested.
- [x] R1-L11. The settings-problem line and notification aren't translated.
      Fixed: `problem.*` strings in i18n/en.json, built through Translations.
- [x] R1-L12. The hidden icon keeps 1 px, so Omarchy's numbered panel keys
      count an invisible slot (a trade-off: state it in the README).
      Kept (Tab reaches the panel); stated in the README's indicators route.
- [x] R1-L13. The drag-off warning is only in the optional indicators section.
      Fixed: a paragraph under Install.
- [x] R1-L14. Omarchy's own Night Light indicator is stale while Locus
      drives the screen (it refreshes only on its own actions).
      Fixed: `omarchy-shell -q nightlight refresh` as the tint settles; tested (once per edge).
- [x] R1-L15. Overclaims: "pausing adds no checking of its own", looks a day,
      uninstall leftovers (gamma, shader).
      Fixed in the README (pausing, looks, uninstall leftovers).
- [x] R1-L16. `tests/run` writes a predictable `/tmp` file.
      Fixed: mktemp.
- [x] R1-L17. Personal machine details and `~/Work` paths in public docs.
      Fixed: CLAUDE.md and this plan.
- [x] R1-L18. `panelOpen` is one flag for every monitor's panel.
      Fixed: `openPanels`; tested with two panels.
- [x] R1-L19. A plugin reload's teardown (detached) can land after the new
      instance's first send.
      Fixed: the first look waits 1.5 s after a reload's cleanup and counts a neutral screen within a minute of it as its own; tested with a slow cleanup.
- [x] R1-L20. Nits: `lastStartAttempt` and a backwards clock jump;
      `warm-shader.sh` passes a path to grep/sed without `--`; an outside
      change during Locus's own 2 s switch fade is overwritten.
      Fixed the first two; the third is documented as rule 1's one exception.
- [x] R1-L21. The socket-watch platform fact ("sees it start within about
      2 s") vs the 2.0.1 live note: reconcile (both reviewers' harnesses say
      the watch fires at once).
      Reconciled in CLAUDE.md (the watch acts only once a look found it down); a log line marks it; re-check live.

Tests (false confidence):
- [x] R1-T1. The service test never runs the socket transport, runs with
      Locus off almost throughout, and its "nothing else ran" allows any
      hyprctl. Untested: rule 1 mid-fade, rule 2 in the service, rules 4, 6,
      7, 11, teardown, pausing, night, fades, hold expiry, profile switches,
      commands, the IP-lookup guard, curl's `@file` guard, the panel's wheel
      rows and close.
      Fixed: the service test runs the socket path against `tests/fake-hyprsunset.py` (118 checks).
- [x] R1-T2. The node runner stops at the first failure; fixtures assume New
      York local time; a regex stands in for the text-field behaviour test;
      `hyprsunsetProfiles`' comment stripping is untested.
      Fixed: the runner keeps going; zone checks in child processes; the text-field test checks the exact condition; comment stripping tested.
- [x] R1-T3. The mutation list re-plants only 2.0.1's fixes: add both
      reviewers' engine mutants.
      Run after the fixes: 92 of 119 killed; the survivors led to new tests
      (and two fixes, see R1-L8, R1-L9), then 24 of 27 killed. Two dropped
      as equivalent: `rule7-hold-rewrites-tracked-file` (FileView skips a
      setText whose text is unchanged, so an unchanged half is never
      written either way) and `time-rows-sideways-is-down`
      (`Util.wheelSteps` turns a zero delta into zero steps). The third,
      `fade-resends-same`, was killed by a deterministic test (a fade
      between close values).
      Fixed: `tests/mutations.json` has both reviewers' mutants (`from`).

Claims to correct: README "always looks before it sends... never
overwrites", "Omarchy's Night Light... a hold until its next scheduled
change", `preview` "for 10 seconds", "Off, it leaves the screen alone",
"What it changes"; CLAUDE.md rules 2, 6, 13, the socket-watch fact, "a test
enforces" (text field), the "Not covered by a test" list.

## Strict review, round 2 (2026-11-24, on 726b907)

Fresh reviewers, reports `locus-review2-safety.md` and `locus-review2-fit.md`
(kept outside the repo with their harnesses and mutant lists). Their own
mutants: safety 3 of 13 killed, fit 7 of 24 (service and panel side 1 of 12).
Verified by the author: R2-H1 reproduced (a test Quickshell segfaulted),
R2-M1's start order read in hyprsunset 0.4.0's source (`main.cpp:97`, the
profile applied in `init()` before the socket opens), the rest by reading
the cited code.

High:
- [x] R2-H1. hyprsunset closing a connection before it answers (exiting
      mid-request) segfaults Quickshell, which is the whole Omarchy shell:
      `Socket.onError` closed the socket inside its own error signal. Even
      with Locus off.
      Fixed: `onError` reacts a moment later (`Qt.callLater`, `sunsetSocketFailed`); reproduced first (a test Quickshell segfaulted on the old code), then a service check with the fake closing without answering.
- [x] R2-H2. A shell restart or plugin reload in the first minutes of a
      warm-up (or with a preview stranded by a crash) loses the night: the
      first look judged by the 6000K line and took Locus's own barely warm
      tint for "turned off elsewhere". (Round 1's R1-M2 fix introduced it.)
      Fixed: `isOwnReading` (near what Locus would show, near or between what it last set: `Registry.lastApplied`, the `$XDG_RUNTIME_DIR/locus-last` note; a reload's cleanup; neutral while wanting neutral; a profile's value at night). Tested: a real shell restart early in an hour's warm-up, a preview a crash stranded, a reload with Locus off, a restart at night on a profile's value.

Medium:
- [x] R2-M1. hyprsunset started while a `hyprsunset.conf` temperature profile
      is current reports the profile's value, not 6000K: taken for a hand,
      no night tint.
      Fixed: a profile's value right after hyprsunset was down counts as its start. Tested with the fake starting at the profile's 4000K (and the test no longer passes on a stale value: stopping the fake zeroes its file).
- [x] R2-M2. The midnight sun with Start before sunset still tints daily.
      Fixed: a day with no night has no Start before sunset (`sun.noNight`); node test in Tromso.
- [x] R2-M3. The panel's slider and presets clear a tint set elsewhere (even
      with Locus off): R1-L3 was fixed only for the IPC preview.
      Fixed: `setTemperature` no longer takes over; a slider release or preset over an outside tint is a preview that ends back at it. Tested on and off. Found on the way: the stale-hold check compared with what Locus last sent, which after a preview is the outside tint itself; it now compares with Locus's own level (`ownTarget`).
- [x] R2-M4. The temperature slider (Omarchy's PanelSlider) swallows the
      panel's scrolling and steps 100K per touchpad event, sideways too:
      R1-M6 fixed the rows only.
      Fixed: a MouseArea over the slider takes the wheel (`sliderWheel`: whole notches, sideways ignored, the panel scrolled instead while it scrolls). Tested.

Low:
- [x] R2-L1. A failed send makes Locus call its own previous value a hand.
      Fixed: `applyFailed` re-sends after a failed send. Tested with a hung hyprsunset recovering.
- [x] R2-L2. A preview's end overwrites a change made during the preview.
      Fixed: an outside hold seen during a preview is kept at its end (the hold is cleared at the preview's start and remembered in `previewOutside`). Tested.
- [x] R2-L3. Removal leaves a tint: a preview over an outside tint, or
      Locus's own 6000-6490K; the teardown's hyprctl has no timeout.
      Fixed: teardown gives back a preview's outside tint, clears Locus's own 6000-6490K, and runs hyprctl under `timeout 3`. Tested (removal during a preview, early in a warm-up, while hyprsunset hangs).
- [x] R2-L4. An outside hold is never re-evaluated: stale "Turned off
      elsewhere" (and End hold while Locus is off) after the reading returns.
      Fixed: the hold ends when the screen is back at Locus's own level. Tested on and off.
- [x] R2-L5. Custom hours in the repeated hour of an autumn DST change turn
      the night back on and run both commands twice.
      Fixed: Custom hours by the edges' real times (`lastEdge`/`nextEdge`); node test on New York's autumn change.
- [x] R2-L6. A state key typed into locus.json is dropped silently and the
      tracked file rewritten at load.
      Fixed: `combineSettings` reports misplaced keys (problem `misplaced`), no silent rewrite. Node and service tests.
- [x] R2-L7. Omarchy's Night Light indicator is refreshed at the warm-up's
      start (still 6500K), so it shows off all night (R1-L14's second door).
      Fixed: refreshed when what Omarchy reads crosses 6000K (`omarchyReadsOn`). Tested: the last refresh comes at a warm value.
- [x] R2-L8. Updates run the old code until a shell restart (Quickshell
      0.3.2 has no `Qt.clearComponentCache`); nothing tells updaters. The
      omarchy-plugin skill's platform.md says the opposite.
      Fixed: README Updating section; release notes to say it too. (The omarchy-plugin skill's platform.md corrected.)
- [x] R2-L9. Any plugin's add, remove or update blinks the tint off at night
      (teardown can't tell reload from removal): state it.
      Stated in the README's Known limits.
- [x] R2-L10. Every start or reload sends gamma 100 over another tool's
      dimming.
      Fixed: no gamma 100 when Locus never dimmed. Tested with another tool's gamma 70 across a reload.
- [x] R2-L11. A 4 Hz service lookup forever when there is no service.
      Fixed: the lookup backs off to every 10 s after 10 s (Panel, Indicator). Not covered by a test.
- [x] R2-L12. Up/Down are taken and ignored by the panel.
      Fixed: Up/Down scroll the panel. Not covered by a test (the stub panel never scrolls).
- [x] R2-L13. `warm-shader.sh` trusts `hyprctl eval`'s exit status.
      Fixed: `warm-shader.sh` reads the shader back; a failed step isn't retried until it changes. Tested with a refusing stand-in.
- [x] R2-L14. Nits: a failed shader run retried on every sync; the slider's
      save landing after the panel closed; network place names not through
      displayName; a backward clock jump stretching the switch fade;
      `frontAppListed` ignoring wildcards; claims (off "doesn't touch",
      processes, detection retry, stale timings, how to put the icon back,
      the NightLight items list, the deep-red shader's GPU cost).
      Fixed: failed shader runs remembered, the slider's pending save flushed on close (tested), place names through displayName, a backward clock jump ends a switch fade, `frontAppListed` with wildcards (tested), and the README claims.

- [x] R2-L15. With no socket file at all (a fresh login), the socket watch
      never fires, so hyprsunset starting went unseen while Locus idled.
      New, found while verifying R2-H1: with no socket file at all, the watch never fires; each check while down asks again. Tested.

Tests (false confidence):
- [x] R2-T1. The fake hyprsunset starts only at 6000K and never closes a
      connection early; the post-send hand test is built by hand; reloads
      and restarts start from rest only; `await` steps never fail; fade
      checks accept any movement; the outside-tint preview test uses the IPC
      only; seams bypass the fullscreen wiring, the configreloaded wiring
      and the panel's open counting; Indicator.qml is never loaded.
      Fixed: the fake can close early and start at a profile's value; tests/fake-hyprland.py drives the real fullscreen and configreloaded wiring; the real panel is opened (two of them); the indicator is loaded; a shell restart is a real kill and relaunch; key waits are checks; timing rules (fade and ease ends due, one look a step, the big-jump threshold) are node tests. 166 service checks.
- [x] R2-T2. Add both reviewers' surviving mutants.
      Fixed: 180 mutants (both round 2 reviewers' and one or more per fix).

## Controls: Locus's own controls take over (Cody, 2026-11-25; built the same day)

Rounds 1 and 2 made Locus's controls leave a tint set elsewhere alone (R1-L10:
switching off left it, to match removal; R2-M3: the slider and presets became
previews that end back at it). That direction was the author's choice, not the
reviewers'; Cody finds it backwards. Agreed instead:

- [x] **Slider and presets while Locus is on: take over.** Locus's temperature
      applies, and "Set elsewhere" ends (`setTemperature` ends the outside hold
      when `locusOn`).
- [x] **Slider and presets while Locus is off:** a 10 s preview that ends back
      at the outside tint (today's behaviour).
- [x] **Locus's off switch clears everything,** an outside tint included
      (`setEnabled(false)` stops passing `leaveOutside`): off means the night
      light off, an explicit act.
- [x] **Removing Locus:** unchanged, it leaves another tool's tint alone (no
      act about the tint).
- [x] **Command-line `preview`:** unchanged, a preview that ends back at the
      outside tint.
- [x] Tests: split the R2-M3 slider check into on (takes over) and off (ends
      back); flip the R1-L10 check (off clears to 6500K). Re-aim the mutants
      `slider-clears-outside` and `switch-off-clears-outside`. Docs: README
      ("On, off and holds", "Omarchy's Night Light"), CLAUDE.md rule 1 and
      "Omarchy plugin design".
- [x] Built: `setTemperature` ends the outside hold when `locusOn`;
      `setEnabled` no longer leaves it (`switchTo`'s `leaveOutside` is gone).
      The command line's `set` and `preset` and the indicator's wheel go
      through `setTemperature`, so they take over too. Tested at night too:
      the slider's level stays, and a later outside hold back at it ends.
      (A suspected gap, a slider change to what the schedule shows not
      recorded as Locus's own level, turned out not to be one: the next look's
      step applies it anyway. The change and its mutant were dropped.)
      Mutants `switch-off-leaves-outside`, `slider-leaves-outside-when-on`,
      `slider-clears-outside-when-off` replace the two whose meaning inverted.
- [x] `R2-wakes-early` (Cody chose a test over accepting it, 2026-11-25): a
      service check that the next look after a due moment (a hold's end) is
      scheduled just after it, within a second, never before; the hold then
      ends on time.

## Mutation re-run before round 3 (2026-11-25)

Round 2's 14 survivors (their tests had been tightened, but the re-run was
stopped before it finished) and the 4 new controls mutants, on `0b823f8`:
11 of 18 killed. Every survivor was replayed alone in a scenario harness
(kept outside the repo: the service test's own setup, one mutant planted,
a few lines of scenario):

- [x] `profile-boot-is-a-hand` (R2-M1): the check passed only because the
      profile grace set by the checks before it was still running. Cleared
      first (`profileGraceUntil` 0); killed.
- [x] `R2-profile-grace-zero`: `profileSwitchBetween` already looks back 61 s,
      so a switch landing within a minute of a look never needs the grace.
      The profile checks now use a switch time two minutes back; killed.
- [x] `R2-teardown-ignores-shader-in-flight` (R2-L3): the stand-in was slow
      in its read, so the script died with its Process before writing
      anything. Now slow in its write (`hyprctl eval` still running, holding
      the script's lock); killed.
- [x] `first-look-neutral-off-is-a-hand` (R2-H2): with Locus off, R2-L4's
      rule ends the wrong hold at the next look. It matters with Locus on in
      the day: a crash leaving its own 6100K, then a restart with no note. New
      check; killed.
- [x] `R2-refresh-before-settle` (R2-L7): the check raced the 2.5 s refresh
      delay against a fast fade. Now deterministic: no refresh after a reload
      while the warm-up is still above 6000K, then exactly one, warm, once it
      crosses; killed.
- [x] `socket-missing-never-asked` (R2-L15): dropped as equivalent. The
      socket file's watch sees the file created even when there was none
      (measured at start and after a deletion), so the per-check `reload()`
      is a fallback that never gets the chance. Kept (it costs nothing);
      CLAUDE.md's platform fact corrected.
- [x] `preview-own-level-not-own` (mine): dropped, the change reverted (see
      Controls).

## Strict review, round 3 (2026-11-24/25, on 136187a, overnight)

Fresh reviewers, reports `locus-review3-safety.md` and `locus-review3-fit.md`
(outside the repo, with their harnesses). Safety's own mutants: 5 of 18
killed. Every safety finding below was reproduced by the author with the
reviewer's scenarios on 136187a before fixing.

Safety, high:
- [x] R3-H1. After any shell restart or plugin reload, "Turned off
      elsewhere" ended at the second look (a fresh instance's `ownTarget` was
      0, and R2-L4's rule ended any neutral hold then): the dimming came back
      at once and the next fade step re-tinted over the user's "off".
      Fixed: the first look sets Locus's own level (`ownTarget = level`), and
      the `ownTarget === 0` clause is gone. Tested: a reload and a shell
      restart after Omarchy's "off" at night, more looks, nothing sent.

Safety, medium:
- [x] R3-M1. The `locus-last` note (and `Registry.lastApplied`) recorded
      every send, an outside tint given back after a preview included, so a
      later reload or restart took that tint for Locus's own and cleared it,
      Locus off too; and the teardown's give-back (R2-L3) was undone by the
      reloaded instance through the "between" rule.
      Fixed: a give-back isn't noted; whenever an outside hold starts the note
      is cleared (`forgetApplied`, 0 in both); the teardown clears
      `Registry.lastApplied` when it gives a tint back. Tested: reload and
      restart after a preview over 4000K (Locus off), and the reload after
      removal mid-preview.
- [x] R3-M2. A preview's end sent without looking: a change made during the
      preview was overwritten unless a look happened to come between.
      Fixed: the end goes through a look (`endPreview` starts one,
      `finishPreview` runs on its answer; a hand seen then is kept). Tested
      with no look before the end (the command line's preview).

Safety, low:
- [x] R3-L1. The reload-cleanup window took any reading for a minute, and
      carried into a second reload. Fixed: only a neutral reading counts, and
      the window is used once (cleared at the first look). Tested: two reloads
      with an outside "off" between, and 4000K set right after a cleanup.
- [x] R3-L2. A look that only timed out (a hung hyprsunset) was read as "not
      running": Locus forgot its dimming, so switching off and removal left
      the screen dim. Fixed: gamma is forgotten only when hyprsunset is known
      down (a socket error, or hyprctl's own message), not on an empty
      timeout. Tested with a hang.
- [x] R3-L3. Dimming left on by a killed shell stayed when the next start
      didn't want it (Locus off, the night over). Fixed: the note also says
      whether Locus's dimming is on screen (`Registry.dimLeft` for a reload);
      the next first look then sends whatever gamma is wanted, once. Tested:
      killed while dimmed, started with Locus off.
- [x] R3-L4. The polar night cleared towards neutral around solar noon
      every day (the solver puts sunrise and sunset both at noon; both fades
      ran there). Worse than reported: up to about 6300K. Fixed: no fades at a
      polar-night edge (`sun.noDay`, `polarEdge`). Node test in Tromso and
      Longyearbyen, with and without twilight; the first real sunrise still
      clears down.
- [ ] Nit, not changed: after a failed send, any reading is re-sent over
      once (a hand landing while hyprsunset wasn't answering). Read only;
      the window is a hung or starting hyprsunset.
- [x] Nit: the test shell reached the real session bus (Qt's portal
      registration). `launch_qs` now unsets `DBUS_SESSION_BUS_ADDRESS`,
      `WAYLAND_DISPLAY` and `DISPLAY`.

Fit (`locus-review3-fit.md`; its own mutants: 8 of 26 killed, the QML side
1 of 17):
- [x] R3-FM1 (medium): the same bug as R3-M1, found independently, with a
      third way in: a tint set elsewhere early in a warm-up, then a reload
      once Locus's level had passed it ("between" what Locus last sent and
      its level). Fixed with R3-M1 (the note is cleared when the hold
      starts, in a running instance and at a start's first look). Tested
      both ways, with bedtime moving the level past the outside tint.
- [x] R3-FL1 (low): deep red over a user's own shader whose output has a
      layout qualifier (`layout(location = 0) out vec4 fragColor;`)
      appended `gl_FragColor`, which doesn't compile in GLSL ES 3.00.
      Fixed: the qualifier is matched; a `#version 3xx` shader with no
      output found is left alone (exit 1). Tested, with the base shader run
      first and put back after (both were untested).
- [x] R3-FL2 (low): the slider's thumb and label jumped back for the 400 ms
      before a drag's save (PanelSlider resets to its value on release).
      Fixed: they show the pending value (`sliderTemp`). Tested.
- [x] R3-FL3 (low): a private path came back into this plan (the round 2
      re-run notes). Removed. The privacy scan didn't flag it: noted for the
      go-public skill's scan (outside this repo).
- [x] T1: "nothing else ran" read only the commands after the last of four
      `: > calls.txt`. Now `reset_calls` keeps a copy and the check reads the
      whole run, with `curl` pinned to the two URLs. (Mutants: an extra
      `hyprctl keyword` at every hyprsunset start, the geocoder's host
      swapped.)
- [x] Nits fixed: the dead `switching` guard removed; stale comments
      (the socket watch, `FRESH_TEMP`, Manual mode, "no room on the bar",
      "its own process"); the README's process count says "plus once each way
      when an app pauses it"; "a test enforces it" for the location field is
      "a source check".
- [ ] Nits not changed: `Model.shownTemperature` and `restingKelvin` twin
      `Service.activeTemperature`; the command line answers `ok` or nothing
      for some input it ignores; a `locus.json` write per wheel notch on the
      icon and indicator; a second tick after every settings change
      (`location` is a new object). Cost or tidiness only.
- [x] The fit reviewer's surviving mutants now have checks: the bar icon's
      right-click, left-click and wheel, the indicator's wheel, the tooltip's
      on/off text, the panel's 5 s pace and its look on opening, a panel
      destroyed while open, a renewed preview, no `j/clients` with fullscreen
      pausing off, the base shader, and the two T1 mutants.
- For the live test: watch whether the socket watch notices Omarchy's
      toggle starting hyprsunset over a stale socket (the 2.0.1 live test
      saw two misses, one explained).

Safety's surviving mutants: `R3-between-rule-dropped`, `R3-near-level-loose`,
`R3m-near-strict`, `R3-profile-own-without-want`, `R3-double-probe`,
`R3-probe-during-send`, both `warm-shader.sh` guards and
`R3m-clock-in-night-6h` now each have a test and are in `mutations.json`.
Not added: `R3-stale-hold-ownTarget-zero` (its clause is gone),
`R3-cleared-window-wide` (equivalent: the window is used once now),
`R3-fresh-wait-short` (R1-L2's 1.5 s wait: a shorter one ends in the same
state, Omarchy's toggle re-sends its 4000K for 2 s and Locus then sees a
hand; only a flash differs), and `R3m-twilight-dusk-day-before` (equivalent
on real inputs: a scan of every latitude and longitude, all year, Start up to
2 h after sunset, found no difference; the comment says so). Also dropped:
`off-sets-gamma` (round 1), now equivalent, since R2-L10's "never changed
full brightness" guard returns first whenever Locus is off.

## Strict review, round 4 (2026-11-25, on 6f00912, overnight)

Fresh reviewers, reports `locus-review4-safety.md` and `locus-review4-fit.md`.
Safety's own mutants: 1 of 5 new ones killed.

Safety, high:
- [x] R4-F1. A look that timed out (hyprsunset hung, still running) was read
      as "down": R3-L2 had fixed gamma only; the screen was still taken as
      neutral, a failed send as settled, a preview as over. After it, Locus
      never corrected its own tint: a warm hold ending with Locus off left
      2700K with the status "Off"; Custom hours ending, switching off (then
      "Set elsewhere"), a paused app, a preview's end (its tint for good).
      Fixed: a timed-out look changes nothing and launches nothing; the next
      look that answers decides. Tested: a hold ending, switching off, and a
      preview's end, each across a hang.

Safety, medium:
- [x] R4-F2. A shell restart at night at or below 1000K read Locus's own deep
      red as "Set elsewhere to 0K" (a 1000 reading mapped to `applyTarget`,
      still 0 at a start; the first look compared raw Kelvin, never "near"
      below 1000). Fixed: mapped only once something was applied; the first
      look compares as hyprsunset reports (`hyprsunsetKelvin`). Tested at 800K
      and 1000K. (A brief blink remains: the start-up shader clear takes
      deep red off before the first look puts it back.)
- [x] R4-F3. The teardown sent without looking, and the reload's first look
      took any neutral reading in the next minute for that cleanup: an outside
      4000K or "off" set just before a reload was replaced by the night.
      Fixed: the teardown looks first (only the tint Locus last sent is
      cleared or given back), and leaves a marker (`locus-cleared`, the stamp
      in `Registry.clearedAt`) only when it cleared; a neutral reading counts
      as the cleanup only with that marker. Tested with 4000K and with "off".
- [x] R4-F8. `warm-shader.sh` had no `pipefail`: a failed `hyprctl getoption`
      read as "not Locus's shader", exit 0, deep red left on. Fixed:
      `pipefail`, and a failed run taking the deep red off is retried at the
      next checks (up to 5) instead of waiting for the step to change. Tested
      with the stand-in's read failing.

Safety, low:
- [x] R4-F4. Start after sunset in the far north: a neutral gap at the polar
      night's noon every day, and near the midnight sun the night turned on at
      solar midnight. Fixed: no offset in the polar night; before sunrise,
      the previous evening's start is checked (a start after sunrise skips
      the night). Node test (Tromso, Longyearbyen; Tromso in May).
- [x] R4-F5. Removal during a preview over an outside tint gave that tint back
      over a newer change seen during the preview. Fixed (not under a hold,
      and only over the preview itself). Tested.
- [ ] R4-F6. A shell crash during a preview over an outside tint loses that
      tint (the next start clears the stranded preview to Locus's level). Not
      changed: the note would need the outside tint too, for a crash inside a
      10 s window; the result is Locus's own level, not a wrong tint (since
      R7-F1, also within the preview's first 2 s).
- [x] R4-F7. `hours 9pm 7am` and `schedule Custom` reset the saved values to
      the defaults (the patch went through `normalizeSettings`). Fixed: both
      validate and answer `invalid`. Tested.
- [ ] Nits not changed: turning fullscreen pausing on with a fullscreen app
      already in front waits for the next focus event; a false "changed on
      disk unseen" log line after quick saves; `Registry.dimLeft` set false
      even when the teardown's gamma command fails.
- [x] Tests: hangs now last past a change (a look times out at it); reloads
      come before a look; a restart at deep red; polar Start after sunset;
      the shader read failing. The reviewer's surviving mutants now have
      checks: "6000K and up is off" right after a send, the re-dim after a
      `hyprsunset.conf` switch, a preview ending while hyprsunset is down,
      the gamma easing with the switch fade.
Fit (`locus-review4-fit.md`; its own mutants: 17 of 30 killed; the
marketplace's security baseline, run offline, passed):
- [x] R4-FF1 (high, release blocker): `omarchy restart shell` quits the shell
      gracefully (`quickshell kill`), so the teardown runs and clears the
      night; the next shell found a neutral screen and, with the cleanup's
      mark only in `Registry.js` (gone with the process), took it for
      "turned off elsewhere" all night (in Always mode, for good). New in
      2.0.1. Reproduced by the author with a graceful kill. Fixed: the
      `locus-cleared` marker on disk is the cleanup's record, valid across
      processes, used once by the next first look (no time limit; only a
      cleanup that really cleared writes it). CLAUDE.md's "restart kills the
      process, no teardown" corrected. Tested with a graceful restart (night
      back; turned off elsewhere stays off).
- [x] R4-FF2 (medium): the same through two more doors: Locus re-added more
      than 60 s after removal at night stayed neutral, and a restart within
      1.5 s of a plugin reload too. Fixed by R4-FF1 (no time window; the
      reload's marker waits for a first look). Tested both.
- [x] R4-FF3 (low): removal never told Omarchy's Night Light icon to look
      again (it stayed lit). The teardown refreshes it after clearing a
      tint Omarchy reads as on. Tested.
- [x] R4-FF4 (low): with no service (Locus disabled under the indicators
      route) the tooltip offered "Right-click to turn on", which did nothing.
      No offer without a service. Tested.
- [x] Claims: "kills the process" (above), the README's "blinks ... for a
      second or two" (now: plugin changes and shell restarts, as long as the
      shell takes to start), CLAUDE.md's counts. A misplaced comment block
      above `noteText()` moved.
- [ ] Nits not changed: a redundant indicator refresh after Omarchy's own
      toggle; `chmod 600` on `locus.json` at every start (cheap, keeps the
      mode right); much of the panel not reachable by keyboard; hand edits
      silently cut long lists and commands.
- [x] Tests: a graceful restart (every restart was `kill -9`); R1-L14's "once"
      now waits out the settle time and counts; the location field going
      with the panel (by behaviour, not only the source check); the
      indicator dark in the day; no 24-hour view worked out while closed;
      no `j/clients` for title changes with fullscreen pausing on; the
      profile grace's two minutes; a neutral reading after a neutral send;
      a bare `*`; tonight's twilight warm-up length. Not added: the hidden
      icon's one pixel and visibility (the harness has no bar entry
      settings), the IP lookup's 3-hour pace (the stand-in never answers),
      and the strip's minute timer (not reachable from the harness): noted
      as not covered.
- [x] mutate.js: a run that hits the time limit (now 25 minutes) is TIMEOUT,
      not a kill; R1-L6's check waits out the switch fade (it flaked under
      load).
- [x] Round 3's mutation run: 43 of 46; the third survivor,
      `F-base-shader-not-run`, passed because the check matched a commented
      `// locusBase();`: anchored.
- [x] Round 3's own mutation re-run (46 mutants) found two of its checks a
      step short: `R3-first-look-no-own-level` (with the `ownTarget === 0`
      clause gone, a missing first-look level shows only when an outside
      change is undone after a start: now checked) and
      `R3-teardown-keeps-note` (the reload-after-removal check ran at night,
      where the outside 4000K isn't between the preview and Locus's level:
      now also checked in the day).

## Strict review, round 5 (2026-11-25, on 0eca22a, morning)

Fresh reviewers, reports `locus-review5-safety.md` and `locus-review5-fit.md`.
Safety found no high: security, crashes, settings and Sun mode (a 12-zone
sweep) held. Its own mutants: 1 of 4 real ones killed.

Safety:
- [x] R5-F1 (medium): a start with hyprsunset not running (the usual login)
      skipped the first look's bookkeeping (the down path sets `lastPlanOn`
      itself): `ownTarget` stayed 0, so Omarchy's toggle on then off left
      "Turned off elsewhere" (R2-L4 broken); and the cleanup marker was never
      used up, so a later graceful restart took a neutral "off" for a cleanup.
      Fixed: the down path does the bookkeeping on a first look. Tested.
- [x] R5-F2 (medium): a preview renewed after a change elsewhere seen during
      it sent its value over that change and, at its end, left its own tint
      on, called someone else's. Fixed: a renewal under a hold takes the newly
      seen tint to give back. Tested.
- [x] R5-F3 (low): hyprsunset 0.4.0 keeps reporting the last temperature
      after `identity`, so a slow cleanup's `identity` landing after the new
      instance's first send left the night neutral, unseen; the suite's
      R1-L19 check passed only because the fake ignored `identity`. Fixed: the
      cleanup marks its marker "done" after `identity` (only while the marker
      is still its own), and the first look waits for that, up to 5 s. The
      fake and the stand-in keep an `identity` flag. A bare `identity` from
      elsewhere can't be seen: README Known limits. Tested (R1-L19 now
      checks the flag; switch-off and removal end at identity).
- [x] R5-F4 (low): a send into a hung hyprsunset kept a look a second (and a
      `hyprctl` every 5 s) for as long as it hung: R4-F1's timed-out looks
      didn't count toward the 30 tries. They do now. Tested.
- [x] R5-F5 (low): Custom hours starting in the spring-forward gap (02:30 to
      03:15 in New York) stayed warm a whole day (JavaScript moves a skipped
      time a gap's length later). Fixed: `localAt` uses the moment the clock
      jumps. Node test.
- [x] R5-F6 (low): on/off commands took anything but "on" as off (`ramp true`
      turned Gradual off). They answer `invalid` now. Tested.
- [x] Tests: the plan's next flip taking the screen back from a tint set
      elsewhere (the README's central promise) had no check; nor did switch-off
      and removal ending at `identity`. All three mutants now killed by checks.

Fit (no critical or high; its own mutants: 7 of 17 killed, 8 real gaps):
- [x] R5-FF1 (medium): updating at night the README's way loses the night
      once: after `omarchy plugin update`, the old 2.0.0 QML still runs until
      `omarchy restart shell`, whose teardown clears the tint with no marker
      and no note; 2.0.1's first look then said "Turned off elsewhere" all
      night. Fixed: with no note at all in the runtime folder (a fresh login,
      or an update from a version that kept none), a neutral screen is
      Locus's own. Tested (no note, neutral, at night: the night comes back);
      a note of an outside hold still keeps the hold.
- [x] R5-FF2 (low): on/off command typos: fixed with R5-F6.
- [ ] R5-FF3 (low, not changed): the icon wheel, the indicator wheel and the
      arrow keys write `locus.json` once per notch (the slider waits 400 ms).
      Cost only, a few small writes.
- [x] R5-FF4 (low): untested words and wiring: the status line's "Warm
      until", "Warms at", "Paused for", "Movie mode until"; full brightness
      while paused; the "until" time following a change to the hours; a bad
      `pauseApps` entry reported. All now checked. Not added: the 24-hour
      strip's once-a-day cache (cost only, not observable here).
- [ ] R5-FF6 (release, for Cody): about 3,300 lines of test machinery ship to
      every install (`tests/`, with `pkill -f` and small socket servers); the
      marketplace reviewer reads every file. Round 4 ran its security
      baseline offline: passed.
- [x] Claims: the README's "writes only" now names `locus-cleared`; looks a
      day "about 1,500 to 1,700"; "sixteen ways"; "two short commands a night
      (each a handful of processes)"; test times 9 minutes.
- [x] Round 4's mutation run: `R4-first-look-raw-kelvin` survived (the note
      path recognized the deep red anyway): now also checked with no note.
      `R4-teardown-stale-outside` dropped as equivalent: the teardown's
      look-first finds the newer outside tint, not the preview, and gives
      nothing back (the hold had also cleared the note it compares with).
- [ ] Nits not changed: the duplicate tick through `onLocationChanged`,
      `Model.shownTemperature` used only by tests, English command-line
      replies.

## Strict review, round 6 (2026-11-25, on r5-fixes c00bdf4, morning)

A confirmation round on round 5's new code. Reports `locus-review6-safety.md`
and `locus-review6-fit.md`.

Safety (no high; security, crashes, pace, processes, the shader script and
the settings files held):
- [x] R6-F1 (medium, my R5-F4 regression): timed-out looks counted as tries
      also stopped the re-send of a failed change after about 30 (3 minutes of
      a hang); switched off during such a hang, the screen stayed at 2700K
      with "Set elsewhere to 2700K". Fixed: a separate count
      (`timedOutLooks`) for the 1 s pace; re-sends keep their own. Tested
      (one timed-out look at 29 tries, then hyprsunset answers: off).
- [x] R6-F2 (low): a graceful restart during a preview over an outside tint:
      the teardown gave the tint back but left the note on disk claiming the
      preview, so the next shell cleared the tint (Locus off too). Fixed: the
      give-back writes the note "0 0" too. Tested.
- [x] R6-F3 (low): a user action before the first look (`switchTo` sets
      `lastPlanOn`) skipped its bookkeeping: the marker stayed for a later
      restart to misread. Fixed: `switchTo` uses it up then. Tested.
- [x] R6-F4 (low, but it hollowed out two fixes): the shell's JavaScript
      engine (QV4) builds local times differently from node at clock
      changes (a skipped time moved back, the second of a repeated time), so
      R5-F5 did nothing in the shell and R2-L5's autumn fix landed an hour
      late; every daylight-saving test ran only in node. Fixed: `localAt`
      only converts instants to local time (the direction both engines
      agree on), choosing the first occurrence and the jump's moment itself.
      The service test now runs on New York's clock and checks both changes
      inside the shell.
Fit (no critical, high or medium; its own mutants: 22 of 32 killed):
- [x] R6-FF1 (low): the same as R6-F2 (fixed there).
- [x] R6-FF2 (low): with "For fullscreen apps" on, Locus paused for Omarchy's
      own screensaver (it runs fullscreen): neutral and full brightness at
      night while it ran. Not paused for `org.omarchy.screensaver` now
      (listing it by hand still works). Node test.
- [x] R6-FF3 (low): Locus off, a tint set elsewhere, then hyprsunset's own
      6000K (its 07:00 identity profile, the README's "Locus off, use
      hyprsunset.conf" setup) left "Turned off elsewhere" up all day. A fresh
      6000K ends the hold with Locus off too. Tested.
- [x] R6-FF4 (low, for Cody; in 2.0.1's status): no "restart the shell to finish" signal and no
      version in `status` after an update; the README's Updating section
      says to restart.
- [ ] Design, for later: the previous instance's record lives in three places
      (`Registry.js`, `locus-last`, `locus-cleared`) that can disagree; one
      runtime file would remove that class. Some guards can't fire
      (`reattaching`, measured).
- [ ] Untested README promises noted (all work today): Enter and `m` in the
      panel, the indicator's left-click and peek hold, the hidden icon's size
      (`Panel.settings` makes it testable), the detected place deleted when
      detection is turned off.
- [x] Round 5-6's mutation run (25): 24 killed. `R6-hang-uses-resend-tries`
      survived twice: a look is ignored while a send is in flight, and real
      looks timed out at loose moments. The check now waits for the failed
      sends to drain, then gives the timed-out look exactly
      (`timedOutLook`); verified both ways (the mutant ends "Set elsewhere to
      2700K", the fix Off).
- [x] Round 4's full mutation run (46, on 0eca22a): 42 killed. Survivors:
      `R4-first-look-raw-kelvin` (now checked with no note),
      `R4-teardown-stale-outside` (equivalent, dropped in round 5),
      `r4f-star-alone-allowed` (equivalent: the pattern's leading letter or
      digit already refuses a bare `*`; the redundant check removed) and
      `r4f-refresh-undebounced` (a cost guard: in the harness the send lands
      long before the refresh command runs, so it isn't observable without a
      fragile timing check; dropped).
- [ ] Nits not changed: a failed `identity` after switching off isn't retried;
      R5-FF1 brings the night back once over "turned off elsewhere" when
      updating from 2.0.0 (by design: the old cleanup can't be told apart).

## Strict review, round 7 (2026-11-25, on c65e522, Cody's go)

Reports `locus-review7-safety.md` and `locus-review7-fit.md`.

Safety (no critical, high or medium; restarts, reloads, updates from 2.0.0,
hangs, settings abuse, stale runtime files and slow cleanups all held):
- [x] R7-F1 (low): a crash early in a preview (the note is written 2 s after
      a change, and a drag keeps restarting that) stranded the preview,
      read as "Set elsewhere" (with Locus off, until Back to schedule).
      Fixed: while a preview shows, the note carries a "p" flag, written at
      once; the next start takes whatever is on screen as that preview
      (Locus's own), once. Tested (a crash half a second in). R4-F6's
      reason updated: a crash during a preview over an outside tint still
      loses that tint, by design.
- [x] R7-F2 (low): a preview took the tint to give back from a look up to a
      minute old (a tint turned off since came back at its end), and kept it
      when hyprsunset restarted mid-preview. Fixed: a preview starting over a
      tint set elsewhere looks first (drag values during that look are kept,
      the latest sent); a restart clears the tint to give back. Tested both.
- [x] R7-F3 (low): `localAt` probed only 12 hours either side, wrong at clock
      changes in UTC+13 and +13:45 (Auckland, Chatham). Now 26 hours; a sweep
      of all 312 zones in `zone1970.tab` passes. Node tests for both.
- [x] Tests: the reset of the timed-out count, and the teardown's give-back
      looking first (both untested, the reviewer's mutants survived): checked.
      Not added: `R7-teardown-dimleft-kept` (a cost guard, one extra gamma
      send after a reload).
- [ ] Nit, not changed: an outside tint that comes back to exactly Locus's
      level counts as Locus's own, so removal then takes it off (Omarchy's
      toggle did set it; defensible).
- [x] Round 7's mutants (6 new, 2 re-aimed): 8 of 8 killed.

Fit (no critical, high or medium; its own mutants 12 of 20 meaningful killed).
Cody first said judge, don't develop; on 2026-11-25 (evening) he said build
them all, then run round 8. Built before round 8 (the plan's front-loading
rule), each with a test that fails without it:
- [x] R7-FF1 (low, cost): below 1000K every fade step re-sent `temperature
      1000` (hyprsunset re-commits its matrix on every monitor each time).
      `Model.isVisibleStep` now skips a step that changes neither what
      hyprsunset is told nor the shader's step (`Model.sameOnScreen`); the
      fade's end still lands. A 500K night with 3-hour fades: 578 sends, not
      about 1,190; the warm-up's deep red is 11 sends, every shader step in
      order. Node test. (The two-second switch fade was left alone: at most
      one or two repeats per fade, no test could tell them apart.)
- [x] R7-FF2 (low): `omarchy plugin remove` deletes the plugin's folder right
      after disabling it, and the teardown ran `warm-shader.sh` from it. The
      teardown now takes the deep red off itself (`shaderOffScript`: the
      script's lock while it's still there, then its step 0 inline: only a
      shader in Locus's runtime folder, the user's own `base` put back,
      refused the same way for a path that could end the Lua string).
      Service check with the script gone before removal.
- [x] R7-FF3 (low): README lines (Install and Settings) telling Sundown
      (Heliotrope) users to remove it, with its id from the original commit.
- [x] R7-FF4 (low): the time zone's name is read again after a long sleep
      and when the clock's offset changes (`readZone`; a `zoneLinkPath`
      seam). Service checks: not at every look; after a long sleep, the
      fallback place follows. The offset trigger is by reading (the test's
      clock is a fixed `TZ`).
- [x] R7-FF5 (claims): README bullet and table and CLAUDE.md rule 2 now give
      one set of numbers from a fresh simulation on the new code (about
      1,600 a day with the defaults, up to about 2,300 with twilight,
      bedtime and dimming, about 2,900 with three-hour fades into deep red);
      the process row names the evening hyprsunset start and the deep-red
      script runs; CLAUDE.md's reload fact says every plugin's service; the
      "not covered" list updated; two new platform facts (plugin remove's
      `rm -rf`; `QS_DISABLE_FILE_WATCHER` leaves FileView watches working).
      The omarchy-plugin skill's stale "a watch never fires for a new file"
      corrected (dotfiles bc55234).
- [x] Tests: the panel's own controls are pressed now (`click`, `choose`,
      the key catcher's Enter and `m`): header switch, Off 1 h, Warm 1 h,
      Movie, Off till morning, Back to schedule, presets, modes, every switch
      row, the steppers of each kind, the location buttons, the pause
      buttons; the indicator's left-click; the hidden icon's size; the
      detected place forgotten when detection goes off (R6's untested
      promises too). A short night's overlapping fades checked minute by
      minute (node); `movedFar` along one axis and a hold's unreadable end
      (node); identity during the warm-up's first steps; dimming that starts
      over a settled tint noted at once, then a kill and a restart with
      Locus off. `start_sunset` removes the stale socket first, so its wait
      is for the new fake (the "killed at night" flake); `mutate.js
      --confirm` re-runs each service-test kill and calls one that doesn't
      repeat FLAKY.
- [x] R5-FF3 (low, open since round 5; the review confirmed it): the icon's
      wheel, the indicator's wheel and the panel's arrow keys now preview at
      once and save once the steps stop (`Service.nudgeTemperature`, 400 ms,
      like the slider); the panel's close saves a waiting step first.
      Checked: three quick presses show three steps, the file unchanged,
      then saved once; a step waiting at close doesn't blink back.
- [x] Nits: the guard that couldn't fire in `isOwnReading` and the doubled
      timed-out test removed; `Status.tooltip`'s redundant checks. Not
      changed: N2 (the indicator's peek hold on every monitor: cosmetic, on
      the unofficial route, not testable offscreen), N3 (harmless while the
      runtime folder exists, which Omarchy always has), `fadeOutMs`'s
      `dawn < nightEnd` (defensive; its mutant is equivalent).
- [x] Mutants: the reviewer's 8 survivors added, plus 8 of ours (284 in
      all); results in round 8 below.
- [ ] For 2.1 (design, Cody decides): a delayed teardown that a new
      instance can cancel would remove most of the reload-cleanup knot (eight
      past findings) and the tint blink at every plugin install. Also R6-FF4
      (a version in `status`), for Cody.

## Strict review, round 8 (2026-11-25 evening, after round 7's fit items)

Cody: "do all of step 1, then a round 8 review. we are hoping for a review
with no highs plus you feel comfortable with where it's at."

Reviewers on `0b8276c`; reports `locus-review8-safety.md` and
`locus-review8-fit.md`. Fixes on branch `r8-fixes` (a worktree, while the
reviewers and a mutation run read the working copy).

Safety (no critical, high or medium; three lows, all reproduced by the
reviewer and confirmed by reading; its six mutants: 0 killed, all now
checked):
- [x] R8-F1 (low): a preview's first look over a tint set elsewhere that only
      timed out (hyprsunset stalled) was read as "nothing to give back", so
      the preview's end cleared that tint, Locus off too: a second door
      around R4-F1. Now a timed-out look keeps the tint last seen. Tested
      (a 5 s stall as the preview starts: it still ends back at 4000K, held).
- [x] R8-F2 (low): after a preview gave back an outside tint, `applyTarget`
      stayed at that tint, so when it was turned off the hold was released,
      then re-made at the next look, and so on every other minute ("Off" /
      "Turned off elsewhere"; at night with dimming, gamma too). The release
      now makes `applyTarget` Locus's own level. Tested over two looks (R2-L4's
      checks had made one).
- [x] R8-F3 (low): at a deep-red night, a config reload while the step was
      unknown (just after another reload, or after a failed run) was ignored,
      and the deep red stayed off until the step changed. Reloads now count
      whenever Locus wants deep red (`shaderWanted`), clear a failed step,
      and one landing during a run gets one more run after it. Tested (a
      reload after a refused re-run; a reload landing right after the run's
      `eval`, from the stand-in Hyprland).
- [x] Its mutants, each now killed by a check: the teardown's "only Locus's
      shader" guard (a user's shader set over the deep red stays at
      removal); a reload retrying a failed step; `[[EMPTY]]` from a shader
      never set (the stand-in Hyprland now answers it); the note's preview
      flag not trusted after a reload; the flag dropped once a hand is seen;
      a release while Locus's level is barely warm (6000-6490K). (A guard
      added here for `forgetApplied` with both values 0 during a preview was
      taken out in round 9: that state can't happen, a hand isn't seen
      between a preview's look and its send.)
- [x] N1: quick saves read Locus's own save still landing as a change made
      on disk (a false log line and a watcher re-attach each); now skipped
      when the file holds the pending or last saved text. Tested.
- [x] N2: a wheel, arrow-key or slider step still waiting when Locus was
      switched off previewed after the switch; it's saved first, as a
      setting only (`saveTemperature`). Tested.
- [x] N5: the geocoder and IP lookups take at most 64 KB (`--max-filesize`).
- [x] N6: the README's process row names the time zone's `readlink`.
- [ ] Not changed: N3 (`chmod 600` at each start: rule 7, both files 600 on
      purpose; chezmoi's `private_` gives 600 anyway), N4 (the runtime notes
      trust `XDG_RUNTIME_DIR`: Omarchy always has `/run/user/UID`; a shared
      one is a broken session).

Fit (no critical, high or medium; five lows, each checked against the code;
its own mutants: Model.js 19 of 19, service level 3 of 9, two of the
survivors equivalent):
- [x] R8-FF1 (low): the hidden icon (the indicators route) was 1x0 on a top
      bar, and Omarchy's bar leaves a slot with a zero side out of Tab's
      round (`Bar.qml` `panelNavigationSlots`, read): the opposite of what the
      README, CLAUDE.md and Panel.qml said. Now one pixel each way. Tested on
      a horizontal and a vertical stand-in bar (the old check pinned 1x0).
- [x] R8-FF2 (low): below 1000K every config reload is followed by a
      `hyprctl eval` (the deep red put back), which empties `hyprctl
      configerrors`. Locus already evals only when the shader must change;
      now said in README Known limits and the platform facts (the checklist's
      remedy).
- [x] R8-FF3 (low, cost): the panel's stepper rows (the wheel, and - / +)
      saved once a notch (8 notches, 8 writes, measured). They now change
      memory at once and save once they stop, when the panel closes, before a
      switch or at a reload (`updateSettingsSoon`). Tested (four quick
      notches: shown at once, the file unchanged, then saved once).
- [x] R8-FF4 (low, UX, for Cody; built in 2.0.1, see "The open items"): with Omarchy's toggle at 4000K in the day,
      the evening's flip takes the screen back by fading to the warm-up's
      start (neutral) and warming over the fade: about half an hour cooler
      than the user chose. Rule 1 as designed (the flip takes over); options
      for 2.1: skip the part of the warm-up that's cooler than the screen, or
      keep the hold until the warm-up reaches it.
- [x] R8-FF5 (low, design, for Cody; built in 2.0.1): the panel has no keyboard cursor
      (holds, presets and rows only by mouse); Omarchy's own panels drive one
      through `PanelKeyCatcher`. The README describes the keys it has. For 2.1.
- [x] Claims: "fails if any command but the expected ones ran" now names the
      logged stand-ins; "pressed" now says signals are fired, not real
      events; the not-covered list adds which monitor's panel the indicator
      opens and Qt's real event delivery; README says the hyprsunset Locus
      starts keeps running (as Omarchy's toggle's does) and names the
      time zone's `readlink`.
- [x] Tests: the hidden icon's size; four quick notches on a stepper row
      saved once; a time row's wheel direction; two quick slider notches
      adding up. `step()`'s send decision moved to `Model.nextSend`, which the
      node simulations now call (they had re-implemented it, so
      `r8f-fade-end-lands` survived), plus a direct test that a fade's last
      half-mired step lands.
- [x] Nits: the slider's wheel uses the same waiting value as the icon, the
      indicator and the arrow keys (`nudgeTemperature`, N1); the unused
      `Panel.vertical` removed (N2; the reviewer's "unused" `import
      qs.Commons` isn't: `ShellIpc` comes from it, and the suite failed
      to load without it); a shader path
      ending in `]` refused like `]]` (N3, the script and the teardown); the
      shader script runs through `bash`, so a copy that lost its exec bit
      works (N7). Not changed: N5 (the weather file's folder: Omarchy makes it
      at install), N6 (English command-line replies: Omarchy's guide allows
      them), N8 (review tags in comments), N9 (number formatting, plurals and
      the strip's mirroring for other languages: English is the only one
      shipped), `r8f-save-unchanged` (equivalent: Quickshell's `setText`
      skips identical text) and `r8f-detected-write` (cost only, an
      identical answer changes nothing).

## Strict review, round 9 (2026-11-26, on b8d361b)

Cody's standing goal (2026-11-26): rounds until one has no critical or high
issue and Claude is comfortable stopping there. Reports
`locus-review9-safety.md` and `locus-review9-fit.md`. Fixes on branch
`r9-fixes` (a worktree).

Safety (no critical or high; one medium, four lows, each reproduced by the
reviewer and confirmed by reading):
- [x] R9-M1 (medium): with Locus on, any 6000K reading was taken for "a
      restarted hyprsunset" and ended "Turned off elsewhere": Omarchy's
      stock 07:00 identity profile put the night back over the user's "off"
      every winter morning where sunrise is after 07:00; a restart did the
      same. Now a held "off" (neutral) survives hyprsunset's own 6000K, and
      while hyprsunset is down Locus doesn't start it again or keep looking
      (`heldOffDown`); the plan's flip still ends the hold then (a first
      version kept it past the morning, which would have kept the next night
      from starting). Tested: the identity profile, a restart between looks,
      hyprsunset gone (not started again), started by someone else, and the
      flips with it down.
- [x] R9-L1 (low): a preview looked first only over a hold already known: one
      started after an unseen change ended at neutral. Every preview now
      starts with a look (Locus's own controls while it's on take over, as
      decided). Tested (command line, the icon's wheel; a preset with Locus
      on takes over).
- [x] R9-L2 (low): a reload or graceful restart after an unseen change during
      a preview took it for Locus's own ("between" the preview and neutral)
      and cleared it. The reload's first look doesn't use "between" after a
      preview (`Registry.previewAtTeardown`), and the teardown, finding
      someone else's tint, clears the note on disk. Tested both. Also: a
      preview started over a held tint now writes the note's preview flag
      once its look answers (it had none: R7-F1's crash case, and round 8's
      reload mutant, couldn't apply there).
- [x] R9-L3 (low): a `hyprsunset.conf` value was matched against every
      profile: Omarchy's toggle's 4000K passed for the 4000K evening profile
      Omarchy's stock file suggests, at any hour. Only the profile in effect
      counts now (`Model.currentProfileValue`). Tested at a start, within a
      switch's grace and at a restart's first look. At night, under that very
      profile, the two can't be told apart: README Known limits.
- [x] R9-L4 (low): a second city lookup while the first ran said "failed"
      and dropped the answer (the stopped run's empty output). Ignored now.
      Tested with a slow stand-in geocoder.
- [x] N1: a wheel step waiting at a reload is saved by the teardown (a
      stepper's was already; now tested too). N2: the teardown's look accepts
      a send still in flight (tested with a late answer). N3 (hyprsunset
      doesn't ignore SIGPIPE) and hyprctl's request routing: platform facts.
- [x] Claims: "a bare identity can't be seen" was false (0.4.0 answers
      `identity get`; Locus doesn't ask, one request a look): README and
      CLAUDE.md say so now. The fake hyprsunset answers `identity get` and
      fails the test on a connection left open (the real one serves one
      client at a time).
- [x] Round 8's mutation run: 20 of 24 killed. `R8-preview-note-trusted-on-reload`
      (the flag gap above, fixed); `R8-F3-no-run-after-reload-mid-run` (the
      stand-in's reload now lands during the run); `R8-fit-N7` (its check set
      the same step, so the script never ran: fixed); `R8-stale-preview-flag`
      dropped with its guard (that state can't happen).

Fit (no critical, high or medium; six lows):
- [x] R9-FF1 (low, cost; my R7-FF1 claim was false): below 1000K each shader
      step was a "big jump" (55 to 140 mireds), so it went through the
      two-second switch fade, 20 sends of `temperature 1000` each; a short
      fade into very warm values did the same at every step. `nextSend`
      now judges a jump on what hyprsunset is told and against how far the
      schedule itself moves per step. The reviewer's own day simulation:
      2,879 looks and 578 sends with three-hour fades into deep red (3,259
      and 958 before). Node tests (the simulation now records each send's
      kind).
- [x] R9-FF2 (low): a user's shader whose path hyprctl routes elsewhere
      (`/hyprsunset`, `/hyprpaper`, `/--batch`, `/instances`: read in
      hyprctl's `main.cpp`; `/plugin` and `/output` only change its argument
      check) is never wrapped, so no eval of it is needed. Tested.
- [x] R9-FF3 (low): each plugin reload sent the IP lookup again; not within
      three hours of one that answered now (`Registry.detectedAt`). The
      README says what runs at each start and reload. Tested.
- [x] R9-FF4 (doc): the configerrors limit covers every deep-red step's eval.
- [x] R9-FF5 (low): Locus told Omarchy's Night Light to look again after
      changes it didn't make; now only after its own. Tested.
- [x] R9-FF6 (low; per session in 2.0.1): the runtime notes are per user, hyprsunset
      per Hyprland session: two Omarchy sessions at once for one user would
      cross-talk. Rare (nested sessions); keying the paths by the session
      would strand a deep red left by an older version.
- [x] Nits: the service uses `Model.shownTemperature` (the node-tested one)
      instead of its own copy; a refused stepper save takes the step back
      (tested); CLAUDE.md names the teardown's save as the one without a
      re-read, and the privacy scan as the maintainer's tooling. Not
      changed: two guards that can't fire alone (equivalent mutants),
      duplicated helpers in Panel and Indicator, bindings re-evaluated each
      check, English command-line replies.
- [x] Tests: the documented ranges and paces pinned as numbers; an identity
      profile naming a temperature; the geocoder's first result; the slider
      showing a waiting step. The reviewer's survivors among those now killed.

## Strict review, round 10 (2026-11-26, on dd26a11)

Reports `locus-review10-safety.md` and `locus-review10-fit.md`. Neither found
a critical or high issue; fit found one medium. Not the stopping point yet:
four of safety's six lows came from round 9's own "held off while hyprsunset
is down" machinery, so the fixes below simplify it, and round 11 follows.
(Process: at 07:41 a cleanup of mine, `rm -rf /tmp/locus-service.*`, broke
five test runs in flight, three of my round 9 mutation run's and two of the
safety reviewer's; those mutants were re-run, and the reviewer was told.)

Safety (no critical, high or medium; six lows, all reproduced):
- [x] R10-F1: idle with hyprsunset down (no tint wanted: a paused app at
      night, or the day), the plan's flips went unrecorded; when hyprsunset
      next started (Omarchy's toggle, 4000K) the old flip was acted on and
      cleared it. Idle now keeps step()'s bookkeeping current (a flip ends a
      hold there too). Tested.
- [x] R10-F2, F4, F5 (the "held off while down" state round 9 added): a
      command-line preview there ended at the night; the panel said "Warm
      until" without Back to schedule; a reload there put the night back.
      Simplified instead of patched: Locus starts hyprsunset again for the
      night as before round 9, and only remembers the held "off" across the
      gap, so it sends nothing when hyprsunset comes back at 6000K. The
      down state now lasts seconds. Tested (restructured R9-M1 checks: Locus
      starts it, nothing sent, still held; the flips with it down).
- [x] R10-F3: removal left the dimming on while its first gamma change was
      unanswered, and a switch-fade step on screen when the next one was
      queued (the teardown named the queued one, and skipped the clear when
      it was 6500K). The teardown now resets an unanswered dimming and names
      the send in flight. Tested both (a slow-answering stand-in).
- [x] R10-F6: a preview started while a check's look was out lost the change
      that look saw (its own look compared with the value just updated). A
      hold seen meanwhile counts now. Tested.
- [x] Its mutants: the broken-state guard for automatic changes (rule 13)
      had no test: now checked (the file untouched as a hold runs out); its
      four undecided ones (spoiled by my cleanup) are in the list.
      `R10-unsettled-pace-5s` not added: while hyprsunset starts, the 1 s
      pace is also set by `checkSoon`, so it's equivalent there.
- [ ] Not changed: the fake hyprsunset serves clients in parallel (the real
      one one at a time): R9-N2's check shows the teardown's acceptance of a
      send in flight, which with the real one only matters for an answer
      already written. A serial fake would mean reworking the hang checks.

Fit (no critical or high; one medium, five lows):
- [x] R10-FF1 (medium): "Set elsewhere to 4000K until 6:42 PM" was cut off in
      the panel header (Omarchy's `PanelHero` meta is one elided line,
      measured 259 px of 206). The header now says it short ("Set
      elsewhere", "Turned off elsewhere", "Paused") and the whole line shows
      under it (`Status.headline`). Tested.
- [x] R10-FF2 (low, cost, the third door of R7-FF1): the two-second switch
      fade into deep red sent the same `temperature 1000` about 11 times and
      ran the shader script, a Hyprland eval each, about 9. It now sends only
      what changes hyprsunset, with the shader at its end. Tested (at most two
      1000K sends, one eval).
- [x] R10-FF3: the minute of a profile switch untested: node test.
- [x] R10-FF4 (claims): "up to about 2,300 looks with twilight, bedtime and
      dimming" was about 1,800; deep red with twilight far north about 3,100.
      README and CLAUDE.md corrected, and a node test now pins the figures.
- [x] R10-FF5 (release risk, for Cody; LocationField.qml in 2.0.1): the location field is Omarchy's
      `Ui/TextField`, a native text input, a class the marketplace reviewer
      has blocked since 2026-11-10 ("no grandfathering"); it passed the
      2.0.0 review at `25ff262`. Options: keep (it's in a Loader, only while
      editing), or Omarchy's own non-native input. Decide before the
      verification request.
- [x] R10-FF6 (test quality): the R1-M1 check now awaits instead of sleeping
      and reading once (it failed once under load).
- [x] Nits: CLAUDE.md's status refreshed; "nothing runs for the panel while
      it's closed" reworded. Not changed: `sendableKelvin`'s guard that can't
      fire (equivalent), two checks per settings change (cheap).

## Strict review, round 11 (2026-11-26, on fdd1d7d)

Reports `locus-review11-safety.md` and `locus-review11-fit.md`. Neither found
a critical, high or medium issue: the first round since round 8 with nothing
above low. Both found their lows mostly in round 10's own fixes.

Safety (no critical or high; four lows and a nit, all reproduced):
- [x] R11-F1 (pace): after Locus started hyprsunset again under a held
      "off", nothing marked the start settled, so it looked every second till
      morning (29 looks in 30 s). Settled now when the held "off" is kept.
      Tested (the usual pace after).
- [x] R11-F2: the first look after a plugin reload or shell restart took a
      held "off" at 6000K (after the 07:00 identity profile) for a fresh
      hyprsunset and put the night back. If the instance before had handed
      the screen elsewhere (its note says 0: `handedOffBefore`), that 6000K
      is held. Tested (a reload and a `kill -9` restart there).
- [ ] R11-F3 (not changed): under a held "off", hyprsunset restarted while a
      `hyprsunset.conf` temperature profile is in effect comes up at that
      value, which ends the hold. Neither choice there is "off"; rare
      (hyprsunset dying at night with such a profile). In the knot below.
- [x] R11-F4: a preview over a held 6000K gave it back as `temperature 6000`
      (a faint tint), not identity. A neutral tint given back is identity
      now. Tested.
- [x] Nit: a send that failed because hyprsunset was down was later taken
      for "the old value" and re-sent over Omarchy's toggle starting it. A
      failure while down isn't counted. Tested.

Fit (no critical, high or medium; five lows):
- [x] R11-FF1: the Start row's value ("15 min before sunset") was cut off
      (144 px in 132, since 2.0.0); stepper values shrink to fit now. By
      reading (the stand-in panel isn't Omarchy's width).
- [x] R11-FF2 (my round 10 fix's side effect): the deep-red switch fade was a
      2 s pause and a snap (the shader held to the end). The shader moves now
      when it's three of its ten steps behind, three or four runs a switch.
      Tested (a few runs, not one, and it ends at full red).
- [x] R11-FF3: "Turned off elsewhere" said twice in Always mode (nothing to
      add under it). Tested.
- [x] R11-FF4: CLAUDE.md's 9 hours for the full mutation run is 15 to 19 now.
- [x] R10-FF5: done in 2.0.1 ("The open items").
- [x] Tests that gave false confidence: T1, round 10's medium was checked on
      a copy of the header binding, so its mutant survived: the check reads
      Omarchy's `PanelHero.meta` now (and the paused header too); T2, the
      deep-red fade's end wasn't pinned (now `warm-10-` at 500K); T3, R9-FF5
      with Locus on (checked now); T4, the bedtime fade's end as a due moment
      (node test).

**Where it stands after round 11.** Rounds 8, 10 and 11 had no critical or
high issue, and round 11 nothing above low. The final mutation batch (51:
every round 9 to 11 mutant on the final code, the three my 07:41 cleanup
spoiled, the ones re-aimed since) killed 45; of the six survivors, four
are equivalent now (dropped: the teardown's look-first makes its
`!externalHold` guard redundant; `heldOffDown` resets at every reading, so its
second reset went too; a re-pointed watcher sends no load failure; a
working connection clears "down" only where the socket watch already has)
and two were real test gaps, closed (a refused dimming change retried; the
deep-red switch fade shows a step between, not just the crossing and the
end; each proved by its mutant, the dimming one failing that check alone).
One check is timing-sensitive under load: "a five-minute warm-up is under
way" (a 6 s window for 5 s steps) failed once beside four other runs; a
candidate for an await before the release.

**The stopping point (Claude's call under Cody's rule, 2026-11-26).** By
the strict-review skill's rule: no critical or high issue a user could
plausibly hit, and the mutation check kills everything planted. Round 11
qualifies. And by its other rule, "the same area three rounds running: stop
patching and redesign": rounds 9, 10 and 11 all found their lows in one
knot, telling the instance before's cleanup and hyprsunset's own resets
(restarts, the identity profile) from a change made elsewhere, across
reloads and restarts. Patching it further would keep adding flags
(`heldOffDown`, `noteSaysNone`, `previewAtTeardown` came from rounds 9 to 11).
The rule it's really trying to keep, in one sentence: **Locus only touches
the screen while it still shows what Locus last put there, and no instance
ever has to recognize another's cleanup.** The redesign for 2.1, for Cody to
decide: a teardown that waits a few seconds and that the next instance
cancels (so a reload or restart never clears the screen at all), with one
runtime note of what Locus last put there. It would remove `Registry.clearedAt`,
the `locus-cleared` marker and its wait, `consumeCleanup`, the no-note rule,
`previewAtTeardown`, `noteSaysNone`/`handedOffBefore`, and the tint blink at
every plugin install.

**What rounds 8 to 11 cost** (85a83c1 to now): Service.qml 2,220 to 2,542
lines (much of it comments), 158 to 172 properties, 214 to 241 `if`s;
Model.js 1,548 to 1,606; Panel.qml 1,190 to 1,256. The code also carries
about 80 finding IDs in comments (70 in Service.qml), which the skill now
says belong in the plan and commit messages only: a cleanup before the
release, since the marketplace reviewer reads every file.

## Redesign: the teardown knows why it runs (2026-11-26, branch `redesign`)

Round 11's rule, kept in one place: **Locus only touches the screen while it
still shows what Locus last put there, and no instance ever has to recognize
another's cleanup.**

Three designs were weighed (Cody: "we aren't tied to another Claude's design;
if there's a better one, worth trying"):
1. A delayed teardown the next instance cancels (round 11's sketch): timing
   against a shell start that can take 60 s, so a slow start still clears
   and the next instance is back to recognizing a cleanup. Rarer, not gone.
2. **The teardown asks why it runs** (chosen, Cody "yes, 2"): Omarchy hands
   a plugin's service its own registry view (`pluginRegistry`, declared, so
   `ensureService` injects it). Disabling or removing the plugin (or its
   widget dragged off) destroys that view before the service; a reload, an
   update or a graceful quit leaves it enabled.
3. The same, asked of the live shell over IPC by a detached process: public
   commands only, but polling and a process per reload. The fallback had 2
   failed.

**Spike (2026-11-26):** Omarchy 4.5's real shell, a scratch copy with only its
windows taken out (no Wayland offscreen; the plugin lifecycle code
untouched), a scratch HOME and runtime folder, a probe plugin logging what
its teardown sees. Reload (a file touched): view present, enabled. Graceful
quit (`qs kill`, as `omarchy restart shell`): present, enabled; Qt's
`aboutToQuit` never fired, and isn't needed. `setPluginEnabled false` and
`omarchy plugin remove`: the view already destroyed (null). Re-enable and
re-add: a new instance with the view enabled. All five as hoped.

**Built:**
- The teardown: Locus going away (disabled or removed) clears as before,
  looking first; a reload, update or graceful restart leaves the screen
  exactly as it is: tint, dimming, deep red, a preview. Without the
  registry view (an Omarchy that stops handing it over) it can't tell, and
  leaves the screen too.
- One note of the screen instead of three records (`Registry.lastApplied` /
  `dimLeft` / `clearedAt` / `previewAtTeardown`, `locus-last`,
  `locus-cleared`): `Model.noteText` / `parseNote`, "2700 m 1": what's on
  screen, whose (mine/theirs), Locus's dimming, a preview and the tint it
  was shown over. Kept current from the first look on, in `Registry.note`
  (a reload) and `$XDG_RUNTIME_DIR/locus-note-<Hyprland instance>` (a
  restart or a crash; per session, R9-FF6's note half), written at once.
- The first look's judgment is one pure function, `Model.firstLook`, node
  tested case by case: the screen as the note says (or a fade between that
  and Locus's level) is taken over; anything else set elsewhere is left;
  exactly 6000K is hyprsunset's own reset (a restart or its identity
  profile: nothing deliberate sends 6000K, Omarchy's toggle and Locus
  switch off at 6500K), which keeps an off set elsewhere and ends a tint set
  elsewhere; a preview's value counts only as that preview; no note at all
  (a fresh login, the update from 2.0.0) makes a neutral screen blank.
- `screenShown` keeps the last value through hyprsunset going down, which
  replaces `heldOffDown`.
- The deep red isn't synced before the first look (it would blink at every
  reload, and its eval empties `configerrors`).

**Removed:** `Registry.clearedAt`, the `locus-cleared` marker and its
1.5-5 s first-look wait, `cleanupStamp`/`cleanupPending`/`consumeCleanup`,
`isOwnReading`, `handedOffBefore`/`noteSaysNone`, `heldOffDown`,
`previewAtTeardown`, `forgetApplied`/`noteApplied` and the 2 s note timer,
the tint blink at every plugin install or update.

**Tests changed:** removal checks now remove (`t remove`: the registry view
goes first, as in Omarchy; `t disable` leaves it saying disabled); `t unload`
is a reload. Rewritten, their rule gone: the slow-cleanup reload (R1-L19,
R5-F3: now "a quick reload never clears"), the marker checks of R5-F1 and
R6-F3 (now the note, and a switch before the first look taking over). New:
a reload and a graceful restart in deep red and dimmed (nothing comes off,
nothing neutral sent, no shader eval), disabled and turned back on at night,
re-added after a tint was set while Locus was gone, no registry view, a
reload during a preview over a tint set elsewhere (given back by the new
instance), and node tests for the note and every first-look rule.

**Mutants:** 42 dropped (their code is gone; the ones whose rules remain are
re-aimed as `redesign-*`), 48 added.

**Known edges** (each rarer than what it replaced): the shell quit and
never restarted leaves the tint (as a
crash always has); a plugin folder deleted by hand without disabling it
reloads, so the tint stays until a reset or the next login; disabling Locus
within ~150 ms of an unrelated plugin reload is taken for the reload; a
reload during a warm-up's joining (below) goes back to the warm-up's level.

**Found while building it:** the first look's "between" rule (a reading
between the note and Locus's level counted as a fade cut short) took
Omarchy's 4000K, set while Locus was removed, for Locus's own at the night's
re-add. It came from the old note, which lagged up to 2 s behind the screen;
the new one is written as each send goes out, so a value merely between can
only be someone else's. Replaced by the one value the screen can still show:
while a send is unanswered, the note carries the value before it ("3000 m 0
w4000"). Tested (node: the removal case, the unanswered send; service: a
kill with a switch-fade step unanswered, and the note during a slow answer).

## The open items, folded into 2.0.1 (Cody, 2026-11-26)

"I want to get all outstanding work done now and not go through 3 releases
with reviews. Include them all if worth doing." All judged worth doing:
- [x] R10-FF5, the location field: the handoff's pointer
      (`Commons/UntypedInput.qml`) was a misreading: that's Omarchy's
      untyped *microphone* handling. The pattern the marketplace accepted
      for Legato instead: `LocationField.qml`, a FocusScope whose text is a
      string drawn as plain Text, pasting only on Ctrl+V, Shift+Insert or a
      middle-click, through `wl-paste` under `timeout` (2 s, 256 bytes,
      timeout's process group killed at the end: checked by hand against a
      stand-in that floods 5,000 bytes and forks a lingering child: 257 bytes
      read, refused, nothing left running). A node test fails on any native
      text input in the plugin; the service test types, selects, saves and
      escapes through the real field.
- [x] R8-FF5, a keyboard cursor, as Omarchy's panels have (its audio panel's
      model): hidden until Up or Down, which shows it on the slider; Up and
      Down move between the controls shown (header switch, holds, slider,
      presets, modes, each row, the location buttons, the paused apps), Left
      and Right act within the row (temperature, a group's choice, a step, a
      button in a row), Enter or Space press it; the mouse moving hides it.
      Hidden, Left/Right/Enter do what they did. Highlights use Omarchy's own
      `hasCursor`, `cursorIndex` and `CursorSurface`. Tested through the real
      key catcher.
- [x] R8-FF4, the evening dip: a warm-up starting under a warmer tint set
      elsewhere takes it over where it is, and joins it once the warm-up gets
      that warm (`joinAt`). Tested with a one-minute warm-up.
- [x] R6-FF4, a version in `status`: `version`, `installedVersion`,
      `restartNeeded` (Omarchy hands the service the manifest; the code's
      own `Model.VERSION`, kept equal to manifest.json by a node test), and
      a line in the panel saying to restart the shell. It can only help from
      the release after 2.0.1 (the code saying it has to be running).
- [x] R9-FF6, two Hyprland sessions at once: the note is per session
      (above), and so is the shader's `base` (the single file an older
      version kept is still read when there's no session's own, so its deep
      red can come off).
- [x] R11-F3 (under a held off, hyprsunset restarting at a temperature
      profile's value ends the hold): unchanged and rare; neither choice is
      "off".
- [x] The timing-sensitive "five-minute warm-up" check now awaits.
- [x] Finding IDs out of the shipped files' comments (Service.qml, Model.js,
      Panel.qml, Status.js, warm-shader.sh) and CLAUDE.md's rules and facts,
      each comment still saying why in words. They stay in this plan,
      commit messages and test names.

## Strict review, round 12 (2026-11-26/27, on 4097a56: the redesign)

The first round on the redesign and the open items. Reports
`locus-review12-safety.md` and `locus-review12-fit.md`.

Safety (no critical or high; three mediums, two lows, a nit; all verified by
the reviewer by running, L2 in node; each re-read in the source here):
- [x] R12-M1: the note named a send queued behind the one in flight (the
      redesign's "written as each send goes out" held only with no queue):
      with hyprsunset answering more slowly than the switch fade's 100 ms
      steps, a reload or crash during it held the in-between value as set
      elsewhere (switching on: the night lost; off: a tint left with Locus
      off; a slider drag: a preview that never ended). The note now names
      the send in flight, and a preview's note also accepts the value before
      it. Tested with the fake's answers slowed to 0.3 s and 1.8 s (the
      fake's `slowreply` now takes a delay): a reload switching on, a crash
      switching off, a drag's previews and a reload; and the note during a
      send over a change just seen elsewhere. The hand-written note in the
      old "killed mid switch-fade" test stays as a unit of the rule; these
      produce the state for real.
- [x] R12-M2: a typo in `locus.json` at night, then a reload or restart:
      the new instance waits for the file (rule 13), but the night the one
      before left stayed on all day. Now Locus's own leftover comes off,
      looking first, as with Locus off (`takeOffLeftover`), and the note
      then says neutral is Locus's, so the night comes back once the file is
      fixed. Tested (dimmed at night: off, then back).
- [x] R12-M3: disabled and enabled again at once (Omarchy reading
      `shell.json` empty while an editor saves it in place): the new
      instance found the old one's detached cleanup and held "Turned off
      elsewhere" till morning. Each instance writes a claim as it starts; a
      clearing teardown waits half a second and does nothing once a newer
      instance has claimed the screen (its gamma, shader and tint commands
      alike; the shader script's lock is opened at once, as `plugin remove`
      deletes the file). Tested (`t flap`: nothing cleared, the night on).
- [x] R12-L1: the warm-up's joining adopted a tint set elsewhere for the
      whole night when the night was cooler than it (Locus at 4500K against
      the toggle's 4000K). It joins only when the night reaches the tint.
      Tested (a 5000K night: no joining), and a send while joining ends it
      (the reviewer's surviving mutant).
- [x] R12-L2: at the first look, a profile's value overrode a note saying
      that same value was set elsewhere. A reading still as a "theirs" note
      says stays theirs. Node tested. The README's limit narrowed to a tint
      set within two minutes of the profile's switch.
- [x] Nit: the paste refused by characters, not bytes: a long non-Latin
      clipboard was pasted cut. Counted in UTF-8 bytes now, and `pasted()`
      is tested through the real field (the reviewer's surviving mutant).
- [x] False claims corrected: the note's in-flight send, "no instance ever
      has to recognize another's cleanup" (true again with the claim), rule
      13's "does nothing" (now: except Locus's own leftover), the joining's
      condition.
Fit (no critical, high or medium; all low; the reviewer worked at 4097a56
while the safety fixes landed):
- [x] R12-FF1 = R12-M3 (disabled and enabled close together).
- [x] R12-FF2: R11-F4's second door: removed during a preview over an "off"
      set elsewhere, the teardown gave it back as `temperature 6500` without
      `identity` (6500K's faint tint). It sends identity for a neutral one.
      Tested.
- [x] R12-FF3: pressing Back to schedule or End hold with the keyboard
      cursor left it on a button that had hidden itself: nothing
      highlighted, a second Enter did nothing. The cursor moves to its row's
      first control shown (`repairCursor`, also when Locus is switched or a
      hold ends elsewhere). Tested, the highlight as painted.
- [x] R12-FF4 = the paste nit; also a paste longer than the field holds
      (120) is refused whole rather than cut. Tested.
- [x] R12-FF5 (what the field gives up): Ctrl+Backspace takes a word now,
      as a native field does; the rest (no caret, copy or undo, no dead keys
      or input method) is written down in CLAUDE.md and the README's
      location section says to paste an accented name. Tested.
- [x] R12-FF6, claims: CLAUDE.md's "a reload sets gamma back to 100%"
      (no longer), "about 370 checks" (about 430, 25 minutes), the "not
      covered" list's Up/Down scrolling (now `revealCursor`), the one door
      left by the claim written down; the README's "the tint stays on
      through the restart" (from 2.0.1 on; the update from 2.0.0 blinks
      once) and "Enter turns Locus on or off" (Space too); the plan's "45
      added" (48) and "none touching the screen wrongly" (dropped).
- [x] Design notes: the teardown's final note write at a reload was
      redundant (removed); `Registry.note` stays, commented (the only
      carrier without a runtime folder); the note's path takes the Hyprland
      instance only as a plain name, as the shader script does; the
      indicator's tooltip falls back to the bedtime temperature as the
      panel's does.
- [x] Tests (T1): `mutate.js --confirm` confirmed a kill on any failure of
      the rerun; it now needs one of the same checks to fail again, and
      every failing check is named (the first alone hid kills credited to a
      timing check). Its per-run limit is 45 minutes (the suite is about 25
      now, and a slow survivor showed as TIMEOUT). (T2) The cursor tests
      read what paints the highlight (`highlights`), Right past a row's last
      button, a paused app's row pressed. (T3) The native-input ban matches
      anywhere on a line. (T4, the harness's registry view isn't Omarchy's
      parentless one: noted; the spike used Omarchy's own.)
- [x] The reviewer's survivors, each now in the list with a test that kills
      it (`r12-buttons-no-clamp`, `r12-app-remove-no-replace`,
      `r12-steprow-no-highlight`, the paste ones); `onApplySettledChanged`'s
      note write and `Registry.note` left without mutants (each redundant
      with another write: equivalent).
- [x] Eleven mutants re-aimed after round 12's own edits made them stale
      (the claim's commands, the note's in-flight value, the preview rule).
- [x] Round 12's own service batch (25, at `e76f843`): 24 killed; the one
      survivor, `r12-f3-no-repair-after-press`, equivalent (the hold ending
      repairs the cursor through the holding change anyway), dropped.

- [x] The redesign's own mutation batch (35 service mutants, `--jobs 2`, at
      `4097a56`): 33 killed, each by a check that reads it; two survivors,
      both equivalent. The first, `redesign-removal-foreign-note` (the removal's look
      finding someone else's tint stops noting it as theirs), dropped as
      equivalent in practice: a tint close enough to the note to be taken
      for Locus's is also within 8 mireds of Locus's level, which the first
      look takes as Locus's anyway; it differs only when the level has moved
      since the note and the tint sits near the note. The write stays (the
      note is then accurate). A second, `redesign-preview-flag-late` (the
      note not rewritten as a preview starts), equivalent: every path that
      starts one rewrites it at once anyway (the send's value, or the hold
      ending in the look-first path).
- [x] Tests that gave false confidence: "two checks at once: one look"
      raced the look the setting before it started (logged after the count
      began) and failed under load, turning survivors into kills; it settles
      first now. The reviewer's three surviving mutants are in the list
      (`r12-*`) with tests that kill them.

## Strict review, round 13 (2026-11-27, on 7d6fa12: round 12's fixes)

Reports `locus-review13-safety.md` and `locus-review13-fit.md`.

Safety (no critical, high or medium; "the area is settled once L1 and L3
are fixed"; round 12's fixes hold on their paths, none flips a failure; the
graceful-quit lifecycle re-checked with a probe after 0 to 10 reloads; a
25,000-case Model fuzz clean):
- [x] R13-L1: an instance removed before its first look cleared nothing (it
      had seen nothing yet), and after a quick re-enable its claim had also
      stood the previous instance's clear down. Before its first look the
      teardown now clears from the note it was handed (tint, the value
      before a send, dimming, deep red, a preview's outside tint). Tested:
      a flap then a removal, and a reload then a removal, each with the
      first look slowed.
- [x] R13-L2: `omarchy plugin remove` disables a bar-widget plugin only when
      its widget is on the bar; a Locus kept running from `plugins[]`
      without it has its folder deleted, which reloads, so the tint stays.
      Documented (README's limit and Uninstall advice, CLAUDE.md's
      platform facts) rather than guessed at from a missing folder: an
      unusual hand-made setup.
- [x] R13-L3: removed with a send queued behind another and never written,
      the teardown's look didn't accept the value still on screen: Locus's
      own tint stayed and was noted as someone else's. It accepts the last
      confirmed value too. Tested (a slow look, a send queued, removed).
- [x] R13-L4: a failed send was re-sent over whatever the next look read,
      though the reason was that the look shows the old value: a change
      made elsewhere after a long stall was overwritten. Re-sent only over
      the old value now. Tested (a stall past both limits, then 4000K set:
      kept, held).
- [x] R13-L5: a give-back to a tint set elsewhere, cut off before it went
      out, left the preview's tint as set elsewhere: a "theirs" note whose
      value-before matches the reading is the preview, and the tint comes
      back. Node tested.
- [x] R13-L6: the first look's 8-mired tolerance pinned by node cases either
      side of it.
- [x] R13-L7 (nit, not changed): a settings file read empty at the instant
      of a start is taken for a new one and filled with the defaults; only
      an editor's in-place save landing at that very moment (chezmoi
      renames), and rule 13 only promises the wait while running.
- [x] R13-L8 (nit): a profile switch across more than a day of sleep was
      taken for a hand; with profiles, a gap over a day now counts as one.
- [x] Claims: "turns it off first" (not for a Locus without its widget on
      the bar), the cleanup rule (L1), the teardown's acceptance (L3), the
      failed send's re-send (L4); CLAUDE.md's `Qt.callLater` for the socket
      reaction (a timer now).
- [x] Tests that gave false confidence: the fakes' two limits written down
      (the fake hyprsunset isn't single-client, and its slow answers don't
      slow the stand-in `hyprctl`, so the removal's own look is never slow
      in the tests); round 12's claim and take-off in the shapes it hadn't
      tested (a flap dimmed and in deep red, a typo reload in deep red, over
      a tint set elsewhere since the note, with a "theirs" note: the
      reviewer's four scenarios, now in the suite); the R1-M2 reload check
      awaits the hold instead of sleeping (it failed under load).
- [x] Mutants: eleven for the fixes and the reviewer's survivors (`r13-*`),
      eleven re-aimed after the teardown's restructuring.

Fit (no critical, high or medium; "the reload/restart knot is settled";
node 164, service 428, `omarchy plugin validate .` and the marketplace's own
security baseline run offline: all pass; the documented look counts
reproduce):
- [x] R13-FL1 = R13-L3 and R13-FL2 = R13-L5 (fixed above).
- [x] R13-FL3: with the cursor hidden, a held Enter or Space toggled Locus
      at every key repeat, saving each time. One action per press (400 ms).
      Tested (two Enters at once: one toggle).
- [x] R13-FL4 = R13-L7 (noted, not changed).
- [x] R13-FL5 (not changed, predates the redesign): every save writes all
      the settings, so a later change of a default never reaches existing
      users. A design choice; a release that changes a default must say so.
- [x] R13-FL6: the README's "What it changes" now names the claim file.
- [x] Claims: the claim's three checks are now all tested (the flap dimmed
      and in deep red); R12-M2's look first is tested (a tint set elsewhere
      since the note); "the note names the send in flight" reworded (the
      send requested, on its way or waiting behind a look); the stale
      `nearKelvin` comment.
- [x] Tests: the flap check counted only the fake's socket log, which a
      teardown's clear (through the stand-in `hyprctl`) never reaches; it
      counts the `hyprctl` clears too. The cursor on a time row (Right steps
      it) and on the location row (Right, Enter opens the field), the
      reviewer's two UI survivors. The tolerance survivor is killed by
      R13-L6's cases.
- [x] Round 13's own service batch (10, at `885a80f`): all killed, each by
      the check written for it (the Model.js ones in node). With the
      redesign's (33 of 35, two equivalent) and round 12's (24 of 25, one
      equivalent), every mutant planted for the redesign and both rounds is
      killed or shown equivalent.

## Log
- 2026-11-26/27: the redesign (spike on Omarchy's real shell, then built),
  every open item, strict review rounds 12 (three safety mediums, fixed) and
  13 (nothing above low: the stopping point), each finding fixed with a
  test; mutation batches for the redesign and both rounds all killed or
  equivalent. At the handoff (`redesign` at `2b18e62`, worktree
  `~/Work/omarchy-locus-redesign`): 439 service checks, 164 node tests,
  387 mutants; nothing pushed; installed copy still `c65e522`. Next: the
  live test with Cody, then the release.
- 2026-11-25/26: round 7's fit lows and R5-FF3, then strict review rounds 8
  to 11 (8, 10, 11 no critical or high; 9 one medium; 10 one fit medium),
  each fixed with tests; final mutation batch closed. Stopped patching the
  reload/restart knot after three rounds in it; Cody chose to do its
  redesign (and the other open items) before releasing 2.0.1. At the
  handoff (`f517a69`): 374 service checks, 161 node tests, 352 mutants;
  nothing pushed; installed copy on `c65e522`.
- 2026-11-25 evening: round 7's fit lows and the open R5-FF3 built with tests
  (above), then round 8.
- 2026-11-24/25: overnight, strict review rounds 3 to 6; then round 7 on
  Cody's go, and the live test (passed, 2.0.1 stays installed at `c65e522`).
  At the handoff (`4605049`): about 150 node tests, 280-odd service checks,
  268 mutants; each round's mutants run, the full set not yet in one go;
  round 7 fit's lows open; nothing pushed.
- 2026-11-24/25: 2.0.1 grew through two strict-review rounds (above). At the
  handoff (`ba52be5`): 144 node tests, 171 service checks green; 179 mutants,
  round 2's re-run of 14 survivors stopped by Cody before it finished; the
  controls decision agreed, not built; nothing pushed; Cody's installed copy
  still on main `25ff262`.
