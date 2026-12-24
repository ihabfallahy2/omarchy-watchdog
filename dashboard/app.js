"use strict";
// Model.js and figures.js are the panel's own files, so the page agrees with it on every judgement.
const $ = id => document.getElementById(id);
const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
let strings = {}, lang = "en", sensitivity = "normal", colors = {};
let data = [], now = null, span = 600, hover = null, settling = {}, levels = {};

const t = (key, ...args) => args.reduce((s, a, i) => s.replace("%" + (i + 1), a), strings[key] || key);
const num = (v, d = 0) => v.toLocaleString(lang, { minimumFractionDigits: d, maximumFractionDigits: d });
const pct = v => num(Math.round(v)) + "%", deg = v => num(Math.round(v)) + " °C";
const size = mb => mb >= 1024 ? num(mb / 1024, 1) + " GB" : num(Math.round(mb)) + " MB";
const rate = b => b >= 1048576 ? num(b / 1048576, 1) + " MB/s" : num(Math.round(b / 1024)) + " KB/s";
const el = (tag, text, cls) => { const e = document.createElement(tag); if (text) e.textContent = text; if (cls) e.className = cls; return e; };

// One scale per chart: percentages with percentages, degrees with degrees.
const CARDS = [
  { title: "metric.cpu", unit: pct, top: 100, series: [["cpu", "metric.cpu"]], extra: s => s.mhz ? num(s.mhz / 1000, 1) + " GHz" : "" },
  { title: "metric.ram", unit: pct, top: 100, series: [["ram", "metric.ram"], ["swap", "metric.swap"]], extra: s => size(s.ramUsed) + " / " + size(s.ramTotal) },
  { title: "metric.gpu", unit: pct, top: 100, series: [["gpu", "metric.gpu"]], extra: s => (Model.busiest(s) || {}).kind || "" },
  { title: "dash.temps", unit: deg, low: 20, top: 100, series: [["cpuTemp", "metric.cpuTemp"], ["gpuTemp", "metric.gpuTemp"], ["nvme", "metric.nvme"]], extra: s => s.fan ? num(s.fan) + " rpm" : "" },
  { title: "metric.net", unit: rate, top: 0, series: [["down", "↓"], ["up", "↑"]], extra: () => "" },
  { title: "metric.io", unit: rate, top: 0, series: [["read", "R"], ["write", "W"]], extra: () => "" },
];
const Model = { busiest };
const LINES = ["accent", "second", "warn"];
const css = name => getComputedStyle(document.documentElement).getPropertyValue("--" + name).trim();
const rgb = hex => { const n = parseInt(hex.slice(1), 16); return { r: (n >> 16) / 255, g: (n >> 8 & 255) / 255, b: (n & 255) / 255 }; };

function levelColor(l) {
  if (l <= 0) return css("fg");
  if (l === 1) return css("warn");
  if (l >= 3) return css("urgent");
  const a = rgb(css("warn")), b = rgb(css("urgent")), hex = k => Math.round((a[k] + b[k]) * 127.5).toString(16).padStart(2, "0");
  return "#" + hex("r") + hex("g") + hex("b");
}

function build() {
  for (const card of CARDS) {
    const box = el("section");
    card.big = el("div", "", "big"); card.legend = el("div", "", "legend"); card.canvas = el("canvas", "", "chart");
    box.append(el("h2", t(card.title)), card.big, card.legend, card.canvas);
    card.box = box;
    $("cards").append(box);
    card.canvas.onpointermove = e => { hover = e.offsetX / card.canvas.clientWidth; draw(); };
    card.canvas.onpointerleave = () => { hover = null; draw(); };
  }
  for (const s of [60, 600, 3600]) {
    const b = el("button", s === 3600 ? t("dash.hour") : t("dash.minutes", num(s / 60)));
    b.onclick = () => { span = s; press(); draw(); };
    b.dataset.s = s;
    $("ranges").append(b);
  }
  const press = () => { for (const b of $("ranges").children) b.setAttribute("aria-pressed", String(+b.dataset.s === span)); };
  press();
  $("coresTitle").textContent = t("section.cores");
  $("procsTitle").textContent = t("dash.processes");
  $("head").append(el("th", t("dash.table")), el("th", t("metric.cpu")), el("th", t("metric.ram")));
  $("title").textContent = t("title.wait");
}

