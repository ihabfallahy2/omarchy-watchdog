// One picture of a page after it has been running for a while: node shoot.mjs <url> <out.png> <wait ms> <w> <h> [scale]
import { spawn } from "node:child_process"
import { writeFileSync, mkdtempSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
const [url, out, wait, w, h, scale = 1] = process.argv.slice(2), dir = mkdtempSync(tmpdir() + "/shoot-"), port = 47898
const chrome = spawn(process.env.CHROME || "chromium", ["--headless", "--no-sandbox", "--disable-gpu", "--hide-scrollbars", `--user-data-dir=${dir}`,
  `--remote-debugging-port=${port}`, `--window-size=${w},${h}`, `--force-device-scale-factor=${scale}`, url], { stdio: "ignore" })
const sleep = ms => new Promise(r => setTimeout(r, ms))
try {
  let page
  for (let i = 0; i < 50 && !page; i++) {
    await sleep(200)
    page = await fetch(`http://127.0.0.1:${port}/json`).then(r => r.json()).then(l => l.find(p => p.type === "page")).catch(() => null)
  }
  const ws = new WebSocket(page.webSocketDebuggerUrl), waiting = new Map(); let id = 0
  await new Promise(r => ws.onopen = r)
  ws.onmessage = m => {
    const d = JSON.parse(m.data)
    if (d.method === "Runtime.exceptionThrown") console.log("PAGE ERROR", d.params.exceptionDetails.exception?.description)
    if (d.id) waiting.get(d.id)?.(d.result)
  }
  const call = (method, params = {}) => new Promise(r => { waiting.set(++id, r); ws.send(JSON.stringify({ id, method, params })) })
  await call("Runtime.enable")
  await sleep(+wait)
  writeFileSync(out, Buffer.from((await call("Page.captureScreenshot", { format: "png" })).data, "base64"))
  ws.close()
} finally { chrome.kill(); await sleep(300); rmSync(dir, { recursive: true, force: true }) }
