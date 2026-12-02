# LUMEN MATLAB Peak Hours Pipeline

This directory contains the actual **MATLAB** data-processing and visualization pipeline that computes LUMEN's typical-weekday hourly datasets (`people` and `noise_db`) and generates **both peak-hour graphs**:

1. **Foot Traffic by Hour** — occupancy bar chart color-coded by seat availability (`10+ free`, `Under 10 free`, `Full`), dashed floor capacity line, peak callout, and 3-hour moving-average trend (`movmean`).
2. **Noise by Hour** — acoustic $L_{\text{eq}}$ curve across shaded `Quiet` (`<45 dB`), `Low chatter` (`45–60 dB`), and `Social` (`>60 dB`) bands, quietest-hour callout, 3-hour moving-average trend, and occupancy-vs-noise correlation ($R^2$, slope in dB/person via `corrcoef` & `polyfit`).

## Files

| File | Purpose |
| --- | --- |
| `run_lumen_peak_hours.m` | The whole pipeline in one short file: loads the log, computes hourly occupancy, energetic $L_{\text{eq}}$, `movmean(..., 3)` trends, `corrcoef` and `polyfit`, writes `web/src/data/peakHours.json`, and saves the graphs (`floor_2_peak_hours` .. `floor_8_peak_hours` and `slc_all_floors_peak_hours`) in `matlab/output/`. Section 5 tests a Kalman filter for the live noise reading and saves `floor_7_kalman_noise` |
| `sample_snapshots.csv` | 5-weekday sample snapshot log (`minute,floor,on_floor,seats_free,capacity,noise_db,stale`) matching `server/src/persistence.ts` |

## Running in MATLAB or MATLAB Online

Open the repository root (or `matlab/`) in MATLAB and run:

```matlab
run('matlab/run_lumen_peak_hours.m')
```

Or pass an explicit SQLite/CSV path and display interactive figure windows:

```matlab
dataset = run_lumen_peak_hours('matlab/sample_snapshots.csv', true);
```

From a terminal with MATLAB on `PATH`:

```bash
matlab -batch "run('matlab/run_lumen_peak_hours.m')"
```

## Kalman filter for the live noise reading

Section 5 of `run_lumen_peak_hours.m` tests a one-dimensional Kalman filter (local function `kalman1d`) that smooths the live noise level shown on each floor screen, so the Quiet / Low chatter / Social label does not flicker. The hourly $L_{\text{eq}}$ above still uses the raw readings.

The snapshot log only has one reading every 15 minutes, so the section builds a simulated 10-second microphone stream for floor 7 from its hourly $L_{\text{eq}}$ and adds noise with an assumed spread of 3 dB per reading (`sigma`). It tries 25 values of the process noise `Q`, picks the one with the lowest RMS error, and prints the error, label changes per hour and the time to show 90% of a 10 dB jump. The graph `floor_7_kalman_noise` shows raw vs filtered readings, error vs `Q`, and label changes vs response time. Once the microphones are live, set `sigma` to their measured spread and run it again.

The website's `/data` page explains this filter (and the rest of the pipeline) with simple diagrams, and re-runs the same filter in the browser from `web/src/lib/kalman.ts`. See the main README for how `peakHours.json` gets from MATLAB to the React charts.

## Exporting live SQLite snapshots

`server/data/lumen.db` is read with the Database Toolbox `sqlite()` function, or the `sqlite3` command line tool if the toolbox is missing. If neither is available (e.g., MATLAB Online), export the server's SQLite `snapshots` table to `matlab/snapshots.csv` with Node:

```bash
npm run export:snapshots
```

`run_lumen_peak_hours.m` automatically picks up `server/data/lumen.db` or `matlab/snapshots.csv` when present, and falls back to `matlab/sample_snapshots.csv` otherwise.