function draw() {
  const end = data.length ? data[data.length - 1].t : 0, seen = data.filter(s => s.t >= end - span);
  if (!seen.length) return;
  const at = hover === null ? null : end - span + hover * span;
  const point = at === null ? null : seen.reduce((a, b) => Math.abs(b.t - at) < Math.abs(a.t - at) ? b : a);
  const shown = point || seen[seen.length - 1];
  for (const card of CARDS) {
    const live = card.series.filter(([id]) => seen.some(s => value(id, s) !== null));
    card.box.hidden = !live.length;
    if (!live.length) continue;
    const first = value(live[0][0], shown);
    card.big.textContent = first === null ? "–" : card.unit(first);
    card.big.style.color = levelColor(point ? 0 : levels[live[0][0]] || 0);
    card.big.append(el("small", point ? new Date(point.t * 1000).toLocaleTimeString(lang) : card.extra(shown)));
    card.legend.replaceChildren(...(live.length > 1 ? live.map(([id, name]) => {
      const e = el("span"), i = el("i"), v = value(id, shown);
      i.style.background = css(LINES[card.series.findIndex(s => s[0] === id)]);
      e.append(i, (strings[name] || name) + " " + (v === null ? "–" : card.unit(v)));
      return e;
    }) : []));

    const c = card.canvas, scale = devicePixelRatio || 1, w = c.clientWidth, h = c.clientHeight, ctx = c.getContext("2d");
    if (c.width !== w * scale || c.height !== h * scale) { c.width = w * scale; c.height = h * scale; }
    ctx.setTransform(scale, 0, 0, scale, 0, 0);
    ctx.clearRect(0, 0, w, h);
    const low = card.low || 0;
    const top = card.top || Math.max(65536, ...live.flatMap(([id]) => seen.map(s => value(id, s) || 0))) * 1.1;
    const x = s => (s.t - end + span) / span * w, y = v => h - 1 - (Math.min(top, Math.max(low, v)) - low) / (top - low) * (h - 8);
    ctx.font = "10px " + getComputedStyle(document.body).fontFamily; ctx.textBaseline = "bottom";
    for (const f of [0, .5, 1]) {
      const v = low + (top - low) * f;
      ctx.fillStyle = css("line"); ctx.fillRect(0, Math.round(y(v)), w, 1);
      if (f === .5) { ctx.fillStyle = css("dim"); ctx.fillText(card.unit(v), 0, y(v) - 2); }
    }
    for (const [id] of live) {
      const color = css(LINES[card.series.findIndex(s => s[0] === id)]);
      let path = [], runs = [path], before = null;
      for (const s of seen) {                      // a gap in time or a sleeping sensor breaks the line
        const v = value(id, s);
        if (v === null || (before && s.t - before > 30)) { path = []; runs.push(path); }
        if (v !== null) { path.push([x(s), y(v)]); before = s.t; }
      }
      for (const run of runs.filter(r => r.length > 1)) {
        ctx.beginPath(); run.forEach((p, i) => i ? ctx.lineTo(...p) : ctx.moveTo(...p));
        ctx.strokeStyle = color; ctx.lineWidth = 1.8; ctx.lineJoin = "round"; ctx.stroke();
        if (live.length === 1) {
          ctx.lineTo(run[run.length - 1][0], h); ctx.lineTo(run[0][0], h); ctx.closePath();
          ctx.globalAlpha = .14; ctx.fillStyle = color; ctx.fill(); ctx.globalAlpha = 1;
        }
      }
      const v = point && value(id, point);
      if (point && v !== null) {
        ctx.fillStyle = css("dim"); ctx.fillRect(x(point), 0, 1, h);
        ctx.fillStyle = color; ctx.beginPath(); ctx.arc(x(point), y(v), 3.5, 0, 7); ctx.fill();
      }
    }
  }
}

