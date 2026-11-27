#!/usr/bin/env node
// Mutation check: plants each entry of tests/mutations.json, one at a time,
// on a scratch copy of the repo, and expects the test suite to fail.
// A mutant the suite survives is behaviour no test really covers.
//
//   node tests/mutate.js            the node tests (about a second each)
//   node tests/mutate.js --all      also the service test (tests/service.test.sh, ~25 min each; use --jobs)
//   node tests/mutate.js <name>...  only these mutants
//   --jobs N                        run N mutants at once (each in its own copy)
//   --confirm                       run the service test again for each mutant it
//                                   killed: a kill that doesn't repeat is FLAKY,
//                                   not a kill (a racy check once "killed" two
//                                   mutants that change nothing it reads)
//
// It copies only files git knows about (`git add` new test files first),
// runs the unmutated suite first and stops if that fails (a red baseline
// would count every mutant as killed), and names the checks that killed each
// mutant. The working copy is never touched.
"use strict"
const fs = require("fs")
const os = require("os")
const path = require("path")
const { execFileSync, spawn } = require("child_process")

const repo = path.resolve(__dirname, "..")
const args = process.argv.slice(2)
const all = args.includes("--all")
const confirm = args.includes("--confirm")
const jobsAt = args.indexOf("--jobs")
const jobs = jobsAt >= 0 ? Math.max(1, Number(args[jobsAt + 1]) || 1) : 1
const only = args.filter((arg, i) => !arg.startsWith("--") && !(jobsAt >= 0 && i === jobsAt + 1))
const mutants = JSON.parse(fs.readFileSync(path.join(__dirname, "mutations.json"), "utf8"))
  .filter((mutant) => only.length === 0 || only.includes(mutant.name))

function copyRepo() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "locus-mutant-"))
  const files = execFileSync("git", ["ls-files", "-z"], { cwd: repo, encoding: "utf8" }).split("\0").filter(Boolean)
  for (const file of files) {
    const from = path.join(repo, file)
    if (!fs.existsSync(from)) continue
    fs.mkdirSync(path.join(dir, path.dirname(file)), { recursive: true })
    fs.copyFileSync(from, path.join(dir, file))
    fs.chmodSync(path.join(dir, file), fs.statSync(from).mode)
  }
  return dir
}

function run(command, commandArgs, dir) {
  return new Promise((resolve) => {
    const child = spawn(command, commandArgs, { cwd: dir, env: Object.assign({}, process.env, { TZ: "America/New_York" }) })
    let out = ""
    child.stdout.on("data", (data) => { out += data })
    child.stderr.on("data", (data) => { out += data })
    // The service test runs about 25 minutes alone, longer beside other runs.
    const timer = setTimeout(() => child.kill("SIGTERM"), 2700000)
    child.on("close", (status) => { clearTimeout(timer); resolve({ status, out }) })
  })
}

// Runs the suite in dir: { passed, failures: [names of failed checks] }. Stops
// at the first command that fails: a mutant the node tests catch doesn't wait
// for the service test.
async function runSuite(dir, serviceOnly) {
  const commands = serviceOnly ? [] : [["node", ["tests/model.test.js"]]]
  if (all) commands.push(["bash", ["tests/service.test.sh"]])
  const failures = []
  let stage = ""
  for (const [command, commandArgs] of commands) {
    stage = command === "bash" ? "service" : "node"
    const result = await run(command, commandArgs, dir)
    for (const line of result.out.split("\n")) {
      const match = line.match(/^(?:FAIL|not ok -) (.*)/)
      if (match) failures.push(match[1].trim())
    }
    // Stopped by the time limit with nothing failed yet: undecided, never
    // counted as a kill (a slow run would otherwise "catch" any mutant).
    if (result.status === null && failures.length === 0) return { passed: false, timedOut: true, failures: [commandArgs.join(" ") + " ran out of time"] }
    if (result.status !== 0 && failures.length === 0) failures.push(commandArgs.join(" ") + " exited " + result.status)
    if (failures.length > 0) break
  }
  return { passed: failures.length === 0, failures, stage }
}

async function judge(mutant) {
  const dir = copyRepo()
  try {
    const file = path.join(dir, mutant.file)
    const text = fs.readFileSync(file, "utf8")
    const count = text.split(mutant.find).length - 1
    if (count !== 1) return { mutant, line: "STALE   " + mutant.name + ": the text to change occurs " + count + " times in " + mutant.file, survived: true }
    fs.writeFileSync(file, text.replace(mutant.find, mutant.replace))
    const result = await runSuite(dir)
    if (result.passed) return { mutant, line: "SURVIVED " + mutant.name + " (" + mutant.why + ")", survived: true }
    if (result.timedOut) return { mutant, line: "TIMEOUT  " + mutant.name + ": undecided, run it again", survived: true }
    if (confirm && result.stage === "service") {
      // Confirmed only when one of the same checks fails again: a timing
      // check failing under load on the rerun "confirmed" kills of mutants
      // no test could reach.
      const again = await runSuite(dir, true)
      const repeated = result.failures.filter((name) => again.failures.includes(name))
      if (again.passed || again.timedOut || repeated.length === 0)
        return { mutant, line: "FLAKY    " + mutant.name + ": failed " + result.failures.join("; ") + ", then "
          + (again.passed ? "passed" : again.timedOut ? "ran out of time" : "only " + again.failures.join("; ")), survived: true }
      return { mutant, line: "killed   " + mutant.name + "  <- " + repeated.join("; ") + " (failed twice)", survived: false }
    }
    // Every failing check named: the first alone hid kills credited to a
    // timing check beside the real one.
    return { mutant, line: "killed   " + mutant.name + "  <- " + result.failures.join("; "), survived: false }
  } finally {
    fs.rmSync(dir, { recursive: true, force: true })
  }
}

async function main() {
  const baselineDir = copyRepo()
  const baseline = await runSuite(baselineDir)
  fs.rmSync(baselineDir, { recursive: true, force: true })
  if (!baseline.passed) {
    console.log("The unmutated suite fails, so no mutant can be judged:\n  " + baseline.failures.join("\n  "))
    process.exit(2)
  }
  let survivors = 0
  let next = 0
  async function worker() {
    while (next < mutants.length) {
      const result = await judge(mutants[next++])
      if (result.survived) survivors++
      console.log(result.line)
    }
  }
  await Promise.all(Array.from({ length: Math.min(jobs, mutants.length) }, worker))
  console.log("\n" + (mutants.length - survivors) + " of " + mutants.length + " killed")
  process.exit(survivors ? 1 : 0)
}

main()
