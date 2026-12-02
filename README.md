# LUMEN

**Decide before you ride.** LUMEN shows live seat availability and noise ("vibe") for every floor of TMU's
Student Learning Centre (SLC), so students know where to go before they line up for the elevator.

A student engineering project for CEN100, Fall 2026. This repository is the real, runnable website and
backend. It runs today on simulated sensors and switches to real ESP32 sensor data by setting one
environment variable.

![Home page](screenshots/home-1440.png)

## What it does

- **Seats free per floor.** Two-beam laser gates at each way onto a floor count people in and out: the beam that
  breaks first and the one that clears last give the direction [1]. Seats free = floor capacity minus the people on it.
  The gates use Class 2 lasers (under 1 mW) [2] and ESP32 boards, whose pins take 3.3 V [3], so each 5 V receiver
  signal goes through a 10 kΩ / 20 kΩ divider (5 × 20/30 = 3.33 V) [4] and a 2N2222 transistor switches the
  lasers [5]. Short beam breaks are ignored by a software debounce [6]. Details are on `/hardware`.
- **Noise per floor.** Decibel-only microphones report one loudness number (Leq) every 10 s [7]. No audio is kept.
  The ESP32 takes the RMS of each 125 ms block from the INMP441 mic [8] in dBFS. The mic's −26 dBFS sensitivity at
  94 dB SPL is a peak level, which is −29 dBFS RMS for a sine, so dB SPL ≈ dBFS (RMS) + 123 [9]. The +120 often quoted
  only applies if dBFS is measured against the RMS of a full-scale sine. The planned sound-meter calibration sets the
  final value.
- **The same data in four places:** the website (`/`), a phone view (`/phone`), the elevator lobby screen
  (`/lobby`) and a screen on each floor (`/floor/7`). There are also two explainers: hardware (`/hardware`) and
  data + math (`/data`), which walks through the MATLAB pipeline and the Kalman filter.
- **Honest about gaps.** If a floor stops reporting for 2 minutes, every screen greys it out and says
  "Last updated N min ago". Zone percentages are estimates (door counters cannot see zones) and are
  marked `estimated: true` in the API and "estimated" on screen. While `SIMULATE=1` is on, every screen
  shows a SAMPLE DATA badge.

## Architecture

```
 ESP32 gate nodes (2 lasers per door)  ─┐
 ESP32 noise nodes (INMP441 mic)       ─┤  Bluetooth LE adverts, 1 per second
                                        ▼
                               ESP32 floor hub (one per floor)
                                        │  Wi-Fi, MQTT (TLS in production)
                                        ▼
                                  MQTT broker (e.g. Mosquitto)
                                        │  lumen/slc/#
                                        ▼
            LUMEN server (Node 22 + TypeScript + Express)  ── SQLite: 1 snapshot per floor per minute
                 │ REST: /api/floors, /api/floors/:n, /api/health
                 │ Server-Sent Events: /api/stream
                 ▼
     Web app (Vite + React)  ──  website, phone view, lobby kiosk, floor kiosks
```

Nodes send Bluetooth LE advertisements (legacy advertising data holds up to 31 bytes; LUMEN uses 15) [10]. The hub
forwards them over MQTT [11]. The server pushes updates to the browsers with Server-Sent Events [12] and keeps one
SQLite row per floor per minute, a repeat for the same minute replacing the first (`INSERT OR REPLACE`) [13].

```
lumen-site/
├── server/                 Node 22 + TypeScript backend
│   ├── config/floors.json  floors 2 to 8: capacity, vibe, zones, gate + mic node IDs
│   ├── scripts/            export-snapshots.mjs (SQLite snapshots -> CSV for MATLAB)
│   ├── src/occupancy.ts    counting logic (running totals, baselines, reboots, staleness, noise median)
│   ├── src/store.ts        live state per floor, API views
│   ├── src/ingest.ts       MQTT topic + payload parsing
│   ├── src/mqtt.ts         broker connection (mqtt.js)
│   ├── src/simulator.ts    SIMULATE=1 fake nodes
│   ├── src/api.ts          REST, SSE, serves the built web app
│   ├── src/persistence.ts  saved gate baselines (JSON) + optional SQLite history
│   └── test/               Vitest
├── matlab/                 MATLAB analytics & plotting pipeline for both peak-hour graphs
│   ├── run_lumen_peak_hours.m      the whole pipeline in one file: load logs, compute, export JSON, plot
│   └── sample_snapshots.csv        5-weekday sample snapshot log (2,439 rows)
├── web/                    Vite + React + TypeScript + React Router
│   ├── src/components/     floor plan, peak-hour charts, QR code, kiosk frame
│   ├── src/data/           MATLAB-generated typical-weekday data (peakHours.json)
│   ├── src/pages/          Home, hardware/, data/ (MATLAB + Kalman explainer), Lobby, FloorScreen, Phone
│   ├── src/lib/            logic (recommendation rule etc.), peak-hour helpers, Kalman port, live data hook
│   └── test/
└── screenshots/
```

