<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/arc/lockup-dark.svg">
    <img alt="Locus" src="branding/arc/lockup-light.svg" width="300">
  </picture>
</h1>

**A night light for [Omarchy](https://omarchy.org) that follows the sun:**
gradual fades, timed holds, presets, a warmer bedtime, and pausing for apps
that need true colour.

![The same Omarchy desktop split down the middle: untinted on the left, warmed to 3000K on the right, with Locus's panel open in the warm half](media/hero.png)

Locus warms your screen at sunset, or at hours you pick, and clears it by
sunrise, gradually enough that you're unlikely to notice it happening. It
lives in Omarchy's own shell, drives the `hyprsunset` Omarchy already ships,
and looks like the rest of your bar. (A locus is the path a point traces: the
logo is a warm point on the sun's arc, and the colours a night light moves
through lie on a curve called the Planckian locus.)

![An evening's warm-up over an hour after sunset, then the morning's clear-down over the half hour before sunrise, sped up](media/fade.gif)

## What you get

- **Follows the sun, or your hours.** Sun mode is on from sunset to sunrise,
  worked out on your computer for where you are, and can start up to 3 hours
  before sunset or 2 after. Or pick your own hours, or keep it on all the
  time.
- **Gradual.** The screen warms over an hour after sunset and clears over the
  half hour before sunrise. Choose each length from instant to 3 hours, or
  let them follow twilight, so they stretch in summer and shrink in winter.
- **On, off, or off for a while.** The switch turns Locus on or off, like the
  switches in Omarchy's other panels. One click holds things for a while:
  **Off 1 h**, **Warm 1 h**, **Movie 2.5 h** (milder, 5000K) and **Off till
  morning**. The line under the title says when the screen will next change.
- **Your choice of warmth, down to deep red.** A slider from 5500K to 500K and
  four presets: Mild 4500K, Night 3400K, Warm 2700K, Candle 1900K. Below
  hyprsunset's 1000K floor, a screen shader takes away green and blue until
  only red is left.
- **A warmer bedtime, and dimmer late at night,** both optional. From 22:30 the
  screen moves to a second, warmer level (2200K), an hour later on Friday and
  Saturday nights. From 23:30 it can also dim past what your screen's own
  brightness reaches.
- **Steps aside for apps that need true colour:** any app in real fullscreen,
  apps you name (`steam_app_*` covers every Steam game), and a button to add
  the app in front.
- **The night at a glance.** The panel shows the day from noon to noon: when
  the screen warms and clears, bedtime and dimming, any hold, and now.

  ![A strip from noon to noon: a pale warm-up from sunset to 3000K, a deeper band from bedtime, dimmed, then the clear-down before 6 AM](media/day-strip.png)

- **Looks like Omarchy.** The panel follows your theme, and the bar icon is
  Locus's mark: its point lights up in your theme's accent colour while the
  screen is warm, and disappears when Locus is off.

  ![Locus's panel in five Omarchy themes: Catppuccin Latte, Tokyo Night, Ristretto, Hackerman and Everforest](media/themes.png)

- **Light on your battery.** Locus talks to hyprsunset directly over its
  socket, so in normal running it starts almost no processes (a short
  command about twice a night, telling Omarchy's own Night Light icon to look
  again), and it looks only when something is due (at least once a minute
  while hyprsunset runs, so changes made elsewhere are noticed): about 1,600
  looks a day with the defaults, at a fraction of a millisecond each. See
  [Battery](#battery).
- **Plays well with Omarchy.** Omarchy's own Night Light toggle still works:
  Locus treats it as a hold until its next scheduled change. Locus never
  edits `hyprsunset.conf` or any of Omarchy's files.
- **A command at sunset and sunrise,** if you want one: a dark theme for the
  night, say.
- **Everything from the command line too,** through `omarchy-shell`.

## Battery

A night light runs all day, so Locus is built to cost almost nothing:

| | Sundown 1.x, which Locus grew from | Locus 2.0 |
|---|---|---|
| Looks at hyprsunset | every 15 seconds: 5,760 a day | when something is due, at least once a minute: about 1,600 a day with the defaults, about 1,800 with twilight fades, bedtime and dimming, about 2,900 with three-hour fades into deep red (up to about 3,100 with twilight far north) |
| How | a new `hyprctl` process each time (about 9 ms of processor time) | a message on hyprsunset's own socket (about 0.1 ms) |
| Processes started | about 35,000 a day, counting its shader script | a short command about twice a night (Omarchy's indicator), plus one each way when an app pauses the tint, around a preview, and after a plugin reload at night; hyprsunset itself when the evening needs it; below 1000K, the deep-red shader's script as it changes step (about 20 runs a night, a dozen short processes each); one `readlink` after a long sleep or a time zone change; `wl-paste` when you paste into the place field; and at each start, which includes every plugin reload (Omarchy reloads all plugins when any is installed, updated or changed), a handful: the settings folder check, the runtime folder check, the time zone, the shader check. Disabling or removing Locus runs up to three short shell commands, each done within a few seconds, that take its tint, dimming and deep red off |
| Processor time | more than a minute a day | a few seconds a day |

How it stays that small:

- **It sleeps until something is due:** the next step of a fade, a scheduled
  change, the end of a hold, a switch time in `hyprsunset.conf`. Outside
  fades that's one look a minute; during the hour after sunset, about one
  look per visible step.
- **It talks to hyprsunset directly,** the way `hyprctl` does, instead of
  starting `hyprctl` for every look and change. If the socket ever fails, it
  falls back to `hyprctl` for that one request.
- **It listens instead of polling** for the things it reacts to: Hyprland's
  events for focus, fullscreen and config reloads; file watchers for its
  settings and `hyprsunset.conf`.
- **The panel does almost nothing while it's closed** (its status line
  follows each check), and the 24-hour strip is worked out once per day and
  setting, not every time the panel opens.
- **The deep-red shader script runs only when the shader changes,** not on
  every look. While the deep red itself is on (below 1000K), Hyprland draws
  through a screen shader every frame, a small GPU cost that hyprsunset's own
  tint doesn't have.
- **No network** unless you turn on location detection or type a city, and
  never once your own coordinates are set.

## Install

```bash
omarchy plugin add https://github.com/cwilliams5/omarchy-locus.git --enable
omarchy restart shell
```

The icon appears at the right end of the bar. Left-click it for the panel.

The icon is how Omarchy knows Locus is on: installed this way, dragging it off
the bar (or `omarchy plugin disable`) turns Locus off entirely, and its tint,
dimming and deep red come off the screen. Your settings stay; put the icon
back (`omarchy plugin enable io.github.cwilliams5.locus`) and Locus carries on
as it was.

**Coming from Sundown** (Heliotrope in the marketplace)? Locus brings its
settings over the first time it runs. Then remove it
(`omarchy plugin remove io.github.williamjohndavisiii.heliotrope`): with both
on, the two night lights fight over the one hyprsunset.

Then, optionally:

- **One night light icon instead of two:** Omarchy's own Night Light stays in
  its indicators widget. To leave only Locus's, give the `omarchy.indicators`
  entry in `~/.config/omarchy/shell.json` an `items` list without it (a stock
  file has none, so list the rest: `["PasswordlessSudo", "ScreenRecording",
  "RemoteSession", "Reminder", "Dnd", "StayAwake"]`).
- **Locus among Omarchy's indicators** instead of on its own: see
  [Show it with Omarchy's indicators](#show-it-with-omarchys-indicators).

**Dependencies:** none beyond Omarchy. It uses `hyprsunset`, Omarchy's
Quickshell shell, `jq` and `curl`, which Omarchy ships. Only for development:
`node`, for the tests.

**What it changes:** it writes only its own two settings files,
`~/.local/state/omarchy/settings/locus.json` and `locus-state.json` (readable
only by you), and a few small files in its own folder, `$XDG_RUNTIME_DIR/locus`
(readable only by you, and gone at logout): a one-line note of what's on
screen and whether it's Locus's, `note-<session>` (so after a shell restart
it takes over its own tint and leaves another's), the id of the Locus running
last, `claim-<session>` (so one being turned off doesn't clear the screen
under one just turned on), and, once the deep red has been used, its shader
files, which Hyprland's `screen_shader` setting points to until Locus takes it
off. Locus uses that folder only while it's a real folder of yours that no one
else can write to, reads the note only as a regular file of yours (at most 128
bytes), and removes a note that's a link rather than follow it. It starts
`hyprsunset` when the screen needs a tint (it keeps running afterwards,
removal included, as the one Omarchy's own toggle starts does; at neutral it
changes nothing). Pasting into the place field runs `wl-paste`, stopped after
2 seconds and 256 bytes; disabling or removing Locus runs up to three short
shell commands that take its tint, dimming and deep red off.
It never edits `hyprsunset.conf`, your Hyprland config or anything else of
Omarchy's. It makes no network requests unless you turn on location detection
or look up a city.

## Updating

```bash
omarchy plugin update io.github.cwilliams5.locus
omarchy restart shell
```

The restart matters: the shell keeps running the code it already loaded
(Quickshell 0.3.2 caches it), so until then the update hasn't taken effect.
From 2.0.1 on, Locus's panel (and its `status` command) says when an update
is installed but not running yet. From 2.0.1 on, the tint stays on through
the restart; the update from 2.0.0 blinks it off once (2.0.0's own way of
stopping) and Locus puts it back.

## Uninstall

```bash
omarchy plugin remove io.github.cwilliams5.locus
rm ~/.local/state/omarchy/settings/locus.json ~/.local/state/omarchy/settings/locus-state.json
```

Locus takes its tint, dimming and deep-red shader off the screen as it's
removed (a tint set by Omarchy's own toggle is left alone). The second line
deletes your settings. If you took `NightLight` out of the indicators, or
added Locus to them, put `~/.config/omarchy/shell.json` back as it was. If
anything is ever left behind: `hyprctl hyprsunset identity` clears a tint,
`hyprctl hyprsunset gamma 100` undoes dimming, and `hyprctl reload` drops the
deep-red shader.

**Tested with** Omarchy 4.5.0, Hyprland 0.56.2, hyprsunset 0.4.0 and
Quickshell 0.3.2, on an Intel laptop with a 2x screen. Sundown, which Locus
builds on, was tested on a MacBook Air (M1, 2020) running Asahi, where the
tint survived a suspend and resume.

## Known limits

- **One temperature for every screen:** hyprsunset applies the same setting to
  all monitors.
- **hyprsunset 0.4.0 changes colour in whole steps of 100K,** so an hour's
  fade from 6500K to 3000K changes the screen 35 times, in steps that grow
  from about 2 mireds at the start to about 11 near 3000K. Locus works fades
  out in finer steps and sends them, and they'll show once hyprsunset applies
  them: it's fixed upstream
  ([hyprwm/hyprsunset#103](https://github.com/hyprwm/hyprsunset/issues/103),
  after [#94](https://github.com/hyprwm/hyprsunset/issues/94)), and arrives
  with hyprsunset's next release.
- **Screenshots and screen recordings don't show the tint,** because it's
  applied on the way to the screen, after capture. Only the deep-red shader
  below 1000K shows up in them. The warm images on this page apply
  hyprsunset's own colour matrix to real screenshots (`media/tint.sh`).
- **After a suspend,** the tint may not come back on some hardware:
  [omacom/omarchy#16052](https://github.com/omacom/omarchy/issues/16052)
  reports it disappearing on an AMD Framework laptop, while hyprsunset still
  reports the old value, so Locus can't tell. Turning Locus off and on sends
  the tint afresh.
- **Omarchy's stock `hyprsunset.conf` clears the tint at 07:00.** Locus reads
  that file, looks just after each of its switch times, and puts the tint
  back within seconds (a minute if hyprsunset switches late, as it can after
  a sleep). To avoid the blink, remove the profile from the file.
- **The tint stays if the shell stops for good:** installing or updating a
  plugin, or `omarchy restart shell`, leaves the screen as it is for the
  Locus that starts next, which takes it over. So a shell that's quit and not
  started again (or that crashes) leaves the tint on, and so does deleting
  Locus's folder by hand instead of `omarchy plugin remove` (which turns it
  off first, as long as its widget is on the bar: if you keep Locus running
  without it, from `plugins[]`, run `omarchy plugin disable
  io.github.cwilliams5.locus` before removing it). Starting the shell again
  hands the screen back to Locus; once it's removed, the commands under
  Uninstall clear what's left.
- **Telling a removal from a reload relies on Omarchy 4.5 handing each
  plugin a view of its own registry entry** (not in Omarchy's plugin docs). If
  a later Omarchy stops doing that, Locus can't tell them apart and leaves the
  screen as it is when disabled or removed (it says so once in the shell's
  log); the commands under Uninstall clear it. And turned off and on again
  within half a second, Locus can find its own cleanup on screen and show
  "Turned off elsewhere"; Back to schedule hands the screen back.
- **A bare `hyprctl hyprsunset identity` isn't seen:** hyprsunset 0.4.0 keeps
  reporting the last temperature after it, and Locus reads only the
  temperature (one request a look; asking `identity get` too would double
  them), so its next change undoes it. Set a temperature (6500 for neutral)
  instead.
- **A tint set elsewhere at exactly the value of the `hyprsunset.conf`
  profile in effect** (Omarchy's toggle's 4000K under a 4000K evening
  profile), set within two minutes of that profile's switch time, looks like
  the switch, so Locus takes the screen back. At other times it's left alone.
- **While Locus is on, it overrides your own `hyprsunset.conf` profiles:** a
  profile's switch is put back to Locus's schedule within seconds. Switch
  Locus off to schedule with `hyprsunset.conf` instead; off, Locus leaves it
  alone.
- **The time zone is only a rough location:** sunset can be off by a while if
  you live far from your time zone's main city. Type your city into the panel
  instead.
- **Below 1000K, Locus's shader changes empty `hyprctl configerrors`:**
  each is a `hyprctl eval`, which clears Hyprland's list of config errors:
  every step of the deep red (about 20 a night with the default fades), three
  or four for each switch or hold into or out of it, and putting it back after each
  config reload (which drops it). To check a
  config change for errors at night, look right after the reload, or set a
  temperature of 1000K or more first. Above 1000K Locus never evals.

---

The rest of this page is the reference: how to use each part, every setting
and command, and notes for changing Locus.

## Using it

| Do this | And |
|---|---|
| Left-click the icon | Open the panel |
| Right-click the icon | Turn Locus on or off |
| Scroll on the icon | Change the temperature |

In the panel, Left and Right change the temperature, Enter or Space turns
Locus on or off, and `m` changes the mode. Up or Down shows a keyboard cursor, as in
Omarchy's own panels: Up and Down then move it between the controls, Left and
Right change or choose within the one it's on, and Enter or Space press it
(moving the mouse hides it again). The mouse wheel over the slider steps 100K
a notch.

![Locus's panel, top and bottom: the switch, hold buttons, the 24-hour strip, temperature and presets, the schedule, bedtime and dimming, and pausing for apps](media/panel.png)

### On, off and holds

The switch at the top of the panel turns Locus on or off. On, it follows the
mode. Switching it off clears the screen, a tint set elsewhere (Omarchy's
toggle, say) included; removing Locus leaves such a tint alone. From then on
it leaves the screen alone until you turn it on again, through restarts too:
it doesn't change hyprsunset at all (it still looks once a minute while
hyprsunset runs, to keep its status right), so Omarchy's toggle and your own
`hyprsunset.conf` work as if Locus weren't there. The icon shows the arc
without its point. The line under the
title says what happens next: "Warm until 6:30 AM", "Warms at 4:47 PM",
"Warm", or "Off".

![The bar icon in three states: warm (the point in the theme's accent), clear (on, but daytime or a hold), and off (no point)](media/icon-states.png)

For a while rather than for good, use the buttons under it: **Off 1 h** and
**Warm 1 h**, then back to the schedule; **Movie 2.5 h**, milder (5000K) for
long enough to watch a film; **Off till morning** for the rest of the night
(or for tonight, if it's still day); and **Back to schedule** ends any hold.
Turning Locus on or off ends a hold too. **Warm 1 h** and **Movie 2.5 h** also
work while Locus is off, which it is again when they end. Changing the
temperature during Movie mode changes it for the rest of the film only; your
saved temperature stays as it was.

### Modes

- **Sun:** on from sunset to sunrise. **Start** moves the beginning up to 3
  hours before sunset or 2 hours after it, in 15-minute steps.
- **Custom:** on between two times you choose.
- **Always:** warm whenever Locus is on.

### Fades

With **Gradual** on, which is the default, Sun and Custom modes warm the
screen over the hour after they turn on, and clear it over the 30 minutes
before they turn off. **Warm up over** and **Clear over** change those
lengths, from at once to 3 hours. Turn Gradual off to change at the scheduled
time instead. Turning Locus on or off always takes about 2 seconds.

In Sun mode, **Follow twilight** times the fades by the sky instead: the
screen warms from the start until civil dusk (when the sun is 6 degrees below
the horizon) and clears from civil dawn until sunrise, so the fades are longer
in summer and in the far north. With **Start** before sunset, the warm-up
starts that much earlier. Where the sun never gets that low, as on summer
nights in the far north, the lengths you set apply.

Locus works a fade out in steps of about 3 mireds and sends one when it has
moved far enough to matter. (hyprsunset 0.4.0 changes colour only in whole
hundreds of Kelvin: see [Known limits](#known-limits).) It looks at hyprsunset
when something is due (a scheduled change, the next step, a switch time in
`hyprsunset.conf`) and otherwise once a minute, so a change made elsewhere is
noticed within a minute. It looks before it sends anything, and a change made
elsewhere is left alone once seen (see [Omarchy's Night Light](#omarchys-night-light)).
The one exception is Locus's own two-second fade when you flip its switch or
start a hold: a change made in those two seconds is overwritten.

### Temperature and presets

The slider runs from 5500K (mild) on the left to 500K (deep red) on the right.
Under it, **Mild**, **Night**, **Warm** and **Candle** set 4500K, 3400K, 2700K
and 1900K in one click. Moving the slider while the night light is off
previews that temperature for 10 seconds.

hyprsunset stops at 1000K, and on some screens that is more orange than red.
Below 1000K, Locus leaves hyprsunset there and adds a Hyprland screen shader
that takes away more green and blue, until 500K shows only red. A screen
shader you already use, like a grayscale one, keeps working underneath. The
shader goes away on a config reload and comes back at once.

### Bedtime and dimming

**Warmer from bedtime** adds a second, warmer level later in the night, in Sun
and Custom modes. From **Bedtime** (22:30 unless you change it), the screen
moves to the **Bedtime level** (2200K) over the warm-up length, or at once
with Gradual off. Nights that start on a Friday or Saturday reach bedtime
later (**Fri and Sat**, an hour unless you change it). A bedtime after
midnight counts for the night before it, and one that has already passed when
the night starts covers the whole night. Once bedtime has come, the slider,
the presets and scrolling on the icon change the bedtime level.

**Dimmer late at night** turns brightness down past what the screen's own
controls reach, through hyprsunset's gamma, in Sun and Custom modes. From
**From** (23:30 unless you change it) it eases down to **Brightness** (80%)
over 15 minutes, or at once with Gradual off, and comes back up with the
morning's clear-down. It stays at full brightness while an app has the night
light paused, during a hold that turns it off, and in Movie mode.

Both are off until you turn them on.

### The 24-hour strip

Under the hold buttons, a strip shows the day from noon to noon: when the
screen warms and clears, how strong the tint is, bedtime and dimming, any
hold, and a mark for now. It's worked out when the panel opens or a setting
changes; while the panel is open only the mark moves, once a minute.

### Omarchy's Night Light

`omarchy toggle nightlight` still works. It uses Omarchy's fixed 4000K, and
Locus leaves that alone until its next scheduled change, even during a
gradual change. Meanwhile Locus's panel says so: "Set elsewhere" (or
"Turned off elsewhere") in its header, and the whole line under it ("Set
elsewhere to 4000K until 6:42 PM"), and **Back to schedule** hands the
screen back to Locus at once. The same goes for any
other change Locus didn't make, such as a `hyprctl hyprsunset temperature`
command (a bare `identity` can't be seen: see Known limits), and
it holds through a shell restart or plugin update, a paused app coming and
going, and a preview (`preview` on the command line, or the slider and presets
while Locus is off), which ends back at the other tint; a change made during
the preview is kept. While Locus is on, its slider, presets and `set` take over
instead: the other tint ends and Locus's own level follows (in the day, after
the usual 10-second preview). Switching
Locus off clears it too. Omarchy's
Night Light icon only reads hyprsunset when it starts and after its own
toggle, so Locus tells it to look again once the tint crosses 6000K, the line
Omarchy reads as on; at night that icon then shows as on, and pressing it
turns the tint off until Locus's next change.

## Pausing for apps

Some apps need true colour, like games and photo or video editors. Locus can
keep the screen neutral while one of them is in front, and warm it again when
you leave it. The **Pause** section of the panel has:

- **For fullscreen apps:** any app in real fullscreen (Super+F). A maximized
  window doesn't count.
- **The app in front**, with a button to pause whenever it's in front, or to
  stop. The apps you've added are listed under it, each with a button to take
  it off.

A name ending in `*` matches every app whose class starts with the rest, so
`steam_app_*` covers every game started from Steam. Add one like that with
the `pauseapp` command below.

While an app has it paused, the switch stays on, and the status line and the
icon's tooltip name the app. Locus hears about focus and fullscreen changes
from Hyprland rather than polling. With **For fullscreen apps** on, it asks
Hyprland for its window list after a focus change or a window closing (no
process, a fraction of a millisecond), since only that list says whether a
window is really fullscreen.

## Run a command at sunset and sunrise

Locus can run a command of yours as the schedule turns on and off, for example
to switch to a dark theme for the night:

```bash
omarchy-shell io.github.cwilliams5.locus.control oncommand "omarchy theme set tokyo-night"
omarchy-shell io.github.cwilliams5.locus.control offcommand "omarchy theme set catppuccin-latte"
omarchy-shell io.github.cwilliams5.locus.control runcommand on    # Try it now
```

They run in the background with `sh -c`, only when the schedule itself
changes (Sun or Custom mode), including when you change the schedule so it
says the other, but not for holds, pausing, or turning Locus on or off. While
Locus is off, nothing runs. If the computer was asleep at sunset, the command
runs when it wakes; if it slept through the whole night, nothing runs.
Restarting the shell doesn't run either. Set one to `""` to stop it.

They belong to the computer you set them on: they're kept in the private
`locus-state.json` (see [Settings](#settings)), never in `locus.json`, so
syncing or sharing your settings never brings a command along. A command
found in `locus.json` (put there by hand, by an older version, or in a file
someone gave you) isn't run or moved: Locus leaves it in the file, says so
once in a notification, and lists it under `ignoredCommands` in `status`.
Set it again on this machine with the commands above if you want it.

## Location

Sun mode uses the first of these it finds:

1. A city or coordinates you enter with the pencil button in the panel (the
   field takes typing, Backspace and pasting; a name with accents typed with
   a dead key loses them, so paste it instead)
2. Your detected location, if the crosshairs button is on
3. Omarchy's weather location, if it has coordinates and not only a name
4. The main city of your system time zone, from `/usr/share/zoneinfo/zone1970.tab`

A city is looked up once, when you press Enter, with
[Open-Meteo](https://open-meteo.com)'s geocoding service, which receives the
name you typed and nothing else. The first place it finds is kept with its
coordinates, so it isn't asked again; if it picks the wrong one, enter
coordinates instead: `52.52, 13.40`, `52.52N 13.40E`, or degrees, minutes and
seconds like `52°31'12"N 13°24'18"E`. Coordinates never leave your computer:
anything you type with a digit in it is read here, and if it can't be read as
coordinates it's refused rather than looked up. Place names come from
[GeoNames](https://www.geonames.org) (CC BY 4.0).

If none of these is available, Sun mode is warm whenever Locus is on, as in
Always mode, until you enter a location.

Location detection is off by default. It asks `geo.omarchy.org` for the city
of your IP address, as Omarchy's weather widget does, when the shell starts,
every three hours (every five minutes until a lookup works), and after a long
sleep; a plugin reload within three hours of a lookup that answered doesn't
ask again. The last answer is kept so it works
offline, and is deleted when you turn this off. A VPN will make it report the
VPN's location.

## Commands

```bash
ID=io.github.cwilliams5.locus.control

omarchy-shell $ID status                # Everything, as JSON
omarchy-shell $ID on                    # Locus on: follow the mode
omarchy-shell $ID off                   # Locus off until you turn it on
omarchy-shell $ID toggle
omarchy-shell $ID set 3000              # Save a temperature, from 500 to 5500
omarchy-shell $ID preset candle         # Or mild, night, warm
omarchy-shell $ID preview 2000          # Show a temperature for 10 seconds
omarchy-shell $ID schedule sun          # Or custom, or always
omarchy-shell $ID hours 21:00 07:00     # Custom on and off times
omarchy-shell $ID location "52.52, 13.40"
omarchy-shell $ID location Berlin       # Looked up once; status shows what it found
omarchy-shell $ID location ""           # Back to the automatic location
omarchy-shell $ID autolocation on       # Or off: detect location from your IP
omarchy-shell $ID offset 30             # Sun mode starts 30 min before sunset; negative is after
omarchy-shell $ID ramp off              # Or on: change gradually
omarchy-shell $ID fade 60 30            # Warm-up and clear-down in minutes, 0 to 180
omarchy-shell $ID twilight on           # Or off: Sun mode's fades follow dusk and dawn
omarchy-shell $ID hold off 60           # Off for 60 minutes; or hold on 60: warm for 60
omarchy-shell $ID movie                 # 5000K for 2.5 hours; or hold movie 100 for 100 minutes
omarchy-shell $ID morning               # Off for the rest of the night
omarchy-shell $ID resume                # End any hold
omarchy-shell $ID bedtime on            # Or off, or a time: bedtime 22:30
omarchy-shell $ID bedtimetemp 2200      # The bedtime level
omarchy-shell $ID weekend 60            # Bedtime this much later on Friday and Saturday nights
omarchy-shell $ID dim on                # Or off, or the time it starts: dim 23:30
omarchy-shell $ID dimlevel 80           # Brightness at its dimmest, 50 to 100 percent
omarchy-shell $ID pausefullscreen on    # Or off
omarchy-shell $ID pauseapp gimp on      # Or off; steam_app_* matches every Steam game
omarchy-shell $ID pausefront            # Pause for the app in front, or stop
omarchy-shell $ID oncommand "..."       # Run as the schedule turns on; "" for none
omarchy-shell $ID offcommand "..."      # Run as it turns off
omarchy-shell $ID runcommand on         # Run one now, to try it
```

A command that changes a setting answers `ok`, `invalid` for input it can't
use, and `refused` while a settings file has a problem that keeps it from
being saved (the panel and a notification say what's wrong; a write that
fails afterwards is rolled back and said the same way).

## Settings

Your choices are saved in `~/.local/state/omarchy/settings/locus.json`, which
is safe to back up or keep in your dotfiles: it holds no commands (those stay
on each computer, in `locus-state.json`), and Locus never runs one found in
it. The panel and the commands above
change it, and you can edit it by hand. If a hand edit leaves it unreadable (a
stray comma) or gives a value Locus can't use (`"enabled": "false"` in quotes,
a time it can't read), Locus keeps the settings it last read, saves nothing
over the file until it's fixed, and says so in the panel and in a
notification, naming the keys. Keys it doesn't know are kept when it saves.

| Setting | Default | What |
|---|---|---|
| `mode` | `"sun"` | `sun`, `custom` or `always` |
| `temperature` | `3000` | The night's temperature, 500 to 5500 Kelvin |
| `onTime`, `offTime` | `"21:00"`, `"07:00"` | Custom mode's hours |
| `sunsetOffset` | `0` | Minutes before sunset Sun mode starts (negative: after), -120 to 180 |
| `ramp` | `true` | Gradual: fade rather than switch |
| `fadeIn`, `fadeOut` | `60`, `30` | Warm-up and clear-down lengths in minutes, 0 to 180 |
| `twilight` | `false` | Sun mode's fades follow civil dusk and dawn instead |
| `bedtime` | `false` | A second, warmer level later in the night |
| `bedtimeAt` | `"22:30"` | When bedtime starts |
| `bedtimeTemperature` | `2200` | The bedtime level |
| `weekendDelay` | `60` | Minutes later on Friday and Saturday nights, 0 to 180 |
| `dim` | `false` | Dimmer late at night |
| `dimFrom` | `"23:30"` | When dimming starts |
| `dimPercent` | `80` | Brightness at its dimmest, 50 to 100 |
| `pauseFullscreen` | `false` | Neutral while an app is in real fullscreen |
| `pauseApps` | `[]` | App classes to pause for (up to 32; a trailing `*` matches a prefix) |
| `autoLocation` | `false` | Detect location from your IP address |

Things that change by themselves, or are private, go in `locus-state.json`
beside it instead, so syncing your settings never syncs your location: whether
Locus is on (`enabled`), any hold (`override`), the city or coordinates you
entered, the detected location, and the commands to run at sunset and sunrise
(`onCommand`, `offCommand`, set with `oncommand` and `offcommand`: this
computer's alone). Locus keeps both files readable only by
your account. If you used Sundown, Locus copies its settings
(`heliotrope.json`) once, the first time it runs, into the private
`locus-state.json`, and sorts them into the two files from there, so Sundown's
coordinates never pass through the file you sync (any commands in that file
aren't taken: set them with `oncommand` and `offcommand`). Then remove Sundown (listed
as Heliotrope): `omarchy plugin remove io.github.williamjohndavisiii.heliotrope`.
Both would drive the same hyprsunset, each taking the other's changes for
changes made elsewhere.

## Show it with Omarchy's indicators

An unofficial workaround, optional: to have the icon appear among Omarchy's
indicators instead of on its own:

1. Hide Locus's own icon (it stays on the bar, a single pixel, and opens the
   panel for the indicator; a pixel rather than nothing so Tab can still reach
   Locus's panel, which means Omarchy's numbered panel keys count it as a
   slot to the right of the others):

   ```bash
   omarchy-shell shell setBarWidget io.github.cwilliams5.locus showIcon false '{}'
   ```

   Don't drag the icon off the bar instead: Omarchy counts a plugin installed
   with `--enable` as on only while its widget is on the bar, so removing the
   icon turns Locus off. To bring the icon back, run the same command with
   `true`.
2. Add this to the `omarchy.indicators` `items` in
   `~/.config/omarchy/shell.json`, using your own home folder:

```
../../../../../../../home/YOU/.config/omarchy/plugins/io.github.cwilliams5.locus/Indicator
```

The path is relative to Omarchy's indicators folder, because Omarchy has no
supported way to load another plugin's indicator yet.

## Developing

```bash
tests/run          # every test; tests/run quick for the node tests only
```

The node tests (`tests/model.test.js`, run in three time zones) cover the
schedule, fades, holds, bedtime, dimming, twilight, the status line and the
settings files, including day-long simulations that count checks and measure
every step, and run the sun schedule on date-line clocks and with distant
coordinates against an independent formula. `tests/service.test.sh` runs the
real service and panel in a throwaway Quickshell on Qt's offscreen platform,
against scratch files, stand-in commands and a stand-in hyprsunset that speaks
its socket protocol (`tests/fake-hyprsunset.py`), so nothing reaches your screen
or settings: nights, fades, pausing, previews, holds, changes made elsewhere,
`hyprsunset.conf` switches, the deep-red shader, dimming, commands, a hung or
missing hyprsunset, removal and reload, the panel's own buttons, switches and
keys, and broken, emptied, replaced and read-only settings files.
`node tests/mutate.js --all --jobs 4` puts known bugs back one at a time (each
fixed bug, and the reviews' own one-line breaks to the core) and checks that a
test catches each (`--confirm` runs the service test again for each catch, so
a flaky check can't pass for one). `omarchy plugin validate .` checks the manifest. [CLAUDE.md](CLAUDE.md) explains how Locus works and the rules it
keeps, and `docs/PLAN.md` what's still open and the decisions behind it.

The warm screenshots are made with `media/tint.sh`, which applies hyprsunset's
own colour matrix to a screenshot (it needs ImageMagick and Python), and the
logo files with `python3 branding/build.py` (it needs `rsvg-convert`).

## Credits

Locus is a hard fork of [Sundown](https://github.com/WilliamJohnDavisIII/omarchy-sundown) by [William John Davis III](https://github.com/WilliamJohnDavisIII) (MIT), listed in the Omarchy plugin marketplace as Heliotrope. Its foundation is their work: the sun times and location, the way it drives `hyprsunset` and notices changes made elsewhere, the panel, and the extra-warm shader. Their commits are kept in this repository's history.

Built on:

- [hyprsunset](https://github.com/hyprwm/hyprsunset) by the Hyprland project: it puts the colour on the screen. Locus tells it what and when.
- [Omarchy](https://omarchy.org) and its [Quickshell](https://quickshell.org)-based shell, which Locus runs inside and takes its look from.
- NOAA's [solar calculator equations](https://gml.noaa.gov/grad/solcalc/calcdetails.html), for sunrise, sunset and twilight.
- Tanner Helland's [temperature-to-colour fit](https://tannerhelland.com/2012/09/18/convert-temperature-rgb-algorithm-code.html), which hyprsunset uses and the 24-hour strip draws with.
- Optional, only when you use them: Omarchy's location service (`geo.omarchy.org`), and [Open-Meteo](https://open-meteo.com)'s geocoding with place names from [GeoNames](https://www.geonames.org).

Ideas, not code, from:

- [Dusk](https://github.com/ReidenXerx/omarchy-dusk) by ReidenXerx (MIT): starting before sunset; a fade length you choose; stepping aside for fullscreen apps and apps you name, with a button for the app in front; spacing fade steps by what the eye can tell apart (a few mireds) and looking about once a minute; reading `hyprsunset.conf`'s own switch times so they aren't taken for you; "off until morning" and "warm for an hour"; dimming late at night, below the screen's own minimum, eased in.
- [f.lux](https://justgetflux.com): the night light the rest descend from, including disabling for fullscreen apps, for the app in front, and for an hour; Movie mode; named colour presets like Candle; a warmer bedtime, and sleeping in at weekends; switching to dark mode at sunset.
- [Sunset Night Light](https://github.com/agkrishnendu/omarchy-nightlight) by agkrishnendu: a second, warmer temperature later in the evening.
- [Redshift](https://github.com/jonls/redshift) and [gammastep](https://gitlab.com/chinstrap/gammastep): changing with the sun's height through twilight rather than by the clock; running your own commands as night starts and ends.
- [Moonshine](https://github.com/tiagoabiramia/omarchy-moonshine) by Tiago Abi-Ramia: software dimming for Omarchy.
- [Night Light](https://github.com/key-tone/omarchy-nightlight) by Kenny Keeton: pausing for an hour, or until sunrise; one-click presets, including Night at 3400K and Candle at 1900K; looking up a city with Open-Meteo.

The screenshots show *The Great Wave off Kanagawa* by Katsushika Hokusai (public domain), as shipped with Omarchy's Kanagawa theme.

## License

MIT. See [LICENSE](LICENSE).
