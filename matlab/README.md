# LUMEN MATLAB files

These three MATLAB files hold the analyses used in the report's MATLAB section. Each one prints a table in the Command Window and saves its figures to `matlab/output/`.

| File | What it does | Report figure / table | Decision it informed |
| --- | --- | --- | --- |
| `run_lumen_peak_hours.m` | Loads the snapshot log (`server/data/lumen.db`, `matlab/snapshots.csv`, or the 5-weekday `sample_snapshots.csv`). It keeps weekday, non-stale rows from 7 AM to 11 PM (Toronto time) and works out, for each floor and hour, the average people count and the energy-average noise level (Leq). It then adds 3-hour trends (`movmean`), the busiest, quietest and loudest hours, and the people-vs-noise fit (`corrcoef`, `polyfit`). It writes `web/src/data/peakHours.json` for the website and saves `floor_2..8_peak_hours.png/.svg` and `slc_all_floors_peak_hours.png/.svg`. | Figure 1 | The typical-weekday charts shown in each floor's detail view, and the data used by the next file |
| `recommendation_threshold_check.m` | Reads `peakHours.json`. It tries recommendation thresholds of 5 to 30 free seats and reports, for each one, how often a floor qualifies, which floor students get sent to on average, and how many seats are left there. Saves `threshold_sensitivity.png`. | Table 1 (its figure is optional, not used in the report) | The 15-free-seat rule behind the "go to Floor N" recommendation |
| `gate_timing_check.m` | Engineering calculation for the two-beam laser door counter. Using the 40 ms filter, the 2 s crossing timeout and a 25 to 30 cm torso, it finds the range of walking speeds each beam spacing counts correctly. Saves `gate_spacing_design_space.png`. | Table 2, Figure 2 | The 12 cm beam spacing and the walking speeds used in gate testing |
| `sample_snapshots.csv` | 5-weekday **sample** snapshot log (`minute,floor,on_floor,seats_free,capacity,noise_db,stale`), in the same format the server logs. | | |

## How to run

Open the repository in MATLAB (R2021a or newer) and run the files in this order. The second file reads what the first one writes.

```matlab
run('matlab/run_lumen_peak_hours.m')
run('matlab/recommendation_threshold_check.m')
run('matlab/gate_timing_check.m')
```

To use real sensor data instead of the sample, export the server's SQLite log first with `npm run export:snapshots`. You can skip this if MATLAB can read `server/data/lumen.db` directly, which needs the Database Toolbox or the `sqlite3` tool.

**Note:** `sample_snapshots.csv` is sample data, not measured data. Figure 1 and Table 1 should be re-run once real logs exist.