## Run it

Needs Node.js 22.12 or newer.

```bash
npm install
npm run dev      # server with SIMULATE=1 on :8080, plus Vite on :5173 with an /api proxy
```

Open http://localhost:5173. Kiosk views: http://localhost:5173/lobby and http://localhost:5173/floor/7.

| Script | What it does |
| --- | --- |
| `npm run dev` | Server (simulated sensors, auto-restart) and Vite dev server together |
| `npm run build` | Type-checks and builds `web/dist` and `server/dist` |
| `npm test` | Vitest for the server and the web logic |
| `npm start` | Production: the server serves the API and the built web app on one port |
| `npm run start:sim` | Same as `npm start` with `SIMULATE=1` |
| `npm run export:snapshots` | Export SQLite `snapshots` table to `matlab/snapshots.csv` for MATLAB |

Production with simulated data:

```bash
npm run build
SIMULATE=1 npm start          # http://localhost:8080
```

## Environment variables

All optional.

| Variable | Default | Meaning |
| --- | --- | --- |
| `PORT` | `8080` | HTTP port |
| `HOST` | `0.0.0.0` | HTTP bind address |
| `SIMULATE` | off | `1` runs fake gate, noise and hub nodes in-process |
| `MQTT_URL` | none | e.g. `mqtt://192.168.1.20:1883` or `mqtts://broker.example:8883`. Turns on MQTT ingest |
| `MQTT_USERNAME`, `MQTT_PASSWORD` | none | Broker credentials |
| `MQTT_CLIENT_ID` | random | Client ID for the server |
| `FLOORS_CONFIG` | `server/config/floors.json` | Path to the floors file |
| `PUBLIC_URL` | the page's own address | Home URL in the lobby QR code (error-correction level M, about 15% of codewords recoverable [14]). Set it to an address phones can reach |
| `STALE_AFTER_S` | `120` | Seconds of silence before a floor is shown as stale |
| `RESET_HOUR` | `3` | Hour of the nightly reset (0 to 23) |
| `RESET_TZ` | `America/Toronto` | Time zone for the nightly reset and the `updated` field |
| `ELEVATOR_WAIT_MIN` | `6` | Elevator wait estimate. It is a configured estimate, not a measurement |
| `STATE_PATH` | `server/data/state.json` (off when simulating) | Saved gate baselines, so a server restart keeps the count |
| `DB_PATH` | `server/data/lumen.db` (`lumen-sim.db` when simulating) | SQLite history file |
| `NO_DB` | off | `1` turns history off |
| `WEB_DIST` | `web/dist` | Built web app to serve |
| `SIM_SILENT_FLOORS` | none | e.g. `2` makes floor 2's fake hub go quiet, to demo stale screens |
| `SIM_SILENT_AFTER_S` | `30` | When the silent floors stop talking |

SQLite history uses `better-sqlite3` if it installed (it is an optional dependency), otherwise Node's built-in
`node:sqlite`, otherwise it is skipped with a log line. Nothing else depends on it.

## How the counting works

Gate nodes send **running totals** (`in_total`, `out_total` since the node booted), never "+1". A missed
message is fixed by the next one. The server keeps, per gate, the totals at the last nightly reset (the
baseline):

```
on_floor   = max(0, sum over the floor's gates of (in_total - out_total) - baseline)
seats_free = max(0, capacity - on_floor)
noise_db   = median of the floor's mics' latest leq_db
```

- **Running totals** measured from a baseline, with a reboot treated as a counter reset, follow the usual
  counter pattern [15]: gate net = carried + (in_total − base_in) − (out_total − base_out).
- **Duplicates and out-of-order messages** are ignored using the 16-bit `seq` (wraparound handled) [16]. A message
  up to 64 behind the newest is a late copy and is dropped [17].
- **Node reboot:** if a gate's totals go down, the node restarted from zero. The people counted so far are
  carried over and that gate is re-baselined at zero.
- **Nightly reset** at `RESET_HOUR` in `RESET_TZ` (default 03:00 Toronto time) sets every baseline to the current
  totals, so small misses never pile up. Baselines are saved to `STATE_PATH`.
- **Stale:** a floor with no message or heartbeat for 2 minutes, or whose hub's MQTT last will says
  `offline` [11], is `stale: true`. Its last numbers are kept and labelled.