function judge(s) {
  for (const id of ORDER) { settling[id] = settle(settling[id], id, s, sensitivity, s.t * 1000); levels[id] = settling[id].level; }
}

function show() {
  const bad = worst(levels, []), level = bad ? bad.level : 0, a = advice(bad, now);
  document.documentElement.style.setProperty("--tint", levelColor(level));
  $("title").textContent = t("title." + level);
  $("advice").textContent = a.key === "rec.mem" ? t(a.key, a.name, size(a.mem)) : a.key === "rec.cpu" ? t(a.key, a.name, pct(a.cpu)) : t(a.key, a.name);
  figure.to(level);
  const cores = $("cores");
  while (cores.children.length < now.cores.length) { const d = el("div"); d.append(el("span")); cores.append(d); }
  now.cores.forEach((v, i) => { cores.children[i].title = pct(v); cores.children[i].firstChild.style.height = Math.max(3, v) + "%"; });
  $("procs").replaceChildren(...sorted(now.procs, false).slice(0, 12).map(p => {
    const r = el("tr"), name = el("td", p.name + (p.pids.length > 1 ? "  ×" + p.pids.length : "")), share = Math.min(100, p.cpu);
    r.style.background = `linear-gradient(90deg, color-mix(in srgb, var(--accent) 16%, transparent) ${share}%, transparent ${share}%)`;
    r.append(name, el("td", num(p.cpu, 1) + "%"), el("td", size(p.mem)));
    return r;
  }));
  draw();
}

const figure = {
  mood: mood(0, false), level: 0, from: POSES[mood(0, false)], target: POSES[mood(0, false)], blend: 1, clock: 0, joy: 0,
  to(level) {
    const next = mood(level, false); this.level = level;
    if (next === this.mood) return;
    this.from = blend(this.from, this.target, this.blend); this.target = POSES[next]; this.mood = next; this.blend = still ? 1 : 0;
    if (still) this.paint();
  },
  paint() {
    const ctx = $("figure").getContext("2d");
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, 264, 264);
    paint(ctx, 264, { kind, mood: this.mood, pose: blend(this.from, this.target, this.blend), blend: this.blend, clock: this.clock, joy: this.joy,
      still, detailed: true, tint: rgb(levelColor(this.level)), shade: rgb(css("bg")), accent: rgb(css("accent")) });
  },
  run() {
    let last = 0;
    const step = ms => {
      if (ms - last > 32) {
        const dt = Math.min(.1, (ms - last) / 1000); last = ms;
        this.clock += dt; this.blend = Math.min(1, this.blend + dt * 4); this.joy = Math.max(0, this.joy - dt / 2.6);
        this.paint();
      }
      requestAnimationFrame(step);
    };
    if (still) this.paint(); else requestAnimationFrame(step);
  }
};
let kind = KINDS[0];

(async () => {
  const setup = await (await fetch("setup.json")).json();
  ({ lang, sensitivity } = setup);
  strings = Object.assign({}, ...setup.strings);      // English, then the language, then its regional variant, and the same three of a pack
  document.documentElement.lang = lang;
  if (KINDS.includes(setup.figure)) kind = setup.figure;
  const c = setup.colors, root = document.documentElement.style;
  const names = { bg: c.background, fg: c.foreground, accent: c.accent, second: c.cyan || c.blue, warn: c.yellow, urgent: c.red };
  for (const k in names) if (names[k] && names[k][0] === "#") root.setProperty("--" + k, names[k]);
  root.colorScheme = c.mode || "dark";
  build();
  figure.run();
  $("figure").onclick = () => { figure.joy = 1; };
  const live = new EventSource("events");
  live.addEventListener("history", e => { data = JSON.parse(e.data); settling = {}; data.forEach(judge); draw(); });
  live.onmessage = e => {
    now = parse(e.data);
    if (!now) return;
    const slim = { ...now }; delete slim.procs; delete slim.cores;
    data.push(slim); if (data.length > 1900) data.shift();
    judge(now); show();
    $("state").textContent = t("dash.live"); $("state").className = "";
  };
  live.onerror = () => { $("state").textContent = t("dash.lost"); $("state").className = "lost"; };
  addEventListener("resize", draw);
})();
