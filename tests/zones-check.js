// Run by tests/model.test.js in a child process with TZ set (node reads TZ
// once, at start): Sun mode's on/off against an independent solar-altitude
// formula, every 15 minutes for a week in March and one in June, ignoring a
// quarter of an hour either side of sunrise and sunset. Prints the number of
// mismatches. Usage: TZ=Zone node tests/zones-check.js lat lon
"use strict"
const path = require("path")
const Model = require(path.join(__dirname, "..", "src", "Model.js"))
const lat = Number(process.argv[2]), lon = Number(process.argv[3])

// Low-precision almanac formulae (not NOAA's, which Model.js uses).
function altitude(ms) {
  const d = ms / 86400000 + 2440587.5 - 2451545.0
  const g = (357.529 + 0.98560028 * d) * Math.PI / 180
  const q = 280.459 + 0.98564736 * d
  const L = (q + 1.915 * Math.sin(g) + 0.020 * Math.sin(2 * g)) * Math.PI / 180
  const e = (23.439 - 0.00000036 * d) * Math.PI / 180
  const ra = Math.atan2(Math.cos(e) * Math.sin(L), Math.cos(L))
  const dec = Math.asin(Math.sin(e) * Math.sin(L))
  const gmst = (18.697374558 + 24.06570982441908 * d) % 24
  const ha = (gmst * 15 + lon) * Math.PI / 180 - ra
  const phi = lat * Math.PI / 180
  return Math.asin(Math.sin(phi) * Math.sin(dec) + Math.cos(phi) * Math.cos(dec) * Math.cos(ha)) * 180 / Math.PI
}

const settings = Model.normalizeSettings({ mode: "sun", ramp: false })
const place = { latitude: lat, longitude: lon }
const on = (t) => Model.desiredState(settings, place, t).on
let mismatches = 0, checked = 0, nextWrong = 0
for (const start of [new Date(2026, 2, 8).getTime(), new Date(2026, 5, 18).getTime()]) {
  for (let t = start; t < start + 7 * 86400000; t += 15 * 60000) {
    const dark = (m) => altitude(t + m * 60000) < -0.833
    // Where the sun sets at all: the schedule's next change is the next real flip.
    if (Math.abs(lat) < 60 && t % (3 * 3600000) === start % (3 * 3600000)) {
      const next = Model.scheduleAt(settings, place, t).next
      if (!(next > t && next - t < 26 * 3600000 && on(next - 60000) === on(t) && on(next + 60000) !== on(t))) nextWrong++
    }
    if (dark(-15) !== dark(0) || dark(15) !== dark(0)) continue
    checked++
    if (on(t) !== dark(0)) mismatches++
  }
}
console.log(JSON.stringify({ zone: process.env.TZ, mismatches, nextWrong, checked }))