- **Noise** is the median of the floor's mics [18], so one odd mic cannot pull the floor's number.
- **Zones** are configured estimates scaled by floor occupancy (`estimated: true`). A full floor shows every zone full.
  The floor plan fills seats in a fixed order from a 32-bit FNV-1a hash [19], so the same count lights the same seats.
- **Recommendation** (web): the closest floor (lowest number) with at least 15 free seats, otherwise the
  matching floor with the most free seats. Stale floors are never recommended. Taking the first floor that is good
  enough, rather than searching for the best, is satisficing [20]; the 15-seat bar is a design choice (below).

## Design parameters

These numbers are team decisions (design choices), not values taken from an outside source. Each web value lives
in one named constant, so tests and screens cannot drift apart. The values are listed here so the validation tests
can confirm or retune them.

| Parameter | Value | Where in code | Why it was chosen | How it will be validated |
| --- | --- | --- | --- | --- |
| Plenty of room | 15 free seats | `PLENTY_OF_ROOM_SEATS` in `web/src/lib/logic.ts` (`pickFor`, `recommend`) | Carried over from the prototype. 15 is 25% to 50% of a floor's seats (30 to 62), so the pick should still have room when you get there | Watching recommendations at the 11:00 to 14:00 peak |
| Filling up | under 10 free seats | `FILLING_UP_SEATS` in `web/src/lib/logic.ts` (`seatColor`, `statusWord`) | Carried over from the prototype. Warns (gold) before a floor is full (red) | Watching recommendations at the 11:00 to 14:00 peak |
| Zone status | 50% Moderate, 75% Busy, 100% Full | `ZONE_MODERATE_PCT`, `ZONE_BUSY_PCT`, `ZONE_FULL_PCT` in `web/src/lib/logic.ts` (`zoneStatus`) | Half and three quarters are easy steps to read at a glance | One-hour headcount comparison at the 11:00 to 14:00 peak |
| Table occupied | 1 person (1 or 2 seats), else 50% of seats | `SMALL_TABLE_MAX_SEATS`, `TABLE_OCCUPIED_FRACTION` in `web/src/lib/floorOccupancy.ts` | A small desk is taken by one person; a bigger table looks taken once half its seats are used | One-hour headcount comparison at the 11:00 to 14:00 peak |
| Room occupied | 1 person (up to 12 seats), else 35% of seats | `SMALL_ROOM_MAX_SEATS`, `ROOM_OCCUPIED_FRACTION` in `web/src/lib/floorOccupancy.ts` | A study room is used by one group at a time; a large hall only looks busy once about a third full | One-hour headcount comparison at the 11:00 to 14:00 peak |
| Noise meter bars | lit = round((dB − 30) / 4), clamped 1 to 10 | `NOISE_METER_BASE_DB`, `NOISE_METER_DB_PER_BAR`, `NOISE_METER_BARS` in `web/src/lib/logic.ts` (`noiseMeter`) | Spreads 30 to 70 dB over 10 bars. Display only: the colour follows the 45 and 60 dB bands | Unit tests in `web/test/logic.test.ts` (no field test, it changes no decision) |
| Beam debounce | ignore breaks under 40 ms | Gate firmware (shown on `/hardware`; not in this repo) | Software debounce [6]; the 40 ms value is the design choice. Shorter than the roughly 90 ms between the two beams at walking speed, so real crossings survive | Walk-through test: 50 walk-throughs each way, fast and slow, with bags |
| Crossing timeout | 2 s | Gate firmware (shown on `/hardware`) | A walk-through takes well under a second, so 2 s leaves room for slow walkers | Walk-through test: 50 walk-throughs each way, fast and slow, with bags |
| Doorway blocked flag | both beams blocked 10 s | Gate firmware (shown on `/hardware`) | Long enough that only someone standing in the doorway trips it | Walk-through test: 50 walk-throughs each way, fast and slow, with bags |
| Laser self-test | every 10 min, lasers off 50 ms | Gate firmware (shown on `/hardware`) | Finds a dead receiver within minutes without getting in the way of counts | Walk-through test: 50 walk-throughs each way, fast and slow, with bags |
| Beam height | 1.0 m (hip height) | Install plan on `/hardware` | Catches the torso, stays below eye level | Walk-through test: 50 walk-throughs each way, fast and slow, with bags |
| Nightly reset | 03:00 America/Toronto | `nightly_reset_hour` in `server/config/floors.json` (env `RESET_HOUR`) | The SLC's quietest hour, so small misses never pile up day after day | Server tests (reset timing across daylight saving) and the one-hour headcount comparison for drift |
| Stale timeout | 120 s | `stale_after_s` in `server/config/floors.json` (env `STALE_AFTER_S`) | Four missed 30 s hub heartbeats | Server stale tests and the `SIM_SILENT_FLOORS` demo |
| Zone estimate | linear: zone % = estimate_pct × floor % / zones_at_occupancy_pct, capped 0 to 100 | `estimateZones()` in `server/src/occupancy.ts` | Door counters cannot see zones; a straight line is the simplest estimate from one number | One-hour headcount comparison at the 11:00 to 14:00 peak |

