# Locus plan

What's still open, the decisions not to reopen, and the review findings
accepted as they are. The history (every phase, the 2.0.0 release, all
thirteen strict-review rounds of 2.0.1 with their findings, fixes and tests)
is in git: `git log`, and this file's own history (`git log -p -- docs/PLAN.md`
up to the 2.0.1 release). CLAUDE.md has the rules and the reasons behind them.

## Where things stand (2026-12-05)

- **2.0.5 released** (tag `v2.0.5`, 2026-12-05): the maintainer's fourth
  Medium (#16774, at 2.0.4): the new cleanup of deep-red files unused for a
  day could delete one another Hyprland session still showed (an unchanged
  file keeps its date). Removed; nothing generated is deleted.
- **2.0.4 released** (tag `v2.0.4`, 2026-12-05): the maintainer's third
  Medium (#16774, at 2.0.3: Sundown's import could copy commands in) and a
  whole-plugin "predict the reviewer" sweep, in one release (Cody): Sundown's
  import and the commands at sunset and sunrise removed; location detection
  set on each computer; curl hardened (`-q`, https only, no redirects) with
  the city on stdin and a process per lookup; key repeat and the paste's
  group kill in the location field; the pause list; the teardown's tint and
  dimming under the folder lock, the dimming reset only if it's Locus's; the
  lows (setup skips symlinks, the wrapped shader bounded, old deep-red files
  pruned (removed again in 2.0.5), README texts, the indicator route's
  limits). Three sweep findings
  kept as they are (Accepted: the settings files' rare edges).

- **2.0.3 released** (tag `v2.0.3`, 2026-12-04): the maintainer's second
  Medium (#16774, at 2.0.2): sunset and sunrise commands lived in the synced
  `locus.json`; they're now this machine's alone, in `locus-state.json`, and
  one found in `locus.json` or an import is never run (CLAUDE.md rule 7).
- **2.0.2 released** (tag `v2.0.2`, 2026-12-04): 2.0.1 plus the fix for
  the Medium the marketplace's maintainer found in its review (#16774): the
  deep red's teardown and script now share one lock on the runtime folder,
  and the teardown reads the claim only once it holds it.
- **2.0.1 released** (tag `v2.0.1`, 2026-12-03). Thirteen strict-review rounds (rounds
  12 and 13, on the redesign, ended with nothing above low), every finding
  fixed with a test and every planted mutant caught or shown equivalent; the
  live test of the final code passed on Cody's machine; the test suite's
  seal is asserted by the suite itself (CLAUDE.md, "Working on it"); the
  code moved into `src/`; and the four findings a "predict the reviewer"
  check expected were fixed first (runtime files only in a checked private
  folder, a deadline on the paste's reader itself, refused changes reported
  as refused, the README's processes and limits).
- **Marketplace:** listed 2026-11-22 (omacom/omarchy-plugin-marketplace#15493),
  verified at `25ff262`; the "Plugin verification" request (#16774), filed
  with 2.0.1, now targets 2.0.5. Until it's approved the listing shows "Update
  unverified".
- Nothing else is planned (Cody, 2026-12-03).

## Open

- [ ] **The verification (#16774, now 2.0.5):** approved, or its findings fixed through the
      go-public skill's review loop (`omarchy.md`, section 4): reproduce,
      fix with a test, push only the fix, a reply Cody approves.
- [ ] The Locus row in the dotfiles' customizations doc; remove the local
      worktrees and branches used for 2.0.1.
- [ ] **When a hyprsunset newer than 0.4.0 arrives** (hyprwm/hyprsunset#103,
      the 100K rounding, fixed upstream in 7d75ea3 on 2026-11-24): check that
      a fade really steps finer, then drop the README's Known limit and
      update "Tested with" in the README and CLAUDE.md.
- [ ] After Omarchy, Hyprland, hyprsunset or Quickshell updates: re-check
      CLAUDE.md's platform facts (each says what to look for).

## Decisions (don't reopen without Cody)

- **No daytime tint** (2026-11-20). A day level under 6000K crosses the line
  Locus, Omarchy's Night Light icon and `omarchy toggle nightlight` all read
  as "on", and every fade would mix from it; the bedtime level covers
  "warmer later".
- **None of the heavier features** (2026-11-20): screen effects (Darkroom
  red, grayscale), an ambient light sensor, off during calls or screen
  sharing, a strength per monitor, smart bulbs. Each would add steady work
  or network calls (rule 9).
- **The header switch is Locus on/off,** Omarchy-style, and right-click on
  the icon does the same (2026-11-20). It used to mean "warm now", which
  read "Off until 6:30 AM" when switched off. Manual mode became Always.
- **Defaults** (2026-11-19): presets Candle 1900K, Warm 2700K, Night 3400K,
  Mild 4500K; Movie mode 5000K for 2.5 hours; bedtime off, 22:30, 2200K, 60
  minutes later on Friday and Saturday nights. The bar icon's point keeps
  the theme's accent, not the brand amber.
- **Omarchy's own Night Light stays** (2026-11-24): Locus never writes
  `shell.json` to remove it; while it holds the screen, Locus's panel says
  "Set elsewhere" with Back to schedule.
- **Locus's own controls take over** (2026-11-25): while Locus is on, its
  switch, slider and presets end a tint set elsewhere; switching Locus off
  clears it; removing Locus leaves it.
- **The bar widget isn't optional** (2026-11-24): no hide switch, way back
  or drag-off warning; hiding the icon is only for the indicators route
  (CLAUDE.md, "Omarchy plugin design").
- **Reloads and restarts never touch the screen** (2026-11-26): only a real
  disable or removal clears it, told apart by Omarchy's registry view. Chosen
  over a delayed teardown the next instance cancels (still a race against a
  slow start) and asking the live shell over IPC (polling, a process per
  reload), after a spike on Omarchy's real shell. It replaced nine rounds of
  patching a design where each reload cleared the screen and the next
  instance had to recognize that cleanup.
- **One release for all of 2.0.1's work,** and one marketplace verification
  (2026-11-26); it stays 2.0.1 although it adds small features (2026-12-03).
- **Locus runs no commands of the user's** (2026-12-04): the commands at
  sunset and sunrise were removed in 2.0.4. Each fix of how one could reach
  a computer without being set there exposed another way (the synced file,
  Sundown's import, a copied state file); don't bring them back.
- **Nothing is imported from Sundown** (2026-12-04), for the same reason.
- **Generated deep-red files are never deleted** (2026-12-05): another
  session's screen shader may be one. They're small and the runtime folder
  is emptied at logout.
- **Location detection is each computer's choice** (2026-12-04): a state
  key; one found in `locus.json` isn't used, is said once a session, and is
  dropped at the next save.
- **The tests ship with the plugin** (the installed copy is a git clone);
  the marketplace's baseline passed with them.

## Accepted as they are

Found in review and left, each for the reason given.

- **Locus's own two-second switch fade sends without looking,** so a change
  made elsewhere in those two seconds is overwritten (rule 1's one
  exception; README).
- **A tint set elsewhere that comes back to exactly Locus's level** counts as
  Locus's own, so a removal then takes it off. Defensible: it is Locus's
  level.
- **Under a held "off", hyprsunset restarting while a `hyprsunset.conf`
  temperature profile is in effect** comes up at that value and ends the
  hold. Neither choice there is "off", and it needs hyprsunset to die at
  night under such a profile.
- **A settings file read empty at the very instant of a start** is taken for
  a new one and filled with the defaults. Only an in-place editor save
  landing at that moment does it (chezmoi renames); rule 13 promises the
  half-second wait only while running.
- **Every save writes all the settings,** so a later change of a default
  never reaches existing users. A release that changes a default must say
  so.
- **`omarchy plugin remove` of a Locus kept running from `plugins[]`
  without its widget** deletes the folder without disabling it, which looks
  like a reload, so the tint stays. Documented (README: disable first)
  rather than guessed at from a missing folder.
- **The reload design's own edges,** each rarer than what it replaced: a
  shell quit and never started again leaves the tint (as a crash always
  has); a plugin folder deleted by hand reloads, so the tint stays until a
  reset or the next login; a disable within about 150 ms of an unrelated
  plugin reload is taken for the reload; a reload during a warm-up's joining
  goes back to the warm-up's level.
- **Disabled or removed in the milliseconds before a new Locus's runtime
  check answers** (right after a shell start), the teardown has no claim to
  check and no note to write, and after a restart doesn't yet know the
  screen: it clears nothing. No one disables a plugin that fast.
- **A note write that fails only when Qt commits it** (a full runtime
  folder) is reported as saved by Quickshell 0.3.2, so it isn't retried and
  the note can be a step behind until the next one; and the leftover
  take-off's note (a broken settings file at start) isn't retried before the
  first look. Upstream's, and rare: `/run/user` is a small tmpfs Omarchy
  never fills.
- **Instance ids start with the wall-clock time,** so a clock stepped back
  between a disable and a re-enable can make the new instance's claim look
  older: the old teardown then clears under it (one blink, then the next
  look puts the night back).
- **Settings files, rare edges** (2.0.4 sweep, Cody 2026-12-04): they're
  read whole in the shell, so a FIFO or a huge file behind a symlinked
  `locus.json` could stall it; a save that fails only at Qt's commit is
  reported as saved (Quickshell 0.3.2), so it isn't rolled back or said; a
  hand edit in the instant between the re-read and the save is written over.
  Bounding the reads or reading back each save would rewrite rule 13's
  synchronous re-read before every save, the most reviewed code, right
  before a release. README, Known limits.
- **A command answers `ok` when its change is taken;** a write that fails
  afterwards is rolled back and said in the panel and a notification, not in
  that command's answer.
- **The update from 2.0.0** blinks the tint off once (2.0.0's own teardown)
  and Locus puts it back; the release notes say so.
- **Small costs and tidiness, noted and left:** `chmod 600` on both files at
  every start (keeps the mode right); a second check after some settings
  changes; turning fullscreen pausing on with a fullscreen app already in
  front waits for the next focus event; English-only command-line replies;
  the indicator's peek hold shows on every monitor (the unofficial route);
  the runtime files trust `XDG_RUNTIME_DIR` (Omarchy always has
  `/run/user/<uid>`); some helpers duplicated between the panel and the
  indicator.
- **The test fakes' two limits** (CLAUDE.md, "Working on it"): the fake
  hyprsunset serves clients in parallel, and its slow answers don't slow the
  stand-in `hyprctl`. A serial fake would mean reworking the hang checks.
- **Mutants dropped as equivalent** are named, with the reason, in the
  commits that dropped them (`git log --grep equivalent`); don't plant them
  again without reading why.
