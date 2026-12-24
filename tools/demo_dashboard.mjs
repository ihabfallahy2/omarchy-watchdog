// The dashboard on invented data:  node tools/demo_dashboard.mjs [port] [figure] [language]
import { createServer } from "node:http"
import { readFileSync } from "node:fs"
import vm from "node:vm"
const [port = 47899, figure = "cube", lang = "en"] = process.argv.slice(2)
const file = f => readFileSync(new URL("../" + f, import.meta.url), "utf8").replace(".pragma library", "")
const demo = vm.createContext({ Math }); vm.runInContext(file("tools/Demo.js"), demo)
const now = Date.now(), stress = i => i > 1690 ? .97 : i < 560 ? 0 : Math.min(1, (i - 560) / 40) * (i < 900 ? 1 : Math.max(0, 1 - (i - 900) / 50)) * .95
const sample = i => demo.sample(i, stress(i), now - (1799 - i) * 2000)
const colors = { mode: "dark", background: "#1a1b26", foreground: "#c0caf5", accent: "#7aa2f7", cyan: "#7dcfff", yellow: "#e0af68", red: "#f7768e" }
const pages = { "/": ["dashboard/index.html", "text/html"], "/app.js": ["dashboard/app.js", "text/javascript"], "/Model.js": ["ui/Model.js", "text/javascript"], "/figures.js": ["ui/figures.js", "text/javascript"] }
createServer((q, r) => {
  if (q.url === "/setup.json") return r.end(JSON.stringify({ lang, sensitivity: "normal", figure, colors, strings: [JSON.parse(file("i18n/en.json")), JSON.parse(file(`i18n/${lang}.json`))] }))
  if (q.url === "/events") {
    r.writeHead(200, { "Content-Type": "text/event-stream" })
    r.write("event: history\ndata: " + JSON.stringify(Array.from({ length: 1799 }, (_, i) => sample(i))) + "\n\n")
    let i = 1799
    const t = setInterval(() => r.write("data: " + JSON.stringify(sample(i++)) + "\n\n"), 1000)
    return q.on("close", () => clearInterval(t))
  }
  const p = pages[q.url]
  r.writeHead(p ? 200 : 404, { "Content-Type": p ? p[1] : "text/plain" }); r.end(p ? file(p[0]) : "")
}).listen(+port, "127.0.0.1")