## Peak hours data (MATLAB pipeline)

`web/src/data/peakHours.json` holds typical-weekday hourly foot traffic and noise levels from 7 AM to 11 PM for floors 2 to 8, plus 3-hour moving-average trends and occupancy-vs-noise regression stats. It powers both charts under the floor detail view on `/` and `/phone`, and is clearly labelled on screen as `"Typical weekday · sample (MATLAB)"` (or `"Typical weekday · MATLAB measured"` once live logs are processed).

The `matlab/` pipeline ([`matlab/run_lumen_peak_hours.m`](matlab/run_lumen_peak_hours.m)) computes both datasets from snapshot logs (`server/data/lumen.db`, `matlab/snapshots.csv`, or the 5-weekday `matlab/sample_snapshots.csv`), generates **both MATLAB graphs** (Foot Traffic by Hour + Noise by Hour) in `matlab/output/`, and exports `web/src/data/peakHours.json`:

```matlab
run('matlab/run_lumen_peak_hours.m')
```

- **Graph 1 (Foot traffic):** weekday mean occupancy clamped to `[0, capacity]`, seat-availability color bars, capacity reference line, and 3-hour `movmean(..., 3)` trend [21]. Missing hours are filled with `fillmissing(x, 'linear', 'EndValues', 'nearest')` [22].
- **Graph 2 (Noise):** energetic equivalent sound level [7] $L_{\text{eq}} = 10 \log_{10}(\text{mean}(10^{\text{dB}/10}))$ [23], the steady level with the same sound energy as the varying readings [24]. It is not the plain average: the two agree only when readings vary by under about 5 dB, and 20, 50 and 80 dB average to 50 dB but give an $L_{\text{eq}}$ of 75 dB [25]. Sound level meters report the same kind of time-averaged level [26]. Bands: `Quiet` (`<45 dB`, the indoor level EPA identified for conversation, sleep and work [27]), `Low chatter` (`45–60 dB`), and `Social` (`>60 dB`, louder than normal conversation [28]), with the `movmean(..., 3)` trend and traffic–noise linear regression ($R^2$ from Pearson's $r$ via `corrcoef` [29], least-squares slope via `polyfit` [30]).

To export live SQLite snapshots to CSV for MATLAB Online or installs without Database Toolbox, run `npm run export:snapshots` before running `matlab/run_lumen_peak_hours.m`.

```json
{
  "source": "sample",
  "description": "Typical weekday, sample sensor snapshot averages computed via MATLAB",
  "pipeline": {
    "engine": "MATLAB",
    "script": "matlab/run_lumen_peak_hours.m",
    "timezone": "America/Toronto",
    "sample_count": 2380
  },
  "hours": [7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23],
  "floors": {
    "7": {
      "people": [3, 11, 22, ...],
      "noise_db": [34.4, 36.1, 38.2, ...],
      "matlab": { "trend_people": [...], "trend_noise_db": [...], "traffic_noise_r2": 0.991 }
    }
  }
}
```

Each floor entry has 17 whole-number occupancy values (`people`), 17 one-decimal energetic $L_{\text{eq}}$ decibel values (`noise_db`), and the MATLAB `movmean`/regression summary matching the 17 hours in `hours`.

### Kalman filter for the live noise reading

Section 5 of the same MATLAB file tests a one-dimensional Kalman filter [31], [32] that would smooth the 10-second noise readings, so a floor's Quiet / Low chatter / Social label stops flickering. It builds a simulated 10 s stream for floor 7 from its hourly $L_{\text{eq}}$, adds 3 dB of noise, tries 25 values of the process noise `Q` and keeps the one with the lowest RMS error. It saves `matlab/output/floor_7_kalman_noise` and does **not** change `peakHours.json`. The live screens still show the median of each floor's mics. The filter is meant to go live once the mics are installed and their real spread is measured. See [`matlab/README.md`](matlab/README.md) and the `/data` page for the math.

### How the MATLAB output reaches the React front end

There is no server call and no upload step. MATLAB writes a file into the web app's source folder and Vite bundles it into the JavaScript at build time.

```
server/data/lumen.db ─┐
matlab/snapshots.csv ─┼─► matlab/run_lumen_peak_hours.m ──► web/src/data/peakHours.json ──► web/src/lib/peakHours.ts ──► PeakHoursCharts.tsx
sample_snapshots.csv ─┘          (MATLAB)                     (committed to git)          (import + types)        (React charts on / and /phone)
```

1. **MATLAB writes the JSON.** Section 3 of `matlab/run_lumen_peak_hours.m` builds a struct (`result.source`, `result.pipeline`, `result.hours`, `result.floors`), then calls `jsonencode(result, 'PrettyPrint', true)` and writes it to `web/src/data/peakHours.json`. The path is worked out from the script's own location (`mfilename('fullpath')`), so it lands in the right place wherever the repo is cloned. `result.floors` is a `containers.Map` keyed `"2"` to `"8"`, which `jsonencode` turns into a JSON object keyed by floor number.
2. **The JSON is committed.** `peakHours.json` is a normal source file in git, so the site builds without MATLAB installed. Re-running MATLAB just overwrites it, and `git diff` shows what changed.
3. **TypeScript imports it.** `web/src/lib/peakHours.ts` does `import peakData from '../data/peakHours.json'` (allowed by `"resolveJsonModule": true` in `web/tsconfig.json`) and gives it types (`PeakHoursDataset`, `FloorPeakData`, `FloorMatlabAnalytics`). If MATLAB ever writes a field with the wrong shape, `npm run build` fails at the type check instead of shipping a broken chart.
4. **Vite bundles it.** On `npm run build` (or live in `npm run dev`), Vite inlines the JSON into the JavaScript bundle. The browser never fetches it separately, so the charts still work when the API is down.
5. **React draws it.** `PeakHoursCharts.tsx` calls `peakFor(floor)` for the selected floor and draws the foot traffic chart from `people` + `matlab.trend_people` and the noise chart from `noise_db` + `matlab.trend_noise_db`. The `source` field picks the label (`sample (MATLAB)` or `MATLAB measured`). If `trend_*` is missing, `movingMean3()` recomputes MATLAB's `movmean(x, 3)` in TypeScript so the chart never breaks.
6. **Tests check the hand-off.** `web/test/peakHours.test.ts` re-reads `matlab/sample_snapshots.csv`, recomputes the hourly means and $L_{\text{eq}}$ in TypeScript and checks they match the JSON, so a mistake in either side is caught by `npm test`. These tests expect the sample data. After exporting measured data, update them to match.

To refresh the charts with new data:

```bash
npm run export:snapshots                                   # only needed without Database Toolbox / sqlite3
matlab -batch "run('matlab/run_lumen_peak_hours.m')"       # rewrites web/src/data/peakHours.json
npm run build                                              # or just keep npm run dev running: Vite hot-reloads the JSON
```

Section 5 (the Kalman test) only writes graphs to `matlab/output/`. It is not part of this hand-off. The `/data` page re-runs the same filter in the browser (`web/src/lib/kalman.ts`) from the floor 7 numbers in `peakHours.json` to show how it behaves. Its random noise comes from the Box–Muller transform [33] fed by a seeded mulberry32 generator (which has no formal published source).

## MQTT reference

Topics use the site code from `floors.json` (`slc`). The server subscribes to `lumen/slc/#`.

**Gate node**, `lumen/slc/f{n}/gate/{name}` (e.g. `lumen/slc/f7/gate/elevator`):

```json
{ "node": "f7-gate-elevator", "seq": 18342, "in_total": 1240, "out_total": 1202, "flags": [], "rssi": -61 }
```

**Noise node**, `lumen/slc/f{n}/noise/{name}` (e.g. `lumen/slc/f7/noise/quiet-side`):

```json
{ "node": "f7-mic-quiet", "seq": 5521, "leq_db": 42.3, "peak_db": 55.1, "window_s": 60 }
```

**Floor hub heartbeat**, `lumen/slc/f{n}/hub/status`: `online` (or `{"status":"online", ...}`) every 30 s.
Hubs should set their MQTT last will on this topic to `offline`; the server then greys out that floor at once.

The `node` IDs must be listed under that floor's `gates` or `mics` in `server/config/floors.json`; anything
else is logged once and ignored. The server announces itself on `lumen/slc/server/status` (retained `online`,
last will `offline`).

## API reference

| Endpoint | Returns |
| --- | --- |
| `GET /api/floors` | `{ site, simulated, public_url, server_time, stale_after_s, elevator_wait_min, elevator_wait_estimated, floors: [...] }`, floors 8 to 2 |
| `GET /api/floors/:n` | One floor (below). Add `?nodes=1` for per-node totals, seq, flags and last seen |
| `GET /api/stream` | Server-Sent Events: `event: floors` with the same body as `/api/floors` on every change (at most 2 per second, and at least every 30 s), plus `: heartbeat` comments every 15 s |
| `GET /api/health` | Uptime, MQTT status, message counters, stale floors, history engine |

```json
{
  "floor": 7, "vibe": "Quiet", "capacity": 60, "on_floor": 38, "seats_free": 22, "noise_db": 42,
  "updated": "11:42:07", "updated_at": "2026-11-18T16:42:07.000Z", "age_s": 3,
  "stale": false, "stale_reason": null,
  "zones": [{ "name": "Quiet Study", "pct": 34, "estimated": true }],
  "elevator_wait_min": 6, "faults": []
}
```

## Pointing it at a real broker

1. Run a broker the hubs can reach. For the class demo, Mosquitto on a laptop on the same phone hotspot:
   `mosquitto -p 1883` (add a password file and TLS before anything leaves the bench).
2. List every node ID in `server/config/floors.json` (capacity, vibe, `gates`, `mics` per floor).
3. Start the server:

   ```bash
   npm run build
   MQTT_URL=mqtt://192.168.43.10:1883 PUBLIC_URL=http://192.168.43.10:8080/ npm start
   ```

4. Check it: `curl localhost:8080/api/health` shows `"mqtt": {"connected": true, ...}` and message counts.
   To test without hardware, publish a message by hand:

   ```bash
   mosquitto_pub -h 192.168.43.10 -t lumen/slc/f7/gate/elevator \
     -m '{"node":"f7-gate-elevator","seq":1,"in_total":40,"out_total":2,"flags":[],"rssi":-60}'
   ```

`SIMULATE=1` together with `MQTT_URL` makes the fake nodes publish through the broker instead of in-process,
which is a quick end-to-end test of a broker.

## Raspberry Pi kiosks

Each lobby or floor screen is a TV with a Raspberry Pi running Chromium full screen. One server update
reaches every screen.

1. Raspberry Pi OS with desktop. Set the Pi to log in automatically and turn off screen blanking
   (`sudo raspi-config` → Display Options → Screen Blanking → No).
2. Lobby screen (portrait TV): rotate the display in Screen Configuration, then open `/lobby`. The design is
   540 × 960 and scales to fill any portrait screen, with letterbox bars if the ratio differs.
3. Floor screen (landscape TV): open `/floor/7` (use the floor's own number). The design is 1280 × 720 and scales to fit.
4. Start Chromium in kiosk mode on boot. Create `~/.config/autostart/lumen.desktop`:

   ```ini
   [Desktop Entry]
   Type=Application
   Name=LUMEN kiosk
   Exec=chromium-browser --kiosk --noerrdialogs --disable-infobars --incognito --check-for-update-interval=31536000 --autoplay-policy=no-user-gesture-required http://lumen-server.local:8080/lobby
   ```

   For a floor screen use `http://lumen-server.local:8080/floor/7`. On newer Raspberry Pi OS the binary is `chromium`.
5. Optional: `sudo apt install unclutter` and add `unclutter -idle 1 &` to hide the mouse pointer.

The screens reconnect on their own (Server-Sent Events with automatic retry, and REST polling while the stream is
down). If the server itself is unreachable, floors grey out after 2 minutes and show when they last updated.

## Accessibility and privacy

- Colour is never the only signal: numbers and words (FULL, Busy, Moderate, NO SIGNAL) are always shown.
- Real buttons and links, 44 px touch targets [34] (inline [n] citation links are exempt), a visible gold focus ring, 4.5:1 text contrast (two floor-map
  tile colours are a shade darker than the prototype for this), and `prefers-reduced-motion` is respected.
- No cameras, no audio kept, no phone scanning, no accounts, no cookies, no analytics. The API only ever holds
  counts and decibel levels. Privacy is built in from the start (Privacy by Design) [35].

## Tests

`npm test` runs Vitest: occupancy from running totals (duplicates, out-of-order `seq`, wraparound, node reboot,
nightly reset, clamp at 0), stale detection (silence, heartbeats, hub last will), the noise median, nightly reset
timing across daylight saving, the simulator, MQTT end to end through an in-process broker (Aedes), and the
recommendation rule and display helpers in the web app, including the noise band edges at 44.9, 45, 60 and 60.1 dB.
It also checks the phone-detection helpers in `web/src/lib/mobile.ts` (User-Agent Client Hints [36] and the
`pointer` media feature [37]), and that every citation on `/hardware`, `/data` and `/` uses a known key and that each
page's reference numbers run 1 to n with no gaps.

## References

Every source used anywhere in this repository (site pages, code comments and the MATLAB pipeline), in IEEE style, numbered in order of first citation in this file. The site keeps the same list in `web/src/lib/references.ts` and numbers it separately on each page.

[1] Point Six Wireless, LLC, "Pulsed wireless directional object counter," U.S. Patent 7 448 548 B1. [Online]. Available: https://patents.google.com/patent/US7448548

[2] The Ohio State University, High Energy Density Physics, "Laser classification." [Online]. Available: https://hedp.osu.edu/classes/laser-training/classification. Accessed: Dec. 1, 2026.

[3] Espressif Systems, "ESP32-WROOM-32 datasheet." [Online]. Available: https://www.espressif.com/sites/default/files/documentation/esp32-wroom-32_datasheet_en.pdf. Accessed: Dec. 1, 2026.

[4] SparkFun Electronics, "Voltage dividers." [Online]. Available: https://learn.sparkfun.com/tutorials/voltage-dividers. Accessed: Dec. 1, 2026.

[5] ON Semiconductor, "P2N2222A amplifier transistors NPN silicon," Datasheet P2N2222A/D. [Online]. Available: https://www.onsemi.com/pdf/datasheet/p2n2222a-d.pdf. Accessed: Dec. 1, 2026.

[6] J. G. Ganssle, "A guide to debouncing," The Ganssle Group, Baltimore, MD, USA, Rev. 3, Jun. 2008. [Online]. Available: https://www.ganssle.com/debouncing.htm

[7] Acoustics: Description, Measurement and Assessment of Environmental Noise, Part 1: Basic Quantities and Assessment Procedures, ISO Standard 1996-1:2016, Mar. 2016. [Online]. Available: https://www.iso.org/standard/59765.html

[8] InvenSense, "INMP441 omnidirectional microphone with bottom port and I²S digital output," Datasheet DS-INMP441-00, Rev. 1.1, May 2014. [Online]. Available: https://invensense.tdk.com/digital/inmp441

[9] J. Lewis, "Understanding microphone sensitivity," Analog Dialogue, vol. 46, no. 2, May 2012. [Online]. Available: https://www.analog.com/en/resources/analog-dialogue/articles/understanding-microphone-sensitivity.html

[10] Silicon Labs, "Bluetooth advertising data basics," Bluetooth documentation. [Online]. Available: https://docs.silabs.com/bluetooth/5.0/bluetooth-fundamentals-advertising-scanning. Accessed: Dec. 1, 2026.

[11] A. Banks, E. Briggs, K. Borgendale, and R. Gupta, Eds., "MQTT Version 5.0," OASIS Standard, Mar. 7, 2019. [Online]. Available: https://docs.oasis-open.org/mqtt/mqtt/v5.0/mqtt-v5.0.html

[12] WHATWG, "9.2 Server-sent events," in HTML Living Standard. [Online]. Available: https://html.spec.whatwg.org/multipage/server-sent-events.html. Accessed: Dec. 1, 2026.

[13] SQLite, "The ON CONFLICT clause." [Online]. Available: https://sqlite.org/lang_conflict.html. Accessed: Dec. 1, 2026.

[14] Seagull Scientific, "Error correction (QR Code)," BarTender help. [Online]. Available: https://help.seagullscientific.com/10.1/en/Content/ErrorCorrection_QRCode.html. Accessed: Dec. 1, 2026. (Levels are defined in ISO/IEC 18004:2015, Information technology: Automatic identification and data capture techniques: QR Code bar code symbology specification.)

[15] InfluxData, "Work with Prometheus counters," Flux documentation. [Online]. Available: https://docs.influxdata.com/flux/v0/prometheus/metric-types/counter/. Accessed: Dec. 1, 2026.

[16] R. Elz and R. Bush, "Serial number arithmetic," RFC 1982, Aug. 1996, doi: 10.17487/RFC1982.

[17] S. Kent, "IP Encapsulating Security Payload (ESP)," RFC 4303, Dec. 2005, doi: 10.17487/RFC4303.

[18] NIST/SEMATECH, "1.3.5.1 Measures of location," in e-Handbook of Statistical Methods. [Online]. Available: https://itl.nist.gov/div898/handbook/eda/section3/eda351.htm. Accessed: Dec. 1, 2026.

[19] L. Noll, K. Vo, D. Eastlake 3rd, and T. Hansen, "The FNV non-cryptographic hash algorithm," RFC 9923, Feb. 2026, doi: 10.17487/RFC9923.

[20] H. A. Simon, "A behavioral model of rational choice," Q. J. Econ., vol. 69, no. 1, pp. 99–118, 1955.

[21] The MathWorks, Inc., "movmean: Moving mean," MATLAB documentation. [Online]. Available: https://www.mathworks.com/help/matlab/ref/movmean.html. Accessed: Dec. 1, 2026.

[22] The MathWorks, Inc., "fillmissing: Fill missing entries," MATLAB documentation. [Online]. Available: https://www.mathworks.com/help/matlab/ref/fillmissing.html. Accessed: Dec. 1, 2026.

[23] U.S. Federal Highway Administration, "Chapter 2: Noise measurements," in Highway Construction Noise: Measurement, Prediction, and Mitigation (Special Report). Washington, DC, USA: U.S. Dept. of Transportation, updated Jun. 28, 2017. [Online]. Available: https://www.fhwa.dot.gov/ENVIRonment/noise/construction_noise/special_report/hcn02.cfm. Accessed: Dec. 1, 2026.

[24] Government of Ontario, "Appendix B: Determining noise exposure and calculating Lex,8," in A Guide to the Noise Regulation under the Occupational Health and Safety Act. [Online]. Available: https://www.ontario.ca/document/guide-noise-regulation-under-occupational-health-and-safety-act/appendix-b-determining-noise-exposure-and-calculating-lex8. Accessed: Dec. 1, 2026.

[25] B. Truax, Ed., "Equivalent energy level," in Handbook for Acoustic Ecology, 2nd ed. Cambridge Street Publishing, 1999. [Online]. Available: https://www.sfu.ca/sonic-studio-webdav/cmns/Handbook5/handbook/Equivalent_Energy_Level.html. Accessed: Dec. 1, 2026.

[26] Electroacoustics: Sound Level Meters, Part 1: Specifications, IEC Standard 61672-1:2013, Sep. 2013. [Online]. Available: https://webstore.iec.ch/publication/5708

[27] Centers for Disease Control and Prevention, "Public health and scientific information," Noise-Induced Hearing Loss. [Online]. Available: https://www.cdc.gov/nceh/hearing_loss/public_health_scientific_info.html. Accessed: Dec. 1, 2026.

[28] National Institute for Occupational Safety and Health, "Noise levels by decibels," CDC Stacks. [Online]. Available: https://stacks.cdc.gov/view/cdc/78630. Accessed: Dec. 1, 2026.

[29] Encyclopaedia Britannica, "Pearson's correlation coefficient." [Online]. Available: https://www.britannica.com/topic/Pearsons-correlation-coefficient. Accessed: Dec. 1, 2026.

[30] NIST/SEMATECH, "4.4.3.1 Least squares," in e-Handbook of Statistical Methods. [Online]. Available: https://itl.nist.gov/div898/handbook/pmd/section4/pmd431.htm. Accessed: Dec. 1, 2026.

[31] R. E. Kalman, "A new approach to linear filtering and prediction problems," Trans. ASME, J. Basic Eng., vol. 82, no. 1, pp. 35–45, Mar. 1960, doi: 10.1115/1.3662552.

[32] G. Welch and G. Bishop, "An introduction to the Kalman filter," Dept. Comput. Sci., Univ. North Carolina at Chapel Hill, Chapel Hill, NC, USA, Tech. Rep. TR 95-041, updated Jul. 24, 2006. [Online]. Available: https://www.cs.unc.edu/~welch/kalman/kalmanIntro.html

[33] G. E. P. Box and M. E. Muller, "A note on the generation of random normal deviates," Ann. Math. Statist., vol. 29, no. 2, pp. 610–611, Jun. 1958, doi: 10.1214/aoms/1177706645.

[34] W3C, "Understanding SC 2.5.5: Target size (Level AAA)," in Understanding WCAG 2.1. [Online]. Available: https://www.w3.org/WAI/WCAG21/Understanding/target-size.html. Accessed: Dec. 1, 2026.

[35] A. Cavoukian, "Privacy by Design: The 7 foundational principles," Information and Privacy Commissioner of Ontario, Toronto, ON, Canada. [Online]. Available: https://www.ietf.org/slides/slides-privacyws-privacy-by-design-the-seven-foundational-principles-00.pdf. Accessed: Dec. 1, 2026.

[36] Web Platform Incubator Community Group, "User-Agent Client Hints," Draft Community Group Report. [Online]. Available: https://wicg.github.io/ua-client-hints. Accessed: Dec. 1, 2026.

[37] MDN Web Docs, "pointer CSS media feature" (Media Queries Level 4). [Online]. Available: https://developer.mozilla.org/en-US/docs/Web/CSS/@media/pointer. Accessed: Dec. 1, 2026.

## Team

CEN100 Engineering Innovation Challenge, Fall 2026. Vathusan Udayakumaran, Aisha Salek, Yusuf Siddiqui,
Dilan Sellathurai, Aarav Rajanikanthan, Iunos Valizada, Namirah Tasniim, Shanthosh Suthaharan, Stavan Shelat.
