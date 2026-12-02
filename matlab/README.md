# LUMEN MATLAB Peak Hours Pipeline

This directory contains the actual **MATLAB** data-processing and visualization pipeline that computes LUMEN's typical-weekday hourly datasets (`people` and `noise_db`) and generates **both peak-hour graphs**:

1. **Foot Traffic by Hour**: occupancy bar chart color-coded by seat availability (`10+ free`, `Under 10 free`, `Full`), dashed floor capacity line, peak callout, and 3-hour moving-average trend (`movmean`, which shrinks the window at the first and last hour [1]). Hours with no usable rows are filled with `fillmissing(x, 'linear', 'EndValues', 'nearest')`: a straight line between neighbouring hours, and the nearest hour at the ends [2].
2. **Noise by Hour**: acoustic $L_{\text{eq}}$ [3] curve, computed from the readings as $10 \log_{10}(\text{mean}(10^{\text{dB}/10}))$ [4], across shaded `Quiet` (`<45 dB`), `Low chatter` (`45–60 dB`), and `Social` (`>60 dB`) bands, quietest-hour callout, 3-hour moving-average trend, and occupancy-vs-noise correlation ($R^2 = r^2$ from Pearson's $r$ via `corrcoef` [5], least-squares slope in dB/person via `polyfit` [6]).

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

Section 5 of `run_lumen_peak_hours.m` tests a one-dimensional Kalman filter [7], [8] (local function `kalman1d`) that smooths the live noise level shown on each floor screen, so the Quiet / Low chatter / Social label does not flicker. The hourly $L_{\text{eq}}$ above still uses the raw readings.

The snapshot log only has one reading every 15 minutes, so the section builds a simulated 10-second microphone stream for floor 7 from its hourly $L_{\text{eq}}$ and adds noise with an assumed spread of 3 dB per reading (`sigma`). It tries 25 values of the process noise `Q`, picks the one with the lowest RMS error, and prints the error, label changes per hour and the time to show 90% of a 10 dB jump. The graph `floor_7_kalman_noise` shows raw vs filtered readings, error vs `Q`, and label changes vs response time. Once the microphones are live, set `sigma` to their measured spread and run it again.

The website's `/data` page explains this filter (and the rest of the pipeline) with simple diagrams, and re-runs the same filter in the browser from `web/src/lib/kalman.ts`. See the main README for how `peakHours.json` gets from MATLAB to the React charts.

## Exporting live SQLite snapshots

`server/data/lumen.db` is read with the Database Toolbox `sqlite()` function, or the `sqlite3` command line tool if the toolbox is missing. If neither is available (e.g., MATLAB Online), export the server's SQLite `snapshots` table to `matlab/snapshots.csv` with Node:

```bash
npm run export:snapshots
```

`run_lumen_peak_hours.m` automatically picks up `server/data/lumen.db` or `matlab/snapshots.csv` when present, and falls back to `matlab/sample_snapshots.csv` otherwise.

## References

IEEE style, numbered in order of first citation in this file. The same sources are listed in the root README and in `web/src/lib/references.ts`.

[1] The MathWorks, Inc., "movmean: Moving mean," MATLAB documentation. [Online]. Available: https://www.mathworks.com/help/matlab/ref/movmean.html. Accessed: Dec. 1, 2026.

[2] The MathWorks, Inc., "fillmissing: Fill missing entries," MATLAB documentation. [Online]. Available: https://www.mathworks.com/help/matlab/ref/fillmissing.html. Accessed: Dec. 1, 2026.

[3] Acoustics: Description, Measurement and Assessment of Environmental Noise, Part 1: Basic Quantities and Assessment Procedures, ISO Standard 1996-1:2016, Mar. 2016. [Online]. Available: https://www.iso.org/standard/59765.html

[4] U.S. Federal Highway Administration, "Chapter 2: Noise measurements," in Highway Construction Noise: Measurement, Prediction, and Mitigation (Special Report). Washington, DC, USA: U.S. Dept. of Transportation, updated Jun. 28, 2017. [Online]. Available: https://www.fhwa.dot.gov/ENVIRonment/noise/construction_noise/special_report/hcn02.cfm. Accessed: Dec. 1, 2026.

[5] Encyclopaedia Britannica, "Pearson's correlation coefficient." [Online]. Available: https://www.britannica.com/topic/Pearsons-correlation-coefficient. Accessed: Dec. 1, 2026.

[6] NIST/SEMATECH, "4.4.3.1 Least squares," in e-Handbook of Statistical Methods. [Online]. Available: https://itl.nist.gov/div898/handbook/pmd/section4/pmd431.htm. Accessed: Dec. 1, 2026.

[7] R. E. Kalman, "A new approach to linear filtering and prediction problems," Trans. ASME, J. Basic Eng., vol. 82, no. 1, pp. 35–45, Mar. 1960, doi: 10.1115/1.3662552.

[8] G. Welch and G. Bishop, "An introduction to the Kalman filter," Dept. Comput. Sci., Univ. North Carolina at Chapel Hill, Chapel Hill, NC, USA, Tech. Rep. TR 95-041, updated Jul. 24, 2006. [Online]. Available: https://www.cs.unc.edu/~welch/kalman/kalmanIntro.html
