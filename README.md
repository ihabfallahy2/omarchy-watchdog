<p align="center"><img src="docs/banner.gif" width="760" alt="Five geometric figures turn calmly, open up, burst into rays and dim again"></p>

<p align="center">
<b>A quiet guard for your <a href="https://omarchy.org">Omarchy</a> bar.</b><br>
A small figure turns calmly in your bar while your computer is fine. When it isn't, it opens up, tells you why and helps you fix it.
</p>

<p align="center">
<img src="https://img.shields.io/badge/Omarchy-plugin-7aa2f7" alt="Omarchy plugin">
<img src="https://img.shields.io/badge/engine-Rust-e0af68" alt="Engine in Rust">
<img src="https://img.shields.io/badge/licence-MIT-9ece6a" alt="MIT licence">
</p>

```bash
omarchy plugin add https://github.com/ihabfallahy2/omarchy-watchdog.git --enable
```

Nothing to compile and nothing else to install.

## What it does

<img src="docs/story.gif" width="380" align="right" alt="The processor gets busy, the cube bursts open, the program is paused and everything calms down">

- **You can read the figure.** Whole is calm. It opens up as things get worse, changes colour, and shakes when they are critical. After five calm minutes it dims and rests.
- **It says what is wrong**, in a sentence, with the program behind it and a button that helps.
- **It lets you act.** Pause a program, resume it or close it, right from the panel.
- **It keeps a diary** of the session: what happened, when, and which program was busy.
- **It isn't noisy.** A short burst of work is ignored, and a warning isn't repeated while nothing gets worse.
- **It changes power profile** in one click, when the computer runs hot.
- **It looks like your theme**, light or dark, and speaks English and Spanish.
- **Click the figure.** It has no purpose. It is just nice.

<br clear="right">

### Three ways to look at it

![Bars, rings and graphs](docs/views.png)

### Processes, diary and settings

![The three other pages](docs/pages.png)

Five figures: orbit, cube, gem, wave and gyro.

### Your theme, always

![Gruvbox, Rosé Pine, Everforest and Catppuccin Latte](docs/themes.png)

### A dashboard with the last hour

![The dashboard in the browser](docs/dashboard.png)

## Using it

| In the bar | |
|---|---|
| Left click | Open the panel |
| Right click | Open the dashboard in the browser |
| Middle click | Make the figure spin |

From a terminal, a script or a key binding:

```bash
omarchy-shell shell toggle ihabfa.watchdog
```

```bash
omarchy-shell ihabfa.watchdog dashboard
```

```bash
omarchy-shell ihabfa.watchdog status
```

`status` prints JSON, so other tools can use it.

The settings are in the panel: figure, view, a number beside the figure, how soon to warn, sound and notifications.

## Light as a feather

A monitor shouldn't be what slows your computer down. The engine is one small Rust program (about 600 KB, no runtime) that reads the kernel's own files, and it looks only as closely as it needs to:

| | Looks every | Processor | Memory |
|---|---|---|---|
| Calm, nearly always | 5 s | **0.2 %** of one core | under 1 MB |
| Something is brewing | 2 s | 0.9 % of one core | under 1 MB |
| Panel open | 1 s | 2.2 % of one core | under 1 MB |

Measured for two minutes on a laptop with about 490 processes. It includes `nvidia-smi`, which is most of the cost; without an NVIDIA card there is none of that. The drawing is done by the Omarchy shell and is not in the table. The figure stops moving when the bar is hidden, the screen is locked or a window is full screen.

## What it watches

Processor (use, each core, speed, temperature, fan), memory, swap, graphics (AMD and NVIDIA), SSD temperature, storage, battery, network and disk. What your computer doesn't have is simply not shown.

**Known limits.** Use of Intel graphics is not shown, because reading it needs extra privileges. The ARM program is built and checked for being reproducible, but it has not been tried on a real ARM computer yet: [tell me how it goes](https://github.com/ihabfallahy2/omarchy-watchdog/issues).

## Private and careful

- Nothing leaves your computer. There is no telemetry and it never connects to the internet.
- It runs as you, never as root, and has no `unsafe` code of its own.
- It only signals your own programs, after checking that each is still the very process you saw. It refuses to touch the desktop itself.
- The dashboard listens on `127.0.0.1` only, behind a random address, and closes itself half a minute after its last page.

## How it is made

| | |
|---|---|
| `Service.qml` | One per session: runs the engine, decides how worried to be, keeps the diary |
| `BarWidget.qml`, `ui/` | The figure and the panel |
| `ui/Model.js` | Every decision, as plain functions with tests |
| `engine/` | The Rust program: sensors, processes, signals and dashboard server |
| `dashboard/` | The page in the browser |
| `bin/` | The engine, built for x86_64 and ARM |

**You don't have to trust the programs in `bin/`.** The build is reproducible: with [rustup](https://rustup.rs) installed, this gives the same files, byte for byte.

```bash
engine/build.sh /tmp/watchdog && cmp /tmp/watchdog/watchdog-x86_64 bin/watchdog-x86_64 && echo identical
```

To run the tests:

```bash
node --test tests/*.test.mjs && (cd engine && cargo test --locked)
```

**Add your language:** copy `i18n/en.json` to your Omarchy language code, such as `i18n/fr.json`, translate it and open a pull request. `tools/pictures.sh` remakes every picture on this page, on invented data.

**Draw your own figures:** copy `ui/figures.js` and `ui/Figures.qml` to a folder `own/` inside the plugin and change them. They replace the ones that come with it, in the bar, the panel and the dashboard, and updates leave them alone.

## Licence

[MIT](LICENSE).
