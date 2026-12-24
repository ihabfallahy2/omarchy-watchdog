import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync, readdirSync } from "node:fs"
import vm from "node:vm"

const root = new URL("..", import.meta.url)
const load = (...names) => {
  const box = vm.createContext({ Math, JSON, isFinite, Array, Object })
  for (const n of names) vm.runInContext(readFileSync(new URL(n, root), "utf8").replace(".pragma library", ""), box)
  return box
}
const M = load("ui/Model.js"), plain = v => JSON.parse(JSON.stringify(v))
const base = { cpu: 10, cpuTemp: 50, ram: 40, swap: 5, gpus: [], nvme: 40, disk: { percent: 50, free: 90000 }, battery: null, down: 0, up: 0, read: 0, write: 0, procs: [] }
const proc = (name, cpu, mem, more = {}) => ({ name, cpu, mem, pids: [[10, 5]], paused: false, protected: false, ...more })

test("a short burst does not raise the alarm, a long one does", () => {
  const hot = { ...base, cpu: 99 }
  let s = null
  for (let t = 1000; t <= 11000; t += 2000) s = M.settle(s, "cpu", hot, "normal", t)
  assert.equal(s.level, 0)
  s = M.settle(s, "cpu", hot, "normal", 13000)
  assert.equal(s.level, 3)
})

test("a dip restarts the count", () => {
  const hot = { ...base, cpu: 99 }
  let s = M.settle(null, "cpu", hot, "normal", 1000)
  s = M.settle(s, "cpu", base, "normal", 9000)
  s = M.settle(s, "cpu", hot, "normal", 14000)
  assert.equal(s.level, 0)
})

test("it does not flicker around a limit", () => {
  let s = { level: 1, up: 0, down: 0 }
  for (let t = 0; t < 60000; t += 2000) s = M.settle(s, "ram", { ...base, ram: t % 4000 ? 83 : 80 }, "normal", t + 1)
  assert.equal(s.level, 1)
  for (let t = 60000; t < 72000; t += 2000) s = M.settle(s, "ram", { ...base, ram: 60 }, "normal", t)
  assert.equal(s.level, 0)
})

test("a full graphics card is only a warning", () =>
  assert.equal(M.tier("gpu", { ...base, gpus: [{ busy: 100 }] }, "strict", false), 1))

test("storage goes by the room left, battery only counts when unplugged", () => {
  assert.equal(M.tier("disk", { ...base, disk: { percent: 97, free: 120000 } }, "normal"), 0)
  assert.equal(M.tier("disk", { ...base, disk: { percent: 97, free: 5000 } }, "normal"), 1)
  assert.equal(M.tier("disk", { ...base, disk: { percent: 99, free: 500 } }, "normal"), 3)
  assert.equal(M.tier("battery", { ...base, battery: { level: 4, discharging: false } }, "normal"), 0)
  assert.equal(M.tier("battery", { ...base, battery: { level: 4, discharging: true } }, "normal"), 3)
})

test("a missing sensor is absent, not zero", () => {
  assert.equal(M.value("gpu", base), null)
  assert.equal(M.value("cpuTemp", { ...base, cpuTemp: null }), null)
})

test("ignored metrics do not count", () => {
  assert.equal(M.worst({ disk: 3, ram: 1 }, ["disk"]).id, "ram")
  assert.equal(M.worst({ disk: 3 }, ["disk"]), null)
})

test("it never blames the session, a paused program or a small one", () => {
  const procs = [proc("Hyprland", 90, 10, { protected: true }), proc("old", 80, 10, { paused: true }), proc("render", 40, 10)]
  assert.equal(M.culprit(procs, false).name, "render")
  assert.equal(M.culprit([proc("tiny", 2, 10)], false), null)
  assert.equal(M.advice({ id: "cpu", level: 2 }, { ...base, procs: [] }).key, "rec.cpuNone")
})

test("rows keep their places under the pointer", () => {
  const procs = [proc("a", 1, 1), proc("b", 9, 1), proc("c", 5, 1)]
  assert.deepEqual(plain(M.arrange(procs, false, 9, [])).map(p => p.name), ["b", "c", "a"])
  assert.deepEqual(plain(M.arrange(procs, false, 9, ["a", "gone", "b"])).map(p => p.name), ["a", "b"])
})

test("bad settings fall back", () => {
  assert.deepEqual(plain(M.settings({ figure: "../x", view: 3, ignored: "cpu", sound: false })), { ...plain(M.DEFAULTS), sound: false })
  assert.deepEqual(plain(M.settings({ ignored: ["cpu", "<img>"] }).ignored), ["cpu"])
})

test("garbage from the sampler is dropped", () => {
  for (const line of ["", "{", "null", "[]", '{"cpu":1}', '{"cpu":"x","ram":1,"procs":[]}']) assert.equal(M.parse(line), null)
  assert.equal(M.parse(JSON.stringify(base)).cpu, 10)
})

test("every figure draws in every mood without an invalid number", () => {
  const D = load("ui/figures.js"), white = { r: 1, g: 1, b: 1 }
  const ctx = new Proxy({}, { set: (o, k, v) => { if (typeof v === "number") assert.ok(isFinite(v), k); return true },
    get: (_, k) => (...a) => a.forEach(v => { if (typeof v === "number") assert.ok(isFinite(v), String(k)) }) })
  for (const kind of D.KINDS) for (const mood of Object.keys(D.POSES)) for (const detailed of [true, false]) for (let c = 0; c < 4; c += .13)
    D.paint(ctx, 100, { kind, mood, pose: D.POSES[mood], blend: 1, clock: c, joy: c % 1, still: false, detailed, tint: white, shade: white, accent: white })
})

test("translations have the same keys and placeholders as English", () => {
  const read = f => JSON.parse(readFileSync(new URL("i18n/" + f, root), "utf8")), en = read("en.json")
  for (const f of readdirSync(new URL("i18n", root))) {
    const other = read(f)
    assert.deepEqual(Object.keys(other).filter(k => !(k in en)), [], f)
    for (const k in other) assert.deepEqual((other[k].match(/%\d/g) || []).sort(), (en[k].match(/%\d/g) || []).sort(), f + " " + k)
  }
  const code = ["Service.qml", "BarWidget.qml", ...readdirSync(new URL("ui", root)).map(f => "ui/" + f), "dashboard/app.js"].map(f => readFileSync(new URL(f, root), "utf8")).join("\n")
  for (const [, k] of code.matchAll(/\bt\("([a-z]+\.[A-Za-z]+)"\)/g)) assert.ok(k in en, k)
})
