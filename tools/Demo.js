.pragma library
// Invented samples for pictures and recordings: nobody's real processes end up in the README.
// `stress` goes from 0 to 1.
function sample(i, stress, at) {
  function wave(a, b, f) { return a + b * Math.sin(i * f) + b * .5 * Math.sin(i * f * 2.7 + 1) }
  function lim(v) { return Math.max(0, Math.min(100, v)) }
  var cpu = lim(wave(16, 6, .31) + stress * 80), cores = []
  for (var c = 0; c < 12; c++) cores.push(Math.round(lim(cpu + 16 * Math.sin(i * .7 + c * 2.1) * (1 - stress * .7))))
  var ram = lim(41 + stress * 34 + Math.sin(i * .05) * 2)
  return {
    at: at, t: Math.floor(at / 1000), cpu: cpu, cores: cores, mhz: 2100 + stress * 2100, cpuTemp: 46 + stress * 45 + Math.sin(i * .2) * 2,
    ram: ram, ramUsed: ram * 320, ramTotal: 32000, swap: 6 + stress * 12, swapUsed: 480 + stress * 960,
    gpus: [{ kind: "AMD", busy: lim(wave(14, 8, .23) + stress * 30), vram: 30, temp: 44 + stress * 22 }],
    nvme: 38 + stress * 7, disk: { percent: 61, free: 187000 }, battery: { level: 84, discharging: true, watts: 9 + stress * 38 },
    fan: 1800 + Math.round(stress * 2600), down: Math.abs(wave(900000, 800000, .4)), up: Math.abs(wave(120000, 90000, .5)),
    read: Math.abs(wave(300000, 300000, .33)), write: Math.abs(wave(700000, 600000, .21)), load: 1.4 + stress * 11, uptime: 187200,
    procs: [
      { name: "render.py (python3)", cpu: 2 + stress * 68, mem: 900 + stress * 5200, pids: [[4101, 1]], paused: false, protected: false },
      { name: "chromium", cpu: 4.2 + Math.sin(i) , mem: 3140, pids: [[1, 1], [2, 1], [3, 1], [4, 1], [5, 1], [6, 1], [7, 1], [8, 1], [9, 1]], paused: false, protected: false },
      { name: "code", cpu: 2.6, mem: 1480, pids: [[21, 1], [22, 1], [23, 1], [24, 1]], paused: false, protected: false },
      { name: "spotify", cpu: 1.4, mem: 512, pids: [[31, 1], [32, 1]], paused: false, protected: false },
      { name: "blender", cpu: 0, mem: 2210, pids: [[41, 1]], paused: true, protected: false },
      { name: "vite (node)", cpu: .8, mem: 340, pids: [[51, 1]], paused: false, protected: false },
      { name: "quickshell", cpu: .6, mem: 240, pids: [[61, 1]], paused: false, protected: true },
      { name: "Hyprland", cpu: .5, mem: 160, pids: [[71, 1]], paused: false, protected: true },
      { name: "signal-desktop", cpu: .2, mem: 390, pids: [[81, 1], [82, 1]], paused: false, protected: false }
    ]
  }
}
